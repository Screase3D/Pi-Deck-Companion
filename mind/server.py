"""Bigger language models, with llama.cpp. It runs as a process of its own and
only listens on a socket in the folder of the user, not on the network."""

import hashlib
import http.client
import json
import os
import queue
import re
import shutil
import socket
import subprocess
import tempfile
import threading
import time

import store

CONTEXT = 6144
ANSWER = 500
# So many times in a row it may call functions for one question.
ROUNDS = 5


class _Line(http.client.HTTPConnection):
    """HTTP over a socket that is a file."""

    def __init__(self, path, timeout):
        super().__init__("localhost", timeout=timeout)
        self.path = path

    def connect(self):
        self.sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.sock.settimeout(self.timeout)
        self.sock.connect(self.path)


class Server:
    """llama-server with one model in memory."""

    def __init__(self, model):
        info = store.MODELS[model]
        folder = store.engine_dir("server")
        runtime = os.environ.get("XDG_RUNTIME_DIR") or tempfile.gettempdir()
        self.folder = tempfile.mkdtemp(prefix="pideck-mind-", dir=runtime)
        self.path = os.path.join(self.folder, "model.sock")
        self.kept = os.path.join(store.base(), "cache")
        os.makedirs(self.kept, exist_ok=True)
        command = [os.path.join(folder, "llama-server"), "--model", store.model_path(model), "--host", self.path, "--offline", "--no-ui", "--jinja",
                   "--ctx-size", str(CONTEXT), "--parallel", "1", "--threads", str(min(4, os.cpu_count() or 4)), "--n-gpu-layers", "0",
                   "--slot-save-path", self.kept, "--log-verbosity", "1", *info.get("options", [])]
        # It does not stay in memory if the assistant is killed. The kernel
        # looks at the thread that has started it, so one stays for that.
        if shutil.which("setpriv"):
            command = ["setpriv", "--pdeathsig", "TERM", "--", *command]
        begun = queue.Queue()

        def keep():
            with open(os.path.join(self.folder, "errors"), "wb") as errors:
                process = subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=errors,
                                           env=os.environ | {"LD_LIBRARY_PATH": folder})
            begun.put(process)
            process.wait()

        threading.Thread(target=keep, daemon=True).start()
        self.process = begun.get(timeout=10)
        end = time.monotonic() + 180
        while time.monotonic() < end:
            if self.process.poll() is not None:
                with open(os.path.join(self.folder, "errors"), encoding="utf-8", errors="replace") as errors:
                    why = " ".join(errors.read().split())[-300:]
                self.close()
                raise store.Trouble("broken", why or f"llama-server {self.process.returncode}")
            try:
                if self.get("GET", "/health")[0] == 200:
                    return
            except OSError:
                pass
            time.sleep(0.1)
        self.close()
        raise store.Trouble("broken", "llama-server does not get ready")

    def get(self, method, path, body=None, timeout=300):
        line = _Line(self.path, timeout)
        try:
            line.request(method, path, json.dumps(body) if body is not None else None, {"Content-Type": "application/json"})
            answer = line.getresponse()
            return answer.status, answer.read()
        finally:
            line.close()

    def stream(self, body):
        """The pieces of an answer. Closing it stops the model."""
        line = _Line(self.path, 600)
        try:
            line.request("POST", "/v1/chat/completions", json.dumps(body | {"stream": True}), {"Content-Type": "application/json"})
            answer = line.getresponse()
            if answer.status != 200:
                raise store.Trouble("broken", answer.read().decode(errors="replace")[:200])
            for text in answer:
                if text.startswith(b"data: ") and text.strip() != b"data: [DONE]":
                    yield json.loads(text[6:])
        finally:
            line.close()

    def close(self):
        self.process.terminate()
        try:
            self.process.wait(timeout=5)
        except subprocess.TimeoutExpired:
            self.process.kill()
            self.process.wait()
        for name in os.listdir(self.folder):
            os.remove(os.path.join(self.folder, name))
        os.rmdir(self.folder)


class Talk:
    """A conversation with a model behind `Server`, which may use functions.
    `use(name, args)` carries them out."""

    def __init__(self, model, rules, tools, use):
        self.info = store.MODELS[model]
        self.rules, self.tools, self.use = rules, tools, use
        self.server = Server(model)
        self.stopped = False
        self.messages = []
        self.used = 0
        self._read_rules(model)

    def _read_rules(self, model):
        """What the rules and functions say is the same every time. Read once,
        it is kept on the SSD: the next start takes a second and not a minute."""
        key = hashlib.sha256(json.dumps([self.rules, self.tools, self.info["file"]["sha256"], store.ENGINES["server"]["version"]]).encode()).hexdigest()[:16]
        name = f"{model}-{key}.rules"
        if os.path.exists(os.path.join(self.server.kept, name)):
            status, _ = self.server.get("POST", "/slots/0?action=restore", {"filename": name})
            if status == 200:
                return
        for old in os.listdir(self.server.kept):
            if old.startswith(model + "-") and old.endswith(".rules"):
                os.remove(os.path.join(self.server.kept, old))
        self.server.get("POST", "/v1/chat/completions", self._request([{"role": "user", "content": "Hallo!"}]) | {"max_tokens": 1})
        self.server.get("POST", "/slots/0?action=save", {"filename": name})

    def _request(self, messages):
        return {"messages": [{"role": "system", "content": self.rules}, *messages], "tools": self.tools, "max_tokens": ANSWER, "cache_prompt": True, "id_slot": 0,
                "stream_options": {"include_usage": True}, "chat_template_kwargs": {"enable_thinking": False}, **self.info.get("sampling", {})}

    def clear(self):
        self.messages, self.used = [], 0

    def _shorten(self):
        """Forgets the first questions when the conversation gets too long."""
        while self.used > CONTEXT - ANSWER - 900 and sum(m["role"] == "user" for m in self.messages) > 1:
            self.messages.pop(0)
            while self.messages and self.messages[0]["role"] != "user":
                self.messages.pop(0)
            self.used = int(self.used * 0.8)

    def answer(self, message):
        self.stopped = False
        self._shorten()
        self.messages.append({"role": "user", "content": message})
        for _ in range(ROUNDS):
            words, calls = "", {}
            pieces = self.server.stream(self._request(self.messages))
            try:
                for piece in pieces:
                    if self.stopped:
                        break
                    self.used = (piece.get("usage") or {}).get("total_tokens", self.used)
                    for choice in piece.get("choices", []):
                        delta = choice.get("delta", {})
                        if delta.get("content"):
                            words += delta["content"]
                            yield delta["content"]
                        for call in delta.get("tool_calls") or []:
                            one = calls.setdefault(call.get("index", 0), {"id": "", "type": "function", "function": {"name": "", "arguments": ""}})
                            one["id"] = call.get("id") or one["id"]
                            one["function"]["name"] += call.get("function", {}).get("name") or ""
                            one["function"]["arguments"] += call.get("function", {}).get("arguments") or ""
            finally:
                pieces.close()
            done = {"role": "assistant", "content": re.sub(r"<think>.*?</think>\s*", "", words, flags=re.S)}
            self.messages.append(done | ({"tool_calls": list(calls.values())} if calls else {}))
            if self.stopped or not calls:
                return
            for call in calls.values():
                try:
                    args = json.loads(call["function"]["arguments"] or "{}")
                except ValueError:
                    args = {}
                self.messages.append({"role": "tool", "tool_call_id": call["id"], "content": self.use(call["function"]["name"], args if isinstance(args, dict) else {})})
            if words.strip():
                yield " "

    def stop(self):
        self.stopped = True

    def close(self):
        self.server.close()
