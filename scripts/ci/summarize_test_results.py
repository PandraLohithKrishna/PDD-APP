#!/usr/bin/env python3
"""Aggregate machine-readable test outputs into JSON and Markdown CI summaries."""

import argparse
import json
from pathlib import Path
from xml.etree import ElementTree as ET


def parse_junit(path: Path) -> dict | None:
    if not path.is_file():
        return None
    tree = ET.parse(path)
    root = tree.getroot()
    suites = [root] if root.tag == "testsuite" else root.findall(".//testsuite")

    total = failed = errors = skipped = 0
    for s in suites:
        total += int(s.attrib.get("tests", 0))
        failed += int(s.attrib.get("failures", 0))
        errors += int(s.attrib.get("errors", 0))
        skipped += int(s.attrib.get("skipped", 0))

    failed_total = failed + errors
    executed = max(0, total - skipped)
    passed = max(0, total - skipped - failed_total)
    return {
        "executed": executed,
        "passed": passed,
        "failed": failed_total,
        "skipped": skipped,
        "status": "PASS" if failed_total == 0 and executed > 0 and skipped == 0 else "FAIL",
    }


def parse_flutter_json(path: Path) -> dict | None:
    if not path.is_file():
        return None
    tests_seen = {}
    outcomes = {}
    for line in path.read_text(encoding="utf-8", errors="ignore").splitlines():
        line = line.strip()
        if not line:
            continue
        try:
            ev = json.loads(line)
        except Exception:
            continue
        ev_type = ev.get("type")
        if ev_type == "testStart":
            t = ev.get("test", {})
            tid = t.get("id")
            name = t.get("name", "")
            if tid is not None and not name.startswith("loading "):
                tests_seen[tid] = t
        elif ev_type == "testDone":
            tid = ev.get("testID")
            if tid in tests_seen and not ev.get("hidden", False):
                if ev.get("skipped"):
                    outcomes[tid] = "skipped"
                elif ev.get("result") == "success":
                    outcomes[tid] = "passed"
                else:
                    outcomes[tid] = "failed"

    passed = sum(1 for v in outcomes.values() if v == "passed")
    failed = sum(1 for v in outcomes.values() if v == "failed")
    skipped = sum(1 for v in outcomes.values() if v == "skipped")
    executed = passed + failed
    return {
        "executed": executed,
        "passed": passed,
        "failed": failed,
        "skipped": skipped,
        "status": "PASS" if failed == 0 and executed > 0 else "FAIL",
    }


def parse_website_json(path: Path) -> dict | None:
    if not path.is_file():
        return None
    data = json.loads(path.read_text(encoding="utf-8", errors="ignore"))
    lint_ok = bool(data.get("lint_passed"))
    build_ok = bool(data.get("build_passed"))
    executed = 2
    passed = int(lint_ok) + int(build_ok)
    failed = executed - passed
    return {
        "executed": executed,
        "passed": passed,
        "failed": failed,
        "skipped": 0,
        "lint_errors": int(data.get("lint_errors", 0)),
        "lint_warnings": int(data.get("lint_warnings", 0)),
        "status": "PASS" if failed == 0 else "FAIL",
    }


def _find_artifact_file(root: Path, filename: str) -> Path | None:
    matches = sorted(root.rglob(filename))
    return matches[0] if matches else None


def main() -> int:
    parser = argparse.ArgumentParser(description="Compile CI master test summary.")
    parser.add_argument("--artifacts-dir", required=True)
    parser.add_argument("--out-json", required=True)
    parser.add_argument("--out-md", required=True)
    args = parser.parse_args()

    root = Path(args.artifacts_dir)
    suites = []

    web = parse_website_json(_find_artifact_file(root, "website-results.json") or root / "missing.json")
    suites.append({
        "suite": "Website (ESLint + Vite Build)",
        "scope": "Web lint & production bundle verification",
        **(web or {"executed": 0, "passed": 0, "failed": 1, "skipped": 0, "status": "MISSING"}),
    })

    backend = parse_junit(_find_artifact_file(root, "backend-results.xml") or root / "missing.xml")
    suites.append({
        "suite": "Backend Unit & API Validation",
        "scope": "Flask routes, 28-state tax & Admin RBAC/audit logic",
        **(backend or {"executed": 0, "passed": 0, "failed": 1, "skipped": 0, "status": "MISSING"}),
    })

    flutter = parse_flutter_json(_find_artifact_file(root, "flutter-results.json") or root / "missing.json")
    suites.append({
        "suite": "Flutter Unit & Widget Tests",
        "scope": "Flutter 3.24.1 analyze + unit/widget suite",
        **(flutter or {"executed": 0, "passed": 0, "failed": 1, "skipped": 0, "status": "MISSING"}),
    })

    catalog = parse_junit(_find_artifact_file(root, "catalog-results.xml") or root / "missing.xml")
    suites.append({
        "suite": "Appium Catalog Integrity Check (Non-Execution)",
        "scope": "Validates 344 documented test specs & Excel workbook (NOT live app scenarios)",
        **(catalog or {"executed": 0, "passed": 0, "failed": 1, "skipped": 0, "status": "MISSING"}),
    })

    appium = parse_junit(_find_artifact_file(root, "appium-e2e-results.xml") or root / "missing.xml")
    suites.append({
        "suite": "Appium Android E2E Scenarios",
        "scope": "Live UiAutomator2 scenarios on Android emulator (Auth, Route, Docs, QR, Ledger, Admin)",
        **(appium or {"executed": 0, "passed": 0, "failed": 1, "skipped": 0, "status": "BLOCKED / NOT EXECUTED"}),
    })

    summary = {"suites": suites}
    Path(args.out_json).write_text(json.dumps(summary, indent=2), encoding="utf-8")

    lines = [
        "# Master CI Verification & Security Summary",
        "",
        "| Suite | Scope | Executed | Passed | Failed | Skipped | Status |",
        "| --- | --- | ---: | ---: | ---: | ---: | --- |",
    ]
    for s in suites:
        lines.append(
            f"| {s['suite']} | {s['scope']} | {s['executed']} | {s['passed']} | {s['failed']} | {s['skipped']} | {s['status']} |"
        )
    lines.append("")

    exec_summary = _find_artifact_file(root, "executive-summary.md")
    if exec_summary and exec_summary.is_file():
        lines.append(exec_summary.read_text(encoding="utf-8", errors="ignore"))

    Path(args.out_md).write_text("\n".join(lines), encoding="utf-8")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
