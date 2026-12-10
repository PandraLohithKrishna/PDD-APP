import os
import mysql.connector
from werkzeug.security import generate_password_hash


def seed():
    seed_pw = os.environ.get('DRIVER_SEED_PASSWORD', '').strip()
    if not seed_pw:
        print("Set DRIVER_SEED_PASSWORD env var to seed synthetic driver account cleanly.")
        return

    conn = mysql.connector.connect(
        host=os.environ.get('DB_HOST', 'localhost'),
        port=int(os.environ.get('DB_PORT', '3306')),
        user=os.environ.get('DB_USER', 'root'),
        password=os.environ.get('DB_PASSWORD', ''),
        database=os.environ.get('DB_NAME', 'borderpass_db'),
    )
    cursor = conn.cursor()

    pw_hash = generate_password_hash(seed_pw, method='pbkdf2:sha256:600000')
    cursor.execute("SELECT id FROM users WHERE phone = '9999999999'")
    user = cursor.fetchone()

    if not user:
        cursor.execute(
            "INSERT INTO users (name, phone, password_hash) VALUES ('Demo Driver', '9999999999', %s)",
            (pw_hash,),
        )
        user_id = cursor.lastrowid
    else:
        user_id = user[0]
        cursor.execute(
            "UPDATE users SET password_hash = COALESCE(password_hash, %s) WHERE id = %s",
            (pw_hash, user_id),
        )

    cursor.execute("SELECT id FROM vehicles WHERE vehicle_no = 'GJ 08 AS 5432'")
    vehicle = cursor.fetchone()

    if not vehicle:
        cursor.execute(
            "INSERT INTO vehicles (user_id, vehicle_no, type) VALUES (%s, 'GJ 08 AS 5432', 'Heavy Wheeler')",
            (user_id,),
        )
        vehicle_id = cursor.lastrowid
        docs = [
            (vehicle_id, 'Vehicle RC', 'valid', '2027-12-31', None),
            (vehicle_id, 'Insurance Policy', 'valid', '2027-12-31', None),
            (vehicle_id, 'National Permit', 'valid', '2027-12-31', None),
        ]
        cursor.executemany(
            "INSERT INTO documents (vehicle_id, doc_type, status, expiry_date, file_path) VALUES (%s, %s, %s, %s, %s)",
            docs,
        )

    conn.commit()
    cursor.close()
    conn.close()
    print("Seed completed without plaintext credentials.")


if __name__ == '__main__':
    seed()
