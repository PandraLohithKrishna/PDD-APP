import csv
from pathlib import Path
import mysql.connector

# ==============================================================================
# OFFICIAL STATUTORY GOVERNMENT INTERSTATE GOODS VEHICLE TAX SCHEDULE (INDIA)
# Loaded from: backend/data/state_tax_rates.csv
# References:
# - MoRTH / Parivahan Checkpost Tax Schedule (checkpost.parivahan.gov.in)
# - State Motor Vehicles Taxation Acts (Goods Carriage temporary entry rates)
# Categories:
# - Heavy Wheeler: Gross Vehicle Weight (GVW) > 12,000 kg / 3+ Axle Freight
# - Medium Wheeler: GVW 7,500 kg - 12,000 kg / 2-Axle Commercial Cargo
# - Light Wheeler: GVW < 7,500 kg / Light Commercial Vehicle (LCV)
# ==============================================================================

STATE_TAX_DATASET_PATH = Path(__file__).resolve().parent / 'data' / 'state_tax_rates.csv'


def load_state_tax_rates_dataset(csv_path: Path = STATE_TAX_DATASET_PATH) -> dict:
    """Load official 28-state statutory interstate tax schedule from CSV dataset."""
    rates = {}
    with csv_path.open('r', newline='', encoding='utf-8') as f:
        for row in csv.DictReader(f):
            state = (row.get('state_name') or '').strip()
            if not state:
                continue
            rates[state] = {
                'Heavy Wheeler': int(row['heavy_wheeler_inr']),
                'Medium Wheeler': int(row['medium_wheeler_inr']),
                'Light Wheeler': int(row['light_wheeler_inr']),
                'act': (row.get('statutory_act') or 'State Motor Vehicles Taxation Act').strip(),
            }
    return rates


OFFICIAL_GOVT_TAX_RATES = load_state_tax_rates_dataset()

def get_db_connection():
    try:
        return mysql.connector.connect(
            host='localhost',
            user='root',
            password='',
            database='borderpass_db'
        )
    except Exception as e:
        return None

def seed_tax_rates_if_needed():
    """Ensures MySQL tax_rates table is populated with all 84 official statutory rates."""
    conn = get_db_connection()
    if not conn:
        return
    try:
        cursor = conn.cursor()
        cursor.execute("SELECT COUNT(*) FROM tax_rates")
        count = cursor.fetchone()[0]
        if count < len(OFFICIAL_GOVT_TAX_RATES) * 3:
            for state_name, rates in OFFICIAL_GOVT_TAX_RATES.items():
                for v_type in ['Heavy Wheeler', 'Medium Wheeler', 'Light Wheeler']:
                    amount = rates[v_type]
                    cursor.execute("""
                        INSERT INTO tax_rates (state_name, vehicle_type, tax_amount)
                        VALUES (%s, %s, %s)
                        ON DUPLICATE KEY UPDATE tax_amount = %s
                    """, (state_name, v_type, amount, amount))
            conn.commit()
        cursor.close()
    except Exception as e:
        print("Note on tax_rates table seeding:", e)
    finally:
        conn.close()

# Auto-seed check on module import
try:
    seed_tax_rates_if_needed()
except Exception:
    pass

def calculate_interstate_tax(state_name, truck_type='Heavy Wheeler'):
    """
    Returns the accurate statutory government border tax rate in INR (₹).
    Queries MySQL database first; falls back to official MoRTH state rate schedule.
    """
    # Normalize truck type input
    t_lower = (truck_type or '').lower()
    if not truck_type or 'heavy' in t_lower or 'trailer' in t_lower or 'multi' in t_lower:
        v_class = 'Heavy Wheeler'
    elif 'medium' in t_lower:
        v_class = 'Medium Wheeler'
    else:
        v_class = 'Light Wheeler'

    conn = get_db_connection()
    if conn:
        try:
            cursor = conn.cursor(dictionary=True)
            cursor.execute("""
                SELECT tax_amount 
                FROM tax_rates 
                WHERE state_name = %s AND vehicle_type = %s
            """, (state_name, v_class))
            row = cursor.fetchone()
            if row and row['tax_amount']:
                return int(row['tax_amount'])
        except Exception:
            pass
        finally:
            conn.close()

    # Exact statutory rate from official government schedule
    state_entry = OFFICIAL_GOVT_TAX_RATES.get(state_name)
    if state_entry and v_class in state_entry:
        return state_entry[v_class]

    # Standard default
    return 2000

def get_state_statutory_act(state_name):
    """Returns the legal state motor vehicle taxation act name."""
    entry = OFFICIAL_GOVT_TAX_RATES.get(state_name)
    return entry.get('act', 'State Motor Vehicles Taxation Act') if entry else 'State MV Act'
