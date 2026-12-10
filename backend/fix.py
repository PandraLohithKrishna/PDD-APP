import mysql.connector

conn = mysql.connector.connect(
    host='localhost',
    user='root',
    password='',
    database='borderpass_db'
)
cursor = conn.cursor()
cursor.execute("ALTER TABLE documents MODIFY COLUMN status VARCHAR(30) DEFAULT 'valid'")
conn.commit()
print("Column status converted to VARCHAR(30) successfully!")
cursor.execute("DESCRIBE documents")
for col in cursor.fetchall():
    if col[0] == 'status':
        print("Status column:", col)
conn.close()
