#!/usr/bin/env python3
"""Concurrent HTTP Load & Performance Test Runner for BorderPass API."""

from __future__ import annotations

import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
import json
import math
from pathlib import Path
import sys
import time
import requests

QA_ROOT = Path(__file__).resolve().parent
if str(QA_ROOT) not in sys.path:
    sys.path.insert(0, str(QA_ROOT))


def _percentile(sorted_vals: list[float], pct: float) -> float:
    if not sorted_vals:
        return 0.0
    idx = min(len(sorted_vals) - 1, max(0, int(math.ceil((pct / 100.0) * len(sorted_vals))) - 1))
    return round(sorted_vals[idx], 2)


def _fire_request(url: str, method: str, payload: dict | None, timeout: float = 10.0) -> tuple[bool, int, float]:
    t0 = time.perf_counter()
    try:
        if method == "POST":
            r = requests.post(url, json=payload or {}, timeout=timeout)
        else:
            r = requests.get(url, timeout=timeout)
        elapsed_ms = (time.perf_counter() - t0) * 1000.0
        return (200 <= r.status_code < 400), r.status_code, elapsed_ms
    except Exception:
        elapsed_ms = (time.perf_counter() - t0) * 1000.0
        return False, 0, elapsed_ms


def run_endpoint_load(
    base_url: str,
    endpoint: str,
    method: str,
    total_requests: int,
    concurrency: int,
    payload: dict | None = None,
) -> dict:
    url = f"{base_url.rstrip('/')}{endpoint}"
    latencies: list[float] = []
    ok_count = 0
    fail_count = 0
    status_counts: dict[str, int] = {}

    wall_start = time.perf_counter()
    with ThreadPoolExecutor(max_workers=concurrency) as pool:
        futures = [
            pool.submit(_fire_request, url, method, payload)
            for _ in range(total_requests)
        ]
        for f in as_completed(futures):
            ok, code, ms = f.result()
            latencies.append(ms)
            key = str(code)
            status_counts[key] = status_counts.get(key, 0) + 1
            if ok:
                ok_count += 1
            else:
                fail_count += 1
    wall_elapsed = max(0.001, time.perf_counter() - wall_start)
    latencies.sort()
    success_rate = round((ok_count / max(1, total_requests)) * 100.0, 2)
    avg_ms = round(sum(latencies) / max(1, len(latencies)), 2)

    return {
        "target_url": url,
        "endpoint": endpoint,
        "method": method,
        "concurrency": concurrency,
        "total_requests": total_requests,
        "successful_requests": ok_count,
        "failed_requests": fail_count,
        "success_rate_pct": success_rate,
        "throughput_rps": round(total_requests / wall_elapsed, 2),
        "avg_latency_ms": avg_ms,
        "min_latency_ms": round(latencies[0], 2) if latencies else 0.0,
        "max_latency_ms": round(latencies[-1], 2) if latencies else 0.0,
        "p50_latency_ms": _percentile(latencies, 50),
        "p90_latency_ms": _percentile(latencies, 90),
        "p99_latency_ms": _percentile(latencies, 99),
        "status_counts": status_counts,
        "status": "PASSED" if fail_count == 0 else "FAILED",
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="Run concurrent load test against BorderPass API.")
    parser.add_argument("--base-url", default="", help="Running API base URL (starts embedded mock server if empty)")
    parser.add_argument("--requests", type=int, default=100, help="Primary endpoint total requests")
    parser.add_argument("--concurrency", type=int, default=25, help="Concurrent worker threads")
    parser.add_argument("--out", default=str(QA_ROOT / "reports" / "load-results.json"))
    args = parser.parse_args()

    srv = None
    base_url = args.base_url.strip()
    if not base_url:
        import mock_backend
        srv = mock_backend.LiveMockBackendServer(host="127.0.0.1", port=5055).start()
        base_url = "http://127.0.0.1:5055"
        time.sleep(0.3)

    try:
        targets = [
            ("/api/health", "GET", args.requests, args.concurrency, None),
            (
                "/api/route/analyze",
                "POST",
                max(50, args.requests // 2),
                args.concurrency,
                {"start": "Gujarat", "destination": "Maharashtra", "truckType": "Heavy Wheeler"},
            ),
            (
                "/api/route/analyze",
                "POST",
                max(50, args.requests // 2),
                args.concurrency,
                {"start": "Punjab", "destination": "Tamil Nadu", "truckType": "Medium Wheeler"},
            ),
        ]
        benchmarks = [
            run_endpoint_load(base_url, ep, m, reqs, conc, body)
            for ep, m, reqs, conc, body in targets
        ]
        primary = benchmarks[0]
        total_req = sum(b["total_requests"] for b in benchmarks)
        total_ok = sum(b["successful_requests"] for b in benchmarks)
        total_fail = sum(b["failed_requests"] for b in benchmarks)

        summary = {
            "primary": primary,
            "overall": {
                "target_endpoint": primary["target_url"],
                "total_requests": total_req,
                "successful_requests": total_ok,
                "failed_requests": total_fail,
                "success_rate_pct": round((total_ok / max(1, total_req)) * 100.0, 2),
                "throughput_rps": primary["throughput_rps"],
                "avg_latency_ms": primary["avg_latency_ms"],
                "min_latency_ms": primary["min_latency_ms"],
                "max_latency_ms": primary["max_latency_ms"],
                "p50_latency_ms": primary["p50_latency_ms"],
                "p90_latency_ms": primary["p90_latency_ms"],
                "p99_latency_ms": primary["p99_latency_ms"],
                "status": "PASSED" if total_fail == 0 else "FAILED",
            },
            "benchmarks": benchmarks,
        }

        out_path = Path(args.out)
        out_path.parent.mkdir(parents=True, exist_ok=True)
        out_path.write_text(json.dumps(summary, indent=2), encoding="utf-8")
        print(json.dumps(summary["overall"], indent=2))
        return 0 if total_fail == 0 else 1
    finally:
        if srv:
            srv.stop()


if __name__ == "__main__":
    raise SystemExit(main())
