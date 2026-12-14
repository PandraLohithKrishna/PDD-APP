#!/usr/bin/env python3
"""Seed an isolated synthetic MySQL database for live Appium E2E tests.

Reads test credentials exclusively from protected environment variables
(BP_TEST_DRIVER_PHONE, BP_TEST_DRIVER_PASSWORD, BP_TEST_DRIVER_VEHICLE,
BP_TEST_PENDING_VEHICLE, BP_TEST_ADMIN_USERNAME, BP_TEST_ADMIN_PASSWORD)
and refuses to run against non-local database hosts unless
--allow-remote-staging is explicitly supplied.
"""

import argparse
import os
import sys
import mysql.connector
from werkzeug.security import generate_password_hash


LOCAL_DB_HOSTS = {"localhost", "127.0.0.1", "::1", "mysql"}


def main() -> int:
    parser = argparse.ArgumentParser(description="Seed isolated E2E test fixtures.")
    parser.add_argument(
        "--allow-remote-staging",
        action="store_true",
        help="Explicitly allow non-local isolated staging database host.",
    )
    args = parser.parse_args()

    db_host = os.environ.get("DB_HOST", "127.0.0.1").strip()
    if not args.allow_remote_staging and db_host.lower() not in LOCAL_DB_HOSTS:
        print(
            f"REFUSING to seed non-local DB host '{db_host}' without --allow-remote-staging.",
            file=sys.stderr,
        )
        return 2

    required_vars = [
        "BP_TEST_DRIVER_PHONE",
        "BP_TEST_DRIVER_PASSWORD",
        "BP_TEST_ADMIN_USERNAME",
        "BP_TEST_ADMIN_PASSWORD",
    ]
    missing = [name for name in required_vars if not os.environ.get(name, "").strip()]
    if missing:
        print(
            "Missing required E2E environment variables: " + ", ".join(missing),
            file=sys.stderr,
        )
        return 1

    driver_phone = "".join(ch for ch in os.environ["BP_TEST_DRIVER_PHONE"] if ch.isdigit())[-10:]
    driver_password = os.environ["BP_TEST_DRIVER_PASSWORD"]
    driver_vehicle = (os.environ.get("BP_TEST_DRIVER_VEHICLE") or "").strip().upper() or "GJ 08 AS 5432"
    pending_vehicle = (os.environ.get("BP_TEST_PENDING_VEHICLE") or "").strip().upper() or "KA 05 TP 2026"
    if driver_vehicle == pending_vehicle:
        print(
            f"Driver vehicle '{driver_vehicle}' and pending vehicle '{pending_vehicle}' must be distinct.",
            file=sys.stderr,
        )
        return 1
    admin_username = os.environ["BP_TEST_ADMIN_USERNAME"].strip()
    admin_password = os.environ["BP_TEST_ADMIN_PASSWORD"]

    conn = mysql.connector.connect(
        host=db_host,
        port=int(os.environ.get("DB_PORT", "3306")),
        user=os.environ.get("DB_USER", "root"),
        password=os.environ.get("DB_PASSWORD", ""),
        database=os.environ.get("DB_NAME", "borderpass_db"),
    )
    cursor = conn.cursor(dictionary=True)
    try:
        # 1. Seed or update synthetic admin user from protected secret
        admin_hash = generate_password_hash(admin_password, method="pbkdf2:sha256:600000")
        cursor.execute("SELECT id FROM admins WHERE username = %s", (admin_username,))
        admin_row = cursor.fetchone()
        if admin_row:
            cursor.execute(
                "UPDATE admins SET password = %s, role = 'SUPER_ADMIN' WHERE id = %s",
                (admin_hash, admin_row["id"]),
            )
        else:
            cursor.execute(
                "INSERT INTO admins (username, email, password, role, name, department) "
                "VALUES (%s, %s, %s, 'SUPER_ADMIN', 'Synthetic CI RTO Officer', 'E2E Test Authority')",
                (admin_username, f"{admin_username}@test.borderpass.local", admin_hash),
            )

        # 2. Seed synthetic driver
        driver_hash = generate_password_hash(driver_password, method="pbkdf2:sha256:600000")
        cursor.execute("SELECT id FROM users WHERE phone = %s", (driver_phone,))
        user_row = cursor.fetchone()
        if user_row:
            user_id = user_row["id"]
            cursor.execute(
                "UPDATE users SET password_hash = %s, identity_status = 'verified' WHERE id = %s",
                (driver_hash, user_id),
            )
        else:
            cursor.execute(
                "INSERT INTO users (name, phone, password_hash, identity_status) "
                "VALUES ('Synthetic CI Driver', %s, %s, 'verified')",
                (driver_phone, driver_hash),
            )
            user_id = cursor.lastrowid

        # 3. Seed approved driver vehicle and pending review vehicle
        def ensure_vehicle(plate: str, vtype: str, approval_status: str) -> int:
            cursor.execute("SELECT id FROM vehicles WHERE vehicle_no = %s", (plate,))
            row = cursor.fetchone()
            if row:
                cursor.execute(
                    "UPDATE vehicles SET user_id = %s, type = %s, approval_status = %s, rejection_reason = NULL "
                    "WHERE id = %s",
                    (user_id, vtype, approval_status, row["id"]),
                )
                return row["id"]
            cursor.execute(
                "INSERT INTO vehicles (user_id, vehicle_no, type, wallet_balance, approval_status) "
                "VALUES (%s, %s, %s, 5000.00, %s)",
                (user_id, plate, vtype, approval_status),
            )
            return cursor.lastrowid

        driver_vid = ensure_vehicle(driver_vehicle, "Heavy Wheeler", "approved")
        pending_vid = ensure_vehicle(pending_vehicle, "Medium Wheeler", "pending")

        # 4. Seed synthetic documents (including accepted-expired + pending review cases)
        docs = [
            (driver_vid, "Vehicle RC", "2024-01-01", "valid", "2030-12-31", "approved"),
            (driver_vid, "Insurance Policy", "2023-01-01", "expired", "2024-01-01", "approved"),
            (driver_vid, "National Permit", "2025-01-01", "valid", "2030-06-30", "approved"),
            (driver_vid, "Pollution Under Control (PUC)", "2025-01-01", "valid", "2029-12-31", "pending"),
            (pending_vid, "Fitness Certificate", "2025-01-01", "valid", "2029-12-31", "pending"),
        ]
        for vid, doc_type, from_d, status, exp_d, admin_status in docs:
            cursor.execute(
                "SELECT id FROM documents WHERE vehicle_id = %s AND doc_type = %s",
                (vid, doc_type),
            )
            d_row = cursor.fetchone()
            if not d_row:
                cursor.execute(
                    "INSERT INTO documents (vehicle_id, doc_type, from_date, status, expiry_date, admin_status) "
                    "VALUES (%s, %s, %s, %s, %s, %s)",
                    (vid, doc_type, from_d, status, exp_d, admin_status),
                )

        # 5. Seed synthetic trip record for Transit Ledger E2E tests
        cursor.execute("SELECT id FROM trips WHERE vehicle_id = %s LIMIT 1", (driver_vid,))
        if not cursor.fetchone():
            cursor.execute(
                "INSERT INTO trips (vehicle_id, start_location, end_location, total_tax) "
                "VALUES (%s, 'Gujarat', 'Maharashtra', 2800.00)",
                (driver_vid,),
            )

        conn.commit()
        print(
            f"Seeded isolated synthetic test data on {db_host}: driver_vehicle={driver_vehicle}, "
            f"pending_vehicle={pending_vehicle}, docs={len(docs)}."
        )
        return 0
    finally:
        cursor.close()
        conn.close()


if __name__ == "__main__":
    raise SystemExit(main())
