# Automated Backend Security Assessment Toolkit

Framework-agnostic scripts for backend discovery, static analysis (SAST), non-destructive live API probes (DAST), dependency tracking, and Markdown/Excel report generation.

## Scripts

- `discover_backend.py` — Detects language/framework/DB/middleware/auth mechanisms and inventories routes across Python (Flask/FastAPI/Django), JS/TS (Express/NestJS), Java, Go, PHP, and Ruby.
- `sast_scanner.py` — Scans backend source files and manifests for auth, CORS, upload, debug, error-leakage, secret, SQL, and dependency risks.
- `dast_probe.py` — Runs read-only, non-destructive HTTP detection probes against a live API URL (`--base-url`).
- `xlsx_writer.py` — Pure-Python OpenXML generator creating 4-sheet `.xlsx` workbooks without extra Excel package dependencies.
- `generate_reports.py` — Orchestrates all phases and writes `Vulnerability Test Results/`:
  - `security-review.md`
  - `executive-summary.md`
  - `dependency-report.md`
  - `endpoint-inventory.xlsx` (4 sheets: `Security Findings`, `Endpoint Inventory`, `Dependency Vulnerabilities`, `Risk Summary`)
  - `findings.xlsx` (4 sheets: `Security Findings`, `Endpoint Inventory`, `Dependency Vulnerabilities`, `Risk Summary`)

## Usage

### Local Run (Static + Dependency + Optional Non-Destructive Live DAST)

```powershell
python scripts/security/generate_reports.py --repo . --out-dir "Vulnerability Test Results" --dast-url http://127.0.0.1:5000
```

Add `--fail-on-critical` in CI pipelines to fail only when Critical findings are present:

```powershell
python scripts/security/generate_reports.py --repo . --out-dir "Vulnerability Test Results" --fail-on-critical
```

### GitHub Actions Automation

`.github/workflows/security-review.yml` runs on `push`, `pull_request`, and `workflow_dispatch`:
1. Detects backend technology automatically.
2. Runs Semgrep, Gitleaks, Trivy, Dependency Review (on PRs), and `pip-audit` / `npm audit`.
3. Runs read-only DAST probes when `SECURITY_TEST_API_URL` repository variable is configured or when Flask starts locally.
4. Generates all Markdown and Excel deliverables into `Vulnerability Test Results/`, uploads them as workflow artifacts, writes the Executive Summary to `$GITHUB_STEP_SUMMARY`, and fails only on Critical findings.
