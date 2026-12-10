import mysql.connector

def seed():
    conn = mysql.connector.connect(
        host='localhost',
        user='root',
        password='',
        database='borderpass_db'
    )
    cursor = conn.cursor()
    
    # Add file_path if not exists
    try:
        cursor.execute("ALTER TABLE documents ADD COLUMN file_path VARCHAR(255)")
        print("Added file_path column.")
    except Exception as e:
        pass # Probably already exists
        
    # Check if user already exists
    cursor.execute("SELECT id FROM users WHERE phone = '9999999999'")
    user = cursor.fetchone()
    
    if not user:
        cursor.execute("INSERT INTO users (name, phone) VALUES ('akash', '9999999999')")
        user_id = cursor.lastrowid
    else:
        user_id = user[0]
        
    cursor.execute("SELECT id FROM vehicles WHERE vehicle_no = 'GJ 08 AS 5432'")
    vehicle = cursor.fetchone()
    
    if not vehicle:
        cursor.execute("INSERT INTO vehicles (user_id, vehicle_no, type) VALUES (%s, 'GJ 08 AS 5432', 'Heavy Wheeler')", (user_id,))
        vehicle_id = cursor.lastrowid
        
        # Seed default documents
        docs = [
            (vehicle_id, 'Vehicle RC', 'valid', 'Dec 2026', None),
            (vehicle_id, 'Insurance Policy', 'valid', 'Dec 2026', None),
            (vehicle_id, 'National Permit', 'valid', 'Dec 2026', None)
        ]
        cursor.executemany("INSERT INTO documents (vehicle_id, doc_type, status, expiry_date, file_path) VALUES (%s, %s, %s, %s, %s)", docs)
    
    conn.commit()
    cursor.close()
    conn.close()
    print("Database seeded with user akash and vehicle GJ 08 AS 5432!")

if __name__ == '__main__':
    seed()
