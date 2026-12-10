import mysql.connector
from mysql.connector import Error

def init_db():
    try:
        # Connect to MySQL server without database to create the DB first
        connection = mysql.connector.connect(
            host='localhost',
            user='root',
            password='' # XAMPP default is an empty password
        )
        
        if connection.is_connected():
            cursor = connection.cursor()
            
            # Create Database
            cursor.execute("CREATE DATABASE IF NOT EXISTS borderpass_db")
            cursor.execute("USE borderpass_db")
            
            # Create Users Table
            cursor.execute("""
                CREATE TABLE IF NOT EXISTS users (
                    id INT AUTO_INCREMENT PRIMARY KEY,
                    name VARCHAR(255) NOT NULL,
                    phone VARCHAR(20) NOT NULL,
                    identity_status ENUM('verified', 'pending', 'unverified') DEFAULT 'verified',
                    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
                )
            """)
            
            # Create Tax Rates Table
            cursor.execute("""
                CREATE TABLE IF NOT EXISTS tax_rates (
                    id INT AUTO_INCREMENT PRIMARY KEY,
                    state_name VARCHAR(100) NOT NULL,
                    vehicle_type VARCHAR(50) NOT NULL,
                    tax_amount DECIMAL(10,2) NOT NULL,
                    UNIQUE KEY unique_rate (state_name, vehicle_type)
                )
            """)
            
            # Create Vehicles Table
            cursor.execute("""
                CREATE TABLE IF NOT EXISTS vehicles (
                    id INT AUTO_INCREMENT PRIMARY KEY,
                    user_id INT,
                    vehicle_no VARCHAR(20) UNIQUE NOT NULL,
                    type VARCHAR(50),
                    wallet_balance DECIMAL(10,2) DEFAULT 0.00,
                    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
                )
            """)
            
            # Create Documents Table
            cursor.execute("""
                CREATE TABLE IF NOT EXISTS documents (
                    id INT AUTO_INCREMENT PRIMARY KEY,
                    vehicle_id INT,
                    doc_type VARCHAR(50) NOT NULL,
                    status ENUM('valid', 'expiring', 'invalid') DEFAULT 'valid',
                    expiry_date VARCHAR(50),
                    FOREIGN KEY (vehicle_id) REFERENCES vehicles(id) ON DELETE CASCADE
                )
            """)
            
            # Create Transactions Table
            cursor.execute("""
                CREATE TABLE IF NOT EXISTS transactions (
                    id INT AUTO_INCREMENT PRIMARY KEY,
                    vehicle_id INT,
                    amount DECIMAL(10,2) NOT NULL,
                    type ENUM('credit', 'debit') NOT NULL,
                    description VARCHAR(255),
                    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
                    FOREIGN KEY (vehicle_id) REFERENCES vehicles(id) ON DELETE CASCADE
                )
            """)

            
            # Create Trips Table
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
            
            # Clear existing data for a fresh seed
            cursor.execute("SET FOREIGN_KEY_CHECKS = 0;")
            cursor.execute("TRUNCATE TABLE transactions;")
            cursor.execute("TRUNCATE TABLE sos_alerts;")
            cursor.execute("TRUNCATE TABLE trips;")
            cursor.execute("TRUNCATE TABLE documents;")
            cursor.execute("TRUNCATE TABLE vehicles;")
            cursor.execute("TRUNCATE TABLE users;")
            cursor.execute("SET FOREIGN_KEY_CHECKS = 1;")
            
            connection.commit()
            print("Database 'borderpass_db' created and initialized successfully!")
            
    except Error as e:
        print(f"Error while connecting to MySQL: {e}")
        print("Please ensure your MySQL server is running and the password in init_db.py is correct.")
    finally:
        if 'connection' in locals() and connection.is_connected():
            cursor.close()
            connection.close()

if __name__ == '__main__':
    init_db()
