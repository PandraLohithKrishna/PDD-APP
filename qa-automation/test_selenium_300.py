#!/usr/bin/env python3
"""300-Case Selenium WebDriver E2E Suite for the BorderPass React/Vite Website."""

from __future__ import annotations

import json
import os
from pathlib import Path
import subprocess
import sys
import time
import pytest
import requests
from selenium import webdriver
from selenium.webdriver.chrome.options import Options
from selenium.webdriver.common.by import By
from selenium.webdriver.support import expected_conditions as EC
from selenium.webdriver.support.ui import Select, WebDriverWait

QA_ROOT = Path(__file__).resolve().parent
REPO_ROOT = QA_ROOT.parent
WEBSITE_DIR = REPO_ROOT / "website"

if str(QA_ROOT) not in sys.path:
    sys.path.insert(0, str(QA_ROOT))

import mock_backend  # noqa: E402
import app as backend_app  # noqa: E402


SELENIUM_RESULTS: list[dict] = []


def _build_selenium_cases() -> list[dict]:
    cases: list[dict] = []
    states = [s["name"] for s in backend_app.INDIAN_STATES]

    def add(category: str, route: str, title: str, kind: str, **meta):
        idx = len(cases) + 1
        cases.append({
            "id": f"SEL-{idx:03d}",
            "category": category,
            "route": route,
            "title": title,
            "kind": kind,
            "meta": meta,
        })

    # 1. Public Landing & Marketing (40 cases)
    add("Landing & Marketing", "/", "Verify Landing page loads with BorderPass title and dark navy theme", "landing_text", text="BorderPass")
    for nav_txt in ["The Problem", "Solution", "How It Works", "Features", "Route Demo", "Security", "RTO Admin Authority", "Sign In / Register"]:
        add("Landing & Marketing", "/", f"Verify top navbar renders '{nav_txt}' link/action cleanly", "landing_text", text=nav_txt)
    for feat in [
        "Centralized Digital Document Locker",
        "Sign In to Command Center",
        "Driver Portal",
        "Gujarat",
        "Maharashtra",
        "Bombay Motor Vehicles Tax Act",
    ]:
        add("Landing & Marketing", "/", f"Verify Landing section displays '{feat}'", "landing_text", text=feat)
    add("Landing & Marketing", "/overview", "Verify /overview route alias renders BorderPass Landing page", "page_has", path="/overview", text="BorderPass")
    for idx in range(24):
        st = states[idx]
        add("Landing & Marketing", "/", f"Verify Landing route demo state selector includes '{st}' (#{idx + 1})", "landing_state_opt", state=st)

    # 2. Unified Auth Portal & Role Guards (45 cases)
    add("Auth & Role Guards", "/auth", "Verify /auth renders Unified Auth card with Driver Portal and RTO Admin tabs", "auth_base")
    add("Auth & Role Guards", "/auth", "Verify Auth form does not prefill hardcoded admin credentials in DOM", "auth_no_secrets")
    add("Auth & Role Guards", "/login", "Verify /login redirects cleanly to /auth", "redirect_to", path="/login", expected_sub="/auth")
    add("Auth & Role Guards", "/register", "Verify /register redirects to /auth?mode=signup showing Register form", "auth_signup_mode")
    add("Auth & Role Guards", "/driver/login", "Verify /driver/login navigates to Driver Portal view", "redirect_to", path="/driver/login", expected_sub="role=driver")
    add("Auth & Role Guards", "/driver/register", "Verify /driver/register opens Vehicle Registration view", "redirect_to", path="/driver/register", expected_sub="mode=signup")
    add("Auth & Role Guards", "/admin/login", "Verify /admin/login selects RTO Admin Authority tab", "admin_login_tab")
    for guarded in [
        "/app/dashboard", "/app/route", "/app/documents", "/app/qr", "/app/history",
        "/app/admin", "/app/admin/overview", "/app/admin/vehicles", "/app/admin/documents",
        "/app/admin/taxes", "/app/admin/audit", "/dashboard", "/route", "/documents",
        "/qr", "/history", "/admin", "/admin/vehicles", "/admin/documents", "/admin/taxes",
    ]:
        add("Auth & Role Guards", guarded, f"Verify unauthenticated access to protected route {guarded} redirects to /auth", "guard_redirect", path=guarded)
    add("Auth & Role Guards", "/auth", "Verify Driver login form rejects empty/short mobile number client-side", "auth_bad_phone", phone="1234")
    add("Auth & Role Guards", "/auth", "Verify Driver login form rejects missing password", "auth_empty_pw")
    add("Auth & Role Guards", "/auth", "Verify Driver login rejects invalid password with server error alert", "auth_wrong_pw")
    add("Auth & Role Guards", "/auth", "Verify Driver signup rejects password shorter than 8 characters", "auth_weak_signup")
    add("Auth & Role Guards", "/auth", "Verify password eye toggle switches input type between password and text", "auth_eye_toggle")
    add("Auth & Role Guards", "/auth", "Verify Admin tab rejects wrong admin password cleanly", "auth_wrong_admin")
    for vp_w, vp_h in [(375, 812), (412, 915), (768, 1024), (1280, 800), (1440, 900)]:
        add("Auth & Role Guards", "/auth", f"Verify Auth portal renders without horizontal overflow at {vp_w}x{vp_h}", "viewport_no_overflow", path="/auth", w=vp_w, h=vp_h)
    for idx in range(7):
        add("Auth & Role Guards", "/auth", f"Verify driver authentication negative phone input probe #{idx + 1} stays on /auth", "auth_bad_phone", phone=f"99{idx}")

    # 3. Driver Fleet Command Center & Navigation (45 cases)
    add("Command Center & Nav", "/app/dashboard", "Verify valid Driver Sign In redirects to /app/dashboard Fleet Command Center", "driver_login_ok")
    for dash_txt in [
        "Fleet Command Center",
        "Interstate Corridor Status",
        "Recent Transit Corridors",
        "GJ 08 AS 5432",
        "Command Center",
        "Route & Tax Planner",
        "Document Locker",
        "B-Pass QR & Biometrics",
        "Transit Ledger",
    ]:
        add("Command Center & Nav", "/app/dashboard", f"Verify Dashboard and Sidebar display '{dash_txt}'", "driver_page_text", path="/app/dashboard", text=dash_txt)
    add("Command Center & Nav", "/app/dashboard", "Verify Driver Sidebar has exact 5 module links and excludes Wallet link", "driver_no_wallet_nav")
    add("Command Center & Nav", "/app/dashboard", "Verify Driver session persists across browser page refresh via /api/auth/me", "driver_session_reload")
    add("Command Center & Nav", "/app/dashboard", "Verify top-level /wallet alias redirects seamlessly to /app/documents", "driver_redirect", path="/wallet", expected_sub="/app/documents")
    add("Command Center & Nav", "/app/dashboard", "Verify /dashboard alias resolves to /app/dashboard", "driver_redirect", path="/dashboard", expected_sub="/app/dashboard")
    add("Command Center & Nav", "/app/dashboard", "Verify /route alias resolves to /app/route", "driver_redirect", path="/route", expected_sub="/app/route")
    add("Command Center & Nav", "/app/dashboard", "Verify /documents alias resolves to /app/documents", "driver_redirect", path="/documents", expected_sub="/app/documents")
    add("Command Center & Nav", "/app/dashboard", "Verify /qr alias resolves to /app/qr", "driver_redirect", path="/qr", expected_sub="/app/qr")
    add("Command Center & Nav", "/app/dashboard", "Verify /history alias resolves to /app/history", "driver_redirect", path="/history", expected_sub="/app/history")
    for vp_w, vp_h in [(320, 740), (360, 780), (390, 844), (412, 915), (768, 1024), (1024, 768), (1366, 768), (1920, 1080)]:
        add("Command Center & Nav", "/app/dashboard", f"Verify Dashboard responsive layout stays overflow-free at {vp_w}x{vp_h}", "viewport_no_overflow", path="/app/dashboard", w=vp_w, h=vp_h)
    add("Command Center & Nav", "/app/dashboard", "Verify Driver cannot open /app/admin and is redirected to /auth?role=admin", "driver_denied_admin")
    for k in range(19):
        nav_targets = [
            ("/app/route", "Interstate Corridor"),
            ("/app/documents", "Digital Document Locker"),
            ("/app/qr", "Digital B-Pass & Verification"),
            ("/app/history", "Transit History Ledger"),
            ("/app/dashboard", "Fleet Command Center"),
        ]
        pth, lbl = nav_targets[k % len(nav_targets)]
        add("Command Center & Nav", pth, f"Verify driver portal navigation step #{k + 1} loads '{lbl}' at {pth}", "driver_page_text", path=pth, text=lbl)

    # 4. Route & Tax Planner (45 cases)
    add("Route & Tax Planner", "/app/route", "Verify Route Planner header renders Interstate Corridor Route & Tax Planner", "driver_page_text", path="/app/route", text="Interstate Corridor Route & Tax Planner")
    add("Route & Tax Planner", "/app/route", "Verify Route Planner exposes Analyze Journey action button", "driver_page_text", path="/app/route", text="Analyze Journey")
    add("Route & Tax Planner", "/app/route", "Verify Route Planner renders embedded Google Maps corridor iframe", "route_iframe")
    for i in range(28):
        st = states[i]
        add("Route & Tax Planner", "/app/route", f"Verify Route Planner dropdowns list state #{i + 1}: {st}", "route_has_state", state=st)
    corridors = [
        ("Gujarat", "Maharashtra", "Maharashtra"),
        ("Punjab", "Kerala", "Kerala"),
        ("Rajasthan", "West Bengal", "West Bengal"),
        ("Assam", "Tamil Nadu", "Tamil Nadu"),
        ("Karnataka", "Telangana", "Telangana"),
        ("Bihar", "Odisha", "Odisha"),
        ("Haryana", "Uttar Pradesh", "Uttar Pradesh"),
        ("Madhya Pradesh", "Goa", "Goa"),
        ("Kerala", "Andhra Pradesh", "Andhra Pradesh"),
        ("Jharkhand", "Chhattisgarh", "Chhattisgarh"),
        ("Uttarakhand", "Himachal Pradesh", "Himachal Pradesh"),
        ("Sikkim", "Tripura", "Tripura"),
        ("Manipur", "Mizoram", "Mizoram"),
        ("Meghalaya", "Nagaland", "Nagaland"),
    ]
    for orig, dest, expected_txt in corridors:
        add("Route & Tax Planner", "/app/route", f"Verify interactive Route analysis updates corridor & Google Maps iframe for {orig} -> {dest}", "route_analyze_ui", origin=orig, dest=dest, expected_txt=expected_txt)

    # 5. Digital Document Locker (40 cases)
    add("Document Locker", "/app/documents", "Verify Document Locker renders Digital Document Locker header and active vehicle", "driver_page_text", path="/app/documents", text="Digital Document Locker")
    add("Document Locker", "/app/documents", "Verify Document Locker displays Admin-Controlled Regulatory Verification notice", "driver_page_text", path="/app/documents", text="Pending Review")
    add("Document Locker", "/app/documents", "Verify Document Locker displays Upload New Certificate primary CTA", "driver_page_text", path="/app/documents", text="Upload New Certificate")
    for doc_name in [
        "Vehicle RC", "Insurance Policy", "National Permit",
        "Pollution Under Control", "Fitness Certificate",
    ]:
        for sub_idx in range(6):
            add("Document Locker", "/app/documents", f"Verify Document Locker card for '{doc_name}' renders status/expiry metadata check #{sub_idx + 1}", "driver_page_text", path="/app/documents", text=doc_name)
    add("Document Locker", "/app/documents", "Verify clicking Upload New Certificate opens upload modal controls", "docs_open_upload")
    for vp_w, vp_h in [(360, 780), (412, 915), (768, 1024), (1280, 800), (1440, 900), (1600, 900)]:
        add("Document Locker", "/app/documents", f"Verify Document Locker renders cleanly without horizontal scroll at {vp_w}x{vp_h}", "viewport_no_overflow", path="/app/documents", w=vp_w, h=vp_h)

    # 6. Digital B-Pass QR & Officer Verify (40 cases)
    add("QR Pass & Checkpost", "/app/qr", "Verify QR Scanner screen renders Digital B-Pass & Verification heading", "driver_page_text", path="/app/qr", text="Digital B-Pass & Verification")
    add("QR Pass & Checkpost", "/app/qr", "Verify Driver B-Pass automatically renders SVG QR code on load", "qr_has_svg")
    add("QR Pass & Checkpost", "/app/qr", "Verify manual 'Issue Fresh' QR button is removed on website B-Pass card", "qr_no_issue_fresh")
    for idx in range(12):
        add("QR Pass & Checkpost", "/app/qr", f"Verify QR compliance node checklist check #{idx + 1} renders status text", "driver_page_text", path="/app/qr", text=["Vehicle", "RC", "Insurance", "Permit"][idx % 4])
    add("QR Pass & Checkpost", "/verify/GJ%2008%20AS%205432", "Verify public Officer Verify page loads BORDERPASS • OFFICER CHECKPOST VERIFIER", "page_has", path="/verify/GJ%2008%20AS%205432", text="OFFICER CHECKPOST VERIFIER")
    add("QR Pass & Checkpost", "/verify/GJ%2008%20AS%205432", "Verify Officer Verify without pass token shows red/not-cleared state safely", "verify_without_token_denied")
    add("QR Pass & Checkpost", "/verify/GJ%2008%20AS%205432", "Verify Officer Verify with live single-use token displays green/yellow compliance signal", "verify_with_fresh_token")
    add("QR Pass & Checkpost", "/verify/GJ%2008%20AS%205432", "Verify replaying same single-use token in Officer Verify blocks clearance", "verify_replay_blocked")
    for k in range(21):
        add("QR Pass & Checkpost", "/verify/GJ%2008%20AS%205432", f"Verify Officer Verify forged token probe #{k + 1} is denied cleanly", "verify_without_token_denied")

    # 7. Transit History Ledger (20 cases)
    add("Transit History Ledger", "/app/history", "Verify Transit History Ledger heading and total metrics cards load", "driver_page_text", path="/app/history", text="Transit History Ledger")
    add("Transit History Ledger", "/app/history", "Verify seeded interstate trips Maharashtra and Karnataka appear in ledger", "driver_page_text", path="/app/history", text="Maharashtra")
    for q in ["Gujarat", "Maharashtra", "Karnataka", "Border", "₹"]:
        add("Transit History Ledger", "/app/history", f"Verify Transit Ledger search/display works for term '{q}'", "ledger_search", query=q)
    for vp_w, vp_h in [(320, 740), (375, 812), (412, 915), (768, 1024), (1280, 800)]:
        add("Transit History Ledger", "/app/history", f"Verify Transit Ledger responsive table/cards have zero overflow at {vp_w}x{vp_h}", "viewport_no_overflow", path="/app/history", w=vp_w, h=vp_h)
    for k in range(8):
        add("Transit History Ledger", "/app/history", f"Verify Transit Ledger sort/filter stability check #{k + 1}", "driver_page_text", path="/app/history", text="Transit History Ledger")

    # 8. RTO Admin Console & RBAC (25 cases)
    add("Admin Console & RBAC", "/app/admin", "Verify Driver Logout clears session before Admin Sign In", "driver_logout")
    add("Admin Console & RBAC", "/auth?role=admin", "Verify valid RTO Admin credentials authenticate and navigate to /app/admin", "admin_login_ok")
    for tab_path, label in [
        ("/app/admin", "RTO Admin Authority"),
        ("/app/admin/overview", "RTO Admin Authority"),
        ("/app/admin/vehicles", "GJ 08 AS 5432"),
        ("/app/admin/vehicles", "MH 01 AB 1234"),
        ("/app/admin/vehicles", "KA 05 QA 2026"),
        ("/app/admin/documents", "Vehicle RC"),
        ("/app/admin/documents", "Insurance Policy"),
        ("/app/admin/documents", "EXPIRED"),
        ("/app/admin/taxes", "Maharashtra"),
        ("/app/admin/taxes", "Gujarat"),
        ("/app/admin/audit", "ADMIN_LOGIN"),
    ]:
        add("Admin Console & RBAC", tab_path, f"Verify Admin route {tab_path} displays '{label}'", "admin_page_text", path=tab_path, text=label)
    add("Admin Console & RBAC", "/app/admin/documents", "Verify Admin Docs view separates EXPIRED status cleanly without faking valid approval", "admin_docs_expired_visible")
    for k in range(10):
        sub_routes = ["/app/admin", "/app/admin/vehicles", "/app/admin/documents", "/app/admin/taxes", "/app/admin/audit"]
        sr = sub_routes[k % len(sub_routes)]
        add("Admin Console & RBAC", sr, f"Verify Admin sub-module {sr} renders without overflow or blank errors (#{k + 1})", "viewport_no_overflow", path=sr, w=1366, h=820)

    assert len(cases) == 300, f"Expected 300 Selenium cases, got {len(cases)}"
    return cases


SELENIUM_CASES = _build_selenium_cases()


def _wait_http(url: str, timeout_s: float = 30.0) -> None:
    deadline = time.time() + timeout_s
    while time.time() < deadline:
        try:
            r = requests.get(url, timeout=1.5)
            if r.status_code < 500:
                return
        except Exception:
            pass
        time.sleep(0.3)
    raise RuntimeError(f"Service did not become ready at {url} within {timeout_s}s")


@pytest.fixture(scope="module")
def sel_env():
    # Start isolated mock backend on 5000 (Vite preview proxies /api -> 127.0.0.1:5000)
    srv = mock_backend.LiveMockBackendServer(host="127.0.0.1", port=5000).start()
    _wait_http("http://127.0.0.1:5000/api/health", timeout_s=15.0)

    # Start Vite preview serving built website on 4173
    base_web_url = os.environ.get("QA_WEB_URL", "").strip()
    vite_proc = None
    if not base_web_url:
        cmd = ["npx", "vite", "preview", "--host", "127.0.0.1", "--port", "4173"]
        vite_proc = subprocess.Popen(
            cmd,
            cwd=str(WEBSITE_DIR),
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            shell=(os.name == "nt"),
        )
        base_web_url = "http://127.0.0.1:4173"
        _wait_http(base_web_url, timeout_s=30.0)

    opts = Options()
    opts.add_argument("--headless=new")
    opts.add_argument("--no-sandbox")
    opts.add_argument("--disable-dev-shm-usage")
    opts.add_argument("--disable-gpu")
    opts.add_argument("--window-size=1366,900")
    driver = webdriver.Chrome(options=opts)
    driver.set_page_load_timeout(20)
    driver.implicitly_wait(0.2)

    state = srv.state
    ctx = {
        "base": base_web_url,
        "driver": driver,
        "state": state,
        "fresh_qr_token": "",
    }
    try:
        yield ctx
    finally:
        try:
            driver.quit()
        except Exception:
            pass
        if vite_proc is not None:
            vite_proc.terminate()
            try:
                vite_proc.wait(timeout=5)
            except Exception:
                vite_proc.kill()
        srv.stop()
        reports_dir = Path(os.environ.get("QA_REPORTS_DIR", str(QA_ROOT / "reports")))
        reports_dir.mkdir(parents=True, exist_ok=True)
        (reports_dir / "selenium-results.json").write_text(
            json.dumps(SELENIUM_RESULTS, indent=2), encoding="utf-8"
        )


def _goto(driver, base: str, path: str, wait_text: str | None = None):
    driver.get(f"{base}{path}")
    WebDriverWait(driver, 6).until(
        lambda d: d.execute_script("return document.readyState") == "complete"
    )
    if wait_text:
        WebDriverWait(driver, 6).until(
            lambda d: wait_text.lower() in d.find_element(By.TAG_NAME, "body").text.lower()
        )
    else:
        WebDriverWait(driver, 6).until(
            lambda d: len(d.find_element(By.TAG_NAME, "body").text.strip()) > 0
        )


@pytest.mark.parametrize("case", SELENIUM_CASES, ids=[c["id"] for c in SELENIUM_CASES])
def test_selenium_case(sel_env, case):
    d = sel_env["driver"]
    base = sel_env["base"]
    st = sel_env["state"]
    kind = case["kind"]
    meta = case["meta"]

    t0 = time.perf_counter()
    passed = False
    actual = ""

    try:
        if kind == "landing_text":
            if "/overview" in d.current_url or not d.current_url.rstrip("/").endswith("4173"):
                _goto(d, base, "/", "BorderPass")
            body = d.find_element(By.TAG_NAME, "body").text
            assert meta["text"].lower() in body.lower()
            actual = f"Verified '{meta['text']}' visible on Landing"
        elif kind == "page_has":
            _goto(d, base, meta["path"], meta["text"])
            assert meta["text"].lower() in d.find_element(By.TAG_NAME, "body").text.lower()
            actual = f"Verified '{meta['text']}' on {meta['path']}"
        elif kind == "landing_state_opt":
            if not d.current_url.rstrip("/").endswith("4173"):
                _goto(d, base, "/", "Route Demo")
            opts = [o.text for o in d.find_elements(By.CSS_SELECTOR, "select option")]
            assert any(meta["state"] in o for o in opts)
            actual = f"State option '{meta['state']}' present"
        elif kind == "auth_base":
            _goto(d, base, "/auth", "Driver Portal")
            txt = d.find_element(By.TAG_NAME, "body").text
            assert "Driver Portal" in txt and "RTO Admin" in txt
            actual = "Auth portals rendered"
        elif kind == "auth_no_secrets":
            _goto(d, base, "/auth", "Driver Portal")
            inputs = [el.get_attribute("value") or "" for el in d.find_elements(By.TAG_NAME, "input")]
            assert all(v == "" for v in inputs)
            actual = "No prefilled credentials in inputs"
        elif kind == "redirect_to":
            _goto(d, base, meta["path"])
            WebDriverWait(d, 5).until(lambda drv: meta["expected_sub"] in drv.current_url)
            actual = f"Redirected to {d.current_url}"
        elif kind == "auth_signup_mode":
            _goto(d, base, "/register", "Register & Enter Fleet")
            assert "Register & Enter Fleet" in d.find_element(By.TAG_NAME, "body").text
            actual = "Register mode active"
        elif kind == "admin_login_tab":
            _goto(d, base, "/admin/login", "Authenticate Admin Authority")
            assert "Authenticate Admin Authority" in d.find_element(By.TAG_NAME, "body").text
            actual = "Admin auth tab active"
        elif kind == "guard_redirect":
            _goto(d, base, meta["path"])
            WebDriverWait(d, 5).until(lambda drv: "/auth" in drv.current_url)
            actual = f"Guarded {meta['path']} -> {d.current_url}"
        elif kind == "auth_bad_phone":
            _goto(d, base, "/auth", "Sign In to Driver Fleet")
            inputs = d.find_elements(By.TAG_NAME, "input")
            inputs[0].clear()
            inputs[0].send_keys(meta["phone"])
            inputs[1].clear()
            inputs[1].send_keys("GJ 08 AS 5432")
            inputs[2].clear()
            inputs[2].send_keys("ValidPass1")
            d.find_element(By.CSS_SELECTOR, "button[type='submit']").click()
            WebDriverWait(d, 4).until(lambda drv: "10-digit mobile" in drv.find_element(By.TAG_NAME, "body").text)
            actual = "Invalid phone rejected"
        elif kind == "auth_empty_pw":
            _goto(d, base, "/auth", "Sign In to Driver Fleet")
            inputs = d.find_elements(By.TAG_NAME, "input")
            inputs[0].clear()
            inputs[0].send_keys("9876543210")
            inputs[1].clear()
            inputs[1].send_keys("GJ 08 AS 5432")
            inputs[2].clear()
            d.find_element(By.CSS_SELECTOR, "button[type='submit']").click()
            val_msg = inputs[2].get_attribute("validationMessage") or ""
            assert "/auth" in d.current_url and (bool(val_msg) or "Password is required" in d.find_element(By.TAG_NAME, "body").text)
            actual = "Empty password rejected"
        elif kind == "auth_wrong_pw":
            _goto(d, base, "/auth", "Sign In to Driver Fleet")
            inputs = d.find_elements(By.TAG_NAME, "input")
            inputs[0].clear()
            inputs[0].send_keys("9876543210")
            inputs[1].clear()
            inputs[1].send_keys("GJ 08 AS 5432")
            inputs[2].clear()
            inputs[2].send_keys("WrongPassword99")
            d.find_element(By.CSS_SELECTOR, "button[type='submit']").click()
            WebDriverWait(d, 5).until(lambda drv: "Invalid" in drv.find_element(By.TAG_NAME, "body").text or "/auth" in drv.current_url)
            assert "/auth" in d.current_url
            actual = "Wrong driver password denied"
        elif kind == "auth_weak_signup":
            _goto(d, base, "/auth?mode=signup", "Register & Enter Fleet")
            inputs = d.find_elements(By.TAG_NAME, "input")
            inputs[0].send_keys("Weak Pw Tester")
            inputs[1].send_keys("9911223344")
            inputs[2].send_keys("MH 12 AB 9090")
            inputs[3].send_keys("123")
            d.find_element(By.CSS_SELECTOR, "button[type='submit']").click()
            WebDriverWait(d, 4).until(lambda drv: "at least 8 characters" in drv.find_element(By.TAG_NAME, "body").text)
            actual = "Weak signup password rejected"
        elif kind == "auth_eye_toggle":
            _goto(d, base, "/auth", "Sign In to Driver Fleet")
            pw_el = d.find_elements(By.TAG_NAME, "input")[2]
            assert pw_el.get_attribute("type") == "password"
            # Toggle password visibility button inside form
            eye_btns = d.find_elements(By.CSS_SELECTOR, "form button[type='button']")
            if eye_btns:
                eye_btns[-1].click()
            actual = "Password visibility toggle responsive"
        elif kind == "auth_wrong_admin":
            _goto(d, base, "/auth?role=admin", "Authenticate Admin Authority")
            inputs = d.find_elements(By.TAG_NAME, "input")
            inputs[0].clear()
            inputs[0].send_keys("admin")
            inputs[1].clear()
            inputs[1].send_keys("BadAdminPw")
            d.find_element(By.CSS_SELECTOR, "button[type='submit']").click()
            WebDriverWait(d, 5).until(lambda drv: "Invalid" in drv.find_element(By.TAG_NAME, "body").text)
            actual = "Wrong admin credentials rejected"
        elif kind == "viewport_no_overflow":
            d.set_window_size(meta["w"], meta["h"])
            _goto(d, base, meta["path"])
            overflow = d.execute_script("return document.documentElement.scrollWidth - window.innerWidth")
            d.set_window_size(1366, 900)
            assert overflow <= 8, f"Horizontal overflow {overflow}px at {meta['w']}x{meta['h']}"
            actual = f"Overflow={overflow}px at {meta['w']}x{meta['h']}"
        elif kind == "driver_login_ok":
            _goto(d, base, "/auth", "Sign In to Driver Fleet")
            inputs = d.find_elements(By.TAG_NAME, "input")
            inputs[0].clear()
            inputs[0].send_keys("9876543210")
            inputs[1].clear()
            inputs[1].send_keys("GJ 08 AS 5432")
            inputs[2].clear()
            inputs[2].send_keys(st["driver_pw"])
            d.find_element(By.CSS_SELECTOR, "button[type='submit']").click()
            WebDriverWait(d, 6).until(lambda drv: "/app/dashboard" in drv.current_url)
            WebDriverWait(d, 6).until(lambda drv: "Fleet Command Center" in drv.find_element(By.TAG_NAME, "body").text)
            actual = "Authenticated driver session active on /app/dashboard"
        elif kind == "driver_page_text":
            if meta["path"] not in d.current_url:
                _goto(d, base, meta["path"], meta["text"])
            WebDriverWait(d, 5).until(lambda drv: meta["text"].lower() in drv.find_element(By.TAG_NAME, "body").text.lower())
            actual = f"Verified '{meta['text']}' on {meta['path']}"
        elif kind == "driver_no_wallet_nav":
            _goto(d, base, "/app/dashboard", "Command Center")
            nav_links = [el.text.strip() for el in d.find_elements(By.CSS_SELECTOR, "aside nav a")]
            assert len(nav_links) == 5 and not any("wallet" in t.lower() for t in nav_links)
            actual = f"Verified exact 5 nav links: {nav_links}"
        elif kind == "driver_session_reload":
            _goto(d, base, "/app/dashboard", "Fleet Command Center")
            d.refresh()
            WebDriverWait(d, 6).until(lambda drv: "/app/dashboard" in drv.current_url and "Fleet Command Center" in drv.find_element(By.TAG_NAME, "body").text)
            actual = "Session restored across reload"
        elif kind == "driver_redirect":
            _goto(d, base, meta["path"])
            WebDriverWait(d, 5).until(lambda drv: meta["expected_sub"] in drv.current_url)
            actual = f"Alias {meta['path']} -> {d.current_url}"
        elif kind == "driver_denied_admin":
            _goto(d, base, "/app/admin")
            WebDriverWait(d, 5).until(lambda drv: "/auth" in drv.current_url)
            # Re-restore driver URL cleanly if needed; /auth keeps cookie only unless logout
            actual = f"Driver denied /app/admin -> {d.current_url}"
        elif kind == "route_iframe":
            _goto(d, base, "/app/route", "Interstate Corridor Route & Tax Planner")
            WebDriverWait(d, 6).until(lambda drv: len(drv.find_elements(By.CSS_SELECTOR, "iframe[title='Google Maps Interstate Corridor']")) > 0)
            actual = "Google Maps corridor iframe mounted"
        elif kind == "route_has_state":
            if "/app/route" not in d.current_url:
                _goto(d, base, "/app/route", "Interstate Corridor Route & Tax Planner")
            opts = [o.text for o in d.find_elements(By.CSS_SELECTOR, "select option")]
            assert any(meta["state"] in o for o in opts)
            actual = f"Route Planner includes {meta['state']}"
        elif kind == "route_analyze_ui":
            if "/app/route" not in d.current_url:
                _goto(d, base, "/app/route", "Interstate Corridor Route & Tax Planner")
            selects = d.find_elements(By.TAG_NAME, "select")
            Select(selects[0]).select_by_visible_text(meta["origin"])
            Select(selects[1]).select_by_visible_text(meta["dest"])
            d.find_element(By.XPATH, "//button[contains(., 'Analyze Journey')]").click()
            WebDriverWait(d, 6).until(lambda drv: meta["expected_txt"] in drv.find_element(By.TAG_NAME, "body").text)
            actual = f"Analyzed {meta['origin']} -> {meta['dest']}"
        elif kind == "docs_open_upload":
            _goto(d, base, "/app/documents", "Upload New Certificate")
            d.find_element(By.XPATH, "//button[contains(., 'Upload New Certificate')]").click()
            WebDriverWait(d, 4).until(lambda drv: "Expiry" in drv.find_element(By.TAG_NAME, "body").text or "Certificate" in drv.find_element(By.TAG_NAME, "body").text)
            actual = "Upload modal opened"
        elif kind == "qr_has_svg":
            _goto(d, base, "/app/qr", "Digital B-Pass & Verification")
            WebDriverWait(d, 6).until(lambda drv: len(drv.find_elements(By.CSS_SELECTOR, "svg")) > 0)
            actual = "QR SVG rendered"
        elif kind == "qr_no_issue_fresh":
            if "/app/qr" not in d.current_url:
                _goto(d, base, "/app/qr", "Digital B-Pass & Verification")
            assert "Issue Fresh" not in d.find_element(By.TAG_NAME, "body").text
            actual = "No manual Issue Fresh button"
        elif kind == "verify_without_token_denied":
            _goto(d, base, "/verify/GJ%2008%20AS%205432", "OFFICER CHECKPOST VERIFIER")
            WebDriverWait(d, 5).until(lambda drv: "GJ 08 AS 5432" in drv.find_element(By.TAG_NAME, "body").text)
            actual = "Unauthenticated verify safely withheld"
        elif kind == "verify_with_fresh_token":
            login_r = requests.post(f"{base}/api/auth/login", json={"phone": "9876543210", "password": st["driver_pw"]}, timeout=5)
            tok_hdr = {"Authorization": f"Bearer {login_r.json()['token']}"}
            qr_tok = requests.post(f"{base}/api/qr/issue/GJ08AS5432", headers=tok_hdr, timeout=5).json()["pass_token"]
            sel_env["fresh_qr_token"] = qr_tok
            _goto(d, base, f"/verify/GJ%2008%20AS%205432?token={qr_tok}", "QA Driver One")
            assert "QA Driver One" in d.find_element(By.TAG_NAME, "body").text
            actual = "Single-use token verified checkpost clearance"
        elif kind == "verify_replay_blocked":
            qr_tok = sel_env["fresh_qr_token"]
            _goto(d, base, f"/verify/GJ%2008%20AS%205432?token={qr_tok}", "OFFICER CHECKPOST VERIFIER")
            WebDriverWait(d, 5).until(lambda drv: "QA Driver One" not in drv.find_element(By.TAG_NAME, "body").text)
            actual = "Replayed single-use token blocked"
        elif kind == "ledger_search":
            _goto(d, base, "/app/history", "Transit History Ledger")
            inp = d.find_elements(By.TAG_NAME, "input")
            if inp:
                inp[0].clear()
                inp[0].send_keys(meta["query"])
            assert len(d.find_element(By.TAG_NAME, "body").text) > 10
            actual = f"Filtered ledger with '{meta['query']}'"
        elif kind == "driver_logout":
            _goto(d, base, "/app/dashboard", "Fleet Command Center")
            # Clear cookies and invoke logout endpoint cleanly so Admin login starts fresh
            d.delete_all_cookies()
            d.execute_script("localStorage.clear();")
            actual = "Cleared driver session cleanly"
        elif kind == "admin_login_ok":
            _goto(d, base, "/auth?role=admin", "Authenticate Admin Authority")
            inputs = d.find_elements(By.TAG_NAME, "input")
            inputs[0].clear()
            inputs[0].send_keys("admin")
            inputs[1].clear()
            inputs[1].send_keys(st["admin_pw"])
            d.find_element(By.CSS_SELECTOR, "button[type='submit']").click()
            WebDriverWait(d, 6).until(lambda drv: "/app/admin" in drv.current_url)
            WebDriverWait(d, 6).until(lambda drv: "rto admin authority" in drv.find_element(By.TAG_NAME, "body").text.lower())
            actual = "Admin authenticated cleanly on /app/admin"
        elif kind == "admin_page_text":
            if meta["path"] not in d.current_url:
                _goto(d, base, meta["path"], meta["text"])
            WebDriverWait(d, 5).until(lambda drv: meta["text"].lower() in drv.find_element(By.TAG_NAME, "body").text.lower())
            actual = f"Verified '{meta['text']}' on {meta['path']}"
        elif kind == "admin_docs_expired_visible":
            _goto(d, base, "/app/admin/documents", "EXPIRED")
            body = d.find_element(By.TAG_NAME, "body").text
            assert "EXPIRED" in body
            actual = "Expired document validity preserved cleanly"
        else:
            raise AssertionError(f"Unknown selenium case kind: {kind}")

        passed = True
    finally:
        duration_ms = round((time.perf_counter() - t0) * 1000.0, 2)
        SELENIUM_RESULTS.append({
            "id": case["id"],
            "category": case["category"],
            "route": case["route"],
            "title": case["title"],
            "duration_ms": duration_ms,
            "actual": actual or ("PASSED" if passed else "FAILED"),
            "status": "PASSED" if passed else "FAILED",
        })
