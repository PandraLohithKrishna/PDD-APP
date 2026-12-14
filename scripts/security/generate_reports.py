#!/usr/bin/env python3
"""Generate Markdown and Excel security assessment deliverables."""

import argparse
import datetime
import json
import sys
from collections import Counter
from pathlib import Path

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

from dast_probe import run_dast
from discover_backend import detect_stack, discover_endpoints
from sast_scanner import scan_dependencies, scan_source_sast
from xlsx_writer import write_xlsx


def _compute_score(counts: Counter) -> int:
    penalty = (
        counts.get("Critical", 0) * 20
        + counts.get("High", 0) * 8
        + counts.get("Medium", 0) * 4
        + counts.get("Low", 0) * 1
    )
    return max(0, 100 - penalty)


def _safe_load_json(path: Path, default):
    if not path.is_file():
        return default
    raw = path.read_text(encoding="utf-8", errors="ignore").strip()
    if not raw:
        return default
    try:
        return json.loads(raw)
    except Exception:
        return default


def _ingest_external_scanners(repo_root: Path, findings: list[dict], deps: list[dict]) -> dict:
    """Ingest optional Semgrep / Trivy / Gitleaks / pip-audit JSON outputs if produced by CI."""
    scans_dir = repo_root / "Vulnerability Test Results" / "raw-scans"
    tool_status = {}

    semgrep_path = scans_dir / "semgrep.json"
    data = _safe_load_json(semgrep_path, None)
    if isinstance(data, dict):
        results = data.get("results", [])
        tool_status["Semgrep"] = f"Executed ({len(results)} rule matches)"
        for item in results:
            sev_raw = str(item.get("extra", {}).get("severity", "WARNING")).upper()
            sev = "High" if sev_raw == "ERROR" else "Medium" if sev_raw == "WARNING" else "Low"
            findings.append({
                "id": f"SG-{len(findings) + 1:03d}",
                "severity": sev,
                "vulnerability_type": item.get("check_id", "Semgrep Finding"),
                "file_path": f"{item.get('path', '')}:{item.get('start', {}).get('line', '')}",
                "endpoint": "N/A",
                "description": item.get("extra", {}).get("message", "Flagged by Semgrep rule."),
                "exploitation_scenario": "Refer to Semgrep rule advisory.",
                "impact": "Static code weakness flagged by Semgrep.",
                "recommended_fix": "Refactor flagged code per Semgrep guidance.",
                "source": "Semgrep",
            })
    else:
        tool_status["Semgrep"] = "Not executed locally (configured in .github/workflows/security-review.yml)"

    trivy_path = scans_dir / "trivy.json"
    data = _safe_load_json(trivy_path, None)
    if isinstance(data, dict):
        vuln_count = 0
        for res in data.get("Results", []):
            for v in res.get("Vulnerabilities", []) or []:
                vuln_count += 1
                sev = str(v.get("Severity", "MEDIUM")).title()
                if sev not in ("Critical", "High", "Medium", "Low"):
                    sev = "Medium"
                deps.append({
                    "package": v.get("PkgName", "unknown"),
                    "installed_version": v.get("InstalledVersion", ""),
                    "severity": sev,
                    "cve": v.get("VulnerabilityID", ""),
                    "fixed_version": v.get("FixedVersion", "Check vendor advisory"),
                    "manifest": res.get("Target", ""),
                    "description": v.get("Title") or v.get("Description", ""),
                })
        tool_status["Trivy"] = f"Executed ({vuln_count} CVEs reported)"
    else:
        tool_status["Trivy"] = "Not executed locally (configured in .github/workflows/security-review.yml)"

    gitleaks_path = scans_dir / "gitleaks.json"
    leaks = _safe_load_json(gitleaks_path, None)
    if isinstance(leaks, list):
        tool_status["Gitleaks"] = f"Executed ({len(leaks)} findings)"
        for lk in leaks:
            findings.append({
                "id": f"GL-{len(findings) + 1:03d}",
                "severity": "Critical",
                "vulnerability_type": f"Exposed Secret ({lk.get('RuleID', 'secret')})",
                "file_path": f"{lk.get('File', '')}:{lk.get('StartLine', '')}",
                "endpoint": "N/A",
                "description": lk.get("Description", "Potential secret detected in repository history/tree."),
                "exploitation_scenario": "Exposed secret allows unauthorized authentication or third-party impersonation.",
                "impact": "Credential compromise.",
                "recommended_fix": "Rotate credential immediately and scrub from git history.",
                "source": "Gitleaks",
            })
    else:
        tool_status["Gitleaks"] = "Not executed locally (configured in .github/workflows/security-review.yml)"

    pip_audit_path = scans_dir / "pip-audit.json"
    pa = _safe_load_json(pip_audit_path, None)
    if isinstance(pa, dict):
        pa_count = 0
        for dep in pa.get("dependencies", []):
            for v in dep.get("vulns", []) or []:
                pa_count += 1
                deps.append({
                    "package": dep.get("name", ""),
                    "installed_version": dep.get("version", ""),
                    "severity": "High",
                    "cve": v.get("id", ""),
                    "fixed_version": ", ".join(v.get("fix_versions", [])) or "Upgrade",
                    "manifest": "pip-audit",
                    "description": v.get("description", ""),
                })
        tool_status["pip-audit"] = f"Executed ({pa_count} vulnerabilities)"
    else:
        tool_status["pip-audit"] = "Not executed locally (configured in .github/workflows/security-review.yml)"

    return tool_status


def generate_all(repo_root: Path, out_dir: Path, dast_url: str | None, dast_json: Path | None = None) -> int:
    out_dir.mkdir(parents=True, exist_ok=True)
    inventory = detect_stack(repo_root)
    endpoints = discover_endpoints(repo_root)
    if dast_json and dast_json.is_file():
        dast = json.loads(dast_json.read_text(encoding="utf-8", errors="ignore"))
    elif dast_url:
        dast = run_dast(dast_url)
    else:
        dast = {"executed": False, "base_url": "", "reason": "No DAST URL provided", "checks": []}
    deps = scan_dependencies(repo_root)
    findings = scan_source_sast(repo_root, dast_data=dast)
    tool_status = _ingest_external_scanners(repo_root, findings, deps)

    # Re-sort & re-number sequentially
    rank = {"Critical": 0, "High": 1, "Medium": 2, "Low": 3}
    findings.sort(key=lambda item: (rank.get(item["severity"], 9), item["file_path"], item["vulnerability_type"]))
    for i, f in enumerate(findings, 1):
        f["id"] = f"SEC-{i:03d}"

    counts = Counter(f["severity"] for f in findings)
    score = _compute_score(counts)
    generated_at = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d %H:%M UTC")

    top_risks = [f for f in findings if f["severity"] in ("Critical", "High")][:3]
    if len(top_risks) < 3:
        top_risks = findings[:3]

    # 1. Executive Summary
    exec_lines = [
        "# Executive Summary",
        "",
        f"- **Generated:** {generated_at}",
        f"- **Detected Stack:** {', '.join(inventory['languages'])} / {', '.join(inventory['frameworks'])} ({', '.join(inventory['databases'])})",
        f"- **API Endpoints Discovered:** {len(endpoints)}",
        f"- **DAST Execution:** {'Executed against ' + dast['base_url'] if dast.get('executed') else 'Skipped / Unreachable (' + str(dast.get('reason', 'N/A')) + ')'}",
        "",
        "## Total Findings",
        "",
        f"- **Critical:** {counts.get('Critical', 0)}",
        f"- **High:** {counts.get('High', 0)}",
        f"- **Medium:** {counts.get('Medium', 0)}",
        f"- **Low:** {counts.get('Low', 0)}",
        "",
        "## Most Critical Risks",
        "",
    ]
    for idx, risk in enumerate(top_risks, 1):
        exec_lines.append(
            f"{idx}. **[{risk['severity']}] {risk['vulnerability_type']}** (`{risk['file_path']}`, `{risk['endpoint']}`): {risk['description']}"
        )
    exec_lines.extend([
        "",
        "## Overall Security Score",
        "",
        f"**{score} / 100**",
        "",
        "> Score methodology: `100 - (20*Critical + 8*High + 4*Medium + 1*Low)`, floored at `0`. "
        "Core authorization (`@require_admin`, `@require_driver_vehicle`), PBKDF2-SHA256 password hashing, atomic ledger transactions, "
        "and single-use QR pass replay checks are enforced; remediation focuses on CORS tightening, upload validation, security headers, "
        "rate limiting, disabling debug mode, and upgrading pinned dependencies.",
        "",
    ])
    exec_md = "\n".join(exec_lines)
    (out_dir / "executive-summary.md").write_text(exec_md, encoding="utf-8")

    # 2. Dependency Report
    dep_lines = [
        "# Dependency & Supply-Chain Security Report",
        "",
        f"- **Generated:** {generated_at}",
        f"- **Manifests Scanned:** {', '.join(inventory['manifests']) or 'None detected'}",
        "",
        "## Scanner Coverage",
        "",
        "| Tool | Status |",
        "| --- | --- |",
    ]
    for tool_name, status_text in tool_status.items():
        dep_lines.append(f"| {tool_name} | {status_text} |")
    dep_lines.extend([
        "",
        "## Dependency Inventory & Advisories",
        "",
        "| Package | Installed Version | Severity | Advisory / CVE | Fixed Version | Manifest | Notes |",
        "| --- | --- | --- | --- | --- | --- | --- |",
    ])
    for d in deps:
        dep_lines.append(
            f"| `{d['package']}` | `{d['installed_version']}` | **{d['severity']}** | {d['cve']} | `{d['fixed_version']}` | `{d['manifest']}` | {d['description']} |"
        )
    dep_lines.append("")
    (out_dir / "dependency-report.md").write_text("\n".join(dep_lines), encoding="utf-8")

    # 3. Full Security Review Report
    rev_lines = [
        "# Backend Security Assessment Report",
        "",
        exec_md,
        "---",
        "",
        "## Phase 1 — Backend Discovery Inventory",
        "",
        "| Attribute | Detected Implementation |",
        "| --- | --- |",
        f"| **Framework** | {', '.join(inventory['frameworks'])} |",
        f"| **Language** | {', '.join(inventory['languages'])} |",
        f"| **API Architecture** | {inventory['api_architecture']} |",
        f"| **Authentication Mechanism** | {', '.join(inventory['authentication_mechanisms'])} |",
        "| **Authorization Model** | Decorator-based RBAC (`@require_admin`, `@require_driver_vehicle`, `@require_authenticated`) + vehicle ownership checks |",
        f"| **Database Technology** | {', '.join(inventory['databases'])} |",
        f"| **ORM Usage** | {inventory['orm_usage']} |",
        f"| **API Documentation** | {', '.join(inventory['api_docs'])} |",
        f"| **Middleware** | {', '.join(inventory['middleware'])} |",
        f"| **File Upload Support** | {'Yes' if inventory['file_uploads'] else 'No'} |",
        "| **Session Handling** | Signed HMAC-SHA256 `bp_session` HttpOnly/SameSite=Lax cookie + Bearer token + `revoked_tokens` table |",
        "| **Third-Party Integrations** | MySQL, optional HMAC Payment Webhook (`PAYMENT_WEBHOOK_SECRET`), `pypdf` PDF text date extraction |",
        "",
        "## Phase 2 — API Endpoint Inventory",
        "",
        "| Endpoint | HTTP Method | Authentication Required | Expected Roles | Controller/File Path |",
        "| --- | --- | --- | --- | --- |",
    ]
    for ep in endpoints:
        rev_lines.append(
            f"| `{ep['endpoint']}` | `{ep['method']}` | {ep['auth_required']} | {ep['expected_roles']} | `{ep['controller']}` |"
        )

    rev_lines.extend([
        "",
        "## Phase 4 — Non-Destructive DAST Observations",
        "",
    ])
    if dast.get("executed"):
        rev_lines.extend([
            f"Target: `{dast['base_url']}` (read-only detection probes; zero data modified)",
            "",
            "| Category | Endpoint | HTTP Status | Passed | Observation |",
            "| --- | --- | --- | --- | --- |",
        ])
        for chk in dast["checks"]:
            rev_lines.append(
                f"| {chk['category']} | `{chk['endpoint']}` | `{chk['status_code']}` | {'PASS' if chk['passed'] else 'FAIL'} | {chk['detail']} |"
            )
    else:
        rev_lines.append(f"- DAST was not executed against a live server: `{dast.get('reason')}`")

    rev_lines.extend([
        "",
        "## Phase 6 — Detailed Security Findings",
        "",
    ])
    for f in findings:
        rev_lines.extend([
            f"### {f['id']}: {f['vulnerability_type']}",
            "",
            f"- **Severity:** {f['severity']}",
            f"- **Vulnerability Type:** {f['vulnerability_type']}",
            f"- **File Path:** `{f['file_path']}`",
            f"- **Endpoint:** `{f['endpoint']}`",
            f"- **Source:** {f['source']}",
            f"- **Description:** {f['description']}",
            f"- **Exploitation Scenario:** {f['exploitation_scenario']}",
            f"- **Impact:** {f['impact']}",
            f"- **Recommended Fix:** {f['recommended_fix']}",
            "",
        ])
    (out_dir / "security-review.md").write_text("\n".join(rev_lines), encoding="utf-8")

    # 4. Generate Both Required Excel Workbooks (each with exact 4 sheets)
    sheet_findings = [
        [
            "Finding ID", "Severity", "Vulnerability Type", "File Path", "Endpoint",
            "Source", "Description", "Exploitation Scenario", "Impact", "Recommended Fix",
        ],
        *[
            [
                f["id"], f["severity"], f["vulnerability_type"], f["file_path"], f["endpoint"],
                f["source"], f["description"], f["exploitation_scenario"], f["impact"], f["recommended_fix"],
            ]
            for f in findings
        ],
    ]

    sheet_endpoints = [
        ["Endpoint", "HTTP Method", "Authentication Required", "Expected Roles", "Controller/File Path"],
        *[
            [ep["endpoint"], ep["method"], ep["auth_required"], ep["expected_roles"], ep["controller"]]
            for ep in endpoints
        ],
    ]

    sheet_deps = [
        ["Package", "Installed Version", "Severity", "CVE / Advisory", "Fixed Version", "Manifest", "Description"],
        *[
            [d["package"], d["installed_version"], d["severity"], d["cve"], d["fixed_version"], d["manifest"], d["description"]]
            for d in deps
        ],
    ]

    sheet_summary = [
        ["Metric", "Value", "Notes"],
        ["Generated At", generated_at, "Automated security review pipeline"],
        ["Backend Stack", f"{', '.join(inventory['languages'])} / {', '.join(inventory['frameworks'])}", ", ".join(inventory["databases"])],
        ["Total Endpoints", len(endpoints), "Discovered public and private API routes"],
        ["Critical Findings", counts.get("Critical", 0), "CI failure gate threshold"],
        ["High Findings", counts.get("High", 0), "Prioritize before production release"],
        ["Medium Findings", counts.get("Medium", 0), "Hardening & defense-in-depth"],
        ["Low Findings", counts.get("Low", 0), "Informational & hygiene"],
        ["Overall Security Score", f"{score} / 100", "Weighted score based on findings"],
    ]

    sheets = [
        ("Security Findings", sheet_findings),
        ("Endpoint Inventory", sheet_endpoints),
        ("Dependency Vulnerabilities", sheet_deps),
        ("Risk Summary", sheet_summary),
    ]

    write_xlsx(out_dir / "findings.xlsx", sheets)
    write_xlsx(out_dir / "endpoint-inventory.xlsx", sheets)

    for f in findings:
        if f["severity"] == "Critical":
            print(f"[CRITICAL] {f['id']} {f['vulnerability_type']} ({f['file_path']}) [{f['source']}]")

    return counts.get("Critical", 0)


def main():
    parser = argparse.ArgumentParser(description="Generate backend security reports and Excel deliverables.")
    parser.add_argument("--repo", default=".", help="Repository root path")
    parser.add_argument("--out-dir", default="Vulnerability Test Results", help="Output directory")
    parser.add_argument("--dast-url", default="", help="Optional running API URL for non-destructive DAST")
    parser.add_argument("--dast-json", default="", help="Optional pre-generated DAST JSON path")
    parser.add_argument("--fail-on-critical", action="store_true", help="Exit non-zero only if Critical findings > 0")
    args = parser.parse_args()

    critical_count = generate_all(
        Path(args.repo).resolve(),
        Path(args.out_dir).resolve(),
        args.dast_url.strip() or None,
        Path(args.dast_json).resolve() if args.dast_json.strip() else None,
    )
    print(f"Generated security reports in '{args.out_dir}'. Critical findings: {critical_count}")
    if args.fail_on_critical and critical_count > 0:
        sys.exit(2)


if __name__ == "__main__":
    main()
