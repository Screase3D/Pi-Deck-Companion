"""What the assistant on the deck needs: where it comes from, whether it is
there, and how it gets there."""

import hashlib
import json
import os
import platform
import shutil
import sys
import tarfile
import urllib.error
import urllib.request
import zipfile

MB = 1 << 20
MACHINE = platform.machine()
PYTHON = f"cp{sys.version_info.major}{sys.version_info.minor}"
AGENT = "Pi-Deck (https://github.com/Screase3D/Pi-Deck-Companion)"


class Stopped(Exception):
    """The user does not want to wait any longer."""


class Trouble(Exception):
    """Something the user can understand, `kind` is known to the interface."""

    def __init__(self, kind, text=""):
        super().__init__(text or kind)
        self.kind = kind


def _wheel(path, digest, size):
    return {"url": "https://files.pythonhosted.org/packages/" + path, "sha256": digest, "size": size}


def _sherpa(tag, name, digest, size):
    return {"url": f"https://github.com/k2-fsa/sherpa-onnx/releases/download/{tag}/{name}", "sha256": digest, "size": size}


# Neither of them is in Debian 13. Their makers only publish them for Python,
# so this part of Pi-Deck is written in it.
ENGINES = {
    "brain": {
        "version": "0.21.0",
        "module": "litert_lm",
        "files": {
            "aarch64": [_wheel("02/ed/fcc1b32cbfb9b87378b2347ce5264960ff3317fdb6a3ef3822bb55c41d34/litert_lm_api-0.21.0-py3-none-manylinux_2_27_aarch64.whl",
                               "6d8a4fae92bbdd2cbb6dfcd9134201c4f1db1fda20e6b370babbae66637f612e", 28658867)],
            "x86_64": [_wheel("b8/47/c273b02d2f0bd97fc90707d18ed99918ade660f8d5d5a7a7142a25c6c223/litert_lm_api-0.21.0-py3-none-manylinux_2_27_x86_64.whl",
                              "abd1741a9236016f6d43d0ee64a5bc9e40752181021a314eaac48e2879656709", 31594965)],
        },
    },
    "voice": {
        "version": "2.0.4",
        "module": "sherpa_onnx",
        "files": {
            "aarch64-cp313": [
                _wheel("1d/98/85fec18177d519e7a78f5dfea45455334785c65a99017c4231559c0aaac4/sherpa_onnx-2.0.4-cp313-cp313-manylinux2014_aarch64.manylinux_2_17_aarch64.whl",
                       "e6d37cbc0c68f944e22dd920b26dcabf7a83c395ed05d99165c06ab8c1fc83e8", 4901122),
                _wheel("5a/70/2f2e7e829a55e445dd63ab1833e4fdb7853f22eb35d165dff7175356ffec/sherpa_onnx_core-2.0.4-py3-none-manylinux2014_aarch64.whl",
                       "a3660eb06de68740740877fc9362ef871f2ea37f9bc4b9daf1b6309f5ede54a0", 14456127),
                _wheel("62/95/69b4fa4c4ff668252e0316d0153f0408f6a19f9cac2a23f0c7e2f0880638/numpy-2.6.0-cp313-cp313-manylinux_2_27_aarch64.manylinux_2_28_aarch64.whl",
                       "aa39e36e7ec84a8b2d4a2d0abe2ef8ce8cf8f48ce9001109abc7dbe15f403563", 15925951)],
            "aarch64-cp312": [
                _wheel("82/a6/d17b2b4eb2ba6dfdd9c085147488366b7f32f746bbec06136d5d4dc84c6d/sherpa_onnx-2.0.4-cp312-cp312-manylinux2014_aarch64.manylinux_2_17_aarch64.whl",
                       "8ec2a24f41c9a7d2f0d46ceb063d2d79e001bd395b1268f748b47f3bafa1589a", 4901162),
                _wheel("5a/70/2f2e7e829a55e445dd63ab1833e4fdb7853f22eb35d165dff7175356ffec/sherpa_onnx_core-2.0.4-py3-none-manylinux2014_aarch64.whl",
                       "a3660eb06de68740740877fc9362ef871f2ea37f9bc4b9daf1b6309f5ede54a0", 14456127),
                _wheel("0f/e9/208f0dc480b260bab2fd73c3f925a7a500f5b872b4852157eab50df5555e/numpy-2.6.0-cp312-cp312-manylinux_2_27_aarch64.manylinux_2_28_aarch64.whl",
                       "15da4b65ce6dec765761d0c82586a3af717ea968b87b7bc7c1e86652245508e4", 15933251)],
            "x86_64-cp313": [
                _wheel("6a/ca/f4ddeaa7ac802ff2097fa5535149ece68765334f6dc707d8e6373fe7a36e/sherpa_onnx-2.0.4-cp313-cp313-manylinux2014_x86_64.manylinux_2_17_x86_64.whl",
                       "95bdde099e4dceb73d8579ee4a3840d0493522434345b80408f12cd1e2137079", 5155286),
                _wheel("eb/49/72fc824414b42d3f0729f9b6ed7f43c1c506b085b0f927f6217ebcbe6c02/sherpa_onnx_core-2.0.4-py3-none-manylinux2014_x86_64.whl",
                       "085a997fd0d12f1b0dcc98c72dfeed8127be31d88399fb28122c524cb4585698", 11797675),
                _wheel("d5/7c/4ffcbb7484c0cfb386841ae4d40a63d3ac9dfd07c75f5ca3be5015306bcd/numpy-2.6.0-cp313-cp313-manylinux_2_27_x86_64.manylinux_2_28_x86_64.whl",
                       "f70aa880e06c55d07ad9b0575a524204309cbe16e19daf37c15e064e397f4e78", 16393354)],
            "x86_64-cp312": [
                _wheel("43/73/eb35466015d61ef29a1e6f5c10fdc7ebf151108101e58e9082a5243d8f2c/sherpa_onnx-2.0.4-cp312-cp312-manylinux2014_x86_64.manylinux_2_17_x86_64.whl",
                       "7b36dccf08068325026bd5424213c531620a2439b0e3486d8846e21a024d7210", 5154874),
                _wheel("eb/49/72fc824414b42d3f0729f9b6ed7f43c1c506b085b0f927f6217ebcbe6c02/sherpa_onnx_core-2.0.4-py3-none-manylinux2014_x86_64.whl",
                       "085a997fd0d12f1b0dcc98c72dfeed8127be31d88399fb28122c524cb4585698", 11797675),
                _wheel("5d/fe/d2987a3ed1ea262dd5aeaea3d2cfd3a9901d1abbb77b27ee024ce7135dd6/numpy-2.6.0-cp312-cp312-manylinux_2_27_x86_64.manylinux_2_28_x86_64.whl",
                       "9c1737987e8ec612b39a357447e3a6a4d5dbb385b05aa234ea913b2dacd3ecf4", 16399483)],
        },
    },
}


def _llama(name, digest, size):
    return {"url": f"https://github.com/ggml-org/llama.cpp/releases/download/b12939/llama-b12939-bin-ubuntu-{name}.tar.gz", "sha256": digest, "size": size}


# For the bigger models. A program, not a module.
ENGINES["server"] = {
    "version": "b12939",
    "files": {"aarch64": [_llama("arm64", "5053685e9da677cd272417ce2cc219dbf6667b004b71263a22d54c206bc2a1c8", 19284412)],
              "x86_64": [_llama("x64", "eebe8be35ecdb31d4c34ee1c80bcc3e8b197c5373874a37818e170d60679cdd6", 23748482)]},
}


def _hugging(repository, revision, name, digest, size):
    return {"url": f"https://huggingface.co/{repository}/resolve/{revision}/{name}", "name": name, "sha256": digest, "size": size}


# The template in the file of this model wants the rules in one piece, but the
# words of a message arrive in parts.
LFM = """{{- bos_token -}}
{%- for message in messages -%}
{{- "<|im_start|>" + message["role"] + "\\n" -}}
{%- if message["content"] is string -%}{{- message["content"] -}}{%- else -%}
{%- for part in message["content"] -%}{%- if part["type"] == "text" -%}{{- part["text"] -}}{%- endif -%}{%- endfor -%}
{%- endif -%}
{{- "<|im_end|>\\n" -}}
{%- endfor -%}
{%- if add_generation_prompt -%}{{- "<|im_start|>assistant\\n" -}}{%- endif -%}"""


# `memory` is what it needs while it is loaded, in MB. Without `functions` a
# model claims to have done what it has not, so it may only talk. The order is the one in
# the interface.
MODELS = {
    "gemma-4-e2b": {
        "name": "Gemma 4 E2B", "maker": "Google", "licence": "Apache 2.0", "memory": 1500, "fit": "best",
        "file": _hugging("litert-community/gemma-4-E2B-it-litert-lm", "9262660a1676eed6d0c477ab1a86344430854664", "gemma-4-E2B-it.litertlm",
                         "181938105e0eefd105961417e8da75903eacda102c4fce9ce90f50b97139a63c", 2588147712),
    },
    "lfm2.5-1.2b": {
        "name": "LFM2.5 1.2B", "maker": "Liquid AI", "licence": "LFM Open License 1.0", "memory": 1300, "fit": "quick", "template": LFM, "functions": False,
        "file": _hugging("litert-community/LFM2.5-1.2B-Instruct", "f45d8d8abe93bff4026efee20fa483150ce8e687", "LFM2.5-1.2B-Instruct_int4_gpu.litertlm",
                         "36f7f0221bcc42c75291da1d7e3422901024a5b06b9bfa3c02d7feface04f70a", 736220768),
    },
    "lfm3-1.7b": {
        "name": "LFM3 1.7B", "maker": "Liquid AI", "licence": "LFM Open License 1.0", "memory": 1400, "fit": "quick", "engine": "server",
        "sampling": {"temperature": 0.1, "top_k": 50, "repeat_penalty": 1.1},
        "file": _hugging("LiquidAI/LFM3-1.7B-GGUF", "cd0c74c575b5c416f3011b5b4c298077f26ca8c2", "LFM3-1.7B-QAD-Q4_0.gguf",
                         "43a7d09a0e9cba91b63eb7052488b9564569bddfd65754d2e426465e572a7452", 1049615680),
    },
    "qwen3.5-4b": {
        "name": "Qwen3.5 4B", "maker": "Alibaba", "licence": "Apache 2.0", "memory": 3300, "fit": "clever", "engine": "server",
        "options": ["--spec-type", "draft-mtp", "--spec-draft-n-max", "3"],
        "sampling": {"temperature": 0.6, "top_p": 0.95, "top_k": 20, "min_p": 0},
        "file": _hugging("unsloth/Qwen3.5-4B-MTP-GGUF", "86835bf9949e4d14d6860f7910b1340ad4f271a9", "Qwen3.5-4B-Q4_0.gguf",
                         "14e6ef39302330c63c2c1a1ab548c7f6f1b7e36b3150ca8b42cab7193b0c3669", 2669209920),
    },
    "lfm2.5-8b": {
        "name": "LFM2.5 8B", "maker": "Liquid AI", "licence": "LFM Open License 1.0", "memory": 5200, "fit": "strong", "engine": "server",
        "sampling": {"temperature": 0.2, "top_k": 80, "repeat_penalty": 1.05},
        "file": _hugging("LiquidAI/LFM2.5-8B-A1B-GGUF", "49c14831707011e64d70b2ebd8462ba08d608434", "LFM2.5-8B-A1B-Q4_0.gguf",
                         "48ed1465d761311b2fd57b7fb46cf969a20b3a8281945b04e10f52bd1609e715", 4844678368),
    },
    "gemma-4-e4b": {
        "name": "Gemma 4 E4B", "maker": "Google", "licence": "Apache 2.0", "memory": 3100, "fit": "thorough",
        "file": _hugging("litert-community/gemma-4-E4B-it-litert-lm", "f7ad3343bd6ebc9607f4dc3bc4f2398bd5749bc5", "gemma-4-E4B-it.litertlm",
                         "0b2a8980ce155fd97673d8e820b4d29d9c7d99b8fa6806f425d969b145bd52e0", 3659530240),
    },
}

# Hearing, waiting for its name and speaking.
VOICES = {
    "de": _sherpa("tts-models", "vits-piper-de_DE-thorsten-medium.tar.bz2", "50487d9c95fdf2191f31d2588569381063ba1591dcd4c7d4bdd30f12b2191714", 67214254),
    "en": _sherpa("tts-models", "vits-piper-en_US-ljspeech-medium.tar.bz2", "3dfb4b759d8be032a4903a9538d128b0fda2a06ab1de6cbc2d93a97e2dd83dba", 67169893),
}
EARS = [
    _sherpa("asr-models", "sherpa-onnx-nemo-parakeet-tdt-0.6b-v3-int8.tar.bz2", "45894326b0394a80b928be7f80dad937e94275acd0ebbd8de356c95f4d539f9d", 488140948),
    _sherpa("asr-models", "silero_vad.onnx", "9e2449e1087496d8d4caba907f23e0bd3f78d91fa552479bb9c23ac09cbb1fd6", 643854),
    _sherpa("kws-models", "sherpa-onnx-kws-zipformer-gigaspeech-3.3M-2024-01-01.tar.bz2", "f170013b4716e41b62b9bfd809687c207cef798ef9bc6534d524e17af9b6561a", 17626723),
]


def base():
    root = os.environ.get("XDG_DATA_HOME") or os.path.join(os.path.expanduser("~"), ".local", "share")
    return os.path.join(root, "pideck", "mind")


def engine_files(engine):
    files = ENGINES[engine]["files"]
    return files.get(MACHINE) or files.get(f"{MACHINE}-{PYTHON}")


def engine_dir(engine):
    return os.path.join(base(), "engines", f"{engine}-{ENGINES[engine]['version']}")


def model_path(model):
    return os.path.join(base(), "models", MODELS[model]["file"]["name"])


def part_dir(part):
    name = part["url"].rsplit("/", 1)[1]
    return os.path.join(base(), "voice", name.removesuffix(".tar.bz2"))


def has_engine(engine):
    return os.path.exists(os.path.join(engine_dir(engine), "ready"))


def engine_of(model):
    return MODELS[model].get("engine", "brain")


def has_model(model):
    # A model of an older version may still be there while a newer version wants
    # another engine for it.
    if model not in MODELS or not has_engine(engine_of(model)):
        return False
    try:
        return os.path.getsize(model_path(model)) == MODELS[model]["file"]["size"]
    except OSError:
        return False


def has_voice(language):
    return has_engine("voice") and all(os.path.exists(part_dir(p)) for p in EARS + [VOICES[language]])


def state(language):
    """What is there, for the interface."""
    def entry(key, model):
        return {"id": key, "name": model["name"], "maker": model["maker"], "licence": model["licence"], "fit": model["fit"],
                "memory": model["memory"], "size": model["file"]["size"], "installed": has_model(key)}
    voice = EARS + [VOICES[language]]
    return {
        "models": [entry(k, m) for k, m in MODELS.items()],
        "possible": engine_files("brain") is not None,
        "voice": {"installed": has_voice(language), "possible": engine_files("voice") is not None, "parts": shutil.which("espeak-ng") is not None,
                  "size": sum(p["size"] for p in voice if not os.path.exists(part_dir(p)))
                  + (0 if has_engine("voice") else sum(f["size"] for f in engine_files("voice") or []))},
    }


def use(engine):
    """Its modules can be imported from now on."""
    path = engine_dir(engine)
    if path not in sys.path:
        sys.path.insert(0, path)


def _unpack_server(packed, target):
    """Only the server and what it needs. The rest are tools for developers,
    among them some that talk to the network."""
    os.makedirs(target)
    with tarfile.open(packed, "r:gz") as archive:
        for member in archive:
            name = os.path.basename(member.name)
            if name in ("llama-server", "LICENSE") or name.startswith(("libllama.so", "libllama-common.so", "libllama-server", "libggml", "libmtmd.so")) and "rpc" not in name:
                member.name = name
                archive.extract(member, target, filter="data")


class Loader:
    """Fetches files one after the other. `tell(done, total)` hears about it."""

    def __init__(self, tell, stopped):
        self.tell, self.stopped = tell, stopped
        self.done = 0
        self.total = 0

    def fetch(self, file, target):
        """Goes on where the last attempt has ended."""
        os.makedirs(os.path.dirname(target), exist_ok=True)
        part = target + ".part"
        digest = hashlib.sha256()
        have = 0
        if os.path.exists(part):
            with open(part, "rb") as old:
                while block := old.read(MB):
                    digest.update(block)
                    have += len(block)
        if have >= file["size"]:
            os.remove(part)
            digest, have = hashlib.sha256(), 0
        headers = {"User-Agent": AGENT}
        if have:
            headers["Range"] = f"bytes={have}-"
        try:
            with urllib.request.urlopen(urllib.request.Request(file["url"], headers=headers), timeout=30) as answer:
                if have and answer.status != 206:
                    digest, have = hashlib.sha256(), 0
                with open(part, "ab" if have else "wb") as out:
                    got = have
                    self.tell(self.done + got, self.total)
                    while block := answer.read(MB):
                        if self.stopped():
                            raise Stopped
                        out.write(block)
                        digest.update(block)
                        got += len(block)
                        self.tell(self.done + got, self.total)
        except (urllib.error.URLError, TimeoutError, ConnectionError) as error:
            raise Trouble("offline", str(getattr(error, "reason", error))) from error
        except OSError as error:
            raise Trouble("disk" if error.errno == 28 else "offline", str(error)) from error
        if digest.hexdigest() != file["sha256"]:
            os.remove(part)
            raise Trouble("damaged", os.path.basename(target))
        os.replace(part, target)
        self.done += file["size"]

    def engine(self, engine):
        if has_engine(engine):
            return
        target = engine_dir(engine)
        shutil.rmtree(target, ignore_errors=True)
        for file in engine_files(engine):
            packed = os.path.join(base(), "download", file["url"].rsplit("/", 1)[1])
            self.fetch(file, packed)
            if packed.endswith(".whl"):
                with zipfile.ZipFile(packed) as archive:
                    archive.extractall(target)
            else:
                _unpack_server(packed, target)
            os.remove(packed)
        # Older versions are of no use any more.
        for other in os.listdir(os.path.dirname(target)):
            if other.startswith(engine + "-") and other != os.path.basename(target):
                shutil.rmtree(os.path.join(os.path.dirname(target), other), ignore_errors=True)
        with open(os.path.join(target, "ready"), "w", encoding="utf-8") as mark:
            json.dump(ENGINES[engine]["version"], mark)

    def part(self, part):
        target = part_dir(part)
        if os.path.exists(target):
            return
        if not part["url"].endswith(".tar.bz2"):
            self.fetch(part, target)
            return
        packed = os.path.join(base(), "download", part["url"].rsplit("/", 1)[1])
        self.fetch(part, packed)
        fresh = target + ".new"
        shutil.rmtree(fresh, ignore_errors=True)
        with tarfile.open(packed, "r:bz2") as archive:
            archive.extractall(fresh, filter="data")
        inner = os.path.join(fresh, os.path.basename(target))
        os.replace(inner if os.path.isdir(inner) else fresh, target)
        shutil.rmtree(fresh, ignore_errors=True)
        os.remove(packed)

    def _room(self, files):
        self.total = sum(f["size"] for f in files)
        os.makedirs(base(), exist_ok=True)
        # Unpacked it is more, and the deck needs some room to live.
        if shutil.disk_usage(base()).free < self.total * 1.6 + 1024 * MB:
            raise Trouble("disk")

    def model(self, model):
        engine = engine_of(model)
        files = ([] if has_engine(engine) else engine_files(engine)) + ([] if has_model(model) else [MODELS[model]["file"]])
        self._room(files)
        self.engine(engine)
        if not has_model(model):
            self.fetch(MODELS[model]["file"], model_path(model))

    def voice(self, language):
        parts = [p for p in EARS + [VOICES[language]] if not os.path.exists(part_dir(p))]
        self._room(([] if has_engine("voice") else engine_files("voice")) + parts)
        self.engine("voice")
        for part in parts:
            self.part(part)


def remove_model(model):
    folder = os.path.dirname(model_path(model))
    name = os.path.basename(model_path(model))
    if os.path.isdir(folder):
        # The engine keeps prepared parts next to it.
        for file in os.listdir(folder):
            if file.startswith(name):
                os.remove(os.path.join(folder, file))


def remove_voice():
    shutil.rmtree(os.path.join(base(), "voice"), ignore_errors=True)
    shutil.rmtree(engine_dir("voice"), ignore_errors=True)
