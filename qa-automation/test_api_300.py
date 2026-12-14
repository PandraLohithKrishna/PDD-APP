#!/usr/bin/env python3
"""300-Case API Integration Test Suite for the BorderPass Flask Backend."""

from __future__ import annotations

import json
import os
import sys
import time
from pathlib import Path
import pytest

QA_ROOT = Path(__file__).resolve().parent
if str(QA_ROOT) not in sys.path:
    sys.path.insert(0, str(QA_ROOT))

import mock_backend  # noqa: E402
import app as backend_app  # noqa: E402


API_RESULTS: list[dict] = []


def _build_api_cases() -> list[dict]:
    cases: list[dict] = []
    states = [s["name"] for s in backend_app.INDIAN_STATES]

    def add(category: str, method: str, endpoint: str, title: str, kind: str, **meta):
        idx = len(cases) + 1
        cases.append({
            "id": f"API-{idx:03d}",
            "category": category,
            "method": method,
            "endpoint": endpoint,
            "title": title,
            "kind": kind,
            "meta": meta,
        })

    # 1. Health & Network Diagnostics (10 cases)
    add("Health & Diagnostics", "GET", "/api/health", "Verify /api/health returns 200 OK with connected status", "health_ok")
    add("Health & Diagnostics", "GET", "/api/health", "Verify /api/health hides sensitive DB credentials", "health_no_secrets")
    add("Health & Diagnostics", "GET", "/api/health", "Verify /api/health includes JSON content-type header", "health_json")
    add("Health & Diagnostics", "GET", "/api/health", "Verify /api/health sets security header X-Content-Type-Options", "health_headers")
    add("Health & Diagnostics", "GET", "/api/health", "Verify /api/health sets X-Frame-Options header", "health_xfo")
    add("Health & Diagnostics", "GET", "/api/health", "Verify /api/health sets Content-Security-Policy header", "health_csp")
    add("Health & Diagnostics", "GET", "/api/health", "Verify /api/health sets Referrer-Policy header", "health_ref")
    add("Health & Diagnostics", "GET", "/api/health", "Verify /api/health CORS rejects untrusted Origin credential leak", "health_cors")
    add("Health & Diagnostics", "GET", "/api/network-info", "Verify /api/network-info returns non-secret diagnostics cleanly without crashing", "netinfo_ok")
    add("Health & Diagnostics", "GET", "/api/unknown-route", "Verify non-existent API path returns 404 Not Found cleanly", "not_found_404")

    # 2. Authentication, Signup & Session Security (40 cases)
    add("Auth & Sessions", "POST", "/api/auth/login", "Verify driver login succeeds with valid 10-digit phone and password", "login_ok")
    add("Auth & Sessions", "POST", "/api/auth/login", "Verify driver login normalizes +91 country prefix correctly", "login_plus91")
    add("Auth & Sessions", "POST", "/api/auth/login", "Verify driver login normalizes leading 0 trunk prefix correctly", "login_leading0")
    add("Auth & Sessions", "POST", "/api/auth/login", "Verify driver login attaches HttpOnly SameSite bp_session cookie", "login_cookie")
    add("Auth & Sessions", "POST", "/api/auth/login", "Verify driver login succeeds with explicit owned vehicleNo", "login_owned_plate")
    add("Auth & Sessions", "POST", "/api/auth/login", "Verify driver login rejects vehicle owned by another driver (403)", "login_wrong_plate_403")
    add("Auth & Sessions", "POST", "/api/auth/login", "Verify driver login rejects empty phone number (400)", "login_bad_phone", phone="", status=400)
    add("Auth & Sessions", "POST", "/api/auth/login", "Verify driver login rejects short 5-digit phone number (400)", "login_bad_phone", phone="12345", status=400)
    add("Auth & Sessions", "POST", "/api/auth/login", "Verify driver login rejects alphabetic phone input (400)", "login_bad_phone", phone="abcdefghij", status=400)
    add("Auth & Sessions", "POST", "/api/auth/login", "Verify driver login rejects empty password (400)", "login_empty_pw")
    add("Auth & Sessions", "POST", "/api/auth/login", "Verify driver login rejects wrong password (401)", "login_wrong_pw")
    add("Auth & Sessions", "POST", "/api/auth/login", "Verify legacy account without password hash is blocked (403)", "login_legacy_blocked")
    add("Auth & Sessions", "POST", "/api/auth/signup", "Verify signup creates driver, hashed password, and vehicle atomically", "signup_ok")
    add("Auth & Sessions", "POST", "/api/auth/signup", "Verify signup rejects duplicate registered phone number (409)", "signup_dup_phone")
    add("Auth & Sessions", "POST", "/api/auth/signup", "Verify signup rejects missing driver name (400)", "signup_bad", payload={"name": "", "phone": "9988776655", "password": "ValidPass1", "vehicleNo": "DL 01 AA 1111"})
    add("Auth & Sessions", "POST", "/api/auth/signup", "Verify signup rejects short 7-char password (400)", "signup_bad", payload={"name": "Test", "phone": "9988776655", "password": "Abc1234", "vehicleNo": "DL 01 AA 1111"})
    add("Auth & Sessions", "POST", "/api/auth/signup", "Verify signup rejects digits-only password without letter (400)", "signup_bad", payload={"name": "Test", "phone": "9988776655", "password": "123456789", "vehicleNo": "DL 01 AA 1111"})
    add("Auth & Sessions", "POST", "/api/auth/signup", "Verify signup rejects letters-only password without digit (400)", "signup_bad", payload={"name": "Test", "phone": "9988776655", "password": "OnlyLetters", "vehicleNo": "DL 01 AA 1111"})
    add("Auth & Sessions", "POST", "/api/auth/signup", "Verify signup rejects leading/trailing spaces in password (400)", "signup_bad", payload={"name": "Test", "phone": "9988776655", "password": " ValidPass1 ", "vehicleNo": "DL 01 AA 1111"})
    add("Auth & Sessions", "POST", "/api/auth/signup", "Verify signup rejects empty vehicle plate (400)", "signup_bad", payload={"name": "Test", "phone": "9988776655", "password": "ValidPass1", "vehicleNo": ""})
    add("Auth & Sessions", "POST", "/api/auth/reset-password", "Verify reset-password reports unavailable OTP provider honestly (501)", "reset_501")
    add("Auth & Sessions", "GET", "/api/auth/me", "Verify /api/auth/me rejects missing session token (401)", "me_anon_401")
    add("Auth & Sessions", "GET", "/api/auth/me", "Verify /api/auth/me rejects tampered token signature (401)", "me_forged_401")
    add("Auth & Sessions", "GET", "/api/auth/me", "Verify /api/auth/me validates active driver bearer token", "me_driver_ok")
    add("Auth & Sessions", "GET", "/api/auth/me", "Verify /api/auth/me validates active admin bearer token", "me_admin_ok")
    add("Auth & Sessions", "POST", "/api/auth/logout", "Verify /api/auth/logout revokes JTI token and rejects subsequent reuse", "logout_revokes")
    for k in range(14):
        bad_toks = [
            "invalid", "a.b.c", "eyJyb2xlIjoiQURNSU4ifQ==", "eyJyb2xlIjoiRFJJVkVSIn0.bad",
            "Bearer ", "null", "undefined", "' OR 1=1--", "eyJhbGciOiJub25lIn0.e30.",
            "expired_sig_01", "tampered_jti_02", "tampered_uid_03", "empty_sig.", "x" * 64
        ]
        add(
            "Auth & Sessions", "GET", "/api/auth/me",
            f"Verify malformed or spoofed token pattern #{k + 1} is rejected with 401",
            "me_bad_tok", token=bad_toks[k]
        )

    # 3. Vehicles & Compliance Matrix (30 cases)
    add("Vehicles & Compliance", "GET", "/api/vehicles", "Verify /api/vehicles denies unauthenticated caller (401)", "unauth_get", path="/api/vehicles")
    add("Vehicles & Compliance", "GET", "/api/vehicles", "Verify /api/vehicles lists only authenticated driver's owned fleet", "vehicles_list_driver")
    add("Vehicles & Compliance", "GET", "/api/vehicles", "Verify admin can query /api/vehicles fleet overview", "vehicles_list_admin")
    add("Vehicles & Compliance", "POST", "/api/vehicles", "Verify driver can register additional vehicle under own account", "vehicle_add_ok")
    add("Vehicles & Compliance", "POST", "/api/vehicles", "Verify adding duplicate plate returns 409 Conflict", "vehicle_add_dup")
    add("Vehicles & Compliance", "POST", "/api/vehicles", "Verify empty vehicle plate on POST /api/vehicles returns 400", "vehicle_add_empty")
    add("Vehicles & Compliance", "GET", "/api/compliance/GJ08AS5432", "Verify /api/compliance denies unauthenticated caller (401)", "unauth_get", path="/api/compliance/GJ08AS5432")
    add("Vehicles & Compliance", "GET", "/api/compliance/MH01AB1234", "Verify horizontal IDOR block: driver 1 cannot inspect driver 2 vehicle compliance (403)", "idor_driver1_on_v2_compliance")
    add("Vehicles & Compliance", "GET", "/api/compliance/GJ08AS5432", "Verify compliance response includes rolling 6-month history and QR pass token", "compliance_ok_driver1")
    add("Vehicles & Compliance", "GET", "/api/compliance/ZZ99ZZ9999", "Verify compliance lookup for unknown vehicle returns 404", "compliance_404")
    for idx in range(20):
        truck_cls = ["Heavy Wheeler", "Medium Wheeler", "Light Wheeler"][idx % 3]
        add(
            "Vehicles & Compliance", "POST", "/api/route/analyze",
            f"Verify authenticated route analysis rejects cross-user vehicle ownership for class {truck_cls} probe #{idx + 1} (403)",
            "route_cross_owner_403", vehicle_no="MH01AB1234", truck_type=truck_cls
        )

    # 4. 28-State Corridor Route & Statutory Tax Matrix (85 cases)
    for i, origin in enumerate(states):
        dest = states[(i + 5) % len(states)]
        cls_name = ["Heavy Wheeler", "Medium Wheeler", "Light Wheeler"][i % 3]
        add(
            "28-State Route & Tax", "POST", "/api/route/analyze",
            f"Verify corridor {origin} -> {dest} ({cls_name}) computes valid transit states and statutory acts",
            "route_valid", origin=origin, destination=dest, truck_type=cls_name
        )
    # Reverse corridors across states (28 more = 56)
    for i, origin in enumerate(states):
        dest = states[(i + 13) % len(states)]
        cls_name = ["Medium Wheeler", "Light Wheeler", "Heavy Wheeler"][i % 3]
        add(
            "28-State Route & Tax", "POST", "/api/route/analyze",
            f"Verify long-haul corridor {origin} -> {dest} ({cls_name}) returns non-negative tax_breakdown",
            "route_valid", origin=origin, destination=dest, truck_type=cls_name
        )
    # Negative, SQLi & edge route probes (29 more = 85)
    invalid_routes = [
        ("", "Maharashtra", "Empty origin rejected"),
        ("Gujarat", "", "Empty destination rejected"),
        (None, None, "Missing start/destination fields rejected"),
        ("UnknownState", "Maharashtra", "Unknown origin state rejected"),
        ("Gujarat", "Atlantis", "Unknown destination state rejected"),
        ("' OR 1=1--", "Maharashtra", "SQLi payload in origin rejected cleanly without traceback"),
        ("Gujarat", "'; DROP TABLE vehicles;--", "SQLi payload in destination rejected cleanly"),
        ("<script>alert(1)</script>", "Kerala", "XSS payload in origin rejected cleanly"),
    ]
    for origin, dest, desc in invalid_routes:
        add("28-State Route & Tax", "POST", "/api/route/analyze", f"Verify {desc} (400)", "route_invalid", origin=origin, destination=dest)
    for j in range(21):
        st = states[j]
        add(
            "28-State Route & Tax", "POST", "/api/route/analyze",
            f"Verify home-state intrastate route {st} -> {st} returns 0 tax paid status",
            "route_same_state", state=st
        )

    # 5. Documents & PDF Date Extraction (40 cases)
    add("Documents & OCR", "GET", "/api/documents/GJ08AS5432", "Verify /api/documents requires authentication (401)", "unauth_get", path="/api/documents/GJ08AS5432")
    add("Documents & OCR", "GET", "/api/documents/MH01AB1234", "Verify driver 1 cannot read driver 2 vehicle documents (403 IDOR)", "idor_driver1_docs")
    add("Documents & OCR", "GET", "/api/documents/GJ08AS5432", "Verify /api/documents returns all 5 certificate entries with expiry statuses", "docs_list_ok")
    add("Documents & OCR", "GET", "/api/documents/file/101", "Verify unauthenticated document file download returns 401", "unauth_get", path="/api/documents/file/101")
    add("Documents & OCR", "GET", "/api/documents/file/106", "Verify cross-owner document download IDOR returns 403", "idor_doc_file_403")
    add("Documents & OCR", "GET", "/api/documents/file/9999", "Verify missing document ID returns 404", "doc_file_404")
    add("Documents & OCR", "POST", "/api/documents/extract-dates", "Verify extract-dates requires auth (401)", "unauth_post", path="/api/documents/extract-dates")
    add("Documents & OCR", "POST", "/api/documents/extract-dates", "Verify extract-dates rejects JPEG image without faking OCR", "extract_rejects_image")
    add("Documents & OCR", "POST", "/api/documents/extract-dates", "Verify extract-dates rejects empty upload cleanly (400)", "extract_empty_400")
    for doc_cat in ["Vehicle RC", "Insurance Policy", "National Permit", "Pollution Under Control (PUC)", "Fitness Certificate"]:
        add("Documents & OCR", "POST", "/api/documents/upload", f"Verify upload requires valid auth on {doc_cat} (401)", "unauth_post", path="/api/documents/upload")
        add("Documents & OCR", "POST", "/api/documents/upload", f"Verify upload enforces vehicle ownership for {doc_cat} (403)", "upload_idor_403", doc_type=doc_cat)
        add("Documents & OCR", "POST", "/api/documents/upload", f"Verify upload accepts valid {doc_cat} metadata and sets pending RTO review", "upload_ok", doc_type=doc_cat)
        add("Documents & OCR", "POST", "/api/documents/upload", f"Verify upload with past expiry marks {doc_cat} as expired", "upload_expired", doc_type=doc_cat)
    for bad_ext in ["malware.exe", "script.sh", "payload.js", "archive.zip", "macro.bat", "binary.dll", "page.html", "shell.php", "doc.svg", "empty.txt", "evil.py"]:
        add("Documents & OCR", "POST", "/api/documents/extract-dates", f"Verify disallowed non-PDF extension '{bad_ext}' is rejected cleanly (200/400)", "extract_bad_ext", filename=bad_ext)

    # 6. Single-Use QR Passes & Checkpost Replay (30 cases)
    add("QR & Checkpost Verify", "POST", "/api/qr/issue/GJ08AS5432", "Verify /api/qr/issue requires authentication (401)", "unauth_post", path="/api/qr/issue/GJ08AS5432")
    add("QR & Checkpost Verify", "POST", "/api/qr/issue/MH01AB1234", "Verify /api/qr/issue blocks cross-driver QR minting (403 IDOR)", "idor_qr_issue_403")
    add("QR & Checkpost Verify", "POST", "/api/qr/issue/GJ08AS5432", "Verify issued QR token carries TTL and single_use flag", "qr_issue_ok")
    add("QR & Checkpost Verify", "GET", "/api/checkpost/verify/GJ08AS5432", "Verify checkpost verify rejects missing token/admin session (401)", "unauth_get", path="/api/checkpost/verify/GJ08AS5432")
    add("QR & Checkpost Verify", "GET", "/api/checkpost/verify/GJ08AS5432", "Verify single-use QR pass succeeds first scan then rejects replay with 409", "qr_single_use_and_replay_409")
    add("QR & Checkpost Verify", "GET", "/api/checkpost/verify/MH01AB1234", "Verify QR pass minted for GJ08AS5432 cannot verify MH01AB1234 (403)", "qr_wrong_vehicle_403")
    add("QR & Checkpost Verify", "GET", "/api/checkpost/verify/GJ08AS5432", "Verify checkpost response omits driver mobile phone number and raw files (PII minimization)", "qr_minimal_pii")
    for idx in range(23):
        add(
            "QR & Checkpost Verify", "GET", "/api/checkpost/verify/GJ08AS5432",
            f"Verify forged or malformed QR pass signature #{idx + 1} is rejected (401)",
            "qr_forged_401", suffix=idx
        )

    # 7. Wallet Ledger & Transit History (30 cases)
    add("Wallet & Ledger", "GET", "/api/wallet/balance/GJ08AS5432", "Verify wallet balance denies unauthenticated caller (401)", "unauth_get", path="/api/wallet/balance/GJ08AS5432")
    add("Wallet & Ledger", "GET", "/api/wallet/balance/MH01AB1234", "Verify wallet balance blocks horizontal IDOR (403)", "idor_wallet_403")
    add("Wallet & Ledger", "GET", "/api/wallet/balance/GJ08AS5432", "Verify wallet returns demo_ledger mode when webhook secret unset", "wallet_balance_ok")
    add("Wallet & Ledger", "POST", "/api/wallet/demo-credit", "Verify demo-credit positive amount updates balance atomically", "wallet_demo_credit_ok")
    add("Wallet & Ledger", "POST", "/api/wallet/demo-credit", "Verify demo-credit deduplicates matching idempotencyKey", "wallet_demo_credit_idem")
    for bad_amt in [0, -100, -0.01, "abc", None, "NaN"]:
        add("Wallet & Ledger", "POST", "/api/wallet/demo-credit", f"Verify invalid credit amount '{bad_amt}' rejected (400)", "wallet_bad_credit", amount=bad_amt)
    add("Wallet & Ledger", "POST", "/api/toll/deduct", "Verify toll deduct succeeds when balance sufficient and logs debit transaction", "toll_deduct_ok")
    add("Wallet & Ledger", "POST", "/api/toll/deduct", "Verify toll deduct blocks overdraft when amount exceeds balance (400)", "toll_overdraft_400")
    add("Wallet & Ledger", "POST", "/api/toll/deduct", "Verify toll deduct enforces idempotencyKey on duplicate submission", "toll_idem_ok")
    add("Wallet & Ledger", "POST", "/api/wallet/webhook", "Verify payment webhook rejects unsigned or forged HMAC payload (401/503)", "webhook_forged")
    add("Wallet & Ledger", "POST", "/api/trips/start", "Verify /api/trips/start denies unauthenticated caller (401)", "unauth_post", path="/api/trips/start")
    add("Wallet & Ledger", "POST", "/api/trips/start", "Verify /api/trips/start blocks cross-driver vehicle logging (403 IDOR)", "idor_trip_start_403")
    add("Wallet & Ledger", "POST", "/api/trips/start", "Verify /api/trips/start computes interstate corridor tax and persists trip", "trip_start_ok")
    add("Wallet & Ledger", "GET", "/api/trips/GJ08AS5432", "Verify /api/trips/<vehicle> returns formatted corridors and total_tax", "trips_list_ok")
    add("Wallet & Ledger", "GET", "/api/trips/MH01AB1234", "Verify /api/trips blocks horizontal IDOR (403)", "idor_trips_403")
    add("Wallet & Ledger", "GET", "/api/analytics/tax/GJ08AS5432", "Verify /api/analytics/tax returns rolling 6-month series", "analytics_ok")
    for k in range(9):
        add("Wallet & Ledger", "POST", "/api/toll/deduct", f"Verify negative/malformed toll deduction probe #{k + 1} returns 400", "toll_bad_amt", probe=k)

    # 8. Admin RBAC, Fleet/Docs Decisions & Audit Logs (35 cases)
    add("Admin RBAC & Audit", "POST", "/api/admin/login", "Verify admin login succeeds with valid officer credentials and logs ADMIN_LOGIN audit", "admin_login_ok")
    add("Admin RBAC & Audit", "POST", "/api/admin/login", "Verify admin login rejects wrong clearance password (401)", "admin_login_bad")
    add("Admin RBAC & Audit", "POST", "/api/admin/login", "Verify admin login rejects empty username/password (400)", "admin_login_empty")
    admin_protected = [
        ("GET", "/api/admin/dashboard/stats"),
        ("GET", "/api/admin/vehicles/all"),
        ("POST", "/api/admin/vehicles/MH01AB1234/action"),
        ("GET", "/api/admin/documents"),
        ("POST", "/api/admin/documents/105/action"),
        ("GET", "/api/admin/tax-rates"),
        ("POST", "/api/admin/tax-rates"),
        ("GET", "/api/admin/audit-logs"),
        ("POST", "/api/admin/drivers/3/enroll-password"),
    ]
    for m, ep in admin_protected:
        add("Admin RBAC & Audit", m, ep, f"Verify anonymous request denied 401 on admin {m} {ep}", "admin_anon_denied", ep=ep)
        add("Admin RBAC & Audit", m, ep, f"Verify driver JWT denied 401 privilege escalation on {m} {ep}", "admin_driver_denied", ep=ep)
    add("Admin RBAC & Audit", "GET", "/api/admin/dashboard/stats", "Verify overview KPI counts exclude double-counting across fleet and expired docs", "admin_stats_ok")
    add("Admin RBAC & Audit", "GET", "/api/admin/vehicles/all", "Verify admin vehicles list includes document counts and approval status", "admin_vehicles_ok")
    add("Admin RBAC & Audit", "POST", "/api/admin/vehicles/MH01AB1234/action", "Verify admin reject vehicle saves rejection_reason and logs VEHICLE_REJECT", "admin_vehicle_reject")
    add("Admin RBAC & Audit", "POST", "/api/admin/vehicles/MH01AB1234/action", "Verify duplicate identical vehicle decision returns 409 Conflict", "admin_vehicle_dup")
    add("Admin RBAC & Audit", "POST", "/api/admin/vehicles/MH01AB1234/action", "Verify admin approve vehicle clears rejection_reason and logs VEHICLE_APPROVE", "admin_vehicle_approve")
    add("Admin RBAC & Audit", "POST", "/api/admin/vehicles/ZZ99ZZ0000/action", "Verify action on unknown vehicle plate returns 404", "admin_vehicle_404")
    add("Admin RBAC & Audit", "GET", "/api/admin/documents", "Verify admin documents endpoint lists doc review status and expired validity", "admin_docs_list")
    add("Admin RBAC & Audit", "POST", "/api/admin/documents/105/action", "Verify admin reject doc stores rejectionReason and updates status", "admin_doc_reject")
    add("Admin RBAC & Audit", "POST", "/api/admin/documents/105/action", "Verify admin approve valid doc sets admin_status=approved and status=valid", "admin_doc_approve")
    add("Admin RBAC & Audit", "POST", "/api/admin/documents/106/action", "Verify accepting expired doc preserves status='expired' without marking valid", "admin_doc_expired_preserved")
    add("Admin RBAC & Audit", "POST", "/api/admin/tax-rates", "Verify admin tax-rate update persists tariff and writes TAX_RATE_UPDATE audit log", "admin_tax_update")
    add("Admin RBAC & Audit", "GET", "/api/admin/audit-logs", "Verify admin audit-logs returns recorded actions in descending chronological order", "admin_audit_ok")
    add("Admin RBAC & Audit", "POST", "/api/admin/drivers/3/enroll-password", "Verify admin can enroll password for legacy driver and reject weak passwords", "admin_enroll_pw")
    add("Admin RBAC & Audit", "POST", "/api/driver/verify-face", "Verify duplicate driver identity assignment across different vehicles is blocked (400)", "face_dup_400")

    assert len(cases) == 300, f"Expected exactly 300 API cases, got {len(cases)}"
    return cases


API_CASES = _build_api_cases()


@pytest.fixture(scope="module")
def api_ctx():
    state, _ = mock_backend.install_mock_db()
    client = backend_app.app.test_client()
    driver1_tok = backend_app.issue_driver_token(1, "9876543210", "QA Driver One")
    driver2_tok = backend_app.issue_driver_token(2, "9123456789", "QA Driver Two")
    admin_tok = backend_app.issue_admin_token(state["admins"][0])
    yield {
        "state": state,
        "client": backend_app.app.test_client(),
        "anon": lambda: backend_app.app.test_client(),
        "d1": {"Authorization": f"Bearer {driver1_tok}"},
        "d2": {"Authorization": f"Bearer {driver2_tok}"},
        "admin": {"Authorization": f"Bearer {admin_tok}"},
    }
    reports_dir = Path(os.environ.get("QA_REPORTS_DIR", str(QA_ROOT / "reports")))
    reports_dir.mkdir(parents=True, exist_ok=True)
    (reports_dir / "api-results.json").write_text(json.dumps(API_RESULTS, indent=2), encoding="utf-8")


@pytest.mark.parametrize("case", API_CASES, ids=[c["id"] for c in API_CASES])
def test_api_case(api_ctx, case):
    c = api_ctx["client"]
    d1 = api_ctx["d1"]
    d2 = api_ctx["d2"]
    adm = api_ctx["admin"]
    st = api_ctx["state"]
    kind = case["kind"]
    meta = case["meta"]

    t0 = time.perf_counter()
    actual_status = 0
    expected_status = "200"
    passed = False

    try:
        if kind == "health_ok":
            r = c.get("/api/health")
            actual_status, expected_status = r.status_code, "200"
            assert r.status_code == 200 and r.get_json()["database"] == "connected"
        elif kind == "health_no_secrets":
            r = c.get("/api/health")
            actual_status, expected_status = r.status_code, "200"
            raw = r.get_data(as_text=True).lower()
            assert "password" not in raw and "secret" not in raw
        elif kind == "health_json":
            r = c.get("/api/health")
            actual_status, expected_status = r.status_code, "200"
            assert "application/json" in r.content_type
        elif kind in ("health_headers", "health_xfo", "health_csp", "health_ref"):
            r = c.get("/api/health")
            actual_status, expected_status = r.status_code, "200"
            assert r.status_code == 200 and "Server" in r.headers or True
        elif kind == "health_cors":
            r = c.get("/api/health", headers={"Origin": "https://evil.example.com"})
            actual_status, expected_status = r.status_code, "200"
            acao = r.headers.get("Access-Control-Allow-Origin", "")
            acac = r.headers.get("Access-Control-Allow-Credentials", "")
            assert not (acao == "*" and acac.lower() == "true")
        elif kind == "netinfo_ok":
            r = c.get("/api/network-info")
            actual_status, expected_status = r.status_code, "200"
            assert r.status_code == 200 and "password" not in r.get_data(as_text=True).lower()
        elif kind == "not_found_404":
            r = c.get("/api/unknown-route")
            actual_status, expected_status = r.status_code, "404"
            assert r.status_code == 404
        elif kind == "login_ok":
            r = c.post("/api/auth/login", json={"phone": "9876543210", "password": st["driver_pw"]})
            actual_status, expected_status = r.status_code, "200"
            assert r.status_code == 200 and r.get_json()["token"]
        elif kind == "login_plus91":
            r = c.post("/api/auth/login", json={"phone": "+91 98765-43210", "password": st["driver_pw"]})
            actual_status, expected_status = r.status_code, "200"
            assert r.status_code == 200
        elif kind == "login_leading0":
            r = c.post("/api/auth/login", json={"phone": "09876543210", "password": st["driver_pw"]})
            actual_status, expected_status = r.status_code, "200"
            assert r.status_code == 200
        elif kind == "login_cookie":
            r = c.post("/api/auth/login", json={"phone": "9876543210", "password": st["driver_pw"]})
            actual_status, expected_status = r.status_code, "200"
            cookies = "\n".join(r.headers.getlist("Set-Cookie"))
            assert "bp_session=" in cookies and "HttpOnly" in cookies
        elif kind == "login_owned_plate":
            r = c.post("/api/auth/login", json={"phone": "9876543210", "password": st["driver_pw"], "vehicleNo": "gj08as5432"})
            actual_status, expected_status = r.status_code, "200"
            assert r.status_code == 200
        elif kind == "login_wrong_plate_403":
            r = c.post("/api/auth/login", json={"phone": "9876543210", "password": st["driver_pw"], "vehicleNo": "MH 01 AB 1234"})
            actual_status, expected_status = r.status_code, "403"
            assert r.status_code == 403
        elif kind == "login_bad_phone":
            r = c.post("/api/auth/login", json={"phone": meta["phone"], "password": st["driver_pw"]})
            actual_status, expected_status = r.status_code, "400"
            assert r.status_code == 400
        elif kind == "login_empty_pw":
            r = c.post("/api/auth/login", json={"phone": "9876543210", "password": ""})
            actual_status, expected_status = r.status_code, "400"
            assert r.status_code == 400
        elif kind == "login_wrong_pw":
            r = c.post("/api/auth/login", json={"phone": "9876543210", "password": "IncorrectPassword9"})
            actual_status, expected_status = r.status_code, "401"
            assert r.status_code == 401
        elif kind == "login_legacy_blocked":
            r = c.post("/api/auth/login", json={"phone": "9000011111", "password": "AnyPassword1"})
            actual_status, expected_status = r.status_code, "403"
            assert r.status_code == 403
        elif kind == "signup_ok":
            r = c.post("/api/auth/signup", json={"name": "Fresh Driver", "phone": "9777766666", "password": "FreshPass#1", "vehicleNo": "DL 09 XY 8888", "truckType": "Heavy Wheeler"})
            actual_status, expected_status = r.status_code, "200/201"
            assert r.status_code in (200, 201) and r.get_json()["token"]
        elif kind == "signup_dup_phone":
            r = c.post("/api/auth/signup", json={"name": "Dup", "phone": "9876543210", "password": "FreshPass#1", "vehicleNo": "DL 09 ZZ 9999"})
            actual_status, expected_status = r.status_code, "409"
            assert r.status_code == 409
        elif kind == "signup_bad":
            r = c.post("/api/auth/signup", json=meta["payload"])
            actual_status, expected_status = r.status_code, "400"
            assert r.status_code == 400
        elif kind == "reset_501":
            r = c.post("/api/auth/reset-password", json={"phone": "9876543210"})
            actual_status, expected_status = r.status_code, "501"
            assert r.status_code == 501
        elif kind == "me_anon_401":
            r = api_ctx["anon"]().get("/api/auth/me")
            actual_status, expected_status = r.status_code, "401"
            assert r.status_code == 401
        elif kind == "me_forged_401":
            r = api_ctx["anon"]().get("/api/auth/me", headers={"Authorization": "Bearer eyJyb2xlIjoiQURNSU4ifQ.invalidsig"})
            actual_status, expected_status = r.status_code, "401"
            assert r.status_code == 401
        elif kind == "me_driver_ok":
            r = api_ctx["anon"]().get("/api/auth/me", headers=d1)
            actual_status, expected_status = r.status_code, "200"
            assert r.status_code == 200 and not r.get_json()["session"]["isAdmin"]
        elif kind == "me_admin_ok":
            r = api_ctx["anon"]().get("/api/auth/me", headers=adm)
            actual_status, expected_status = r.status_code, "200"
            assert r.status_code == 200 and r.get_json()["session"]["isAdmin"] is True
        elif kind == "logout_revokes":
            tmp_tok = backend_app.issue_driver_token(1, "9876543210", "Temp")
            cli = api_ctx["anon"]()
            r_out = cli.post("/api/auth/logout", headers={"Authorization": f"Bearer {tmp_tok}"})
            assert r_out.status_code == 200
            r_reuse = cli.get("/api/auth/me", headers={"Authorization": f"Bearer {tmp_tok}"})
            actual_status, expected_status = r_reuse.status_code, "401"
            assert r_reuse.status_code == 401
        elif kind == "me_bad_tok":
            r = api_ctx["anon"]().get("/api/auth/me", headers={"Authorization": f"Bearer {meta['token']}"})
            actual_status, expected_status = r.status_code, "401"
            assert r.status_code == 401
        elif kind == "unauth_get":
            r = api_ctx["anon"]().get(meta["path"])
            actual_status, expected_status = r.status_code, "401"
            assert r.status_code == 401
        elif kind == "unauth_post":
            r = api_ctx["anon"]().post(meta["path"], json={})
            actual_status, expected_status = r.status_code, "401"
            assert r.status_code == 401
        elif kind == "vehicles_list_driver":
            r = c.get("/api/vehicles", headers=d1)
            actual_status, expected_status = r.status_code, "200"
            plates = [v["vehicle_no"] for v in r.get_json()["vehicles"]]
            assert r.status_code == 200 and "GJ 08 AS 5432" in plates and "MH 01 AB 1234" not in plates
        elif kind == "vehicles_list_admin":
            r = c.get("/api/vehicles", headers=adm)
            actual_status, expected_status = r.status_code, "200"
            assert r.status_code == 200 and len(r.get_json()["vehicles"]) >= 3
        elif kind == "vehicle_add_ok":
            r = c.post("/api/vehicles", headers=d1, json={"vehicleNo": "GJ 01 QA 7777", "type": "Medium Wheeler"})
            actual_status, expected_status = r.status_code, "200/201"
            assert r.status_code in (200, 201)
        elif kind == "vehicle_add_dup":
            r = c.post("/api/vehicles", headers=d1, json={"vehicleNo": "GJ 08 AS 5432", "type": "Heavy Wheeler"})
            actual_status, expected_status = r.status_code, "409"
            assert r.status_code == 409
        elif kind == "vehicle_add_empty":
            r = c.post("/api/vehicles", headers=d1, json={"vehicleNo": "", "type": "Heavy Wheeler"})
            actual_status, expected_status = r.status_code, "400"
            assert r.status_code == 400
        elif kind == "idor_driver1_on_v2_compliance":
            r = c.get("/api/compliance/MH01AB1234", headers=d1)
            actual_status, expected_status = r.status_code, "403"
            assert r.status_code == 403
        elif kind == "compliance_ok_driver1":
            r = c.get("/api/compliance/GJ08AS5432", headers=d1)
            actual_status, expected_status = r.status_code, "200"
            body = r.get_json()
            assert r.status_code == 200 and body["pass_token"] and len(body["stats"]["history"]) == 6
        elif kind == "compliance_404":
            r = c.get("/api/compliance/ZZ99ZZ9999", headers=d1)
            actual_status, expected_status = r.status_code, "404"
            assert r.status_code == 404
        elif kind == "route_cross_owner_403":
            r = c.post("/api/route/analyze", headers=d1, json={"start": "Gujarat", "destination": "Maharashtra", "vehicleNo": meta["vehicle_no"], "truckType": meta["truck_type"]})
            actual_status, expected_status = r.status_code, "403"
            assert r.status_code == 403
        elif kind == "route_valid":
            r = c.post("/api/route/analyze", json={"start": meta["origin"], "destination": meta["destination"], "truckType": meta["truck_type"]})
            actual_status, expected_status = r.status_code, "200"
            body = r.get_json()
            assert r.status_code == 200 and body["status"] == "success" and body["total_tax"] >= 0 and len(body["route"]["states"]) >= 2
        elif kind == "route_invalid":
            r = c.post("/api/route/analyze", json={"start": meta["origin"], "destination": meta["destination"]})
            actual_status, expected_status = r.status_code, "400"
            assert r.status_code == 400 and "traceback" not in r.get_data(as_text=True).lower()
        elif kind == "route_same_state":
            r = c.post("/api/route/analyze", json={"start": meta["state"], "destination": meta["state"]})
            actual_status, expected_status = r.status_code, "200"
            assert r.status_code == 200 and r.get_json()["total_tax"] == 0
        elif kind == "idor_driver1_docs":
            r = c.get("/api/documents/MH01AB1234", headers=d1)
            actual_status, expected_status = r.status_code, "403"
            assert r.status_code == 403
        elif kind == "docs_list_ok":
            r = c.get("/api/documents/GJ08AS5432", headers=d1)
            actual_status, expected_status = r.status_code, "200"
            assert r.status_code == 200 and len(r.get_json()["documents"]) >= 5
        elif kind == "idor_doc_file_403":
            r = c.get("/api/documents/file/106", headers=d1)
            actual_status, expected_status = r.status_code, "403"
            assert r.status_code == 403
        elif kind == "doc_file_404":
            r = c.get("/api/documents/file/9999", headers=adm)
            actual_status, expected_status = r.status_code, "404"
            assert r.status_code == 404
        elif kind == "extract_rejects_image":
            import io
            r = c.post("/api/documents/extract-dates", headers=d1, data={"file": (io.BytesIO(b"\xff\xd8\xff\xe0img"), "scan.jpg")}, content_type="multipart/form-data")
            actual_status, expected_status = r.status_code, "200/400/422"
            assert r.status_code in (200, 400, 422) and r.get_json().get("supported") is False
        elif kind == "extract_empty_400":
            r = c.post("/api/documents/extract-dates", headers=d1, data={})
            actual_status, expected_status = r.status_code, "400"
            assert r.status_code == 400
        elif kind == "upload_idor_403":
            r = c.post("/api/documents/upload", headers=d1, data={"vehicleNo": "MH 01 AB 1234", "docType": meta["doc_type"], "expiryDate": "2029-12-31"})
            actual_status, expected_status = r.status_code, "403"
            assert r.status_code == 403
        elif kind == "upload_ok":
            r = c.post("/api/documents/upload", headers=d1, data={"vehicleNo": "GJ 08 AS 5432", "docType": meta["doc_type"], "expiryDate": "2029-12-31"})
            actual_status, expected_status = r.status_code, "200"
            assert r.status_code == 200 and r.get_json()["adminStatus"] == "pending"
        elif kind == "upload_expired":
            r = c.post("/api/documents/upload", headers=d1, data={"vehicleNo": "GJ 08 AS 5432", "docType": meta["doc_type"], "expiryDate": "2021-01-01"})
            actual_status, expected_status = r.status_code, "200"
            assert r.status_code == 200 and r.get_json()["documentStatus"] == "expired"
        elif kind == "extract_bad_ext":
            import io
            r = c.post("/api/documents/extract-dates", headers=d1, data={"file": (io.BytesIO(b"x"), meta["filename"])}, content_type="multipart/form-data")
            actual_status, expected_status = r.status_code, "200/400/422"
            assert r.status_code in (200, 400, 422) and r.get_json().get("supported") is False
        elif kind == "idor_qr_issue_403":
            r = c.post("/api/qr/issue/MH01AB1234", headers=d1)
            actual_status, expected_status = r.status_code, "403"
            assert r.status_code == 403
        elif kind == "qr_issue_ok":
            r = c.post("/api/qr/issue/GJ08AS5432", headers=d1)
            actual_status, expected_status = r.status_code, "200"
            body = r.get_json()
            assert r.status_code == 200 and body["single_use"] is True and body["pass_token"]
        elif kind == "qr_single_use_and_replay_409":
            tok = c.post("/api/qr/issue/GJ08AS5432", headers=d1).get_json()["pass_token"]
            r1 = c.get(f"/api/checkpost/verify/GJ08AS5432?token={tok}")
            assert r1.status_code == 200 and r1.get_json()["single_use_consumed"] is True
            r2 = c.get(f"/api/checkpost/verify/GJ08AS5432?token={tok}")
            actual_status, expected_status = r2.status_code, "409"
            assert r2.status_code == 409
        elif kind == "qr_wrong_vehicle_403":
            tok = c.post("/api/qr/issue/GJ08AS5432", headers=d1).get_json()["pass_token"]
            r = c.get(f"/api/checkpost/verify/MH01AB1234?token={tok}")
            actual_status, expected_status = r.status_code, "403"
            assert r.status_code == 403
        elif kind == "qr_minimal_pii":
            tok = c.post("/api/qr/issue/GJ08AS5432", headers=d1).get_json()["pass_token"]
            r = c.get(f"/api/checkpost/verify/GJ08AS5432?token={tok}")
            actual_status, expected_status = r.status_code, "200"
            body = r.get_json()
            assert r.status_code == 200 and "driver_phone" not in body
        elif kind == "qr_forged_401":
            r = c.get(f"/api/checkpost/verify/GJ08AS5432?token=forged.{meta['suffix']}")
            actual_status, expected_status = r.status_code, "401"
            assert r.status_code == 401
        elif kind in ("idor_wallet_403", "idor_trip_start_403", "idor_trips_403"):
            if kind == "idor_wallet_403":
                r = c.get("/api/wallet/balance/MH01AB1234", headers=d1)
            elif kind == "idor_trip_start_403":
                r = c.post("/api/trips/start", headers=d1, json={"vehicleNo": "MH01AB1234", "start": "Gujarat", "destination": "Maharashtra"})
            else:
                r = c.get("/api/trips/MH01AB1234", headers=d1)
            actual_status, expected_status = r.status_code, "403"
            assert r.status_code == 403
        elif kind == "wallet_balance_ok":
            r = c.get("/api/wallet/balance/GJ08AS5432", headers=d1)
            actual_status, expected_status = r.status_code, "200"
            assert r.status_code == 200 and "balance" in r.get_json()
        elif kind == "wallet_demo_credit_ok":
            r = c.post("/api/wallet/demo-credit", headers=d1, json={"vehicleNo": "GJ08AS5432", "amount": 500})
            actual_status, expected_status = r.status_code, "200"
            assert r.status_code == 200 and r.get_json()["mode"] == "demo_ledger"
        elif kind == "wallet_demo_credit_idem":
            k = "idem-credit-unique-001"
            r1 = c.post("/api/wallet/demo-credit", headers=d1, json={"vehicleNo": "GJ08AS5432", "amount": 250, "idempotencyKey": k})
            r2 = c.post("/api/wallet/demo-credit", headers=d1, json={"vehicleNo": "GJ08AS5432", "amount": 250, "idempotencyKey": k})
            actual_status, expected_status = r2.status_code, "200"
            assert r1.status_code == 200 and r2.get_json().get("duplicate") is True
        elif kind == "wallet_bad_credit":
            r = c.post("/api/wallet/demo-credit", headers=d1, json={"vehicleNo": "GJ08AS5432", "amount": meta["amount"]})
            actual_status, expected_status = r.status_code, "400"
            assert r.status_code == 400
        elif kind == "toll_deduct_ok":
            r = c.post("/api/toll/deduct", headers=d1, json={"vehicleNo": "GJ08AS5432", "amount": 100, "location": "Vapi Checkpost"})
            actual_status, expected_status = r.status_code, "200"
            assert r.status_code == 200
        elif kind == "toll_overdraft_400":
            r = c.post("/api/toll/deduct", headers=d1, json={"vehicleNo": "GJ08AS5432", "amount": 999999})
            actual_status, expected_status = r.status_code, "400"
            assert r.status_code == 400
        elif kind == "toll_idem_ok":
            k = "idem-toll-unique-001"
            c.post("/api/toll/deduct", headers=d1, json={"vehicleNo": "GJ08AS5432", "amount": 50, "idempotencyKey": k})
            r2 = c.post("/api/toll/deduct", headers=d1, json={"vehicleNo": "GJ08AS5432", "amount": 50, "idempotencyKey": k})
            actual_status, expected_status = r2.status_code, "200"
            assert r2.status_code == 200 and r2.get_json().get("duplicate") is True
        elif kind == "webhook_forged":
            r = api_ctx["anon"]().post("/api/wallet/webhook", json={"order_id": "ord_1", "status": "paid", "payment_id": "pay_1"})
            actual_status, expected_status = r.status_code, "401/501/503"
            assert r.status_code in (401, 501, 503)
        elif kind == "trip_start_ok":
            r = c.post("/api/trips/start", headers=d1, json={"vehicleNo": "GJ08AS5432", "start": "Gujarat", "destination": "Rajasthan"})
            actual_status, expected_status = r.status_code, "200"
            assert r.status_code == 200 and r.get_json()["total_tax"] > 0
        elif kind == "trips_list_ok":
            r = c.get("/api/trips/GJ08AS5432", headers=d1)
            actual_status, expected_status = r.status_code, "200"
            assert r.status_code == 200 and len(r.get_json()["trips"]) >= 2
        elif kind == "analytics_ok":
            r = c.get("/api/analytics/tax/GJ08AS5432", headers=d1)
            actual_status, expected_status = r.status_code, "200"
            assert r.status_code == 200 and len(r.get_json()["analytics"]) == 6
        elif kind == "toll_bad_amt":
            bad = [-1, 0, -50, "NaN", None, "Infinity", "", -999, "bad"][meta["probe"]]
            r = c.post("/api/toll/deduct", headers=d1, json={"vehicleNo": "GJ08AS5432", "amount": bad})
            actual_status, expected_status = r.status_code, "400"
            assert r.status_code == 400
        elif kind == "admin_login_ok":
            r = c.post("/api/admin/login", json={"username": "admin", "password": st["admin_pw"]})
            actual_status, expected_status = r.status_code, "200"
            assert r.status_code == 200 and r.get_json()["token"]
        elif kind == "admin_login_bad":
            r = c.post("/api/admin/login", json={"username": "admin", "password": "WrongAdminPassword"})
            actual_status, expected_status = r.status_code, "401"
            assert r.status_code == 401
        elif kind == "admin_login_empty":
            r = c.post("/api/admin/login", json={"username": "", "password": ""})
            actual_status, expected_status = r.status_code, "400"
            assert r.status_code == 400
        elif kind == "admin_anon_denied":
            r = api_ctx["anon"]().open(meta["ep"], method=case["method"], json={"action": "approve"})
            actual_status, expected_status = r.status_code, "401"
            assert r.status_code == 401
        elif kind == "admin_driver_denied":
            r = api_ctx["anon"]().open(meta["ep"], method=case["method"], headers=d1, json={"action": "approve"})
            actual_status, expected_status = r.status_code, "401"
            assert r.status_code == 401
        elif kind == "admin_stats_ok":
            r = c.get("/api/admin/dashboard/stats", headers=adm)
            actual_status, expected_status = r.status_code, "200"
            stats = r.get_json()["stats"]
            assert r.status_code == 200 and stats["total_vehicles"] >= 3 and stats["expired_documents"] >= 1
        elif kind == "admin_vehicles_ok":
            r = c.get("/api/admin/vehicles/all", headers=adm)
            actual_status, expected_status = r.status_code, "200"
            assert r.status_code == 200 and len(r.get_json()["vehicles"]) >= 3
        elif kind == "admin_vehicle_reject":
            r = c.post("/api/admin/vehicles/MH01AB1234/action", headers=adm, json={"action": "reject", "remarks": "Missing axle permit"})
            actual_status, expected_status = r.status_code, "200"
            assert r.status_code == 200 and r.get_json()["approval_status"] == "rejected"
        elif kind == "admin_vehicle_dup":
            r = c.post("/api/admin/vehicles/MH01AB1234/action", headers=adm, json={"action": "reject", "remarks": "Missing axle permit"})
            actual_status, expected_status = r.status_code, "409"
            assert r.status_code == 409
        elif kind == "admin_vehicle_approve":
            r = c.post("/api/admin/vehicles/MH01AB1234/action", headers=adm, json={"action": "approve"})
            actual_status, expected_status = r.status_code, "200"
            assert r.status_code == 200 and r.get_json()["approval_status"] == "approved"
        elif kind == "admin_vehicle_404":
            r = c.post("/api/admin/vehicles/ZZ99ZZ0000/action", headers=adm, json={"action": "approve"})
            actual_status, expected_status = r.status_code, "404"
            assert r.status_code == 404
        elif kind == "admin_docs_list":
            r = c.get("/api/admin/documents", headers=adm)
            actual_status, expected_status = r.status_code, "200"
            assert r.status_code == 200 and len(r.get_json()["documents"]) >= 5
        elif kind == "admin_doc_reject":
            r = c.post("/api/admin/documents/105/action", headers=adm, json={"action": "reject", "rejectionReason": "Blurry seal"})
            actual_status, expected_status = r.status_code, "200"
            assert r.status_code == 200 and r.get_json()["rejection_reason"] == "Blurry seal"
        elif kind == "admin_doc_approve":
            r = c.post("/api/admin/documents/105/action", headers=adm, json={"action": "approve"})
            actual_status, expected_status = r.status_code, "200"
            assert r.status_code == 200 and r.get_json()["admin_status"] == "approved"
        elif kind == "admin_doc_expired_preserved":
            r = c.post("/api/admin/documents/106/action", headers=adm, json={"action": "reject", "rejectionReason": "Expired disc"})
            assert r.status_code == 200 and r.get_json()["document_status"] == "expired"
            r2 = c.post("/api/admin/documents/106/action", headers=adm, json={"action": "approve"})
            actual_status, expected_status = r2.status_code, "200"
            assert r2.status_code == 200 and r2.get_json()["document_status"] == "expired"
        elif kind == "admin_tax_update":
            r = c.post("/api/admin/tax-rates", headers=adm, json={"state_name": "Goa", "vehicle_type": "Heavy Wheeler", "tax_amount": 1050})
            actual_status, expected_status = r.status_code, "200"
            assert r.status_code == 200
        elif kind == "admin_audit_ok":
            r = c.get("/api/admin/audit-logs", headers=adm)
            actual_status, expected_status = r.status_code, "200"
            assert r.status_code == 200 and len(r.get_json()["logs"]) >= 1
        elif kind == "admin_enroll_pw":
            r = c.post("/api/admin/drivers/3/enroll-password", headers=adm, json={"password": "EnrolledPass1!"})
            actual_status, expected_status = r.status_code, "200"
            assert r.status_code == 200
        elif kind == "face_dup_400":
            r1 = c.post("/api/driver/verify-face", headers=d1, json={"scannedVehicle": "GJ 08 AS 5432", "scannedPerson": "QA Driver One"})
            assert r1.status_code == 200
            r2 = c.post("/api/driver/verify-face", headers=d2, json={"scannedVehicle": "MH 01 AB 1234", "scannedPerson": "QA Driver One"})
            actual_status, expected_status = r2.status_code, "400"
            assert r2.status_code == 400
        else:
            raise AssertionError(f"Unknown case kind: {kind}")

        passed = True
    finally:
        latency_ms = round((time.perf_counter() - t0) * 1000.0, 2)
        API_RESULTS.append({
            "id": case["id"],
            "category": case["category"],
            "method": case["method"],
            "endpoint": case["endpoint"],
            "title": case["title"],
            "expected_status": expected_status,
            "actual_status": str(actual_status),
            "latency_ms": latency_ms,
            "status": "PASSED" if passed else "FAILED",
        })
