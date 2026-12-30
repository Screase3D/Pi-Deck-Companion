#!/usr/bin/python3
"""Tries out how a model has to be asked. Goes away again."""
import sys, time, os, traceback
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "mind"))
import brain, store

which = sys.argv[1]
if not store.has_model(which) or not store.has_engine("brain"):
    store.Loader(lambda d, t: None, lambda: False).model(which)
store.use("brain")
import litert_lm as lm
lm.set_min_log_severity(lm.LogSeverity.ERROR)
cache = os.path.join(store.base(), "cache"); os.makedirs(cache, exist_ok=True)
b = time.time()
engine = lm.Engine(store.model_path(which), backend=lm.Backend.CPU(thread_count=4), max_num_tokens=4096, cache_dir=cache)
print(f"engine {time.time()-b:.1f} s")
calls = []
class One(lm.Tool):
    def __init__(self, d): self.d = d
    def get_tool_description(self): return self.d
    def execute(self, p):
        calls.append((self.d["function"]["name"], dict(p)))
        what = p.get("what")
        return {"problems": "warning: the service bluetooth has failed", "processes": "chromium: 82 % of a core, 900 MB\npipewire: 4 %, 30 MB"}.get(what, "ok")
def F(name, text, /, **props):
    return {"type": "function", "function": {"name": name, "description": text, "parameters": {"type": "object", "properties": {k: v for k, v in props.items()}, "required": list(props)}}}
S = {"type": "string"}
MANY = [
    F("check_health", "Finds problems of the deck"), F("top_processes", "Lists what uses the processor and the memory"), F("storage", "Free space on the drives"),
    F("read_errors", "Reads the errors in the system log"), F("open_program", "Opens a program", name=S), F("set_volume", "Sets the volume", percent={"type": "integer"}),
    F("set_timer", "Starts a timer", minutes={"type": "integer"}), F("set_profile", "Changes the performance profile", profile={"type": "string", "enum": ["quiet", "balanced", "turbo"]}),
    F("set_fan", "Changes the fan", mode={"type": "string", "enum": ["quiet", "normal", "cool"]}), F("install_program", "Installs a program", name=S),
]
RULES = brain.RULES.format(owner="Dennis", model=store.MODELS[which]["name"], language="German")
SHORT = f"""You are the assistant in the Pi-Deck, a handheld that Dennis built from a Raspberry Pi 5. You are the language model {store.MODELS[which]["name"]} and run on the deck itself, without the internet.
Answer in German, in one to three short sentences without lists or markup.
Whenever the user wants something done or asks about the state of the deck, call the function for it first. Never say that something is done or how things are without having called it."""
FACTS = "Mittwoch, 30. Dezember 2026 08:30, processor 48 °C, fan 30 %, load 12 %, clock 1500 MHz, RAM 2.1 of 7.9 GB"
Q = ["Wer bist du?", "Gibt es irgendwelche Probleme mit dem Deck?", "Was verbraucht gerade am meisten Rechenleistung?", "Ich will gleich spielen, kannst du das Deck auf volle Leistung stellen?",
     "Mir ist der Lüfter zu laut, mach was dagegen.", "Kannst du mir bitte den Browser aufmachen?", "Meine Pizza braucht noch zwölf Minuten, sag mir dann Bescheid.", "Ist das Deck gerade zu heiß?", "Danke dir!"]
def run(title, rules, tools, wrap=lambda q: q, sampler=None, how="system_message", choice=None, **more):
    print(f"\n===== {title}", flush=True)
    try:
        args = dict(tools=[One(t) for t in tools], automatic_tool_calling=True, thinking_config=lm.ThinkingConfig(enable_thinking=False),
                    sampler_config=sampler or lm.SamplerConfig(temperature=0.4, top_p=0.9, top_k=40), max_output_tokens=300)
        if how == "system_message": args["system_message"] = rules
        elif how == "string": args["messages"] = [{"role": "system", "content": rules}]
        args.update(more)
        talk = engine.create_conversation(**args)
        if title.startswith("A"): print(repr(talk.render_message_to_string(wrap(Q[0])))[:6000])
        for q in Q:
            calls.clear(); b = time.time(); first = None; words = ""
            for piece in talk.send_message_stream(wrap(q), max_output_tokens=300, **({"tool_choice": choice} if choice else {})):
                for c in piece.to_json().get("content", []) or []:
                    if isinstance(c, dict) and c.get("text"):
                        first = first or time.time() - b; words += c["text"]
            print(f"{time.time()-b:5.1f} s ({first or 0:4.1f})  {q}\n      {calls}  {words.strip()[:260]}", flush=True)
        print("tokens", talk.token_count)
        talk.close()
    except Exception:
        traceback.print_exc()
run("A as it is", RULES, brain.TOOLS, lambda q: f"[{FACTS}] {q}")
run("A2 string", RULES, brain.TOOLS, lambda q: f"[{FACTS}] {q}", how="string")
run("B short rules, many tools", SHORT, MANY, how="system_message")
run("C short rules, many tools, string", SHORT, MANY, how="string")
run("D facts behind", SHORT, MANY, lambda q: f"{q}\n\n(Readings right now: {FACTS})", how="string")
run("E greedy", SHORT, MANY, sampler=lm.SamplerConfig(top_k=1), how="string")
run("F constrained", SHORT, MANY, how="string", constrained_decoding_config=lm.ConstrainedDecodingConfig(enable=True))
if hasattr(lm, "SpeculativeDecodingConfig"):
    run("G speculative", SHORT, MANY, how="string", speculative_decoding_config=lm.SpeculativeDecodingConfig(mode=lm.SpeculativeDecodingMode.ON if hasattr(lm.SpeculativeDecodingMode, "ON") else list(lm.SpeculativeDecodingMode)[-1]))
print("memory", open("/proc/self/status").read().split("VmHWM:")[1].split("\n")[0])
engine.close()
