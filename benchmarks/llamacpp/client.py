#!/usr/bin/env python3
"""Practice client for Test 3: keeps N requests in flight against one URL, in the request format of the challenge README.

This is NOT the organisers' serve_bench.py (released on the day). It exists to size the serving setup beforehand.

    client.py --url http://head:8080 --images /data/docvqa/images --questions /data/docvqa/questions.jsonl

--images     directory of JPEG files (ideally DocVQA validation pages, longest side 1024 px); cycled if fewer than --requests
--questions  optional JSON-lines file: {"image": "<file name>", "question": "...", "answers": ["...", ...]}
             With it, ANLS is computed the usual DocVQA way (threshold 0.5). Without it, a fixed question is asked and
             only throughput is measured.
Without --images a small built-in picture is sent: enough to test the plumbing, useless as a performance number.
"""
import argparse
import base64
import json
import sys
import threading
import time
import urllib.request
from pathlib import Path

PROMPT = "Answer the question according to the image using a single word or phrase.\n"
# 8x8 grey JPEG, only for plumbing tests
TINY_JPEG = ("/9j/4AAQSkZJRgABAQEASABIAAD/2wBDAAMCAgICAgMCAgIDAwMDBAYEBAQEBAgGBgUGCQgKCgkICQkKDA8MCgsOCwkJDRENDg8QEBEQCgwS"
             "ExIQEw8QEBD/wAALCAAIAAgBAREA/8QAFQABAQAAAAAAAAAAAAAAAAAAAAj/xAAUEAEAAAAAAAAAAAAAAAAAAAAA/9oACAEBAAA/AKpgA//Z")


def levenshtein(a, b):
    prev = list(range(len(b) + 1))
    for i, ca in enumerate(a, 1):
        cur = [i]
        for j, cb in enumerate(b, 1):
            cur.append(min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (ca != cb)))
        prev = cur
    return prev[-1]


def anls(pred, answers):
    best = 0.0
    p = " ".join(pred.strip().lower().split())
    for ans in answers:
        g = " ".join(ans.strip().lower().split())
        d = levenshtein(p, g) / max(len(p), len(g), 1)
        best = max(best, 1 - d if d < 0.5 else 0.0)
    return best


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--url", required=True)
    ap.add_argument("--images")
    ap.add_argument("--questions")
    ap.add_argument("--requests", type=int, default=100)
    ap.add_argument("--inflight", type=int, default=32)
    ap.add_argument("--timeout", type=float, default=600)
    a = ap.parse_args()

    items = []
    if a.questions:
        base = Path(a.images or Path(a.questions).parent)
        for line in Path(a.questions).read_text().splitlines():
            if line.strip():
                q = json.loads(line)
                items.append((base / q["image"], q["question"], q.get("answers") or []))
    elif a.images:
        for p in sorted(Path(a.images).glob("*.jp*g")):
            items.append((p, "What is the title of this document?", []))
    if not items:
        print("no --images given: sending a built-in 8x8 picture (plumbing test only)", file=sys.stderr)
        items = [(None, "What colour is this image?", [])]
    work = [(i, *items[i % len(items)]) for i in range(a.requests)]
    cache = {}
    results = [None] * len(work)
    lock = threading.Lock()
    nxt = [0]

    def b64(path):
        if path is None:
            return TINY_JPEG
        if path not in cache:
            cache[path] = base64.b64encode(path.read_bytes()).decode()
        return cache[path]

    def worker():
        while True:
            with lock:
                if nxt[0] >= len(work):
                    return
                idx, path, question, answers = work[nxt[0]]
                nxt[0] += 1
            body = {"messages": [{"role": "user", "content": [
                {"type": "text", "text": f"[run practice item {idx}]\n{PROMPT}{question}"},
                {"type": "image_url", "image_url": {"url": "data:image/jpeg;base64," + b64(path)}}]}],
                "max_tokens": 32, "temperature": 0}
            req = urllib.request.Request(a.url.rstrip("/") + "/v1/chat/completions", data=json.dumps(body).encode(),
                                         headers={"Content-Type": "application/json"})
            t0 = time.time()
            try:
                with urllib.request.urlopen(req, timeout=a.timeout) as resp:
                    out = json.loads(resp.read())
                text = out["choices"][0]["message"]["content"]
                results[idx] = (True, time.time() - t0, text, anls(text, answers) if answers else None,
                                (out.get("usage") or {}).get("prompt_tokens"))
            except Exception as exc:  # noqa: BLE001  any failure fails the run, as in the real scoring
                results[idx] = (False, time.time() - t0, str(exc), None, None)

    for p, _, _ in items:
        b64(p)                              # read the images before the clock starts
    t0 = time.time()
    threads = [threading.Thread(target=worker) for _ in range(a.inflight)]
    for t in threads:
        t.start()
    for t in threads:
        t.join()
    wall = time.time() - t0
    ok = [r for r in results if r and r[0]]
    failed = len(results) - len(ok)
    lat = sorted(r[1] for r in ok) or [0.0]
    scores = [r[3] for r in ok if r[3] is not None]
    ptoks = [r[4] for r in ok if r[4]]
    for i, r in enumerate(results):
        if r and not r[0]:
            print(f"request {i} failed: {r[2]}", file=sys.stderr)
    print(f"requests={len(results)} ok={len(ok)} wall={wall:.1f}s latency_median={lat[len(lat) // 2]:.1f}s "
          f"latency_max={lat[-1]:.1f}s prompt_tokens_sum={sum(ptoks)}")
    print(f"FAILED={failed}")
    if scores:
        print(f"ANLS={sum(scores) / len(scores):.4f}")
    print(f"REQ_PER_MIN={len(ok) / wall * 60:.2f}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
