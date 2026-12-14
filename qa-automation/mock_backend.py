#!/usr/bin/env python3
"""Thread-safe in-memory MySQL harness wrapping the real backend Flask app.

Used strictly for isolated synthetic testing (300 API tests, 300 Selenium E2E
tests against Vite, and concurrent Load Testing) without touching any live DB.
"""

from __future__ import annotations

import datetime
import os
import re
import secrets
import sys
import threading
from pathlib import Path
from werkzeug.security import generate_password_hash
from werkzeug.serving import make_server

REPO_ROOT = Path(__file__).resolve().parents[1]
BACKEND_DIR = REPO_ROOT / "backend"
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

os.environ.setdefault("BORDERPASS_SECRET_KEY", secrets.token_hex(32))

import app as backend_app  # noqa: E402
import tax_calculator  # noqa: E402


def build_synthetic_db_state(driver_pw: str | None = None, admin_pw: str | None = None) -> dict:
    """Create fresh synthetic database state (no production credentials)."""
    d_pw = driver_pw or os.environ.get("QA_DRIVER_PASS", "DriverQa#2026")
    a_pw = admin_pw or os.environ.get("QA_ADMIN_PASS", "AdminQa#2026")
    driver_hash = generate_password_hash(d_pw, method="pbkdf2:sha256:1000")
    admin_hash = generate_password_hash(a_pw, method="pbkdf2:sha256:1000")

    now = datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None)
    future_valid = (datetime.date.today() + datetime.timedelta(days=365)).isoformat()
    expiring_soon = (datetime.date.today() + datetime.timedelta(days=12)).isoformat()
    expired_past = "2024-01-01"

    return {
        "driver_pw": d_pw,
        "admin_pw": a_pw,
        "users": [
            {
                "id": 1,
                "name": "QA Driver One",
                "phone": "9876543210",
                "password_hash": driver_hash,
                "identity_status": "verified",
            },
            {
                "id": 2,
                "name": "QA Driver Two",
                "phone": "9123456789",
                "password_hash": driver_hash,
                "identity_status": "verified",
            },
            {
                "id": 3,
                "name": "Legacy Phone User",
                "phone": "9000011111",
                "password_hash": None,
                "identity_status": "pending",
            },
        ],
        "admins": [
            {
                "id": 1,
                "username": "admin",
                "email": "qa-admin@borderpass.local",
                "password": admin_hash,
                "role": "SUPER_ADMIN",
                "name": "QA RTO Director",
                "department": "MoRTH QA Division",
            }
        ],
        "vehicles": [
            {
                "id": 10,
                "user_id": 1,
                "vehicle_no": "GJ 08 AS 5432",
                "type": "Heavy Wheeler",
                "wallet_balance": 15000.00,
                "approval_status": "approved",
                "rejection_reason": None,
            },
            {
                "id": 11,
                "user_id": 2,
                "vehicle_no": "MH 01 AB 1234",
                "type": "Medium Wheeler",
                "wallet_balance": 3500.00,
                "approval_status": "pending",
                "rejection_reason": None,
            },
            {
                "id": 12,
                "user_id": 2,
                "vehicle_no": "KA 05 QA 2026",
                "type": "Light Wheeler",
                "wallet_balance": 1200.00,
                "approval_status": "rejected",
                "rejection_reason": "Chassis verification pending",
            },
        ],
        "documents": [
            {
                "id": 101,
                "vehicle_id": 10,
                "doc_type": "Vehicle RC",
                "from_date": "2024-01-01",
                "expiry_date": future_valid,
                "status": "valid",
                "file_path": None,
                "admin_status": "approved",
                "rejection_reason": None,
                "document_number": "RC-QA-101",
            },
            {
                "id": 102,
                "vehicle_id": 10,
                "doc_type": "Insurance Policy",
                "from_date": "2024-01-01",
                "expiry_date": future_valid,
                "status": "valid",
                "file_path": None,
                "admin_status": "approved",
                "rejection_reason": None,
                "document_number": "INS-QA-102",
            },
            {
                "id": 103,
                "vehicle_id": 10,
                "doc_type": "National Permit",
                "from_date": "2024-01-01",
                "expiry_date": future_valid,
                "status": "valid",
                "file_path": None,
                "admin_status": "approved",
                "rejection_reason": None,
                "document_number": "NP-QA-103",
            },
            {
                "id": 104,
                "vehicle_id": 10,
                "doc_type": "Pollution Under Control (PUC)",
                "from_date": "2025-01-01",
                "expiry_date": expiring_soon,
                "status": "expiring",
                "file_path": None,
                "admin_status": "approved",
                "rejection_reason": None,
                "document_number": "PUC-QA-104",
            },
            {
                "id": 105,
                "vehicle_id": 10,
                "doc_type": "Fitness Certificate",
                "from_date": "2025-01-01",
                "expiry_date": future_valid,
                "status": "valid",
                "file_path": None,
                "admin_status": "pending",
                "rejection_reason": None,
                "document_number": "FIT-QA-105",
            },
            {
                "id": 106,
                "vehicle_id": 11,
                "doc_type": "Insurance Policy",
                "from_date": "2023-01-01",
                "expiry_date": expired_past,
                "status": "expired",
                "file_path": None,
                "admin_status": "approved",
                "rejection_reason": None,
                "document_number": "INS-OLD-106",
            },
        ],
        "trips": [
            {
                "id": 201,
                "vehicle_id": 10,
                "start_location": "Gujarat",
                "end_location": "Maharashtra",
                "total_tax": 2800.00,
                "created_at": now - datetime.timedelta(days=2),
            },
            {
                "id": 202,
                "vehicle_id": 10,
                "start_location": "Maharashtra",
                "end_location": "Karnataka",
                "total_tax": 2200.00,
                "created_at": now - datetime.timedelta(days=1),
            },
        ],
        "transactions": [
            {
                "id": 301,
                "vehicle_id": 10,
                "amount": 2800.00,
                "type": "debit",
                "description": "Demo Checkpost Deduction at Maharashtra Border",
                "idempotency_key": "seed-txn-301",
                "created_at": now - datetime.timedelta(days=2),
            }
        ],
        "payment_orders": [],
        "qr_passes": [],
        "revoked_tokens": set(),
        "audit_logs": [],
        "tax_rates": [
            {"id": 1, "state_name": "Maharashtra", "vehicle_type": "Heavy Wheeler", "tax_amount": 2800.0},
            {"id": 2, "state_name": "Gujarat", "vehicle_type": "Heavy Wheeler", "tax_amount": 2500.0},
            {"id": 3, "state_name": "Karnataka", "vehicle_type": "Heavy Wheeler", "tax_amount": 2200.0},
        ],
    }


class MockCursor:
    def __init__(self, state: dict, lock: threading.RLock):
        self.db = state
        self.lock = lock
        self._results = []
        self.lastrowid = None
        self.rowcount = 0

    def execute(self, sql: str, params=None):
        norm = " ".join(sql.split())
        params = params or ()
        with self.lock:
            self._results = []
            self.rowcount = 0
            self._dispatch(norm, params)

    def executemany(self, sql: str, seq_of_params):
        for params in seq_of_params:
            self.execute(sql, params)

    def _dispatch(self, s: str, p):
        # Health probe
        if s == "SELECT 1":
            self._results = [{"1": 1}]
            return

        # Revoked tokens
        if s.startswith("SELECT 1 FROM revoked_tokens WHERE jti = %s"):
            self._results = [{"1": 1}] if p[0] in self.db["revoked_tokens"] else []
            return
        if s.startswith("INSERT IGNORE INTO revoked_tokens"):
            self.db["revoked_tokens"].add(p[0])
            self.rowcount = 1
            return

        # Auth Me / User lookup
        if "SELECT id, name, phone, identity_status FROM users WHERE id = %s" in s:
            uid = int(p[0])
            self._results = [dict(u) for u in self.db["users"] if u["id"] == uid]
            return
        if "SELECT id, name, phone, password_hash FROM users" in s:
            phone = backend_app.normalize_phone(p[0])
            self._results = [
                dict(u)
                for u in self.db["users"]
                if backend_app.normalize_phone(u["phone"]) == phone
            ][:1]
            return
        if s.startswith("SELECT id FROM users WHERE phone = %s"):
            phone = backend_app.normalize_phone(p[0])
            self._results = [
                {"id": u["id"]}
                for u in self.db["users"]
                if backend_app.normalize_phone(u["phone"]) == phone
            ]
            return
        if s.startswith("INSERT INTO users"):
            name, phone, pw_hash = p
            nid = max((u["id"] for u in self.db["users"]), default=0) + 1
            self.db["users"].append({
                "id": nid,
                "name": name,
                "phone": phone,
                "password_hash": pw_hash,
                "identity_status": "verified",
            })
            self.lastrowid = nid
            self.rowcount = 1
            return
        if s.startswith("UPDATE users SET password_hash = %s WHERE id = %s"):
            pw_hash, uid = p
            for u in self.db["users"]:
                if u["id"] == int(uid):
                    u["password_hash"] = pw_hash
                    self.rowcount = 1
            return

        # Admins lookup
        if "SELECT id, username, name, role, department FROM admins WHERE id = %s" in s or "SELECT id, username, role, name, department FROM admins WHERE id = %s" in s:
            aid = int(p[0])
            self._results = [dict(a) for a in self.db["admins"] if a["id"] == aid]
            return
        if "SELECT id, username, password, role, name, department FROM admins WHERE username = %s" in s:
            uname = p[0]
            self._results = [dict(a) for a in self.db["admins"] if a["username"] == uname]
            return
        if "SELECT id, name FROM users WHERE id = %s" in s:
            uid = int(p[0])
            self._results = [{"id": u["id"], "name": u["name"]} for u in self.db["users"] if u["id"] == uid]
            return

        # Ownership checks
        if "SELECT v.id, v.user_id, v.vehicle_no FROM documents d JOIN vehicles v ON d.vehicle_id = v.id WHERE d.id = %s" in s:
            did = int(p[0])
            vmap = {v["id"]: v for v in self.db["vehicles"]}
            for d in self.db["documents"]:
                if d["id"] == did and d["vehicle_id"] in vmap:
                    v = vmap[d["vehicle_id"]]
                    self._results = [{"id": v["id"], "user_id": v["user_id"], "vehicle_no": v["vehicle_no"]}]
                    return
            return
        if "SELECT id, user_id, vehicle_no FROM vehicles WHERE REPLACE(UPPER(vehicle_no), ' ', '') = %s" in s:
            target = p[0]
            self._results = [
                {"id": v["id"], "user_id": v["user_id"], "vehicle_no": v["vehicle_no"]}
                for v in self.db["vehicles"]
                if backend_app.normalize_plate(v["vehicle_no"]) == target
            ]
            return

        # Vehicle queries
        if "SELECT v.vehicle_no, v.type, u.name as driver_name, u.phone as driver_phone FROM vehicles v JOIN users u ON v.user_id = u.id" in s:
            umap = {u["id"]: u for u in self.db["users"]}
            self._results = [
                {"vehicle_no": v["vehicle_no"], "type": v["type"], "driver_name": umap[v["user_id"]]["name"], "driver_phone": umap[v["user_id"]]["phone"]}
                for v in self.db["vehicles"]
            ]
            return
        if "SELECT v.vehicle_no, v.type, u.name as driver_name FROM vehicles v JOIN users u ON v.user_id = u.id WHERE v.user_id = %s" in s:
            uid = int(p[0])
            umap = {u["id"]: u for u in self.db["users"]}
            self._results = [
                {"vehicle_no": v["vehicle_no"], "type": v["type"], "driver_name": umap[v["user_id"]]["name"]}
                for v in self.db["vehicles"]
                if v["user_id"] == uid
            ]
            return
        if "SELECT v.vehicle_no, u.id as user_id, u.name as driver_name, u.phone as driver_phone FROM vehicles v JOIN users u ON v.user_id = u.id" in s:
            target = p[0]
            umap = {u["id"]: u for u in self.db["users"]}
            for v in self.db["vehicles"]:
                if backend_app.normalize_plate(v["vehicle_no"]) == target:
                    u = umap[v["user_id"]]
                    self._results = [{
                        "vehicle_no": v["vehicle_no"],
                        "user_id": v["user_id"],
                        "driver_name": u["name"],
                        "driver_phone": u["phone"],
                    }]
                    return
            return
        if "SELECT v.vehicle_no, u.name as driver_name, u.phone as driver_phone FROM vehicles v JOIN users u ON v.user_id = u.id WHERE LOWER(TRIM(u.name)) = %s" in s:
            q_name, q_phone = str(p[0]).lower().strip(), str(p[1]).strip()
            umap = {u["id"]: u for u in self.db["users"]}
            for v in self.db["vehicles"]:
                u = umap[v["user_id"]]
                if u["name"].strip().lower() == q_name or u["phone"].strip() == q_phone:
                    self._results = [{
                        "vehicle_no": v["vehicle_no"],
                        "driver_name": u["name"],
                        "driver_phone": u["phone"],
                    }]
                    return
            return
        if "SELECT id, vehicle_no FROM vehicles WHERE REPLACE(UPPER(vehicle_no), ' ', '') = %s" in s:
            target = p[0]
            self._results = [
                {"id": v["id"], "vehicle_no": v["vehicle_no"]}
                for v in self.db["vehicles"]
                if backend_app.normalize_plate(v["vehicle_no"]) == target
            ]
            return
        if "SELECT user_id, type FROM vehicles WHERE REPLACE(UPPER(vehicle_no), ' ', '') = %s" in s:
            target = p[0]
            self._results = [
                {"user_id": v["user_id"], "type": v["type"]}
                for v in self.db["vehicles"]
                if backend_app.normalize_plate(v["vehicle_no"]) == target
            ]
            return
        if "SELECT id, vehicle_no, type FROM vehicles WHERE user_id = %s" in s:
            uid = int(p[0])
            self._results = [
                {"id": v["id"], "vehicle_no": v["vehicle_no"], "type": v["type"]}
                for v in self.db["vehicles"]
                if v["user_id"] == uid
            ]
            return
        if s.startswith("SELECT vehicle_no FROM vehicles WHERE user_id = %s ORDER BY id ASC"):
            uid = int(p[0])
            rows = sorted((v for v in self.db["vehicles"] if v["user_id"] == uid), key=lambda x: x["id"])
            self._results = [{"vehicle_no": r["vehicle_no"]} for r in rows]
            return
        if s.startswith("SELECT vehicle_no FROM vehicles WHERE user_id = %s"):
            uid = int(p[0])
            self._results = [{"vehicle_no": v["vehicle_no"]} for v in self.db["vehicles"] if v["user_id"] == uid]
            return
        if s.startswith("SELECT id FROM vehicles WHERE REPLACE(UPPER(vehicle_no), ' ', '') = %s"):
            target = p[0]
            self._results = [
                {"id": v["id"]}
                for v in self.db["vehicles"]
                if backend_app.normalize_plate(v["vehicle_no"]) == target
            ]
            return
        if s.startswith("SELECT vehicle_no FROM vehicles WHERE REPLACE(UPPER(vehicle_no), ' ', '') = %s"):
            target = p[0]
            self._results = [
                {"vehicle_no": v["vehicle_no"]}
                for v in self.db["vehicles"]
                if backend_app.normalize_plate(v["vehicle_no"]) == target
            ]
            return
        if "SELECT id, type FROM vehicles WHERE REPLACE(UPPER(vehicle_no), ' ', '') = %s" in s:
            target = p[0]
            self._results = [
                {"id": v["id"], "type": v["type"]}
                for v in self.db["vehicles"]
                if backend_app.normalize_plate(v["vehicle_no"]) == target
            ]
            return
        if "SELECT v.id, v.vehicle_no, v.type, u.name as driver_name FROM vehicles v JOIN users u ON v.user_id = u.id" in s:
            target = p[0]
            umap = {u["id"]: u for u in self.db["users"]}
            for v in self.db["vehicles"]:
                if backend_app.normalize_plate(v["vehicle_no"]) == target:
                    u = umap[v["user_id"]]
                    self._results = [{
                        "id": v["id"],
                        "vehicle_no": v["vehicle_no"],
                        "type": v["type"],
                        "driver_name": u["name"],
                    }]
                    return
            return
        if "SELECT v.*, u.name as driver_name, u.phone as driver_phone, u.identity_status as driver_identity_status FROM vehicles v JOIN users u ON v.user_id = u.id" in s:
            target = p[0]
            umap = {u["id"]: u for u in self.db["users"]}
            for v in self.db["vehicles"]:
                if backend_app.normalize_plate(v["vehicle_no"]) == target:
                    u = umap[v["user_id"]]
                    row = dict(v)
                    row.update({
                        "driver_name": u["name"],
                        "driver_phone": u["phone"],
                        "driver_identity_status": u["identity_status"],
                    })
                    self._results = [row]
                    return
            return
        if s.startswith("INSERT INTO vehicles"):
            if len(p) == 4:
                uid, vno, vtype, initial_approval = p
            else:
                uid, vno, vtype = p
                initial_approval = "approved"
            if any(backend_app.normalize_plate(v["vehicle_no"]) == backend_app.normalize_plate(vno) for v in self.db["vehicles"]):
                raise Exception("Duplicate entry for vehicle_no")
            nid = max((v["id"] for v in self.db["vehicles"]), default=0) + 1
            self.db["vehicles"].append({
                "id": nid,
                "user_id": int(uid),
                "vehicle_no": vno,
                "type": vtype,
                "wallet_balance": 0.0,
                "approval_status": initial_approval,
                "rejection_reason": None,
            })
            self.lastrowid = nid
            self.rowcount = 1
            return

        # QR Passes
        if s.startswith("INSERT INTO qr_passes"):
            jti, vno, exp = p
            self.db["qr_passes"].append({
                "jti": jti,
                "vehicle_no": vno,
                "expires_at": int(exp),
                "used_at": None,
                "verified_by": None,
            })
            self.rowcount = 1
            return
        if s.startswith("UPDATE qr_passes SET used_at = NOW(), verified_by = %s WHERE jti = %s AND vehicle_no = %s AND used_at IS NULL"):
            verifier, jti, target, now_ts = p
            for q in self.db["qr_passes"]:
                if q["jti"] == jti and q["vehicle_no"] == target and q["used_at"] is None and q["expires_at"] >= int(now_ts):
                    q["used_at"] = datetime.datetime.now(datetime.timezone.utc)
                    q["verified_by"] = verifier
                    self.rowcount = 1
                    return
            return

        # Documents
        if "SELECT doc_type, status, expiry_date FROM documents WHERE vehicle_id = %s" in s:
            vid = int(p[0])
            self._results = [
                {"doc_type": d["doc_type"], "status": d["status"], "expiry_date": d["expiry_date"]}
                for d in self.db["documents"]
                if d["vehicle_id"] == vid
            ]
            return
        if "SELECT doc_type as name, status, expiry_date as expiry, COALESCE(admin_status, 'approved') as admin_status FROM documents WHERE vehicle_id = %s" in s:
            vid = int(p[0])
            self._results = [
                {
                    "name": d["doc_type"],
                    "status": d["status"],
                    "expiry": d["expiry_date"],
                    "admin_status": d["admin_status"],
                }
                for d in self.db["documents"]
                if d["vehicle_id"] == vid
            ]
            return
        if "SELECT id, doc_type as name, from_date, status, expiry_date as expiry, file_path" in s:
            vid = int(p[0])
            self._results = [
                {
                    "id": d["id"],
                    "name": d["doc_type"],
                    "from_date": d["from_date"],
                    "status": d["status"],
                    "expiry": d["expiry_date"],
                    "file_path": d["file_path"],
                    "admin_status": d["admin_status"],
                    "rejection_reason": d["rejection_reason"],
                    "document_number": d["document_number"],
                }
                for d in self.db["documents"]
                if d["vehicle_id"] == vid
            ]
            return
        if "SELECT file_path, doc_type FROM documents WHERE id = %s" in s:
            did = int(p[0])
            self._results = [
                {"file_path": d["file_path"], "doc_type": d["doc_type"]}
                for d in self.db["documents"]
                if d["id"] == did
            ]
            return
        if s.startswith("SELECT id FROM documents WHERE vehicle_id = %s AND doc_type = %s"):
            vid, dtype = int(p[0]), p[1]
            self._results = [
                {"id": d["id"]}
                for d in self.db["documents"]
                if d["vehicle_id"] == vid and d["doc_type"] == dtype
            ]
            return
        if s.startswith("UPDATE documents SET from_date = %s, status = %s, expiry_date = %s"):
            fdate, st, edate, fpath, docnum, did = p
            for d in self.db["documents"]:
                if d["id"] == int(did):
                    d["from_date"] = fdate
                    d["status"] = st
                    d["expiry_date"] = edate
                    d["file_path"] = fpath
                    d["document_number"] = docnum
                    d["admin_status"] = "pending"
                    d["rejection_reason"] = None
                    self.rowcount = 1
            return
        if s.startswith("INSERT INTO documents"):
            if len(p) == 4:
                vid, dtype, st, edate = p
                fdate, fpath, docnum = None, None, None
            else:
                vid, dtype, fdate, st, edate, fpath, docnum = p
            nid = max((d["id"] for d in self.db["documents"]), default=100) + 1
            self.db["documents"].append({
                "id": nid,
                "vehicle_id": int(vid),
                "doc_type": dtype,
                "from_date": fdate,
                "status": st,
                "expiry_date": edate,
                "file_path": fpath,
                "admin_status": "pending",
                "rejection_reason": None,
                "document_number": docnum,
            })
            self.lastrowid = nid
            self.rowcount = 1
            return

        # Trips & Analytics
        if "FROM trips WHERE vehicle_id = %s ORDER BY created_at DESC" in s:
            vid = int(p[0])
            rows = sorted((t for t in self.db["trips"] if t["vehicle_id"] == vid), key=lambda x: x["created_at"], reverse=True)
            self._results = [dict(r) for r in rows]
            return
        if s.startswith("INSERT INTO trips"):
            vid, st_loc, en_loc, tot = p
            nid = max((t["id"] for t in self.db["trips"]), default=200) + 1
            self.db["trips"].append({
                "id": nid,
                "vehicle_id": int(vid),
                "start_location": st_loc,
                "end_location": en_loc,
                "total_tax": float(tot),
                "created_at": datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None),
            })
            self.lastrowid = nid
            self.rowcount = 1
            return
        if "FROM trips WHERE vehicle_id = %s AND created_at >=" in s:
            vid, win = int(p[0]), p[1]
            buckets = {}
            for t in self.db["trips"]:
                if t["vehicle_id"] == vid and t["created_at"].date() >= win:
                    key = (t["created_at"].year, t["created_at"].month)
                    buckets[key] = buckets.get(key, 0.0) + float(t["total_tax"])
            self._results = [{"y_idx": y, "m_idx": m, "total": tot} for (y, m), tot in buckets.items()]
            return

        # Wallet & Transactions & Payment Orders
        if "SELECT id, wallet_balance FROM vehicles WHERE REPLACE(UPPER(vehicle_no), ' ', '') = %s" in s:
            target = p[0]
            self._results = [
                {"id": v["id"], "wallet_balance": v["wallet_balance"]}
                for v in self.db["vehicles"]
                if backend_app.normalize_plate(v["vehicle_no"]) == target
            ]
            return
        if "SELECT wallet_balance FROM vehicles WHERE id = %s" in s:
            vid = int(p[0])
            self._results = [{"wallet_balance": v["wallet_balance"]} for v in self.db["vehicles"] if v["id"] == vid]
            return
        if "SELECT amount, type, description, created_at FROM transactions WHERE vehicle_id = %s ORDER BY created_at DESC LIMIT 20" in s:
            vid = int(p[0])
            rows = sorted((t for t in self.db["transactions"] if t["vehicle_id"] == vid), key=lambda x: x["created_at"], reverse=True)[:20]
            self._results = [dict(r) for r in rows]
            return
        if "SELECT created_at, amount, description FROM transactions WHERE vehicle_id = %s AND type='debit'" in s:
            vid = int(p[0])
            rows = sorted((t for t in self.db["transactions"] if t["vehicle_id"] == vid and t["type"] == "debit"), key=lambda x: x["created_at"], reverse=True)[:5]
            self._results = [dict(r) for r in rows]
            return
        if "SELECT SUM(amount) as total, MONTH(created_at) as m_idx, YEAR(created_at) as y_idx FROM transactions" in s:
            vid, win = int(p[0]), p[1]
            buckets = {}
            for t in self.db["transactions"]:
                if t["vehicle_id"] == vid and t["type"] == "debit" and t["created_at"].date() >= win:
                    key = (t["created_at"].year, t["created_at"].month)
                    buckets[key] = buckets.get(key, 0.0) + float(t["amount"])
            self._results = [{"total": tot, "m_idx": m, "y_idx": y} for (y, m), tot in buckets.items()]
            return
        if "FROM transactions WHERE vehicle_id = %s AND type = 'debit' AND created_at >=" in s:
            vid, win = int(p[0]), p[1]
            buckets = {}
            for t in self.db["transactions"]:
                if t["vehicle_id"] == vid and t["type"] == "debit" and t["created_at"].date() >= win:
                    key = (t["created_at"].year, t["created_at"].month)
                    buckets[key] = buckets.get(key, 0.0) + float(t["amount"])
            self._results = [{"y_idx": y, "m_idx": m, "total": tot} for (y, m), tot in buckets.items()]
            return
        if s.startswith("SELECT id FROM transactions WHERE vehicle_id = %s AND idempotency_key = %s"):
            vid, ikey = int(p[0]), p[1]
            self._results = [{"id": t["id"]} for t in self.db["transactions"] if t["vehicle_id"] == vid and t["idempotency_key"] == ikey]
            return
        if s.startswith("UPDATE vehicles SET wallet_balance = wallet_balance + %s WHERE id = %s"):
            amt, vid = float(p[0]), int(p[1])
            for v in self.db["vehicles"]:
                if v["id"] == vid:
                    v["wallet_balance"] = round(float(v["wallet_balance"]) + amt, 2)
                    self.rowcount = 1
            return
        if s.startswith("UPDATE vehicles SET wallet_balance = wallet_balance - %s WHERE id = %s AND wallet_balance >= %s"):
            amt, vid, req_amt = float(p[0]), int(p[1]), float(p[2])
            for v in self.db["vehicles"]:
                if v["id"] == vid and float(v["wallet_balance"]) >= req_amt:
                    v["wallet_balance"] = round(float(v["wallet_balance"]) - amt, 2)
                    self.rowcount = 1
            return
        if s.startswith("INSERT INTO transactions"):
            if "'credit'" in s and len(p) == 3:
                vid, amt, ikey = int(p[0]), float(p[1]), p[2]
                desc = "Demo Ledger Credit (Simulated)"
                ttype = "credit"
            elif "'credit'" in s:
                vid, amt, desc, ikey = int(p[0]), float(p[1]), p[2], p[3]
                ttype = "credit"
            else:
                vid, amt, desc, ikey = int(p[0]), float(p[1]), p[2], p[3]
                ttype = "debit"
            nid = max((t["id"] for t in self.db["transactions"]), default=300) + 1
            self.db["transactions"].append({
                "id": nid,
                "vehicle_id": vid,
                "amount": amt,
                "type": ttype,
                "description": desc,
                "idempotency_key": ikey,
                "created_at": datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None),
            })
            self.lastrowid = nid
            self.rowcount = 1
            return
        if s.startswith("INSERT INTO payment_orders"):
            oid, vid, amt = p
            self.db["payment_orders"].append({
                "id": len(self.db["payment_orders"]) + 1,
                "order_id": oid,
                "vehicle_id": int(vid),
                "amount": float(amt),
                "status": "created",
                "payment_id": None,
            })
            self.rowcount = 1
            return
        if "FROM payment_orders WHERE order_id = %s" in s:
            oid = p[0]
            self._results = [dict(o) for o in self.db["payment_orders"] if o["order_id"] == oid]
            return
        if s.startswith("UPDATE payment_orders SET status = %s, payment_id = %s WHERE id = %s"):
            st, pid, oid = p
            for o in self.db["payment_orders"]:
                if o["id"] == int(oid):
                    o["status"] = st
                    o["payment_id"] = pid
                    self.rowcount = 1
            return

        # Tax calculator optional DB check
        if "SELECT tax_amount FROM tax_rates WHERE state_name = %s AND vehicle_type = %s" in s:
            sname, vtype = p
            self._results = [
                {"tax_amount": r["tax_amount"]}
                for r in self.db["tax_rates"]
                if r["state_name"] == sname and r["vehicle_type"] == vtype
            ]
            return

        # Admin routes
        if "SELECT id, COALESCE(approval_status, 'approved') as approval_status FROM vehicles" in s:
            self._results = [{"id": v["id"], "approval_status": v["approval_status"]} for v in self.db["vehicles"]]
            return
        if "SELECT COUNT(*) as count FROM users" in s:
            self._results = [{"count": len(self.db["users"])}]
            return
        if "SELECT id, status, expiry_date, COALESCE(admin_status, 'approved') as admin_status FROM documents" in s:
            self._results = [
                {"id": d["id"], "status": d["status"], "expiry_date": d["expiry_date"], "admin_status": d["admin_status"]}
                for d in self.db["documents"]
            ]
            return
        if "FROM audit_logs ORDER BY created_at DESC LIMIT 8" in s:
            self._results = [dict(a) for a in reversed(self.db["audit_logs"])][:8]
            return
        if "FROM audit_logs ORDER BY created_at DESC LIMIT 50" in s:
            self._results = [dict(a) for a in reversed(self.db["audit_logs"])][:50]
            return
        if "ORDER BY v.id DESC LIMIT 6" in s:
            umap = {u["id"]: u for u in self.db["users"]}
            for v in sorted(self.db["vehicles"], key=lambda x: x["id"], reverse=True)[:6]:
                u = umap[v["user_id"]]
                self._results.append({
                    "vehicle_no": v["vehicle_no"],
                    "type": v["type"],
                    "driver_name": u["name"],
                    "driver_phone": u["phone"],
                    "approval_status": v["approval_status"],
                    "rejection_reason": v.get("rejection_reason"),
                })
            return
        if "FROM vehicles v JOIN users u ON v.user_id = u.id ORDER BY v.id DESC" in s:
            umap = {u["id"]: u for u in self.db["users"]}
            for v in sorted(self.db["vehicles"], key=lambda x: x["id"], reverse=True):
                u = umap[v["user_id"]]
                vdocs = [d for d in self.db["documents"] if d["vehicle_id"] == v["id"]]
                self._results.append({
                    "id": v["id"],
                    "vehicle_no": v["vehicle_no"],
                    "type": v["type"],
                    "driver_name": u["name"],
                    "driver_phone": u["phone"],
                    "approval_status": v["approval_status"],
                    "rejection_reason": v.get("rejection_reason"),
                    "identity_status": u.get("identity_status", "verified"),
                    "doc_count": len(vdocs),
                    "approved_doc_count": sum(1 for d in vdocs if d.get("admin_status") == "approved"),
                    "pending_doc_count": sum(1 for d in vdocs if d.get("admin_status") == "pending"),
                })
            return
        if "SELECT id, vehicle_no, COALESCE(approval_status, 'approved') as approval_status FROM vehicles WHERE REPLACE(UPPER(vehicle_no), ' ', '') = %s" in s:
            target = p[0]
            self._results = [
                {"id": v["id"], "vehicle_no": v["vehicle_no"], "approval_status": v["approval_status"]}
                for v in self.db["vehicles"]
                if backend_app.normalize_plate(v["vehicle_no"]) == target
            ]
            return
        if s.startswith("UPDATE vehicles SET approval_status = %s, rejection_reason = %s WHERE id = %s"):
            st, reason, vid = p
            for v in self.db["vehicles"]:
                if v["id"] == int(vid):
                    v["approval_status"] = st
                    v["rejection_reason"] = reason
                    self.rowcount = 1
            return
        if "FROM documents d JOIN vehicles v ON d.vehicle_id = v.id JOIN users u ON v.user_id = u.id ORDER BY d.id DESC" in s:
            vmap = {v["id"]: v for v in self.db["vehicles"]}
            umap = {u["id"]: u for u in self.db["users"]}
            for d in sorted(self.db["documents"], key=lambda x: x["id"], reverse=True):
                v = vmap[d["vehicle_id"]]
                u = umap[v["user_id"]]
                self._results.append({
                    "id": d["id"],
                    "vehicle_id": d["vehicle_id"],
                    "vehicle_no": v["vehicle_no"],
                    "vehicle_type": v["type"],
                    "driver_name": u["name"],
                    "driver_phone": u["phone"],
                    "name": d["doc_type"],
                    "from_date": d["from_date"],
                    "status": d["status"],
                    "expiry": d["expiry_date"],
                    "file_path": d["file_path"],
                    "admin_status": d["admin_status"],
                    "rejection_reason": d["rejection_reason"],
                })
            return
        if "FROM documents d LEFT JOIN vehicles v ON d.vehicle_id = v.id WHERE d.id = %s" in s:
            did = int(p[0])
            vmap = {v["id"]: v for v in self.db["vehicles"]}
            for d in self.db["documents"]:
                if d["id"] == did:
                    v = vmap.get(d["vehicle_id"], {})
                    self._results = [{
                        "id": d["id"],
                        "doc_type": d["doc_type"],
                        "expiry_date": d["expiry_date"],
                        "status": d["status"],
                        "admin_status": d["admin_status"],
                        "vehicle_no": v.get("vehicle_no"),
                    }]
                    return
            return
        if s.startswith("UPDATE documents SET admin_status = 'approved', status = %s, rejection_reason = NULL WHERE id = %s"):
            val, did = p
            for d in self.db["documents"]:
                if d["id"] == int(did):
                    d["admin_status"] = "approved"
                    d["status"] = val
                    d["rejection_reason"] = None
                    self.rowcount = 1
            return
        if s.startswith("UPDATE documents SET admin_status = 'rejected', status = %s, rejection_reason = %s WHERE id = %s"):
            val, reason, did = p
            for d in self.db["documents"]:
                if d["id"] == int(did):
                    d["admin_status"] = "rejected"
                    d["status"] = val
                    d["rejection_reason"] = reason
                    self.rowcount = 1
            return
        if "SELECT id, state_name, vehicle_type, tax_amount FROM tax_rates ORDER BY state_name ASC, vehicle_type ASC" in s:
            self._results = [dict(r) for r in sorted(self.db["tax_rates"], key=lambda x: (x["state_name"], x["vehicle_type"]))]
            return
        if "SELECT id FROM tax_rates WHERE state_name = %s AND vehicle_type = %s" in s:
            st_name, vtype = p
            self._results = [{"id": r["id"]} for r in self.db["tax_rates"] if r["state_name"] == st_name and r["vehicle_type"] == vtype]
            return
        if s.startswith("UPDATE tax_rates SET tax_amount = %s WHERE id = %s"):
            amt, tid = float(p[0]), int(p[1])
            for r in self.db["tax_rates"]:
                if r["id"] == tid:
                    r["tax_amount"] = amt
                    self.rowcount = 1
            return
        if s.startswith("INSERT INTO tax_rates"):
            st_name, vtype, amt = p[0], p[1], float(p[2])
            nid = max((r["id"] for r in self.db["tax_rates"]), default=0) + 1
            self.db["tax_rates"].append({"id": nid, "state_name": st_name, "vehicle_type": vtype, "tax_amount": amt})
            self.rowcount = 1
            return
        if s.startswith("INSERT INTO audit_logs"):
            nid = len(self.db["audit_logs"]) + 1
            if "ADMIN_LOGIN" in s:
                aid, aname, tid = p
                self.db["audit_logs"].append({
                    "id": nid, "admin_id": aid, "admin_name": aname,
                    "action": "ADMIN_LOGIN", "target_type": "system",
                    "target_id": tid, "details": "Administrative session authenticated",
                    "created_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
                })
            elif "'tax_rate'" in s:
                aname, tid, det = p
                self.db["audit_logs"].append({
                    "id": nid, "admin_id": 1, "admin_name": aname,
                    "action": "TAX_RATE_UPDATE", "target_type": "tax_rate",
                    "target_id": tid, "details": det,
                    "created_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
                })
            elif "'user'" in s:
                aid, aname, tid = p
                self.db["audit_logs"].append({
                    "id": nid, "admin_id": aid, "admin_name": aname,
                    "action": "DRIVER_PASSWORD_ENROLL", "target_type": "user",
                    "target_id": tid, "details": "Enrolled driver password",
                    "created_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
                })
            else:
                aid, aname, action, tid, det = p
                ttype = "vehicle" if "'vehicle'" in s else ("document" if "'document'" in s else "system")
                self.db["audit_logs"].append({
                    "id": nid, "admin_id": aid, "admin_name": aname,
                    "action": action, "target_type": ttype,
                    "target_id": tid, "details": det,
                    "created_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
                })
            self.rowcount = 1
            return

    def fetchall(self):
        return list(self._results)

    def fetchone(self):
        return self._results[0] if self._results else None

    def close(self):
        pass


class MockConnection:
    def __init__(self, state: dict, lock: threading.RLock):
        self.db = state
        self.lock = lock

    def cursor(self, dictionary=False):
        return MockCursor(self.db, self.lock)

    def start_transaction(self):
        pass

    def commit(self):
        pass

    def rollback(self):
        pass

    def close(self):
        pass


def install_mock_db(state: dict | None = None) -> tuple[dict, threading.RLock]:
    db_state = state if state is not None else build_synthetic_db_state()
    lock = threading.RLock()
    backend_app.get_db_connection = lambda: MockConnection(db_state, lock)
    tax_calculator.get_db_connection = lambda: MockConnection(db_state, lock)
    return db_state, lock


class LiveMockBackendServer:
    """Runs the real Flask app backed by thread-safe in-memory state on 127.0.0.1."""

    def __init__(self, host: str = "127.0.0.1", port: int = 5000):
        self.host = host
        self.port = port
        self.state, _ = install_mock_db()
        self.server = make_server(host, port, backend_app.app, threaded=True)
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)

    def start(self) -> "LiveMockBackendServer":
        self.thread.start()
        return self

    def stop(self) -> None:
        self.server.shutdown()
        self.server.server_close()


if __name__ == "__main__":
    import signal
    import time

    srv = LiveMockBackendServer().start()
    print(f"BorderPass mock-DB Flask test server listening on http://{srv.host}:{srv.port}", flush=True)
    stop_flag = False

    def _sig(_signum, _frame):
        global stop_flag
        stop_flag = True

    signal.signal(signal.SIGINT, _sig)
    signal.signal(signal.SIGTERM, _sig)
    while not stop_flag:
        time.sleep(0.5)
    srv.stop()
