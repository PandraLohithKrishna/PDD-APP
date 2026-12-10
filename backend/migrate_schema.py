import mysql.connector

def run_migrations():
    try:
        conn = mysql.connector.connect(
            host='localhost',
            user='root',
            password='',
            database='borderpass_db'
        )
        cursor = conn.cursor()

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

        cursor.execute("SELECT id FROM admins WHERE username = 'admin'")
        if not cursor.fetchone():
            cursor.execute('''
                INSERT INTO admins (username, email, password, role, name, department)
                VALUES ('admin', 'admin@borderpass.gov.in', 'Admin@BorderPass2026', 'SUPER_ADMIN', 'Central RTO Director', 'MoRTH Interstate Enforcement')
            ''')
            print("Seeded default Super Admin account (admin / Admin@BorderPass2026)")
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

        # 4. Vehicles approval_status column
        cursor.execute("SHOW COLUMNS FROM vehicles LIKE 'approval_status'")
        if not cursor.fetchone():
            cursor.execute("ALTER TABLE vehicles ADD COLUMN approval_status VARCHAR(20) DEFAULT 'approved'")
            print("Added approval_status to vehicles table.")

        conn.commit()
        conn.close()
        print("All schema migrations completed successfully!")
    except Exception as e:
        print("Migration error:", e)

if __name__ == '__main__':
    run_migrations()

