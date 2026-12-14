import unittest
from datetime import datetime, timezone
from unittest.mock import patch

import app as backend_app


class InMemoryCursor:
    def __init__(self, db_state):
        self.db = db_state
        self._results = []
        self.lastrowid = None
        self.rowcount = 0

    def execute(self, sql, params=None):
        norm_sql = ' '.join(sql.split())
        params = params or ()
        self._results = []
        self.rowcount = 0

        if norm_sql.startswith("SELECT id, jti FROM revoked_tokens") or "FROM revoked_tokens" in norm_sql:
            self._results = []
            return

        if "SELECT id, COALESCE(approval_status, 'approved') as approval_status FROM vehicles" in norm_sql:
            self._results = [
                {"id": v["id"], "approval_status": v["approval_status"]}
                for v in self.db["vehicles"]
            ]
            return

        if "SELECT COUNT(*) as count FROM users" in norm_sql:
            self._results = [{"count": len(self.db["users"])}]
            return

        if "SELECT id, status, expiry_date, COALESCE(admin_status, 'approved') as admin_status FROM documents" in norm_sql:
            self._results = [
                {
                    "id": d["id"],
                    "status": d["status"],
                    "expiry_date": d["expiry_date"],
                    "admin_status": d["admin_status"],
                }
                for d in self.db["documents"]
            ]
            return

        if "FROM audit_logs ORDER BY created_at DESC LIMIT 8" in norm_sql:
            self._results = list(reversed(self.db["audit_logs"]))[:8]
            return

        if "FROM audit_logs ORDER BY created_at DESC LIMIT 50" in norm_sql:
            self._results = list(reversed(self.db["audit_logs"]))[:50]
            return

        if "ORDER BY v.id DESC LIMIT 6" in norm_sql:
            users_by_id = {u["id"]: u for u in self.db["users"]}
            rows = []
            for v in sorted(self.db["vehicles"], key=lambda x: x["id"], reverse=True)[:6]:
                u = users_by_id[v["user_id"]]
                rows.append({
                    "vehicle_no": v["vehicle_no"],
                    "type": v["type"],
                    "driver_name": u["name"],
                    "driver_phone": u["phone"],
                    "approval_status": v["approval_status"],
                    "rejection_reason": v.get("rejection_reason"),
                })
            self._results = rows
            return

        if "FROM vehicles v JOIN users u ON v.user_id = u.id ORDER BY v.id DESC" in norm_sql:
            users_by_id = {u["id"]: u for u in self.db["users"]}
            rows = []
            for v in sorted(self.db["vehicles"], key=lambda x: x["id"], reverse=True):
                u = users_by_id[v["user_id"]]
                v_docs = [d for d in self.db["documents"] if d["vehicle_id"] == v["id"]]
                rows.append({
                    "id": v["id"],
                    "vehicle_no": v["vehicle_no"],
                    "type": v["type"],
                    "driver_name": u["name"],
                    "driver_phone": u["phone"],
                    "approval_status": v["approval_status"],
                    "rejection_reason": v.get("rejection_reason"),
                    "identity_status": u.get("identity_status", "verified"),
                    "doc_count": len(v_docs),
                    "approved_doc_count": sum(1 for d in v_docs if d.get("admin_status") == "approved"),
                    "pending_doc_count": sum(1 for d in v_docs if d.get("admin_status") == "pending"),
                })
            self._results = rows
            return

        if "SELECT id, vehicle_no, COALESCE(approval_status, 'approved') as approval_status FROM vehicles WHERE REPLACE(UPPER(vehicle_no), ' ', '') = %s" in norm_sql:
            target = params[0]
            self._results = [
                {
                    "id": v["id"],
                    "vehicle_no": v["vehicle_no"],
                    "approval_status": v["approval_status"],
                }
                for v in self.db["vehicles"]
                if backend_app.normalize_plate(v["vehicle_no"]) == target
            ]
            return

        if norm_sql.startswith("UPDATE vehicles SET approval_status = %s, rejection_reason = %s WHERE id = %s"):
            new_status, rej_reason, vid = params
            for v in self.db["vehicles"]:
                if v["id"] == vid:
                    v["approval_status"] = new_status
                    v["rejection_reason"] = rej_reason
                    self.rowcount = 1
            return

        if "FROM documents d JOIN vehicles v ON d.vehicle_id = v.id JOIN users u ON v.user_id = u.id ORDER BY d.id DESC" in norm_sql:
            vehicles_by_id = {v["id"]: v for v in self.db["vehicles"]}
            users_by_id = {u["id"]: u for u in self.db["users"]}
            rows = []
            for d in sorted(self.db["documents"], key=lambda x: x["id"], reverse=True):
                v = vehicles_by_id[d["vehicle_id"]]
                u = users_by_id[v["user_id"]]
                rows.append({
                    "id": d["id"],
                    "vehicle_id": d["vehicle_id"],
                    "vehicle_no": v["vehicle_no"],
                    "vehicle_type": v["type"],
                    "driver_name": u["name"],
                    "driver_phone": u["phone"],
                    "name": d["doc_type"],
                    "from_date": d.get("from_date"),
                    "status": d["status"],
                    "expiry": d["expiry_date"],
                    "file_path": d.get("file_path"),
                    "admin_status": d["admin_status"],
                    "rejection_reason": d.get("rejection_reason"),
                })
            self._results = rows
            return

        if "FROM documents d LEFT JOIN vehicles v ON d.vehicle_id = v.id WHERE d.id = %s" in norm_sql:
            doc_id = params[0]
            vehicles_by_id = {v["id"]: v for v in self.db["vehicles"]}
            for d in self.db["documents"]:
                if d["id"] == doc_id:
                    v = vehicles_by_id.get(d["vehicle_id"], {})
                    self._results = [{
                        "id": d["id"],
                        "doc_type": d["doc_type"],
                        "expiry_date": d["expiry_date"],
                        "status": d["status"],
                        "admin_status": d["admin_status"],
                        "vehicle_no": v.get("vehicle_no"),
                    }]
                    return
            self._results = []
            return

        if norm_sql.startswith("UPDATE documents SET admin_status = 'approved', status = %s, rejection_reason = NULL WHERE id = %s"):
            validity, doc_id = params
            for d in self.db["documents"]:
                if d["id"] == doc_id:
                    d["admin_status"] = "approved"
                    d["status"] = validity
                    d["rejection_reason"] = None
                    self.rowcount = 1
            return

        if norm_sql.startswith("UPDATE documents SET admin_status = 'rejected', status = %s, rejection_reason = %s WHERE id = %s"):
            validity, reason, doc_id = params
            for d in self.db["documents"]:
                if d["id"] == doc_id:
                    d["admin_status"] = "rejected"
                    d["status"] = validity
                    d["rejection_reason"] = reason
                    self.rowcount = 1
            return

        if norm_sql.startswith("INSERT INTO audit_logs"):
            admin_id, admin_name, action, target_type_or_fixed, *rest = self._parse_audit(norm_sql, params)
            next_id = len(self.db["audit_logs"]) + 1
            self.db["audit_logs"].append({
                "id": next_id,
                "admin_id": admin_id,
                "admin_name": admin_name,
                "action": action,
                "target_type": target_type_or_fixed,
                "target_id": rest[0],
                "details": rest[1],
                "created_at": datetime.now(timezone.utc).isoformat(),
            })
            self.lastrowid = next_id
            self.rowcount = 1
            return

        raise AssertionError(f"Unhandled test SQL: {norm_sql}")

    def _parse_audit(self, norm_sql, params):
        if "'document'" in norm_sql:
            admin_id, admin_name, action, target_id, details = params
            return admin_id, admin_name, action, "document", target_id, details
        if "'vehicle'" in norm_sql:
            admin_id, admin_name, action, target_id, details = params
            return admin_id, admin_name, action, "vehicle", target_id, details
        raise AssertionError(f"Unexpected audit SQL: {norm_sql}")

    def fetchall(self):
        return list(self._results)

    def fetchone(self):
        return self._results[0] if self._results else None

    def close(self):
        pass


class InMemoryConnection:
    def __init__(self, db_state):
        self.db = db_state

    def cursor(self, dictionary=False):
        return InMemoryCursor(self.db)

    def commit(self):
        pass

    def rollback(self):
        pass

    def close(self):
        pass


class AdminWorkflowTestCase(unittest.TestCase):
    def setUp(self):
        self.db_state = {
            "users": [
                {"id": 1, "name": "Ravi Kumar", "phone": "9876543210", "identity_status": "verified"},
                {"id": 2, "name": "Sita Devi", "phone": "9123456780", "identity_status": "verified"},
            ],
            "vehicles": [
                {
                    "id": 10,
                    "user_id": 1,
                    "vehicle_no": "GJ 08 AS 5432",
                    "type": "Heavy Wheeler",
                    "approval_status": "approved",
                    "rejection_reason": None,
                },
                {
                    "id": 11,
                    "user_id": 2,
                    "vehicle_no": "MH 01 AB 1234",
                    "type": "Medium Wheeler",
                    "approval_status": "pending",
                    "rejection_reason": None,
                },
                {
                    "id": 12,
                    "user_id": 2,
                    "vehicle_no": "RJ 14 CD 9999",
                    "type": "Light Wheeler",
                    "approval_status": "rejected",
                    "rejection_reason": "Chassis mismatch",
                },
            ],
            "documents": [
                {
                    "id": 101,
                    "vehicle_id": 10,
                    "doc_type": "Vehicle RC",
                    "from_date": "2025-01-01",
                    "expiry_date": "2030-12-31",
                    "status": "valid",
                    "file_path": "uploads/rc.pdf",
                    "admin_status": "pending",
                    "rejection_reason": None,
                },
                {
                    "id": 102,
                    "vehicle_id": 10,
                    "doc_type": "Insurance Policy",
                    "from_date": "2023-01-01",
                    "expiry_date": "2024-01-01",
                    "status": "valid",  # Stale DB status; must still evaluate as expired
                    "file_path": "uploads/ins_old.pdf",
                    "admin_status": "pending",
                    "rejection_reason": None,
                },
                {
                    "id": 103,
                    "vehicle_id": 11,
                    "doc_type": "Fitness Certificate",
                    "from_date": "2023-01-01",
                    "expiry_date": "2024-05-01",
                    "status": "invalid",  # Previously rejected; must still count as expired
                    "file_path": "uploads/fit_old.pdf",
                    "admin_status": "rejected",
                    "rejection_reason": "Expired fitness disc",
                },
                {
                    "id": 104,
                    "vehicle_id": 11,
                    "doc_type": "National Permit",
                    "from_date": None,
                    "expiry_date": "Not Uploaded",
                    "status": "invalid",
                    "file_path": None,
                    "admin_status": "approved",
                    "rejection_reason": None,
                },
            ],
            "audit_logs": [],
        }

        self.client = backend_app.app.test_client()
        self.admin_token = backend_app.issue_admin_token({
            "id": 7,
            "username": "rto_chief",
            "role": "SUPER_ADMIN",
            "name": "Officer Rao",
            "department": "MoRTH",
        })
        self.driver_token = backend_app.issue_driver_token(1, "9876543210", "Ravi Kumar")

        self.patcher = patch.object(
            backend_app,
            "get_db_connection",
            side_effect=lambda: InMemoryConnection(self.db_state),
        )
        self.patcher.start()

    def tearDown(self):
        self.patcher.stop()

    def test_admin_endpoints_reject_unauthenticated_and_driver_tokens(self):
        driver_headers = {"Authorization": f"Bearer {self.driver_token}"}
        endpoints = [
            ("GET", "/api/admin/dashboard/stats", None),
            ("GET", "/api/admin/vehicles/all", None),
            ("POST", "/api/admin/vehicles/MH%2001%20AB%201234/action", {"action": "approve"}),
            ("GET", "/api/admin/documents", None),
            ("POST", "/api/admin/documents/101/action", {"action": "approve"}),
        ]
        for method, url, payload in endpoints:
            res_anon = self.client.open(url, method=method, json=payload)
            self.assertEqual(res_anon.status_code, 401, f"Anon should get 401 on {url}")

            res_drv = self.client.open(url, method=method, headers=driver_headers, json=payload)
            self.assertEqual(res_drv.status_code, 401, f"Driver should get 401 on {url}")

    def test_dashboard_stats_reflect_actual_db_counts_without_double_counting(self):
        res = self.client.get(
            "/api/admin/dashboard/stats",
            headers={"Authorization": f"Bearer {self.admin_token}"},
        )
        self.assertEqual(res.status_code, 200)
        stats = res.get_json()["stats"]
        self.assertEqual(stats["total_vehicles"], 3)
        self.assertEqual(stats["pending_vehicle_approvals"], 1)
        self.assertEqual(stats["approved_vehicles"], 1)
        self.assertEqual(stats["rejected_vehicles"], 1)
        self.assertEqual(stats["pending_document_approvals"], 2)
        # Docs 102 and 103 have past dates; unuploaded doc 104 stays 'invalid' and is not counted as expired.
        self.assertEqual(stats["expired_documents"], 2)

    def test_fleet_approve_reject_persistence_audit_and_duplicate_guard(self):
        headers = {"Authorization": f"Bearer {self.admin_token}"}

        # Reject pending vehicle with custom reason
        rej = self.client.post(
            "/api/admin/vehicles/MH%2001%20AB%201234/action",
            headers=headers,
            json={"action": "reject", "remarks": "Invalid chassis certificate"},
        )
        self.assertEqual(rej.status_code, 200)
        self.assertEqual(rej.get_json()["approval_status"], "rejected")
        self.assertEqual(rej.get_json()["rejection_reason"], "Invalid chassis certificate")

        # Duplicate identical reject -> 409 conflict
        dup = self.client.post(
            "/api/admin/vehicles/MH%2001%20AB%201234/action",
            headers=headers,
            json={"action": "reject", "remarks": "Invalid chassis certificate"},
        )
        self.assertEqual(dup.status_code, 409)

        # Approve now clears rejection_reason and writes audit entry under verified admin token
        app_res = self.client.post(
            "/api/admin/vehicles/MH%2001%20AB%201234/action",
            headers=headers,
            json={"action": "approve"},
        )
        self.assertEqual(app_res.status_code, 200)

        vehicles_res = self.client.get("/api/admin/vehicles/all", headers=headers)
        mh = next(v for v in vehicles_res.get_json()["vehicles"] if v["vehicle_no"] == "MH 01 AB 1234")
        self.assertEqual(mh["approval_status"], "approved")
        self.assertIsNone(mh["rejection_reason"])

        self.assertEqual(len(self.db_state["audit_logs"]), 2)
        self.assertEqual(self.db_state["audit_logs"][0]["admin_id"], 7)
        self.assertEqual(self.db_state["audit_logs"][0]["admin_name"], "Officer Rao")
        self.assertEqual(self.db_state["audit_logs"][0]["action"], "VEHICLE_REJECT")
        self.assertEqual(self.db_state["audit_logs"][1]["action"], "VEHICLE_APPROVE")

        # Unknown vehicle returns 404
        missing = self.client.post(
            "/api/admin/vehicles/ZZ%2099%20ZZ%200000/action",
            headers=headers,
            json={"action": "approve"},
        )
        self.assertEqual(missing.status_code, 404)

    def test_document_review_preserves_expired_validity_and_logs_audit(self):
        headers = {"Authorization": f"Bearer {self.admin_token}"}

        # Approve valid doc 101 -> valid + approved
        ok_res = self.client.post(
            "/api/admin/documents/101/action",
            headers=headers,
            json={"action": "approve"},
        )
        self.assertEqual(ok_res.status_code, 200)
        self.assertEqual(ok_res.get_json()["admin_status"], "approved")
        self.assertEqual(ok_res.get_json()["document_status"], "valid")

        # Approve expired doc 102 -> admin_status becomes 'approved' ONLY, validity remains 'expired'
        exp_res = self.client.post(
            "/api/admin/documents/102/action",
            headers=headers,
            json={"action": "approve"},
        )
        self.assertEqual(exp_res.status_code, 200)
        self.assertEqual(exp_res.get_json()["admin_status"], "approved")
        self.assertEqual(exp_res.get_json()["document_status"], "expired")

        # Reject doc 101 with reason -> admin_status becomes 'rejected' with saved reason
        rej_res = self.client.post(
            "/api/admin/documents/101/action",
            headers=headers,
            json={"action": "reject", "rejectionReason": "Blurry RC scan"},
        )
        self.assertEqual(rej_res.status_code, 200)
        self.assertEqual(rej_res.get_json()["admin_status"], "rejected")
        self.assertEqual(rej_res.get_json()["rejection_reason"], "Blurry RC scan")

        # Duplicate reject -> 409
        dup_res = self.client.post(
            "/api/admin/documents/101/action",
            headers=headers,
            json={"action": "reject", "rejectionReason": "Blurry RC scan"},
        )
        self.assertEqual(dup_res.status_code, 409)

        # Rejecting expired doc 102 records reason while preserving validity='expired'
        exp_rej = self.client.post(
            "/api/admin/documents/102/action",
            headers=headers,
            json={"action": "reject", "rejectionReason": "Policy past expiry date"},
        )
        self.assertEqual(exp_rej.status_code, 200)
        self.assertEqual(exp_rej.get_json()["admin_status"], "rejected")
        self.assertEqual(exp_rej.get_json()["document_status"], "expired")
        self.assertEqual(exp_rej.get_json()["rejection_reason"], "Policy past expiry date")

        # Stats still report 2 expired documents and 0 pending documents
        stats = self.client.get("/api/admin/dashboard/stats", headers=headers).get_json()["stats"]
        self.assertEqual(stats["pending_document_approvals"], 0)
        self.assertEqual(stats["expired_documents"], 2)

        # Audit logs recorded every document decision
        actions = [log["action"] for log in self.db_state["audit_logs"]]
        self.assertEqual(
            actions,
            ["DOCUMENT_APPROVE", "DOCUMENT_APPROVE", "DOCUMENT_REJECT", "DOCUMENT_REJECT"],
        )


if __name__ == "__main__":
    unittest.main()
