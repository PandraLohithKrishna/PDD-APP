import os
import mysql.connector
from mysql.connector import Error


def init_db():
    host = os.environ.get('DB_HOST', 'localhost')
    port = int(os.environ.get('DB_PORT', '3306'))
    user = os.environ.get('DB_USER', 'root')
    password = os.environ.get('DB_PASSWORD', '')
    db_name = os.environ.get('DB_NAME', 'borderpass_db')

    connection = None
    cursor = None
    try:
        connection = mysql.connector.connect(
            host=host,
            port=port,
            user=user,
            password=password,
        )

        if connection.is_connected():
            cursor = connection.cursor()

            cursor.execute(f"CREATE DATABASE IF NOT EXISTS `{db_name}`")
            cursor.execute(f"USE `{db_name}`")

            cursor.execute("""
                CREATE TABLE IF NOT EXISTS users (
                    id INT AUTO_INCREMENT PRIMARY KEY,
                    name VARCHAR(255) NOT NULL,
                    phone VARCHAR(20) NOT NULL,
                    password_hash VARCHAR(255) DEFAULT NULL,
                    identity_status ENUM('verified', 'pending', 'unverified') DEFAULT 'verified',
                    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
                )
            """)

            cursor.execute("""
                CREATE TABLE IF NOT EXISTS tax_rates (
                    id INT AUTO_INCREMENT PRIMARY KEY,
                    state_name VARCHAR(100) NOT NULL,
                    vehicle_type VARCHAR(50) NOT NULL,
                    tax_amount DECIMAL(10,2) NOT NULL,
                    UNIQUE KEY unique_rate (state_name, vehicle_type)
                )
            """)

            cursor.execute("""
                CREATE TABLE IF NOT EXISTS vehicles (
                    id INT AUTO_INCREMENT PRIMARY KEY,
                    user_id INT,
                    vehicle_no VARCHAR(20) UNIQUE NOT NULL,
                    type VARCHAR(50),
                    wallet_balance DECIMAL(10,2) DEFAULT 0.00,
                    approval_status VARCHAR(20) DEFAULT 'approved',
                    rejection_reason VARCHAR(255) DEFAULT NULL,
                    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
                )
            """)

            cursor.execute("""
                CREATE TABLE IF NOT EXISTS documents (
                    id INT AUTO_INCREMENT PRIMARY KEY,
                    vehicle_id INT,
                    doc_type VARCHAR(50) NOT NULL,
                    from_date VARCHAR(50),
                    status ENUM('valid', 'expiring', 'expired', 'invalid') DEFAULT 'valid',
                    expiry_date VARCHAR(50),
                    file_path VARCHAR(255),
                    admin_status VARCHAR(20) DEFAULT 'approved',
                    rejection_reason VARCHAR(255),
                    document_number VARCHAR(100),
                    FOREIGN KEY (vehicle_id) REFERENCES vehicles(id) ON DELETE CASCADE
                )
            """)

            cursor.execute("""
                CREATE TABLE IF NOT EXISTS transactions (
                    id INT AUTO_INCREMENT PRIMARY KEY,
                    vehicle_id INT,
                    amount DECIMAL(10,2) NOT NULL,
                    type ENUM('credit', 'debit') NOT NULL,
                    description VARCHAR(255),
                    idempotency_key VARCHAR(128) DEFAULT NULL,
                    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
                    UNIQUE KEY uniq_txn_idempotency (vehicle_id, idempotency_key),
                    FOREIGN KEY (vehicle_id) REFERENCES vehicles(id) ON DELETE CASCADE
                )
            """)

            cursor.execute("""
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
            """)

            cursor.execute("""
                CREATE TABLE IF NOT EXISTS trips (
                    id INT AUTO_INCREMENT PRIMARY KEY,
                    vehicle_id INT,
                    start_location VARCHAR(100),
                    end_location VARCHAR(100),
                    total_tax DECIMAL(10,2) DEFAULT 0.00,
                    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
                    FOREIGN KEY (vehicle_id) REFERENCES vehicles(id) ON DELETE CASCADE
                )
            """)

            cursor.execute("""
                CREATE TABLE IF NOT EXISTS revoked_tokens (
                    id INT AUTO_INCREMENT PRIMARY KEY,
                    jti VARCHAR(64) UNIQUE NOT NULL,
                    expires_at BIGINT NOT NULL,
                    revoked_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
                )
            """)

            cursor.execute("""
                CREATE TABLE IF NOT EXISTS qr_passes (
                    id INT AUTO_INCREMENT PRIMARY KEY,
                    jti VARCHAR(64) UNIQUE NOT NULL,
                    vehicle_no VARCHAR(32) NOT NULL,
                    expires_at BIGINT NOT NULL,
                    used_at TIMESTAMP NULL DEFAULT NULL,
                    verified_by VARCHAR(100) DEFAULT NULL,
                    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
                )
            """)

            connection.commit()
            print(f"Database '{db_name}' schema initialized safely (non-destructive).")

    except Error as e:
        print(f"Error while initializing MySQL database '{db_name}': {e}")
        raise
    finally:
        if cursor is not None:
            cursor.close()
        if connection is not None and connection.is_connected():
            connection.close()


if __name__ == '__main__':
    init_db()
