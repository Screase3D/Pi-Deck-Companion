#!/usr/bin/python3
"""Tries out how a model has to be asked. Goes away again."""
import sys, time, os, re, traceback
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "mind"))
import brain, store
which = sys.argv[1]
if not store.has_model(which) or not store.has_engine("brain"):
    store.Loader(lambda d, t: None, lambda: False).model(which)
store.use("brain")
import litert_lm as lm
lm.set_min_log_severity(lm.LogSeverity.ERROR)
with open(store.model_path(which), "rb") as f:
    head = f.read(4_000_000) 
    f.seek(-4_000_000, 2); tail = f.read()
found = None
for part in (head, tail):
    for m in re.finditer(rb"[\x09\x0a\x20-\x7e\x80-\xff]{400,}", part):
        if b"{%" in m.group() and b"messages" in m.group():
            found = m.group().decode("utf-8", "replace"); print("TEMPLATE", len(found)); print(found[:7000]); print("END"); break
    if found: break
cache = os.path.join(store.base(), "cache"); os.makedirs(cache, exist_ok=True)
engine = lm.Engine(store.model_path(which), backend=lm.Backend.CPU(thread_count=4), max_num_tokens=4096, cache_dir=cache)
for spec in (False, True):
    try:
        t = engine.create_conversation(system_message="Answer in German.", sampler_config=lm.SamplerConfig(top_k=1), max_output_tokens=260,
            thinking_config=lm.ThinkingConfig(enable_thinking=False),
            speculative_decoding_config=lm.SpeculativeDecodingConfig(mode=lm.SpeculativeDecodingMode.MTP) if spec and hasattr(lm.SpeculativeDecodingMode, "MTP") else None)
        b = time.time(); r = t.send_message("Erkläre ausführlich, wie ein Kühlschrank funktioniert."); d = time.time() - b
        n = t.token_count; print("speculative" if spec else "plain", round(d, 1), "s", n, "tokens", round(n / d, 1), "per s"); t.close()
    except Exception: traceback.print_exc()
print([m for m in dir(lm.SpeculativeDecodingMode) if m.isupper()])
