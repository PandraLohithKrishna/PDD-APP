#!/usr/bin/env python3
"""Concurrent HTTP Baseline & Load Testing Runner (default: 100 VUs for 60s)."""

import argparse
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
import datetime
import json
import math
from pathlib import Path
import random
import threading
import time

import requests
from requests.adapters import HTTPAdapter


ROUTE_PAIRS = [
    ("Gujarat", "Maharashtra"),
    ("Punjab", "Kerala"),
    ("Rajasthan", "West Bengal"),
    ("Haryana", "Karnataka"),
    ("Maharashtra", "Tamil Nadu"),
    ("Assam", "Bihar"),
    ("Madhya Pradesh", "Odisha"),
    ("Telangana", "Gujarat"),
]


def _percentile(sorted_vals: list[float], pct: float) -> float:
    if not sorted_vals:
        return 0.0
    k = (len(sorted_vals) - 1) * (pct / 100.0)
    f = math.floor(k)
    c = math.ceil(k)
    if f == c:
        return sorted_vals[int(k)]
    return sorted_vals[f] * (c - k) + sorted_vals[c] * (k - f)


def _virtual_user(
    vu_id: int,
    base_url: str,
    stop_at: float,
    think_seconds: float,
    timeout_seconds: float,
    include_health: bool,
    start_barrier: threading.Barrier,
) -> dict:
    session = requests.Session()
    adapter = HTTPAdapter(pool_connections=4, pool_maxsize=4)
    session.mount("http://", adapter)
    session.mount("https://", adapter)

    latencies_ms: list[float] = []
    status_counts: Counter = Counter()
    errors: Counter = Counter()
    endpoint_latencies: dict[str, list[float]] = {}

    rng = random.Random(vu_id + 1337)
    start_barrier.wait()

    while time.perf_counter() < stop_at:
        if include_health and rng.random() < 0.15:
            ep_name = "GET /api/health"
            req_start = time.perf_counter()
            try:
                resp = session.get(f"{base_url}/api/health", timeout=timeout_seconds)
                elapsed_ms = (time.perf_counter() - req_start) * 1000.0
                latencies_ms.append(elapsed_ms)
                endpoint_latencies.setdefault(ep_name, []).append(elapsed_ms)
                status_counts[str(resp.status_code)] += 1
            except Exception as exc:
                elapsed_ms = (time.perf_counter() - req_start) * 1000.0
                latencies_ms.append(elapsed_ms)
                endpoint_latencies.setdefault(ep_name, []).append(elapsed_ms)
                errors[type(exc).__name__] += 1
        else:
            start_st, dest_st = ROUTE_PAIRS[rng.randrange(len(ROUTE_PAIRS))]
            ep_name = "POST /api/route/analyze"
            req_start = time.perf_counter()
            try:
                resp = session.post(
                    f"{base_url}/api/route/analyze",
                    json={"start": start_st, "destination": dest_st, "truckType": "Heavy Wheeler"},
                    timeout=timeout_seconds,
                )
                elapsed_ms = (time.perf_counter() - req_start) * 1000.0
                latencies_ms.append(elapsed_ms)
                endpoint_latencies.setdefault(ep_name, []).append(elapsed_ms)
                status_counts[str(resp.status_code)] += 1
            except Exception as exc:
                elapsed_ms = (time.perf_counter() - req_start) * 1000.0
                latencies_ms.append(elapsed_ms)
                endpoint_latencies.setdefault(ep_name, []).append(elapsed_ms)
                errors[type(exc).__name__] += 1

        if think_seconds > 0 and time.perf_counter() < stop_at:
            time.sleep(think_seconds)

    session.close()
    return {
        "latencies_ms": latencies_ms,
        "status_counts": status_counts,
        "errors": errors,
        "endpoint_latencies": endpoint_latencies,
    }


def run_load_test(
    base_url: str,
    users: int,
    duration: int,
    think_ms: int,
    timeout_s: float,
    include_health: bool,
) -> dict:
    base = base_url.rstrip("/")
    barrier = threading.Barrier(users)
    test_start = time.perf_counter()
    stop_at = test_start + duration

    all_latencies: list[float] = []
    total_statuses: Counter = Counter()
    total_errors: Counter = Counter()
    per_endpoint: dict[str, list[float]] = {}

    with ThreadPoolExecutor(max_workers=users) as pool:
        futures = [
            pool.submit(
                _virtual_user,
                i,
                base,
                stop_at,
                think_ms / 1000.0,
                timeout_s,
                include_health,
                barrier,
            )
            for i in range(users)
        ]
        for fut in futures:
            worker_res = fut.result()
            all_latencies.extend(worker_res["latencies_ms"])
            total_statuses.update(worker_res["status_counts"])
            total_errors.update(worker_res["errors"])
            for ep, vals in worker_res["endpoint_latencies"].items():
                per_endpoint.setdefault(ep, []).extend(vals)

    actual_duration = max(0.001, time.perf_counter() - test_start)
    all_latencies.sort()
    total_requests = len(all_latencies)
    success_requests = sum(cnt for code, cnt in total_statuses.items() if code.startswith(("2", "3")))
    failed_requests = total_requests - success_requests

    summary = {
        "timestamp_utc": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d %H:%M:%S UTC"),
        "target_url": base,
        "virtual_users": users,
        "duration_seconds": round(actual_duration, 2),
        "think_time_ms": think_ms,
        "total_requests": total_requests,
        "successful_requests": success_requests,
        "failed_requests": failed_requests,
        "error_rate_pct": round((failed_requests / total_requests) * 100.0, 2) if total_requests else 0.0,
        "requests_per_second": round(total_requests / actual_duration, 2),
        "response_time_ms": {
            "min": round(all_latencies[0], 2) if all_latencies else 0.0,
            "avg": round(sum(all_latencies) / total_requests, 2) if all_latencies else 0.0,
            "p50": round(_percentile(all_latencies, 50), 2),
            "p95": round(_percentile(all_latencies, 95), 2),
            "p99": round(_percentile(all_latencies, 99), 2),
            "max": round(all_latencies[-1], 2) if all_latencies else 0.0,
        },
        "http_status_counts": dict(total_statuses),
        "transport_errors": dict(total_errors),
        "endpoints": {},
    }

    for ep, vals in per_endpoint.items():
        vals.sort()
        summary["endpoints"][ep] = {
            "requests": len(vals),
            "rps": round(len(vals) / actual_duration, 2),
            "min_ms": round(vals[0], 2),
            "avg_ms": round(sum(vals) / len(vals), 2),
            "p95_ms": round(_percentile(vals, 95), 2),
            "max_ms": round(vals[-1], 2),
        }

    return summary


def write_markdown_report(summary: dict, out_path: Path) -> None:
    rt = summary["response_time_ms"]
    lines = [
        "# Baseline / Load Test Results",
        "",
        f"- **Executed:** {summary['timestamp_utc']}",
        f"- **Target Base URL:** `{summary['target_url']}`",
        f"- **Virtual Users (Concurrent):** `{summary['virtual_users']}`",
        f"- **Test Duration:** `{summary['duration_seconds']}s`",
        f"- **Per-User Pacing (Think Time):** `{summary['think_time_ms']}ms`",
        "",
        "## Overall Throughput & Latency",
        "",
        f"- **Requests per second (RPS):** **{summary['requests_per_second']} req/sec**",
        f"- **Total Requests Sent:** **{summary['total_requests']}** (`{summary['successful_requests']}` succeeded / `{summary['failed_requests']}` failed — `{summary['error_rate_pct']}%` error rate)",
        f"- **Average Response Time:** **{rt['avg']} ms**",
        f"- **Fastest Response (Min):** **{rt['min']} ms**",
        f"- **Median (p50):** **{rt['p50']} ms**",
        f"- **95th Percentile (p95):** **{rt['p95']} ms**",
        f"- **99th Percentile (p99):** **{rt['p99']} ms**",
        f"- **Slowest Response (Max):** **{rt['max']} ms**",
        "",
        "## HTTP Status Breakdown",
        "",
        f"- **HTTP Statuses:** `{json.dumps(summary['http_status_counts'])}`",
        f"- **Transport Errors:** `{json.dumps(summary['transport_errors'])}`",
        "",
        "## Endpoint Breakdown",
        "",
        "| Endpoint | Requests | RPS | Min (ms) | Avg (ms) | p95 (ms) | Max (ms) |",
        "| --- | --- | --- | --- | --- | --- | --- |",
    ]
    for ep, m in summary["endpoints"].items():
        lines.append(
            f"| `{ep}` | {m['requests']} | {m['rps']} | {m['min_ms']} | {m['avg_ms']} | {m['p95_ms']} | {m['max_ms']} |"
        )
    lines.append("")
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text("\n".join(lines), encoding="utf-8")


def main():
    parser = argparse.ArgumentParser(description="Run concurrent baseline/load test.")
    parser.add_argument("--base-url", default="http://127.0.0.1:5000")
    parser.add_argument("--users", type=int, default=100)
    parser.add_argument("--duration", type=int, default=60)
    parser.add_argument("--think-ms", type=int, default=50)
    parser.add_argument("--timeout", type=float, default=10.0)
    parser.add_argument("--include-health", action="store_true")
    parser.add_argument("--out-md", default="Vulnerability Test Results/load-test-report.md")
    parser.add_argument("--out-json", default="Vulnerability Test Results/raw-scans/load-test.json")
    args = parser.parse_args()

    summary = run_load_test(
        base_url=args.base_url,
        users=args.users,
        duration=args.duration,
        think_ms=args.think_ms,
        timeout_s=args.timeout,
        include_health=args.include_health,
    )
    if args.out_md:
        write_markdown_report(summary, Path(args.out_md))
    if args.out_json:
        p = Path(args.out_json)
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(json.dumps(summary, indent=2), encoding="utf-8")
    print(json.dumps(summary, indent=2))


if __name__ == "__main__":
    main()
