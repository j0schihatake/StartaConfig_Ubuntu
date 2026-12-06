#!/usr/bin/env python3
"""Measure Strata via SSE. Call /load first to measure warm inference."""
import argparse
import json
import time
import urllib.error
import urllib.request


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("label", nargs="?", default="bench")
    p.add_argument("max_tokens", nargs="?", type=int, default=128)
    p.add_argument("port", nargs="?", type=int, default=8080)
    p.add_argument("--repeat", type=int, default=1)
    p.add_argument("--no-thinking", action="store_true", help="measure the visible answer with reasoning disabled")
    a = p.parse_args()
    if a.max_tokens <= 0 or a.repeat <= 0 or not 1 <= a.port <= 65535:
        p.error("positive token/repeat counts and a valid port are required")
    base = f"http://127.0.0.1:{a.port}"
    with urllib.request.urlopen(base + "/health", timeout=10) as r:
        health = json.load(r)
    for run in range(1, a.repeat + 1):
        payload = {
            "model": health["model"],
            "messages": [{"role": "user", "content":
                "Напиши на Java метод, который читает файл построчно и возвращает список строк. Только код."}],
            "max_tokens": a.max_tokens, "temperature": 0,
            "stream": True, "stream_options": {"include_usage": True},
        }
        if a.no_thinking:
            payload["chat_template_kwargs"] = {"enable_thinking": False}
        body = json.dumps(payload).encode()
        request = urllib.request.Request(base + "/v1/chat/completions", body,
                                         {"Content-Type": "application/json"})
        start = time.monotonic()
        first = last = None
        usage = {}
        answer_chars = reasoning_chars = 0
        finish_reason = None
        done = False
        with urllib.request.urlopen(request, timeout=600) as response:
            for line in response:
                if not line.startswith(b"data: "):
                    continue
                data = line[6:].strip()
                if data == b"[DONE]":
                    done = True
                    break
                event = json.loads(data)
                if "error" in event:
                    raise RuntimeError(str(event["error"]))
                if event.get("usage"):
                    usage = event["usage"]
                for choice in event.get("choices", []):
                    delta = choice.get("delta", {})
                    answer_chars += len(delta.get("content") or "")
                    reasoning_chars += len(delta.get("reasoning_content") or delta.get("reasoning") or "")
                    if choice.get("finish_reason"):
                        finish_reason = choice["finish_reason"]
                    if any(delta.get(k) for k in ("content", "reasoning_content", "reasoning", "tool_calls")):
                        now = time.monotonic()
                        if first is None:
                            first = now
                        last = now
        elapsed = time.monotonic() - start
        n = usage.get("completion_tokens", 0)
        if not done or not n or first is None:
            raise RuntimeError("incomplete stream or missing token usage")
        print(json.dumps({
            "label": a.label, "run": run, "model": health["model"],
            "no_thinking": a.no_thinking, "answer_chars": answer_chars,
            "reasoning_chars": reasoning_chars, "finish_reason": finish_reason,
            "elapsed_s": round(elapsed, 3), "ttft_s": round(first - start, 3),
            "prompt_tokens": usage.get("prompt_tokens"), "completion_tokens": n,
            "end_to_end_tok_s": round(n / elapsed, 3),
            "stream_decode_tok_s": round((n - 1) / (last - first), 3) if last > first else None,
        }, ensure_ascii=False), flush=True)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, RuntimeError, KeyError, urllib.error.URLError) as e:
        raise SystemExit(f"benchmark failed: {e}")
