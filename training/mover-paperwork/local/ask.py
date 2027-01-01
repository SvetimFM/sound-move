"""Puts the test's questions to a small model on this Mac with MLX, one at a time.

    pnpm training prompts PROMPTS.jsonl
    python ask.py --model DIR [--adapter DIR] PROMPTS.jsonl ANSWERS.jsonl

Each answer is written as soon as it is there, so a run that was stopped goes on where it was.
It stops by itself when the Mac runs short of memory or disk, because others work on it too.
"""

import argparse
import copy
import json
import os
import re
import shutil
import subprocess
import time

import mlx.core as mx
from mlx_lm import load, stream_generate
from mlx_lm.models.cache import make_prompt_cache

parser = argparse.ArgumentParser()
parser.add_argument("--model", required=True)
parser.add_argument("--adapter")
parser.add_argument("--most", type=int, default=1500, help="tokens in an answer")
parser.add_argument("--limit", type=int, default=0, help="only this many, to try it out")
parser.add_argument("prompts")
parser.add_argument("answers")
args = parser.parse_args()


def healthy() -> bool:
    """At least 15% of memory and 3 GB of disk free."""
    said = subprocess.run(["memory_pressure"], capture_output=True, text=True, check=False).stdout
    free = re.search(r"free percentage: (\d+)%", said)
    return shutil.disk_usage("/").free > 3e9 and (free is None or int(free.group(1)) >= 15)


def lines(path: str) -> list[dict]:
    if not os.path.exists(path):
        return []
    with open(path, encoding="utf-8") as file:
        return [json.loads(line) for line in file if line.strip()]


have = {answer["id"] for answer in lines(args.answers)}
asks = [ask for ask in lines(args.prompts) if ask["id"] not in have]
if args.limit:
    asks = asks[: args.limit]
print(f"{len(asks)} to answer, {len(have)} already there", flush=True)
if not asks:
    raise SystemExit
if not healthy():
    raise SystemExit("This Mac is short of memory or disk, so nothing was loaded.")

mx.set_wired_limit(int(8e9))
mx.set_cache_limit(int(5e8))
model, tokens = load(args.model, adapter_path=args.adapter)


def written(prompt: str) -> list[int]:
    message = [{"role": "user", "content": prompt}]
    return tokens.apply_chat_template(message, add_generation_prompt=True, enable_thinking=False)


# Every prompt starts with the same instruction, so that part is read once and kept.
first, second = written(asks[0]["prompt"]), written(asks[-1]["prompt"])
shared = 0
if len(asks) > 1:
    while first[shared] == second[shared]:
        shared += 1
kept = make_prompt_cache(model)
if shared > 1:
    model(mx.array(first[:shared])[None], cache=kept)
    mx.eval([layer.state for layer in kept])

began = time.time()
with open(args.answers, "a", encoding="utf-8") as out:
    for count, ask in enumerate(asks, 1):
        started, ids = time.time(), written(ask["prompt"])
        start = shared if shared > 1 and ids[:shared] == first[:shared] else 0
        cache = copy.deepcopy(kept) if start else make_prompt_cache(model)
        text = "".join(
            part.text
            for part in stream_generate(
                model, tokens, ids[start:], max_tokens=args.most, prompt_cache=cache
            )
        )
        answer = {"id": ask["id"], "text": text, "seconds": round(time.time() - started, 2)}
        out.write(json.dumps(answer, ensure_ascii=False) + "\n")
        out.flush()
        if count % 10 == 0 or count == len(asks):
            peak = mx.get_peak_memory() / 1e9
            print(f"{count} of {len(asks)}, {time.time() - began:.0f}s, {peak:.1f} GB", flush=True)
        if not healthy():
            raise SystemExit("Stopped: this Mac is short of memory or disk. Run it again later.")
