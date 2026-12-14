#!/usr/bin/env python3
"""Non-destructive, detection-only DAST probes for REST APIs."""

import argparse
import base64
import json
import time
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen


def _http_probe(url: str, method: str = "GET", headers: dict | None = None, body: bytes | None = None) -> dict:
    last_err = None
    for attempt in range(3):
        req = Request(url, data=body, method=method, headers=headers or {})
        try:
            with urlopen(req, timeout=6) as resp:
                raw = resp.read(2048).decode("utf-8", errors="ignore")
                return {"status": resp.status, "headers": dict(resp.headers), "body": raw, "error": None}
        except HTTPError as exc:
            raw = exc.read(2048).decode("utf-8", errors="ignore") if exc.fp else ""
            return {"status": exc.code, "headers": dict(exc.headers), "body": raw, "error": None}
        except URLError as exc:
            last_err = str(exc.reason)
        except Exception as exc:
            last_err = str(exc)
        if attempt < 2:
            time.sleep(1)
    return {"status": None, "headers": {}, "body": "", "error": last_err}


def run_dast(base_url: str) -> dict:
    base = base_url.rstrip("/")
    health = _http_probe(f"{base}/api/health")
    if health["status"] is None:
        return {
            "executed": False,
            "base_url": base,
            "reason": f"Target API unreachable ({health['error']})",
            "checks": [],
        }

    checks = []

    # 1. Security Headers Check
    hdrs_lower = {k.lower(): v for k, v in health["headers"].items()}
    required_headers = [
        "x-content-type-options",
        "x-frame-options",
        "content-security-policy",
        "strict-transport-security",
        "referrer-policy",
    ]
    missing_headers = [h for h in required_headers if h not in hdrs_lower]
    checks.append({
        "category": "API Security Headers",
        "endpoint": "/api/health",
        "status_code": health["status"],
        "passed": len(missing_headers) == 0,
        "detail": f"Missing headers: {', '.join(missing_headers)}" if missing_headers else "All baseline headers present",
        "server_header": hdrs_lower.get("server", ""),
    })

    # 2. CORS Arbitrary Origin Reflection Probe
    cors_probe = _http_probe(f"{base}/api/health", headers={"Origin": "https://evil.example.com"})
    cors_hdrs = {k.lower(): v for k, v in cors_probe["headers"].items()}
    acao = cors_hdrs.get("access-control-allow-origin", "")
    acac = cors_hdrs.get("access-control-allow-credentials", "")
    cors_vulnerable = (acao in ("*", "https://evil.example.com")) and (acac.lower() == "true")
    checks.append({
        "category": "CORS Configuration",
        "endpoint": "/api/health",
        "status_code": cors_probe["status"],
        "passed": not cors_vulnerable,
        "detail": f"Access-Control-Allow-Origin='{acao}', Access-Control-Allow-Credentials='{acac}'",
    })

    # 3. Unauthenticated Network Info Exposure Check
    net_info = _http_probe(f"{base}/api/network-info")
    checks.append({
        "category": "Excessive Data Exposure",
        "endpoint": "/api/network-info",
        "status_code": net_info["status"],
        "passed": net_info["status"] in (401, 403, 404),
        "detail": f"HTTP {net_info['status']} body={net_info['body'][:120]}",
    })

    # 4. Protected Endpoints & Forged Token Checks
    forged_payload = base64.urlsafe_b64encode(
        b'{"role":"SUPER_ADMIN","id":1,"exp":9999999999}'
    ).decode("ascii").rstrip("=")
    forged_token = f"{forged_payload}.invalidsig"
    auth_targets = [
        ("Missing auth on vehicles", "/api/vehicles", None, "/api/vehicles"),
        ("Missing auth on admin stats", "/api/admin/dashboard/stats", None, "/api/admin/dashboard/stats"),
        ("Forged admin signature rejected", "/api/admin/dashboard/stats", {"Authorization": f"Bearer {forged_token}"}, "/api/admin/dashboard/stats"),
        ("Missing auth on document file download", "/api/documents/file/1", None, "/api/documents/file/1"),
        ("Missing auth on vehicle documents", "/api/documents/GJ08AS5432", None, "/api/documents/GJ08AS5432"),
        ("Missing token on checkpost verify", "/api/checkpost/verify/GJ08AS5432", None, "/api/checkpost/verify/GJ08AS5432"),
        ("Forged QR token rejected", f"/api/checkpost/verify/GJ08AS5432?token={forged_token}", None, "/api/checkpost/verify/GJ08AS5432?token=<forged-token>"),
    ]
    for label, path, hdr, display_path in auth_targets:
        r = _http_probe(f"{base}{path}", headers=hdr)
        checks.append({
            "category": "Authentication / Authorization",
            "endpoint": display_path,
            "status_code": r["status"],
            "passed": r["status"] in (401, 403),
            "detail": f"{label}: HTTP {r['status']}",
        })

    # 5. Non-destructive SQLi / Validation Error Leakage Check
    sqli_probe = _http_probe(
        f"{base}/api/route/analyze",
        method="POST",
        headers={"Content-Type": "application/json"},
        body=json.dumps({"start": "' OR 1=1--", "destination": "Maharashtra"}).encode("utf-8"),
    )
    leaks_sql = any(w in sqli_probe["body"].lower() for w in ("traceback", "syntax error", "mysql", "exception"))
    checks.append({
        "category": "Injection & Error Handling",
        "endpoint": "/api/route/analyze",
        "status_code": sqli_probe["status"],
        "passed": sqli_probe["status"] == 400 and not leaks_sql,
        "detail": f"HTTP {sqli_probe['status']} body={sqli_probe['body'][:140]}",
    })

    # 6. Rate-limit header observation
    has_rate_limit = any(k.startswith("x-ratelimit") or k == "retry-after" for k in hdrs_lower)
    checks.append({
        "category": "Rate Limiting",
        "endpoint": "/api/health",
        "status_code": health["status"],
        "passed": has_rate_limit,
        "detail": "Rate-limit headers detected" if has_rate_limit else "No rate-limit headers observed",
    })

    return {
        "executed": True,
        "base_url": base,
        "checks": checks,
    }


def main():
    parser = argparse.ArgumentParser(description="Run non-destructive API security detection checks.")
    parser.add_argument("--base-url", default="http://127.0.0.1:5000", help="Target API base URL")
    parser.add_argument("--out", default="", help="Optional JSON output path")
    args = parser.parse_args()

    result = run_dast(args.base_url)
    payload = json.dumps(result, indent=2)
    if args.out:
        out_path = Path(args.out)
        out_path.parent.mkdir(parents=True, exist_ok=True)
        out_path.write_text(payload, encoding="utf-8")
    else:
        print(payload)


if __name__ == "__main__":
    main()
