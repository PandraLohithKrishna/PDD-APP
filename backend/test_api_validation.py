import datetime
import unittest
from unittest.mock import patch

import app as backend_app
import tax_calculator


class BackendValidationAndRouteTestCase(unittest.TestCase):
    def setUp(self):
        self.client = backend_app.app.test_client()
        self.db_patcher = patch.object(tax_calculator, "get_db_connection", return_value=None)
        self.db_patcher.start()

    def tearDown(self):
        self.db_patcher.stop()

    def test_route_analyze_covers_all_28_states_and_returns_valid_taxes(self):
        all_states = [s["name"] for s in backend_app.INDIAN_STATES]
        self.assertEqual(len(all_states), 28)

        res = self.client.post(
            "/api/route/analyze",
            json={"start": "Gujarat", "destination": "Maharashtra", "truckType": "Heavy Wheeler"},
        )
        self.assertEqual(res.status_code, 200)
        body = res.get_json()
        self.assertEqual(body["status"], "success")
        self.assertGreater(body["total_tax"], 0)
        self.assertGreaterEqual(len(body["route"]["states"]), 2)
        self.assertGreaterEqual(len(body["tax_breakdown"]), 1)

        for idx, origin in enumerate(all_states):
            dest = all_states[(idx + 3) % len(all_states)]
            r = self.client.post(
                "/api/route/analyze",
                json={"start": origin, "destination": dest, "truckType": "Medium Wheeler"},
            )
            self.assertEqual(r.status_code, 200, f"Failed corridor {origin} -> {dest}")
            self.assertEqual(r.get_json()["status"], "success")

    def test_route_analyze_rejects_invalid_and_missing_states(self):
        missing = self.client.post("/api/route/analyze", json={"start": "Gujarat"})
        self.assertEqual(missing.status_code, 400)

        invalid = self.client.post(
            "/api/route/analyze",
            json={"start": "' OR 1=1--", "destination": "Maharashtra"},
        )
        self.assertEqual(invalid.status_code, 400)
        self.assertEqual(invalid.get_json()["error"], "Invalid state names")

    def test_auth_login_and_signup_input_validation(self):
        bad_phone = self.client.post("/api/auth/login", json={"phone": "123", "password": "Password123"})
        self.assertEqual(bad_phone.status_code, 400)

        missing_pw = self.client.post("/api/auth/login", json={"phone": "9876543210", "password": ""})
        self.assertEqual(missing_pw.status_code, 400)

        weak_pw = self.client.post(
            "/api/auth/signup",
            json={
                "name": "Ravi",
                "phone": "9876543210",
                "password": "short",
                "vehicleNo": "MH 01 AB 1234",
            },
        )
        self.assertEqual(weak_pw.status_code, 400)

    def test_normalization_and_document_expiry_helpers(self):
        self.assertEqual(backend_app.normalize_phone("+91 98765-43210"), "9876543210")
        self.assertEqual(backend_app.normalize_plate("gj 08 as 5432"), "GJ08AS5432")
        self.assertEqual(backend_app.determine_document_status("2020-01-01"), "expired")
        future_valid = (datetime.date.today() + datetime.timedelta(days=120)).isoformat()
        self.assertEqual(backend_app.determine_document_status(future_valid), "valid")
        expiring_soon = (datetime.date.today() + datetime.timedelta(days=10)).isoformat()
        self.assertEqual(backend_app.determine_document_status(expiring_soon), "expiring")


if __name__ == "__main__":
    unittest.main()
