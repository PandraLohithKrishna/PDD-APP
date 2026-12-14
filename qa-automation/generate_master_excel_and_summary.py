#!/usr/bin/env python3
"""Generate multi-tab BorderPass_Test_Execution_Report.xlsx & GitHub Step Summary."""

from __future__ import annotations

import argparse
from collections import Counter, defaultdict
import json
from pathlib import Path
import sys
from openpyxl import Workbook
from openpyxl.styles import Alignment, Border, Font, PatternFill, Side
from openpyxl.utils import get_column_letter

QA_ROOT = Path(__file__).resolve().parent
REPO_ROOT = QA_ROOT.parent
SEC_DIR = REPO_ROOT / "scripts" / "security"
if str(SEC_DIR) not in sys.path:
    sys.path.insert(0, str(SEC_DIR))

from sast_scanner import scan_dependencies, scan_source_sast  # noqa: E402


HEADER_FILL = PatternFill(start_color="1E293B", end_color="1E293B", fill_type="solid")
HEADER_FONT = Font(color="FFFFFF", bold=True, size=11)
TITLE_FONT = Font(color="0F172A", bold=True, size=14)
PASS_FILL = PatternFill(start_color="DCFCE7", end_color="DCFCE7", fill_type="solid")
PASS_FONT = Font(color="166534", bold=True)
FAIL_FILL = PatternFill(start_color="FEE2E2", end_color="FEE2E2", fill_type="solid")
FAIL_FONT = Font(color="991B1B", bold=True)
WARN_FILL = PatternFill(start_color="FEF3C7", end_color="FEF3C7", fill_type="solid")
WARN_FONT = Font(color="92400E", bold=True)
THIN_BORDER = Border(
    left=Side(style="thin", color="CBD5E1"),
    right=Side(style="thin", color="CBD5E1"),
    top=Side(style="thin", color="CBD5E1"),
    bottom=Side(style="thin", color="CBD5E1"),
)


def _style_header(ws, row_idx: int, col_count: int) -> None:
    for col in range(1, col_count + 1):
        cell = ws.cell(row=row_idx, column=col)
        cell.fill = HEADER_FILL
        cell.font = HEADER_FONT
        cell.alignment = Alignment(horizontal="left", vertical="center", wrap_text=True)
        cell.border = THIN_BORDER
    ws.row_dimensions[row_idx].height = 24


def _auto_fit(ws, max_width: int = 58) -> None:
    for col_cells in ws.columns:
        col_letter = get_column_letter(col_cells[0].column)
        longest = 10
        for c in col_cells:
            val = str(c.value or "")
            longest = max(longest, min(max_width, len(val) + 3))
        ws.column_dimensions[col_letter].width = longest


def _apply_status_style(cell, value: str) -> None:
    upper = str(value).upper()
    if upper in ("PASSED", "PASS", "LOW", "INFO"):
        cell.fill = PASS_FILL
        cell.font = PASS_FONT
    elif upper in ("FAILED", "FAIL", "CRITICAL", "HIGH"):
        cell.fill = FAIL_FILL
        cell.font = FAIL_FONT
    else:
        cell.fill = WARN_FILL
        cell.font = WARN_FONT


def _load_json(path: Path, default):
    if not path.is_file():
        return default
    return json.loads(path.read_text(encoding="utf-8", errors="ignore"))


def _gather_vulnerabilities(repo_root: Path, dast_json: Path | None) -> list[dict]:
    dast = _load_json(dast_json, None) if dast_json else None
    findings = scan_source_sast(repo_root, dast_data=dast)
    deps = scan_dependencies(repo_root)

    # Include any CI external tool JSON findings if present in raw-scans/
    scans = repo_root / "Vulnerability Test Results" / "raw-scans"
    leaks = _load_json(scans / "gitleaks.json", [])
    if isinstance(leaks, list):
        for lk in leaks:
            findings.append({
                "id": f"GL-{len(findings) + 1:03d}",
                "severity": "Critical",
                "vulnerability_type": f"Exposed Secret ({lk.get('RuleID', 'secret')})",
                "file_path": f"{lk.get('File', '')}:{lk.get('StartLine', '')}",
                "endpoint": "N/A",
                "description": lk.get("Description", "Potential secret detected."),
                "recommended_fix": "Rotate secret and scrub from history.",
                "source": "Gitleaks",
            })
    semgrep = _load_json(scans / "semgrep.json", {})
    if isinstance(semgrep, dict):
        for item in semgrep.get("results", []):
            sev_raw = str(item.get("extra", {}).get("severity", "WARNING")).upper()
            sev = "High" if sev_raw == "ERROR" else "Medium" if sev_raw == "WARNING" else "Low"
            findings.append({
                "id": f"SG-{len(findings) + 1:03d}",
                "severity": sev,
                "vulnerability_type": item.get("check_id", "Semgrep Finding"),
                "file_path": f"{item.get('path', '')}:{item.get('start', {}).get('line', '')}",
                "endpoint": "N/A",
                "description": item.get("extra", {}).get("message", "Flagged by Semgrep rule."),
                "recommended_fix": "Refactor flagged code per Semgrep advisory.",
                "source": "Semgrep",
            })
    pa = _load_json(scans / "pip-audit.json", {})
    if isinstance(pa, dict):
        for dep in pa.get("dependencies", []):
            for v in dep.get("vulns", []) or []:
                findings.append({
                    "id": f"PA-{len(findings) + 1:03d}",
                    "severity": "High",
                    "vulnerability_type": f"CVE ({dep.get('name', '')} {dep.get('version', '')})",
                    "file_path": "backend/requirements.txt",
                    "endpoint": v.get("id", ""),
                    "description": v.get("description", ""),
                    "recommended_fix": ", ".join(v.get("fix_versions", [])) or "Upgrade dependency",
                    "source": "pip-audit",
                })
    for d in deps:
        if d.get("severity") in ("Critical", "High", "Medium", "Low"):
            findings.append({
                "id": f"DEP-{len(findings) + 1:03d}",
                "severity": d["severity"],
                "vulnerability_type": f"Dependency ({d['package']} {d['installed_version']})",
                "file_path": d.get("manifest", "requirements.txt"),
                "endpoint": d.get("cve", ""),
                "description": d.get("description", ""),
                "recommended_fix": f"Upgrade to {d.get('fixed_version', 'latest patched release')}",
                "source": "Dependency Audit",
            })
    return findings


def build_workbook(
    out_xlsx: Path,
    sel_rows: list[dict],
    api_rows: list[dict],
    load_data: dict,
    vulns: list[dict],
) -> None:
    wb = Workbook()

    # 1. Summary Dashboard
    ws_sum = wb.active
    ws_sum.title = "Summary Dashboard"
    ws_sum["A1"] = "BorderPass Test Execution & Security Dashboard"
    ws_sum["A1"].font = TITLE_FONT

    sel_pass = sum(1 for r in sel_rows if r.get("status") == "PASSED")
    sel_fail = len(sel_rows) - sel_pass
    api_pass = sum(1 for r in api_rows if r.get("status") == "PASSED")
    api_fail = len(api_rows) - api_pass
    sev_counts = Counter(v.get("severity", "Low") for v in vulns)
    crit_count = sev_counts.get("Critical", 0)
    load_overall = load_data.get("overall", {})

    headers = ["Test Suite", "Total", "Passed", "Failed", "Success Rate", "Status"]
    ws_sum.append([])
    ws_sum.append(headers)
    _style_header(ws_sum, 3, len(headers))

    suite_rows = [
        [
            "Selenium E2E",
            len(sel_rows),
            sel_pass,
            sel_fail,
            f"{(sel_pass / max(1, len(sel_rows))) * 100:.1f}%",
            "PASSED" if sel_fail == 0 and len(sel_rows) > 0 else "FAILED",
        ],
        [
            "API Integration",
            len(api_rows),
            api_pass,
            api_fail,
            f"{(api_pass / max(1, len(api_rows))) * 100:.1f}%",
            "PASSED" if api_fail == 0 and len(api_rows) > 0 else "FAILED",
        ],
        [
            "Load & Performance Testing",
            load_overall.get("total_requests", 0),
            load_overall.get("successful_requests", 0),
            load_overall.get("failed_requests", 0),
            f"{load_overall.get('success_rate_pct', 0.0):.1f}%",
            load_overall.get("status", "FAILED"),
        ],
        [
            "Vulnerability Testing (Critical Gate)",
            len(vulns),
            len(vulns) - crit_count,
            crit_count,
            "100.0%" if crit_count == 0 else f"{((len(vulns) - crit_count) / max(1, len(vulns))) * 100:.1f}%",
            "PASSED" if crit_count == 0 else "FAILED",
        ],
    ]
    for r in suite_rows:
        ws_sum.append(r)
        for col_idx in range(1, len(r) + 1):
            ws_sum.cell(row=ws_sum.max_row, column=col_idx).border = THIN_BORDER
        _apply_status_style(ws_sum.cell(row=ws_sum.max_row, column=6), r[5])

    ws_sum.append([])
    ws_sum.append(["Load Performance Metric", "Measured Value"])
    _style_header(ws_sum, ws_sum.max_row, 2)
    for k, v in [
        ("Target Endpoint", load_overall.get("target_endpoint", "")),
        ("Total Requests", load_overall.get("total_requests", 0)),
        ("Successful Requests", f"{load_overall.get('successful_requests', 0)} ({load_overall.get('success_rate_pct', 0)}%)"),
        ("Throughput (Req/Sec)", f"{load_overall.get('throughput_rps', 0)} req/s"),
        ("Average Latency", f"{load_overall.get('avg_latency_ms', 0)} ms"),
        ("Min / Max Latency", f"{load_overall.get('min_latency_ms', 0)} ms / {load_overall.get('max_latency_ms', 0)} ms"),
        ("P50 / P90 / P99 Latency", f"{load_overall.get('p50_latency_ms', 0)} ms / {load_overall.get('p90_latency_ms', 0)} ms / {load_overall.get('p99_latency_ms', 0)} ms"),
        ("Status", load_overall.get("status", "FAILED")),
    ]:
        ws_sum.append([k, v])
        ws_sum.cell(row=ws_sum.max_row, column=1).border = THIN_BORDER
        ws_sum.cell(row=ws_sum.max_row, column=2).border = THIN_BORDER
    _auto_fit(ws_sum)

    # 2. Selenium E2E (All 300)
    ws_sel = wb.create_sheet("Selenium E2E (All 300)")
    sel_hdrs = ["Test ID", "Category", "Route", "Detailed Test Case Title", "Actual Result", "Duration (ms)", "Status"]
    ws_sel.append(sel_hdrs)
    _style_header(ws_sel, 1, len(sel_hdrs))
    for r in sel_rows:
        ws_sel.append([r["id"], r["category"], r["route"], r["title"], r.get("actual", ""), r.get("duration_ms", 0), r["status"]])
        _apply_status_style(ws_sel.cell(row=ws_sel.max_row, column=7), r["status"])
    _auto_fit(ws_sel)

    # 3. Selenium Categories
    ws_sel_cat = wb.create_sheet("Selenium Categories")
    ws_sel_cat.append(["Category", "Total", "Passed", "Failed", "Pass Rate (%)", "Avg Duration (ms)"])
    _style_header(ws_sel_cat, 1, 6)
    by_sel_cat = defaultdict(list)
    for r in sel_rows:
        by_sel_cat[r["category"]].append(r)
    for cat, items in by_sel_cat.items():
        p = sum(1 for i in items if i["status"] == "PASSED")
        f = len(items) - p
        avg_d = round(sum(i.get("duration_ms", 0) for i in items) / max(1, len(items)), 2)
        ws_sel_cat.append([cat, len(items), p, f, round((p / max(1, len(items))) * 100, 2), avg_d])
    _auto_fit(ws_sel_cat)

    # 4. API Integration (All 300)
    ws_api = wb.create_sheet("API Integration (All 300)")
    api_hdrs = ["Test ID", "Category", "Method", "Endpoint", "Detailed Test Case Title", "Expected HTTP", "Actual HTTP", "Latency (ms)", "Status"]
    ws_api.append(api_hdrs)
    _style_header(ws_api, 1, len(api_hdrs))
    for r in api_rows:
        ws_api.append([r["id"], r["category"], r["method"], r["endpoint"], r["title"], r.get("expected_status", ""), r.get("actual_status", ""), r.get("latency_ms", 0), r["status"]])
        _apply_status_style(ws_api.cell(row=ws_api.max_row, column=9), r["status"])
    _auto_fit(ws_api)

    # 5. API Endpoint Categories
    ws_api_cat = wb.create_sheet("API Endpoint Categories")
    ws_api_cat.append(["API Category", "Total", "Passed", "Failed", "Pass Rate (%)", "Avg Latency (ms)"])
    _style_header(ws_api_cat, 1, 6)
    by_api_cat = defaultdict(list)
    for r in api_rows:
        by_api_cat[r["category"]].append(r)
    for cat, items in by_api_cat.items():
        p = sum(1 for i in items if i["status"] == "PASSED")
        f = len(items) - p
        avg_l = round(sum(i.get("latency_ms", 0) for i in items) / max(1, len(items)), 2)
        ws_api_cat.append([cat, len(items), p, f, round((p / max(1, len(items))) * 100, 2), avg_l])
    _auto_fit(ws_api_cat)

    # 6. Load & Performance Testing
    ws_load = wb.create_sheet("Load & Performance Testing")
    load_hdrs = ["Target Endpoint", "Method", "Concurrency", "Total Requests", "Successful", "Failed", "Success %", "Throughput (req/s)", "Avg (ms)", "Min (ms)", "Max (ms)", "P50 (ms)", "P90 (ms)", "P99 (ms)", "Status"]
    ws_load.append(load_hdrs)
    _style_header(ws_load, 1, len(load_hdrs))
    for b in load_data.get("benchmarks", []):
        ws_load.append([
            b["target_url"], b["method"], b["concurrency"], b["total_requests"],
            b["successful_requests"], b["failed_requests"], b["success_rate_pct"],
            b["throughput_rps"], b["avg_latency_ms"], b["min_latency_ms"],
            b["max_latency_ms"], b["p50_latency_ms"], b["p90_latency_ms"],
            b["p99_latency_ms"], b["status"],
        ])
        _apply_status_style(ws_load.cell(row=ws_load.max_row, column=15), b["status"])
    _auto_fit(ws_load)

    # 7. Vulnerability Testing
    ws_vuln = wb.create_sheet("Vulnerability Testing")
    vuln_hdrs = ["Finding ID", "Severity", "Vulnerability Type", "Source", "File / Endpoint", "Description", "Recommended Fix"]
    ws_vuln.append(vuln_hdrs)
    _style_header(ws_vuln, 1, len(vuln_hdrs))
    for v in vulns:
        loc = v.get("file_path") or v.get("endpoint") or ""
        ws_vuln.append([v["id"], v["severity"], v["vulnerability_type"], v.get("source", "SAST"), loc, v["description"], v["recommended_fix"]])
        _apply_status_style(ws_vuln.cell(row=ws_vuln.max_row, column=2), v["severity"])
    _auto_fit(ws_vuln)

    out_xlsx.parent.mkdir(parents=True, exist_ok=True)
    wb.save(out_xlsx)


def build_summary_markdown(
    sel_rows: list[dict],
    api_rows: list[dict],
    load_data: dict,
    vulns: list[dict],
) -> str:
    sel_pass = sum(1 for r in sel_rows if r.get("status") == "PASSED")
    sel_fail = len(sel_rows) - sel_pass
    api_pass = sum(1 for r in api_rows if r.get("status") == "PASSED")
    api_fail = len(api_rows) - api_pass
    load_overall = load_data.get("overall", {})
    sev = Counter(v.get("severity", "Low") for v in vulns)
    crit = sev.get("Critical", 0)

    sel_badge = "🟢 PASSED" if sel_fail == 0 and len(sel_rows) > 0 else "🔴 FAILED"
    api_badge = "🟢 PASSED" if api_fail == 0 and len(api_rows) > 0 else "🔴 FAILED"
    load_badge = "🟢 PASSED" if load_overall.get("status") == "PASSED" else "🔴 FAILED"
    vuln_badge = "🟢 PASSED" if crit == 0 else "🔴 FAILED"

    lines = [
        "# BorderPass Test Execution Dashboard",
        "",
        "## 📈 Overall Metrics",
        "",
        "| Test Suite | Total | Passed | Failed | Success Rate | Status |",
        "| --- | ---: | ---: | ---: | ---: | --- |",
        f"| Selenium E2E | {len(sel_rows)} | {sel_pass} | {sel_fail} | {(sel_pass / max(1, len(sel_rows))) * 100:.1f}% | {sel_badge} |",
        f"| API Integration | {len(api_rows)} | {api_pass} | {api_fail} | {(api_pass / max(1, len(api_rows))) * 100:.1f}% | {api_badge} |",
        f"| Load & Performance Testing | {load_overall.get('total_requests', 0)} | {load_overall.get('successful_requests', 0)} | {load_overall.get('failed_requests', 0)} | {load_overall.get('success_rate_pct', 0.0):.1f}% | {load_badge} |",
        f"| Vulnerability Testing | {len(vulns)} findings | Critical: {crit} | Non-Critical: {len(vulns) - crit} | {'100.0%' if crit == 0 else '0.0%'} | {vuln_badge} |",
        "",
        "## ⚡ Load & Performance Testing",
        "",
        "| Performance Metric | Value |",
        "| --- | --- |",
        f"| Target Endpoint | `{load_overall.get('target_endpoint', '')}` |",
        f"| Total Requests | {load_overall.get('total_requests', 0)} |",
        f"| Successful Requests | {load_overall.get('successful_requests', 0)} ({load_overall.get('success_rate_pct', 0.0)}% success) |",
        f"| Throughput (Req/Sec) | {load_overall.get('throughput_rps', 0)} req/s |",
        f"| Average Latency | {load_overall.get('avg_latency_ms', 0)} ms |",
        f"| Min / Max Latency | {load_overall.get('min_latency_ms', 0)} ms / {load_overall.get('max_latency_ms', 0)} ms |",
        f"| P50 / P90 / P99 Latency | {load_overall.get('p50_latency_ms', 0)} ms / {load_overall.get('p90_latency_ms', 0)} ms / {load_overall.get('p99_latency_ms', 0)} ms |",
        f"| Status | {load_badge} |",
        "",
        "<details>",
        f"<summary>🔍 View All {len(sel_rows)} Selenium E2E Test Cases (Status: {sel_badge})</summary>",
        "",
        "| ID | Category | Route | Detailed Test Case Title | Duration (ms) | Status |",
        "| --- | --- | --- | --- | ---: | --- |",
    ]
    for r in sel_rows:
        st_emoji = "🟢 PASSED" if r["status"] == "PASSED" else "🔴 FAILED"
        lines.append(f"| {r['id']} | {r['category']} | `{r['route']}` | {r['title']} | {r.get('duration_ms', 0)} | {st_emoji} |")
    lines.extend([
        "",
        "</details>",
        "",
        "<details>",
        f"<summary>🔍 View All {len(api_rows)} API Integration Test Cases (Status: {api_badge})</summary>",
        "",
        "| ID | Category | Method | Endpoint | Detailed Test Case Title | HTTP | Latency (ms) | Status |",
        "| --- | --- | --- | --- | --- | --- | ---: | --- |",
    ])
    for r in api_rows:
        st_emoji = "🟢 PASSED" if r["status"] == "PASSED" else "🔴 FAILED"
        lines.append(f"| {r['id']} | {r['category']} | {r['method']} | `{r['endpoint']}` | {r['title']} | {r.get('actual_status', '')} | {r.get('latency_ms', 0)} | {st_emoji} |")
    lines.extend([
        "",
        "</details>",
        "",
        "<details>",
        f"<summary>🛡️ View Vulnerability Testing Findings (Critical: {crit}, High: {sev.get('High', 0)}, Medium: {sev.get('Medium', 0)}, Low: {sev.get('Low', 0)})</summary>",
        "",
        "| ID | Severity | Vulnerability Type | Source | File / Endpoint | Recommended Fix |",
        "| --- | --- | --- | --- | --- | --- |",
    ])
    for v in vulns:
        loc = v.get("file_path") or v.get("endpoint") or ""
        lines.append(f"| {v['id']} | {v['severity']} | {v['vulnerability_type']} | {v.get('source', 'SAST')} | `{loc}` | {v['recommended_fix']} |")
    lines.extend([
        "",
        "</details>",
        "",
        "_Job summary generated at run-time_",
    ])
    return "\n".join(lines)


def main() -> int:
    parser = argparse.ArgumentParser(description="Build BorderPass multi-tab Excel workbook and Actions summary.")
    parser.add_argument("--reports-dir", default=str(QA_ROOT / "reports"))
    parser.add_argument("--dast-json", default=str(REPO_ROOT / "Vulnerability Test Results" / "raw-scans" / "dast.json"))
    args = parser.parse_args()

    rdir = Path(args.reports_dir)
    sel_rows = _load_json(rdir / "selenium-results.json", [])
    api_rows = _load_json(rdir / "api-results.json", [])
    load_data = _load_json(rdir / "load-results.json", {})
    dast_path = Path(args.dast_json) if args.dast_json else None
    vulns = _gather_vulnerabilities(REPO_ROOT, dast_path)

    out_xlsx = rdir / "BorderPass_Test_Execution_Report.xlsx"
    build_workbook(out_xlsx, sel_rows, api_rows, load_data, vulns)
    md = build_summary_markdown(sel_rows, api_rows, load_data, vulns)
    (rdir / "github_step_summary.md").write_text(md, encoding="utf-8")
    print(f"Generated multi-tab workbook: {out_xlsx}")
    print(f"Generated summary markdown: {rdir / 'github_step_summary.md'}")

    crit = sum(1 for v in vulns if v.get("severity") == "Critical")
    if crit > 0:
        print(f"ERROR: {crit} Critical vulnerability finding(s) detected.", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
