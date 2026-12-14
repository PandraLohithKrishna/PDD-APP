import os
import mysql.connector
from werkzeug.security import generate_password_hash


def _column_exists(cursor, table_name, col_name):
    cursor.execute(f"SHOW COLUMNS FROM `{table_name}` LIKE %s", (col_name,))
    return len(cursor.fetchall()) > 0


def _index_exists(cursor, table_name, index_name):
    cursor.execute(f"SHOW INDEX FROM `{table_name}` WHERE Key_name = %s", (index_name,))
    return len(cursor.fetchall()) > 0


def run_migrations():
    host = os.environ.get('DB_HOST', 'localhost')
    port = int(os.environ.get('DB_PORT', '3306'))
    user = os.environ.get('DB_USER', 'root')
    password = os.environ.get('DB_PASSWORD', '')
    db_name = os.environ.get('DB_NAME', 'borderpass_db')

    conn = None
    cursor = None
    try:
        conn = mysql.connector.connect(
            host=host,
            port=port,
            user=user,
            password=password,
            database=db_name,
        )
        cursor = conn.cursor(buffered=True)

        # 1. Admins Table
        cursor.execute('''
            CREATE TABLE IF NOT EXISTS admins (
                id INT AUTO_INCREMENT PRIMARY KEY,
                username VARCHAR(50) UNIQUE NOT NULL,
                email VARCHAR(100),
                password VARCHAR(255) NOT NULL,
                role VARCHAR(50) DEFAULT 'SUPER_ADMIN',
                name VARCHAR(100) NOT NULL,
                department VARCHAR(100),
                created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
            )
        ''')

        initial_admin_pw = os.environ.get('ADMIN_INITIAL_PASSWORD', '').strip()
        cursor.execute("SELECT id FROM admins WHERE username = 'admin'")
        if not cursor.fetchone():
            if initial_admin_pw:
                pw_hash = generate_password_hash(initial_admin_pw, method='pbkdf2:sha256:600000')
                cursor.execute('''
                    INSERT INTO admins (username, email, password, role, name, department)
                    VALUES ('admin', 'admin@borderpass.gov.in', %s, 'SUPER_ADMIN', 'Central RTO Director', 'MoRTH Interstate Enforcement')
                ''', (pw_hash,))
                print("Seeded admin account from ADMIN_INITIAL_PASSWORD.")
            else:
                print("Skipping admin seed: set ADMIN_INITIAL_PASSWORD env var to create initial admin.")
        else:
            print("Admin account already present.")

        # 2. Audit Logs Table
        cursor.execute('''
            CREATE TABLE IF NOT EXISTS audit_logs (
                id INT AUTO_INCREMENT PRIMARY KEY,
                admin_id INT,
                admin_name VARCHAR(100),
                action VARCHAR(100),
                target_type VARCHAR(50),
                target_id VARCHAR(50),
                details TEXT,
                created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
            )
        ''')

        # 3. Notifications Table
        cursor.execute('''
            CREATE TABLE IF NOT EXISTS notifications (
                id INT AUTO_INCREMENT PRIMARY KEY,
                user_id INT,
                vehicle_no VARCHAR(20),
                title VARCHAR(150),
                message TEXT,
                type VARCHAR(30) DEFAULT 'info',
                is_read BOOLEAN DEFAULT FALSE,
                created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
            )
        ''')

        # 4. Security & Ledger Tables (Token Revocation, Single-Use QR Passes, Payment Orders)
        cursor.execute('''
            CREATE TABLE IF NOT EXISTS revoked_tokens (
                id INT AUTO_INCREMENT PRIMARY KEY,
                jti VARCHAR(64) UNIQUE NOT NULL,
                expires_at BIGINT NOT NULL,
                revoked_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
            )
        ''')

        cursor.execute('''
            CREATE TABLE IF NOT EXISTS qr_passes (
                id INT AUTO_INCREMENT PRIMARY KEY,
                jti VARCHAR(64) UNIQUE NOT NULL,
                vehicle_no VARCHAR(32) NOT NULL,
                expires_at BIGINT NOT NULL,
                used_at TIMESTAMP NULL DEFAULT NULL,
                verified_by VARCHAR(100) DEFAULT NULL,
                created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
            )
        ''')

        cursor.execute('''
            CREATE TABLE IF NOT EXISTS payment_orders (
                id INT AUTO_INCREMENT PRIMARY KEY,
                order_id VARCHAR(64) UNIQUE NOT NULL,
                vehicle_id INT NOT NULL,
                amount DECIMAL(10,2) NOT NULL,
                status ENUM('created', 'paid', 'failed') DEFAULT 'created',
                payment_id VARCHAR(128) DEFAULT NULL,
                created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
                FOREIGN KEY (vehicle_id) REFERENCES vehicles(id) ON DELETE CASCADE
            )
        ''')

        # 5. Users required columns (never plaintext passwords)
        if not _column_exists(cursor, 'users', 'identity_status'):
            cursor.execute(
                "ALTER TABLE users ADD COLUMN identity_status ENUM('verified', 'pending', 'unverified') DEFAULT 'verified'"
            )
            print("Added identity_status to users table.")
        if not _column_exists(cursor, 'users', 'password_hash'):
            cursor.execute("ALTER TABLE users ADD COLUMN password_hash VARCHAR(255) DEFAULT NULL")
            print("Added password_hash to users table.")

        # 6. Transactions idempotency_key column & unique index
        if not _column_exists(cursor, 'transactions', 'idempotency_key'):
            cursor.execute("ALTER TABLE transactions ADD COLUMN idempotency_key VARCHAR(128) DEFAULT NULL")
            print("Added idempotency_key to transactions table.")
        if not _index_exists(cursor, 'transactions', 'uniq_txn_idempotency'):
            cursor.execute(
                "ALTER TABLE transactions ADD UNIQUE KEY uniq_txn_idempotency (vehicle_id, idempotency_key)"
            )
            print("Added uniq_txn_idempotency index to transactions table.")

        # 7. Vehicles required columns (wallet_balance & approval_status)
        if not _column_exists(cursor, 'vehicles', 'wallet_balance'):
            cursor.execute(
                "ALTER TABLE vehicles ADD COLUMN wallet_balance DECIMAL(10,2) NOT NULL DEFAULT 0.00"
            )
            cursor.execute(
                "UPDATE vehicles SET wallet_balance = 0.00 WHERE wallet_balance IS NULL"
            )
            print("Added wallet_balance (DEFAULT 0.00) to vehicles table.")
        if not _column_exists(cursor, 'vehicles', 'approval_status'):
            cursor.execute("ALTER TABLE vehicles ADD COLUMN approval_status VARCHAR(20) DEFAULT 'approved'")
            print("Added approval_status to vehicles table.")
        if not _column_exists(cursor, 'vehicles', 'rejection_reason'):
            cursor.execute("ALTER TABLE vehicles ADD COLUMN rejection_reason VARCHAR(255) DEFAULT NULL")
            print("Added rejection_reason to vehicles table.")

        # 8. Trips required columns
        if not _column_exists(cursor, 'trips', 'total_tax'):
            cursor.execute("ALTER TABLE trips ADD COLUMN total_tax DECIMAL(10,2) NOT NULL DEFAULT 0.00")
            print("Added total_tax (DEFAULT 0.00) to trips table.")

        # 8. Documents columns required by upload & admin verification workflows
        doc_columns = [
            ('from_date', "VARCHAR(50) DEFAULT NULL"),
            ('file_path', "VARCHAR(255) DEFAULT NULL"),
            ('admin_status', "VARCHAR(20) DEFAULT 'approved'"),
            ('rejection_reason', "VARCHAR(255) DEFAULT NULL"),
            ('document_number', "VARCHAR(100) DEFAULT NULL"),
        ]
        for col_name, col_def in doc_columns:
            if not _column_exists(cursor, 'documents', col_name):
                cursor.execute(f"ALTER TABLE documents ADD COLUMN `{col_name}` {col_def}")
                print(f"Added {col_name} to documents table.")

        # Ensure documents.status supports 'expired'
        cursor.execute(
            "ALTER TABLE documents MODIFY COLUMN status ENUM('valid', 'expiring', 'expired', 'invalid') DEFAULT 'valid'"
        )

        conn.commit()
        print(f"All schema migrations for '{db_name}' completed safely!")
    except Exception as e:
        print("Migration error:", e)
        raise
    finally:
        if cursor is not None:
            cursor.close()
        if conn is not None:
            conn.close()


if __name__ == '__main__':
    run_migrations()
