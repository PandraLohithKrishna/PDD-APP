from flask import Flask, jsonify, request, send_file, g, make_response, has_request_context
from flask_cors import CORS
from functools import wraps
import base64
import hashlib
import hmac
import json
import math
import os
import random
import re
import secrets
import time
import mysql.connector
import datetime
from werkzeug.security import check_password_hash, generate_password_hash
from tax_calculator import (
    calculate_interstate_tax,
    get_state_statutory_act,
    OFFICIAL_GOVT_TAX_RATES,
    STATE_TAX_DATASET_PATH,
)

app = Flask(__name__)
# Enable credentialed CORS for cookie/bearer web & mobile clients
_cors_origins_raw = os.environ.get('CORS_ORIGINS', '').strip()
if _cors_origins_raw:
    CORS(app, resources={r"/api/*": {"origins": [o.strip() for o in _cors_origins_raw.split(',') if o.strip()]}}, supports_credentials=True)
else:
    CORS(app, supports_credentials=True)

ACCESS_TOKEN_TTL_SECONDS = int(os.environ.get('BORDERPASS_TOKEN_TTL_SECONDS', '1800'))
QR_PASS_TTL_SECONDS = int(os.environ.get('BORDERPASS_QR_TTL_SECONDS', '300'))
PAYMENT_WEBHOOK_SECRET = os.environ.get('PAYMENT_WEBHOOK_SECRET', '').strip()
SESSION_COOKIE_NAME = 'bp_session'

_WEAK_SECRET_VALUES = {
    'secret', 'changeme', 'dev-secret', 'borderpass-secret',
    'default', 'dev', 'password', 'admin', 'test', '123456',
}

def _is_production_env():
    for var in ('BORDERPASS_ENV', 'APP_ENV', 'FLASK_ENV', 'ENV'):
        if os.environ.get(var, '').strip().lower() in ('prod', 'production'):
            return True
    if os.environ.get('RENDER', '').strip().lower() in ('true', '1'):
        return True
    return False

def _is_weak_secret(secret_value):
    val = (secret_value or '').strip()
    if len(val) < 32:
        return True
    if val.lower() in _WEAK_SECRET_VALUES:
        return True
    if len(set(val)) < 8:
        return True
    return False

def _load_secret_key():
    env_secret = os.environ.get('BORDERPASS_SECRET_KEY', '').strip()
    if _is_production_env():
        if not env_secret or _is_weak_secret(env_secret):
            raise RuntimeError(
                'FATAL: BORDERPASS_SECRET_KEY must be set to a strong >=32-character secret in production.'
            )
        return env_secret.encode('utf-8')
    if env_secret:
        if _is_weak_secret(env_secret):
            raise RuntimeError(
                'BORDERPASS_SECRET_KEY is too weak; provide at least 32 varied characters.'
            )
        return env_secret.encode('utf-8')
    print(
        'WARNING: BORDERPASS_SECRET_KEY is not set; using non-production local development signing key.',
        flush=True,
    )
    return b'borderpass-local-dev-only-key-not-for-production-2026'

SECRET_KEY_BYTES = _load_secret_key()

def _sign_token(payload):
    raw = json.dumps(payload, separators=(',', ':')).encode('utf-8')
    b64_payload = base64.urlsafe_b64encode(raw).decode('ascii').rstrip('=')
    sig = hmac.new(SECRET_KEY_BYTES, b64_payload.encode('ascii'), hashlib.sha256).hexdigest()
    return f"{b64_payload}.{sig}"

def issue_admin_token(admin_row):
    payload = {
        "jti": secrets.token_hex(16),
        "id": admin_row['id'],
        "username": admin_row['username'],
        "name": admin_row['name'],
        "role": (admin_row.get('role') or 'SUPER_ADMIN').upper(),
        "exp": int(time.time()) + ACCESS_TOKEN_TTL_SECONDS
    }
    return _sign_token(payload)

def issue_driver_token(user_id, phone, name):
    payload = {
        "jti": secrets.token_hex(16),
        "user_id": int(user_id),
        "phone": normalize_phone(phone),
        "name": name,
        "role": "DRIVER",
        "exp": int(time.time()) + ACCESS_TOKEN_TTL_SECONDS
    }
    return _sign_token(payload)

def issue_qr_pass_token(vehicle_no):
    normalized = normalize_plate(vehicle_no)
    jti = secrets.token_hex(16)
    exp = int(time.time()) + QR_PASS_TTL_SECONDS
    conn = get_db_connection()
    if conn:
        try:
            cursor = conn.cursor()
            cursor.execute(
                "INSERT INTO qr_passes (jti, vehicle_no, expires_at) VALUES (%s, %s, %s)",
                (jti, normalized, exp),
            )
            conn.commit()
            cursor.close()
        finally:
            conn.close()
    payload = {
        "jti": jti,
        "vehicle_no": normalized,
        "role": "QR_PASS",
        "exp": exp
    }
    return _sign_token(payload)

def _is_token_revoked(jti):
    if not jti:
        return False
    conn = get_db_connection()
    if not conn:
        return False
    try:
        cursor = conn.cursor()
        cursor.execute("SELECT 1 FROM revoked_tokens WHERE jti = %s LIMIT 1", (jti,))
        hit = cursor.fetchone() is not None
        cursor.close()
        return hit
    except Exception:
        return False
    finally:
        conn.close()

def _extract_raw_request_token():
    if not has_request_context():
        return ''
    auth_header = request.headers.get('Authorization', '').strip()
    if auth_header:
        return auth_header
    return request.cookies.get(SESSION_COOKIE_NAME, '').strip()

def _should_use_secure_cookie():
    if not has_request_context():
        return _is_production_env()
    if request.is_secure or request.headers.get('X-Forwarded-Proto', '').strip().lower() == 'https':
        return True
    host_only = (request.host or '').split(':')[0].lower()
    if host_only in ('127.0.0.1', 'localhost'):
        return False
    return _is_production_env()

def _attach_session_cookie(response, token):
    response.set_cookie(
        SESSION_COOKIE_NAME,
        value=token,
        max_age=ACCESS_TOKEN_TTL_SECONDS,
        httponly=True,
        samesite='Lax',
        secure=_should_use_secure_cookie(),
        path='/',
    )
    return response

def _clear_session_cookie(response):
    response.delete_cookie(
        SESSION_COOKIE_NAME,
        path='/',
        samesite='Lax',
        secure=_should_use_secure_cookie(),
    )
    return response

def verify_auth_token(token_or_header=None, allowed_roles=None):
    raw_input = token_or_header if token_or_header else _extract_raw_request_token()
    if not raw_input:
        return None
    token = str(raw_input).strip()
    if token.startswith('Bearer '):
        token = token[7:].strip()
    if '.' not in token:
        return None
    b64_payload, sig = token.rsplit('.', 1)
    expected_sig = hmac.new(SECRET_KEY_BYTES, b64_payload.encode('ascii'), hashlib.sha256).hexdigest()
    if not hmac.compare_digest(sig, expected_sig):
        return None
    try:
        padded = b64_payload + '=' * (-len(b64_payload) % 4)
        payload = json.loads(base64.urlsafe_b64decode(padded).decode('utf-8'))
        if int(payload.get('exp', 0)) < int(time.time()):
            return None
        role = str(payload.get('role', '')).upper()
        if allowed_roles is not None and role not in allowed_roles:
            return None
        if _is_token_revoked(payload.get('jti')):
            return None
        return payload
    except Exception:
        return None

def verify_admin_token(auth_header=None):
    return verify_auth_token(auth_header, allowed_roles={'SUPER_ADMIN', 'ADMIN'})

def require_admin(fn):
    @wraps(fn)
    def wrapper(*args, **kwargs):
        admin_claims = verify_admin_token()
        if not admin_claims:
            return jsonify({"error": "Administrator authentication token required, expired, or revoked."}), 401
        g.admin_claims = admin_claims
        return fn(*args, **kwargs)
    return wrapper

def require_authenticated(fn):
    @wraps(fn)
    def wrapper(*args, **kwargs):
        claims = verify_auth_token(
            allowed_roles={'DRIVER', 'ADMIN', 'SUPER_ADMIN'}
        )
        if not claims:
            return jsonify({"error": "Authentication token required, expired, or revoked."}), 401
        g.auth_claims = claims
        return fn(*args, **kwargs)
    return wrapper

def normalize_plate(raw_plate):
    return re.sub(r'\s+', '', str(raw_plate or '')).upper()

def _extract_target_vehicle(kwargs):
    if 'vehicle_no' in kwargs and kwargs['vehicle_no']:
        return kwargs['vehicle_no']
    if request.is_json:
        data = request.get_json(silent=True) or {}
        return data.get('vehicleNo') or data.get('scannedVehicle')
    return request.form.get('vehicleNo') or request.args.get('vehicleNo')

def require_driver_vehicle(doc_param=None):
    def decorator(fn):
        @wraps(fn)
        def wrapper(*args, **kwargs):
            claims = verify_auth_token(
                allowed_roles={'DRIVER', 'ADMIN', 'SUPER_ADMIN'}
            )
            if not claims:
                return jsonify({"error": "Authentication token required, expired, or revoked."}), 401
            g.auth_claims = claims

            if claims.get('role') in ('ADMIN', 'SUPER_ADMIN'):
                return fn(*args, **kwargs)

            conn = get_db_connection()
            if not conn:
                return jsonify({"error": "Database connection failed"}), 500
            try:
                cursor = conn.cursor(dictionary=True)
                if doc_param and doc_param in kwargs:
                    cursor.execute("""
                        SELECT v.id, v.user_id, v.vehicle_no
                        FROM documents d
                        JOIN vehicles v ON d.vehicle_id = v.id
                        WHERE d.id = %s
                    """, (kwargs[doc_param],))
                    row = cursor.fetchone()
                    if not row:
                        return jsonify({"error": "Document not found"}), 404
                else:
                    target_plate = normalize_plate(_extract_target_vehicle(kwargs))
                    if not target_plate:
                        return jsonify({"error": "Vehicle number is required"}), 400
                    cursor.execute("""
                        SELECT id, user_id, vehicle_no
                        FROM vehicles
                        WHERE REPLACE(UPPER(vehicle_no), ' ', '') = %s
                    """, (target_plate,))
                    row = cursor.fetchone()
                    if not row:
                        return jsonify({"error": "Vehicle not found"}), 404

                if int(row['user_id']) != int(claims.get('user_id', -1)):
                    return jsonify({"error": "Forbidden: you do not own this vehicle"}), 403
                g.authorized_vehicle = row
            finally:
                conn.close()
            return fn(*args, **kwargs)
        return wrapper
    return decorator

def normalize_phone(raw_phone):
    """Strip non-digits and normalize Indian country/trunk prefixes to 10 digits."""
    digits = re.sub(r'\D', '', str(raw_phone or ''))
    if len(digits) == 12 and digits.startswith('91'):
        digits = digits[2:]
    elif len(digits) == 11 and digits.startswith('0'):
        digits = digits[1:]
    return digits

def find_user_by_phone(cursor, normalized_phone):
    """Look up an existing driver by exact or normalized 10-digit mobile number."""
    cursor.execute(
        """
        SELECT id, name, phone, password_hash
        FROM users
        WHERE phone = %s
           OR RIGHT(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(phone, ' ', ''), '-', ''), '+', ''), '(', ''), ')', ''), 10) = %s
        LIMIT 1
        """,
        (normalized_phone, normalized_phone)
    )
    return cursor.fetchone()

def validate_password_strength(password):
    if not isinstance(password, str) or len(password) < 8 or password.strip() != password:
        return "Password must be at least 8 characters with no leading/trailing spaces."
    if not re.search(r'[A-Za-z]', password) or not re.search(r'[0-9]', password):
        return "Password must include at least one letter and one number."
    return None

INDIAN_STATES = [
    { "name": 'Andhra Pradesh', "tax": 1800 },
    { "name": 'Arunachal Pradesh', "tax": 1200 },
    { "name": 'Assam', "tax": 1500 },
    { "name": 'Bihar', "tax": 2000 },
    { "name": 'Chhattisgarh', "tax": 1600 },
    { "name": 'Goa', "tax": 1000 },
    { "name": 'Gujarat', "tax": 2500 },
    { "name": 'Haryana', "tax": 1800 },
    { "name": 'Himachal Pradesh', "tax": 1500 },
    { "name": 'Jharkhand', "tax": 1400 },
    { "name": 'Karnataka', "tax": 2200 },
    { "name": 'Kerala', "tax": 2100 },
    { "name": 'Madhya Pradesh', "tax": 1900 },
    { "name": 'Maharashtra', "tax": 2800 },
    { "name": 'Manipur', "tax": 1100 },
    { "name": 'Meghalaya', "tax": 1000 },
    { "name": 'Mizoram', "tax": 900 },
    { "name": 'Nagaland', "tax": 1000 },
    { "name": 'Odisha', "tax": 1700 },
    { "name": 'Punjab', "tax": 1900 },
    { "name": 'Rajasthan', "tax": 2100 },
    { "name": 'Sikkim', "tax": 800 },
    { "name": 'Tamil Nadu', "tax": 2400 },
    { "name": 'Telangana', "tax": 1900 },
    { "name": 'Tripura', "tax": 1000 },
    { "name": 'Uttar Pradesh', "tax": 2600 },
    { "name": 'Uttarakhand', "tax": 1600 },
    { "name": 'West Bengal', "tax": 2000 }
]

ADJACENCY = {
    'Andhra Pradesh': ['Odisha', 'Chhattisgarh', 'Telangana', 'Karnataka', 'Tamil Nadu'],
    'Arunachal Pradesh': ['Assam', 'Nagaland'],
    'Assam': ['West Bengal', 'Arunachal Pradesh', 'Nagaland', 'Manipur', 'Mizoram', 'Tripura', 'Meghalaya'],
    'Bihar': ['Uttar Pradesh', 'West Bengal', 'Jharkhand'],
    'Chhattisgarh': ['Uttar Pradesh', 'Jharkhand', 'Odisha', 'Andhra Pradesh', 'Telangana', 'Maharashtra', 'Madhya Pradesh'],
    'Goa': ['Maharashtra', 'Karnataka'],
    'Gujarat': ['Rajasthan', 'Madhya Pradesh', 'Maharashtra'],
    'Haryana': ['Punjab', 'Himachal Pradesh', 'Rajasthan', 'Uttar Pradesh'],
    'Himachal Pradesh': ['Punjab', 'Haryana', 'Uttarakhand', 'Uttar Pradesh'],
    'Jharkhand': ['Bihar', 'West Bengal', 'Odisha', 'Chhattisgarh', 'Uttar Pradesh'],
    'Karnataka': ['Goa', 'Maharashtra', 'Telangana', 'Andhra Pradesh', 'Tamil Nadu', 'Kerala'],
    'Kerala': ['Karnataka', 'Tamil Nadu'],
    'Madhya Pradesh': ['Uttar Pradesh', 'Chhattisgarh', 'Maharashtra', 'Gujarat', 'Rajasthan'],
    'Maharashtra': ['Gujarat', 'Madhya Pradesh', 'Chhattisgarh', 'Telangana', 'Karnataka', 'Goa'],
    'Manipur': ['Nagaland', 'Assam', 'Mizoram'],
    'Meghalaya': ['Assam'],
    'Mizoram': ['Manipur', 'Assam', 'Tripura'],
    'Nagaland': ['Arunachal Pradesh', 'Assam', 'Manipur'],
    'Odisha': ['West Bengal', 'Jharkhand', 'Chhattisgarh', 'Andhra Pradesh'],
    'Punjab': ['Himachal Pradesh', 'Haryana', 'Rajasthan'],
    'Rajasthan': ['Punjab', 'Haryana', 'Uttar Pradesh', 'Madhya Pradesh', 'Gujarat'],
    'Sikkim': ['West Bengal'],
    'Tamil Nadu': ['Andhra Pradesh', 'Karnataka', 'Kerala'],
    'Telangana': ['Maharashtra', 'Chhattisgarh', 'Andhra Pradesh', 'Karnataka'],
    'Tripura': ['Assam', 'Mizoram'],
    'Uttar Pradesh': ['Uttarakhand', 'Himachal Pradesh', 'Haryana', 'Rajasthan', 'Madhya Pradesh', 'Chhattisgarh', 'Jharkhand', 'Bihar'],
    'Uttarakhand': ['Himachal Pradesh', 'Uttar Pradesh'],
    'West Bengal': ['Odisha', 'Jharkhand', 'Bihar', 'Sikkim', 'Assam']
}

def find_route(start_name, end_name):
    if start_name == end_name:
        return []
    
    queue = [[start_name]]
    visited = set([start_name])

    while queue:
        path = queue.pop(0)
        current = path[-1]

        if current == end_name:
            return path[1:-1]

        neighbors = ADJACENCY.get(current, [])
        for neighbor in neighbors:
            if neighbor not in visited:
                visited.add(neighbor)
                queue.append(path + [neighbor])
                
    return []

import mysql.connector
import os
import re
import pypdf
from werkzeug.utils import secure_filename

UPLOAD_FOLDER = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'uploads')
os.makedirs(UPLOAD_FOLDER, exist_ok=True)

app.config['UPLOAD_FOLDER'] = UPLOAD_FOLDER

def get_db_connection():
    """Create a connection to the MySQL database using environment configuration."""
    try:
        conn = mysql.connector.connect(
            host=os.environ.get('DB_HOST', 'localhost'),
            port=int(os.environ.get('DB_PORT', '3306')),
            user=os.environ.get('DB_USER', 'root'),
            password=os.environ.get('DB_PASSWORD', ''),
            database=os.environ.get('DB_NAME', 'borderpass_db'),
        )
        return conn
    except Exception as e:
        print(f"Error connecting to MySQL Database: {e}")
        return None


@app.route('/api/health', methods=['GET'])
def health_check():
    conn = get_db_connection()
    db_ok = conn is not None
    if conn:
        try:
            conn.close()
        except Exception:
            pass
    return jsonify({
        "status": "ok" if db_ok else "degraded",
        "service": "borderpass-backend",
        "database": "connected" if db_ok else "unreachable",
    }), (200 if db_ok else 503)

@app.route('/api/network-info', methods=['GET'])
def get_network_info():
    import socket
    lan_ip = '127.0.0.1'
    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.settimeout(0.5)
        s.connect(('8.8.8.8', 80))
        lan_ip = s.getsockname()[0]
        s.close()
    except Exception:
        try:
            lan_ip = socket.gethostbyname(socket.gethostname())
        except Exception:
            pass

    return jsonify({
        "status": "success",
        "lan_ip": lan_ip
    })

@app.route('/api/vehicles', methods=['GET'])
@require_authenticated
def get_vehicles():
    conn = get_db_connection()
    if not conn:
        return jsonify({"error": "Database connection failed"}), 500
    try:
        cursor = conn.cursor(dictionary=True)
        claims = g.auth_claims
        if claims.get('role') in ('ADMIN', 'SUPER_ADMIN'):
            cursor.execute("SELECT v.vehicle_no, v.type, u.name as driver_name, u.phone as driver_phone FROM vehicles v JOIN users u ON v.user_id = u.id")
        else:
            cursor.execute(
                "SELECT v.vehicle_no, v.type, u.name as driver_name FROM vehicles v JOIN users u ON v.user_id = u.id WHERE v.user_id = %s",
                (claims.get('user_id'),)
            )
        vehicles = [dict(row) for row in cursor.fetchall()]
        return jsonify({"status": "success", "vehicles": vehicles})
    except Exception as e:
        return jsonify({"error": str(e)}), 500
    finally:
        conn.close()

@app.route('/api/vehicles', methods=['POST'])
@require_authenticated
def register_vehicle():
    data = request.json
    if not data:
        return jsonify({"error": "No data provided"}), 400

    vehicle_no = ' '.join((data.get('vehicleNo') or '').upper().split())
    vehicle_type = data.get('type', 'Heavy Wheeler')
    claims = g.auth_claims

    if not vehicle_no:
        return jsonify({"error": "Vehicle number is required"}), 400

    conn = get_db_connection()
    if not conn:
        return jsonify({"error": "Database connection failed"}), 500

    try:
        cursor = conn.cursor(dictionary=True)
        cursor.execute(
            "SELECT id FROM vehicles WHERE REPLACE(UPPER(vehicle_no), ' ', '') = %s",
            (vehicle_no.replace(' ', ''),)
        )
        if cursor.fetchone():
            return jsonify({"error": "Vehicle number already registered"}), 409

        if claims.get('role') in ('ADMIN', 'SUPER_ADMIN'):
            name = (data.get('name') or '').strip()
            phone = normalize_phone(data.get('phone'))
            if not name or len(phone) != 10:
                return jsonify({"error": "Driver name and valid 10-digit phone are required"}), 400
            existing_user = find_user_by_phone(cursor, phone)
            if existing_user:
                user_id = existing_user['id']
            else:
                cursor.execute("INSERT INTO users (name, phone) VALUES (%s, %s)", (name, phone))
                user_id = cursor.lastrowid
            initial_approval = 'approved'
        else:
            user_id = claims.get('user_id')
            initial_approval = 'pending'

        cursor.execute(
            "INSERT INTO vehicles (user_id, vehicle_no, type, approval_status) VALUES (%s, %s, %s, %s)",
            (user_id, vehicle_no, vehicle_type, initial_approval)
        )
        vehicle_id = cursor.lastrowid

        docs = [
            (vehicle_id, 'Vehicle RC', 'invalid', 'Not Uploaded'),
            (vehicle_id, 'Insurance Policy', 'invalid', 'Not Uploaded'),
            (vehicle_id, 'National Permit', 'invalid', 'Not Uploaded')
        ]
        cursor.executemany("INSERT INTO documents (vehicle_id, doc_type, status, expiry_date) VALUES (%s, %s, %s, %s)", docs)

        conn.commit()
        return jsonify({"status": "success", "message": "Vehicle registered successfully", "vehicleNo": vehicle_no})
    except Exception as e:
        conn.rollback()
        return jsonify({"error": str(e)}), 500
    finally:
        conn.close()

def normalize_date_to_iso(date_str):
    if not date_str:
        return None
    date_str = str(date_str).strip()
    m = re.match(r'^(\d{1,2})[/\-\.](\d{1,2})[/\-\.](\d{2,4})$', date_str)
    if m:
        day, month, year = int(m.group(1)), int(m.group(2)), int(m.group(3))
        if year < 100:
            year += 2000
        try:
            return f"{year:04d}-{month:02d}-{day:02d}"
        except Exception:
            pass
    try:
        return datetime.date.fromisoformat(date_str).strftime('%Y-%m-%d')
    except Exception:
        pass
    for fmt in ('%d/%m/%Y', '%d-%m-%Y', '%d %b %Y', '%d %B %Y', '%Y/%m/%d'):
        try:
            return datetime.datetime.strptime(date_str, fmt).date().strftime('%Y-%m-%d')
        except Exception:
            pass
    return date_str

def extract_dates_from_text(text):
    if not text:
        return None, None
        
    clean = re.sub(r'[ \t]+', ' ', text)
    
    # Specific labeled patterns for From date
    m_from = re.search(r'(?:Valid\s+From|Policy\s+Start|Date\s+of\s+(?:Issue|Registration|Test|Effect)|Registered\s+On|Issued\s+On|From\s*:)\s*[:\-]?\s*([0-9]{1,2}[/\-][0-9]{1,2}[/\-][0-9]{2,4}|[0-9]{4}[/\-][0-9]{1,2}[/\-][0-9]{1,2})', clean, re.I)
    from_date = m_from.group(1) if m_from else None
    
    # Specific labeled patterns for Expiry date
    m_to = re.search(r'(?:Valid\s+(?:Until|Upto|To|Till)|Registration\s+Valid\s+Until|Policy\s+Expiry|Expiry\s+Date|Expires\s+On|Permit\s+Upto|To\s*:)\s*[:\-]?\s*([0-9]{1,2}[/\-][0-9]{1,2}[/\-][0-9]{2,4}|[0-9]{4}[/\-][0-9]{1,2}[/\-][0-9]{1,2})', clean, re.I)
    to_date = m_to.group(1) if m_to else None
    
    # Fallback if either is missing: look for general dates in text
    if not from_date or not to_date:
        all_dates = re.findall(r'\b([0-9]{1,2}[/\-][0-9]{1,2}[/\-][0-9]{4}|[0-9]{4}[/\-][0-9]{1,2}[/\-][0-9]{1,2})\b', clean)
        if all_dates:
            if not from_date and len(all_dates) >= 1:
                from_date = all_dates[0]
            if not to_date:
                if len(all_dates) >= 2:
                    to_date = all_dates[-1]
                elif len(all_dates) == 1 and all_dates[0] != from_date:
                    to_date = all_dates[0]
                    
    return normalize_date_to_iso(from_date), normalize_date_to_iso(to_date)

def extract_dates_from_file(file_path):
    if not file_path or not os.path.exists(file_path):
        return None, None
    lower_path = file_path.lower()
    text = ""
    if lower_path.endswith('.pdf'):
        try:
            reader = pypdf.PdfReader(file_path)
            for page in reader.pages:
                extracted = page.extract_text()
                if extracted:
                    text += extracted + "\n"
        except Exception as e:
            print(f"Error reading PDF {file_path}: {e}")
    return extract_dates_from_text(text)

def determine_document_status(expiry_date_str):
    if not expiry_date_str or 'not uploaded' in expiry_date_str.lower():
        return 'expired'
    iso_date = normalize_date_to_iso(expiry_date_str)
    try:
        exp_date = datetime.date.fromisoformat(iso_date)
        today = datetime.date.today()
        if exp_date < today:
            return 'expired'
        elif exp_date <= today + datetime.timedelta(days=30):
            return 'expiring'
        else:
            return 'valid'
    except Exception:
        s = expiry_date_str.lower()
        if 'expired' in s or 'yesterday' in s or 'invalid' in s:
            return 'expired'
        if 'week' in s or 'day' in s or 'soon' in s:
            return 'expiring'
        return 'valid'

def get_rolling_six_months(ref_date=None):
    """Return the past 6 calendar months ending in the current month across year boundaries."""
    today = ref_date or datetime.date.today()
    months = []
    for offset in range(5, -1, -1):
        total_months = today.year * 12 + (today.month - 1) - offset
        y = total_months // 12
        m = (total_months % 12) + 1
        d = datetime.date(y, m, 1)
        months.append({
            "year": y,
            "month_num": m,
            "month": d.strftime('%b'),
            "fullMonth": f"{d.strftime('%b')} {y}"
        })
    return months

@app.route('/api/compliance/<vehicle_no>', methods=['GET'])
@require_driver_vehicle()
def get_compliance(vehicle_no):
    conn = get_db_connection()
    if not conn:
        return jsonify({"error": "Database connection failed"}), 500
        
    try:
        cursor = conn.cursor(dictionary=True)
        cursor.execute("""
            SELECT v.*, u.name as driver_name, u.phone as driver_phone, u.identity_status as driver_identity_status 
            FROM vehicles v 
            JOIN users u ON v.user_id = u.id 
            WHERE REPLACE(UPPER(v.vehicle_no), ' ', '') = %s
        """, (normalize_plate(vehicle_no),))
        vehicle = cursor.fetchone()
        
        if not vehicle:
            return jsonify({"error": "Vehicle not found"}), 404
            
        cursor.execute("SELECT doc_type, status, expiry_date FROM documents WHERE vehicle_id = %s", (vehicle['id'],))
        documents = [dict(row) for row in cursor.fetchall()]
        
        overall_status = 'valid'
        for doc in documents:
            doc_status = determine_document_status(doc.get('expiry_date')) if doc.get('expiry_date') else doc.get('status', 'valid')
            if doc_status in ('invalid', 'expired'):
                overall_status = 'invalid'
                break
            elif doc_status == 'expiring':
                overall_status = 'expiring'
                
        # Fetch actual tax data from transactions across the rolling 6-month window
        rolling_months = get_rolling_six_months()
        earliest_month = rolling_months[0]
        window_start = datetime.date(earliest_month['year'], earliest_month['month_num'], 1)
        cursor.execute("""
            SELECT SUM(amount) as total, MONTH(created_at) as m_idx, YEAR(created_at) as y_idx
            FROM transactions
            WHERE vehicle_id = %s AND type = 'debit'
              AND created_at >= %s
            GROUP BY y_idx, m_idx
        """, (vehicle['id'], window_start))
        tax_records = {(row['y_idx'], row['m_idx']): float(row['total']) for row in cursor.fetchall()}

        months = []
        total_taxes_paid = 0

        for m_info in rolling_months:
            month_name = m_info['month']
            amount = tax_records.get((m_info['year'], m_info['month_num']), 0.0)
            total_taxes_paid += amount
            height_pct = min(100, int((amount / 25000.0) * 100)) if amount > 0 else 2
            months.append({
                "month": month_name,
                "fullMonth": m_info['fullMonth'],
                "amount": f"₹{int(amount):,}",
                "height": f"{height_pct}%"
            })
            
        # Transit Logs
        cursor.execute("SELECT created_at, start_location, end_location FROM trips WHERE vehicle_id = %s ORDER BY created_at DESC LIMIT 5", (vehicle['id'],))
        trips = cursor.fetchall()
        cursor.execute("SELECT created_at, amount, description FROM transactions WHERE vehicle_id = %s AND type='debit' ORDER BY created_at DESC LIMIT 5", (vehicle['id'],))
        payments = cursor.fetchall()
        
        logs = []
        for t in trips:
            logs.append({
                "type": "system",
                "title": "Route Initialized",
                "route": f"{t['start_location']} to {t['end_location']}",
                "checkpoint": f"{t['end_location']} Checkpost",
                "tax": 0,
                "status": "Logged",
                "time": t['created_at'].strftime('%H:%M'),
                "detail": f"{t['start_location']} to {t['end_location']}",
                "dt": t['created_at']
            })
        for p in payments:
            logs.append({
                "type": "payment",
                "title": "Checkpost Clearance",
                "route": p['description'],
                "checkpoint": p['description'],
                "tax": int(p['amount']),
                "status": "Cleared",
                "time": p['created_at'].strftime('%H:%M'),
                "detail": f"₹{int(p['amount']):,} - {p['description']}",
                "dt": p['created_at']
            })
            
        logs.sort(key=lambda x: x['dt'], reverse=True)
        transit_logs = logs[:4]

        upcoming_border = trips[0]['end_location'] if trips else ("No Active Trip" if overall_status == 'valid' else "Pending Docs")
        stats = {
            "states_crossed": len(trips) if trips else 0,
            "taxes_paid": f"₹{int(total_taxes_paid):,}",
            "upcoming_border": upcoming_border,
            "distance_to_border": None,
            "history": months,
            "transit_logs": transit_logs
        }
                
        return jsonify({
            "status": "success",
            "source": "database",
            "vehicle": vehicle['vehicle_no'],
            "type": vehicle.get('type') or 'Heavy Wheeler',
            "driver_name": vehicle['driver_name'],
            "driver_phone": vehicle['driver_phone'],
            "driver_identity_status": vehicle['driver_identity_status'],
            "compliance_status": overall_status,
            "pass_token": issue_qr_pass_token(vehicle['vehicle_no']),
            "qr_ttl_seconds": QR_PASS_TTL_SECONDS,
            "stats": stats
        })
        
    except Exception as e:
        return jsonify({"error": str(e)}), 500
    finally:
        conn.close()

@app.route('/api/qr/issue/<vehicle_no>', methods=['POST'])
@require_driver_vehicle()
def issue_qr_pass(vehicle_no):
    conn = get_db_connection()
    if not conn:
        return jsonify({"error": "Database connection failed"}), 500
    try:
        cursor = conn.cursor(dictionary=True)
        cursor.execute(
            "SELECT vehicle_no FROM vehicles WHERE REPLACE(UPPER(vehicle_no), ' ', '') = %s",
            (normalize_plate(vehicle_no),),
        )
        vehicle = cursor.fetchone()
        if not vehicle:
            return jsonify({"error": "Vehicle not found"}), 404
        token = issue_qr_pass_token(vehicle['vehicle_no'])
        return jsonify({
            "status": "success",
            "vehicle": vehicle['vehicle_no'],
            "pass_token": token,
            "expires_in": QR_PASS_TTL_SECONDS,
            "single_use": True,
        })
    finally:
        conn.close()

@app.route('/api/checkpost/verify/<vehicle_no>', methods=['GET'])
def verify_checkpost_pass(vehicle_no):
    # Allows either an authenticated ADMIN session or a valid single-use QR_PASS token scoped to this vehicle.
    target_plate = normalize_plate(vehicle_no)
    raw_pass = (request.args.get('token') or request.headers.get('X-Pass-Token', '')).strip()
    admin_claims = verify_admin_token()
    qr_claims = None
    if raw_pass:
        qr_claims = verify_auth_token(raw_pass, allowed_roles={'QR_PASS'})
        if not qr_claims:
            return jsonify({"error": "Invalid or expired QR pass token"}), 401
        if normalize_plate(qr_claims.get('vehicle_no')) != target_plate:
            return jsonify({"error": "Forbidden: QR pass is scoped to a different vehicle"}), 403
    elif not admin_claims:
        return jsonify({"error": "Valid administrator session or single-use QR pass token required"}), 401

    conn = get_db_connection()
    if not conn:
        return jsonify({"error": "Database connection failed"}), 500
    try:
        conn.start_transaction()
        cursor = conn.cursor(dictionary=True)
        if qr_claims is not None:
            verifier = admin_claims.get('username') if admin_claims else 'checkpost_qr'
            cursor.execute(
                """
                UPDATE qr_passes
                SET used_at = NOW(), verified_by = %s
                WHERE jti = %s AND vehicle_no = %s AND used_at IS NULL AND expires_at >= %s
                """,
                (verifier, qr_claims.get('jti'), target_plate, int(time.time())),
            )
            if cursor.rowcount != 1:
                conn.rollback()
                return jsonify({"error": "QR pass has already been used or expired (replay rejected)"}), 409

        cursor.execute("""
            SELECT v.id, v.vehicle_no, v.type, u.name as driver_name
            FROM vehicles v
            JOIN users u ON v.user_id = u.id
            WHERE REPLACE(UPPER(v.vehicle_no), ' ', '') = %s
        """, (target_plate,))
        vehicle = cursor.fetchone()
        if not vehicle:
            conn.rollback()
            return jsonify({"error": "Vehicle not found"}), 404

        cursor.execute("""
            SELECT doc_type as name, status, expiry_date as expiry, COALESCE(admin_status, 'approved') as admin_status
            FROM documents WHERE vehicle_id = %s
        """, (vehicle['id'],))
        documents = [dict(row) for row in cursor.fetchall()]
        overall_status = 'valid'
        for doc in documents:
            if doc.get('expiry'):
                doc['status'] = determine_document_status(doc['expiry'])
            doc['type'] = doc['name']
            if doc['status'] in ('invalid', 'expired') or doc.get('admin_status') != 'approved':
                overall_status = 'invalid'
            elif doc['status'] == 'expiring' and overall_status == 'valid':
                overall_status = 'expiring'

        conn.commit()
        signal = 'GREEN' if overall_status == 'valid' else ('YELLOW' if overall_status == 'expiring' else 'RED')
        # Minimum checkpost response: never exposes phone numbers or document files.
        return jsonify({
            "status": "success",
            "vehicle": vehicle['vehicle_no'],
            "type": vehicle.get('type') or 'Heavy Wheeler',
            "driver_name": vehicle['driver_name'],
            "compliance_status": overall_status,
            "signal": signal,
            "single_use_consumed": qr_claims is not None,
            "documents": documents
        })
    except Exception as e:
        conn.rollback()
        return jsonify({"error": str(e)}), 500
    finally:
        conn.close()

@app.route('/api/documents/<vehicle_no>', methods=['GET'])
@app.route('/api/wallet/<vehicle_no>', methods=['GET'])
@require_driver_vehicle()
def get_wallet(vehicle_no):
    conn = get_db_connection()
    if not conn:
        return jsonify({"error": "Database connection failed"}), 500
        
    try:
        cursor = conn.cursor(dictionary=True)
        cursor.execute("SELECT id FROM vehicles WHERE REPLACE(UPPER(vehicle_no), ' ', '') = %s", (normalize_plate(vehicle_no),))
        vehicle = cursor.fetchone()
        
        if not vehicle:
            return jsonify({"error": "Vehicle not found"}), 404
            
        cursor.execute("""
            SELECT id, doc_type as name, from_date, status, expiry_date as expiry, file_path,
                   COALESCE(admin_status, 'approved') as admin_status,
                   rejection_reason, document_number
            FROM documents
            WHERE vehicle_id = %s
        """, (vehicle['id'],))
        documents = [dict(row) for row in cursor.fetchall()]
        
        for doc in documents:
            doc['type'] = doc['name']
            if doc.get('expiry'):
                doc['status'] = determine_document_status(doc['expiry'])
        
        return jsonify({
            "status": "success",
            "source": "database",
            "documents": documents
        })
        
    except Exception as e:
        return jsonify({"error": str(e)}), 500
    finally:
        conn.close()

@app.route('/api/documents/file/<int:doc_id>', methods=['GET'])
@require_driver_vehicle(doc_param='doc_id')
def get_document_file(doc_id):
    conn = get_db_connection()
    if not conn:
        return jsonify({"error": "Database connection failed"}), 500

    try:
        cursor = conn.cursor(dictionary=True)
        cursor.execute("SELECT file_path, doc_type FROM documents WHERE id = %s", (doc_id,))
        doc = cursor.fetchone()
        if not doc or not doc.get('file_path'):
            return jsonify({"error": "Document file not found"}), 404

        upload_root = os.path.abspath(app.config['UPLOAD_FOLDER'])
        target_path = os.path.abspath(doc['file_path'])
        if not target_path.startswith(upload_root) or not os.path.isfile(target_path):
            return jsonify({"error": "Document file unavailable on server"}), 404

        as_attachment = request.args.get('download') == '1'
        return send_file(target_path, as_attachment=as_attachment)
    except Exception as e:
        return jsonify({"error": str(e)}), 500
    finally:
        conn.close()

@app.route('/api/documents/extract-dates', methods=['POST'])
@require_authenticated
def extract_dates_route():
    file = request.files.get('file')
    if not file or file.filename == '':
        return jsonify({"error": "No file provided for date extraction"}), 400

    lower_name = (file.filename or '').lower()
    if not lower_name.endswith('.pdf'):
        return jsonify({
            "status": "success",
            "supported": False,
            "extractor": "none",
            "fromDate": None,
            "toDate": None,
            "documentStatus": None,
            "message": "Server date extraction supports digital text PDFs only. Please enter the expiry date manually for images."
        })

    temp_filename = secure_filename(f"temp_extract_{file.filename}")
    temp_path = os.path.join(app.config['UPLOAD_FOLDER'], temp_filename)
    file.save(temp_path)
    
    try:
        from_date, to_date = extract_dates_from_file(temp_path)
        status = determine_document_status(to_date) if to_date else None
        msg = None if to_date else "No selectable expiry date found in PDF. Please enter the expiry date manually."
        return jsonify({
            "status": "success",
            "supported": True,
            "extractor": "pypdf",
            "fromDate": from_date,
            "toDate": to_date,
            "documentStatus": status,
            "message": msg
        })
    except Exception as e:
        return jsonify({"error": str(e)}), 500
    finally:
        if os.path.exists(temp_path):
            try:
                os.remove(temp_path)
            except Exception:
                pass

@app.route('/api/documents/upload', methods=['POST'])
@require_driver_vehicle()
def upload_document():
    vehicle_no = request.form.get('vehicleNo')
    doc_type = request.form.get('docType')
    expiry_date = request.form.get('expiryDate')
    from_date = request.form.get('fromDate')
    doc_number = request.form.get('documentNumber')
    
    if not vehicle_no or not doc_type:
        return jsonify({"error": "Vehicle number and document type are required"}), 400
        
    conn = get_db_connection()
    if not conn:
        return jsonify({"error": "Database connection failed"}), 500
        
    try:
        cursor = conn.cursor(dictionary=True)
        cursor.execute("SELECT id, vehicle_no FROM vehicles WHERE REPLACE(UPPER(vehicle_no), ' ', '') = %s", (normalize_plate(vehicle_no),))
        vehicle = cursor.fetchone()
        
        if not vehicle:
            return jsonify({"error": "Vehicle not found"}), 404

        file = request.files.get('file')
        file_path = None
        if file and file.filename != '':
            filename = secure_filename(f"{vehicle['vehicle_no']}_{doc_type}_{file.filename}")
            file_path = os.path.join(app.config['UPLOAD_FOLDER'], filename)
            file.save(file_path)

            # If expiry date or from date wasn't supplied, automatically extract them from the file!
            if not expiry_date or not from_date:
                ext_from, ext_to = extract_dates_from_file(file_path)
                if not from_date and ext_from:
                    from_date = ext_from
                if not expiry_date and ext_to:
                    expiry_date = ext_to

        if not expiry_date:
            return jsonify({"error": "Expiry date could not be detected from document. Please specify an expiry date."}), 400
            
        # Determine status based on actual expiry date comparison
        status = determine_document_status(expiry_date)
            
        cursor.execute("SELECT id, file_path FROM documents WHERE vehicle_id = %s AND doc_type = %s", (vehicle['id'], doc_type))
        existing_doc = cursor.fetchone()
        
        if existing_doc:
            saved_file_path = file_path if file_path else existing_doc.get('file_path')
            cursor.execute("""
                UPDATE documents
                SET from_date = %s, status = %s, expiry_date = %s, file_path = %s,
                    admin_status = 'pending', rejection_reason = NULL,
                    document_number = COALESCE(%s, document_number)
                WHERE id = %s
            """, (from_date, status, expiry_date, saved_file_path, doc_number, existing_doc['id']))
            doc_id = existing_doc['id']
        else:
            saved_file_path = file_path
            cursor.execute("""
                INSERT INTO documents (vehicle_id, doc_type, from_date, status, expiry_date, file_path, admin_status, document_number)
                VALUES (%s, %s, %s, %s, %s, %s, 'pending', %s)
            """, (vehicle['id'], doc_type, from_date, status, expiry_date, file_path, doc_number))
            doc_id = cursor.lastrowid

        conn.commit()
        return jsonify({
            "status": "success",
            "id": doc_id,
            "message": f"{doc_type} updated successfully",
            "fromDate": from_date,
            "expiryDate": expiry_date,
            "documentStatus": status,
            "adminStatus": "pending",
            "filePath": saved_file_path
        })
    except Exception as e:
        conn.rollback()
        return jsonify({"error": str(e)}), 500
    finally:
        conn.close()

@app.route('/api/route/analyze', methods=['POST'])
def analyze_route():
    data = request.json or {}
    start = data.get('start')
    destination = data.get('destination')
    vehicle_no = data.get('vehicleNo')
    
    if not start or not destination:
        return jsonify({"error": "Start and destination required"}), 400
        
    truck_type = data.get('truckType') or data.get('vehicleType') or 'Heavy Wheeler'
    if vehicle_no:
        claims = verify_auth_token(
            allowed_roles={'DRIVER', 'ADMIN', 'SUPER_ADMIN'}
        )
        if not claims:
            return jsonify({"error": "Authentication token required when analyzing a registered vehicle"}), 401
        conn = get_db_connection()
        if conn:
            try:
                cursor = conn.cursor(dictionary=True)
                cursor.execute(
                    "SELECT user_id, type FROM vehicles WHERE REPLACE(UPPER(vehicle_no), ' ', '') = %s",
                    (normalize_plate(vehicle_no),)
                )
                v = cursor.fetchone()
                if v:
                    if claims.get('role') not in ('ADMIN', 'SUPER_ADMIN') and int(v['user_id']) != int(claims.get('user_id', -1)):
                        return jsonify({"error": "Forbidden: you do not own this vehicle"}), 403
                    truck_type = v['type']
            finally:
                conn.close()
        
    start_state = next((s for s in INDIAN_STATES if s['name'] == start), None)
    dest_state = next((s for s in INDIAN_STATES if s['name'] == destination), None)
    
    if not start_state or not dest_state:
        return jsonify({"error": "Invalid state names"}), 400

    transit_names = find_route(start_state['name'], dest_state['name'])
    
    if start_state['name'] != dest_state['name'] and len(transit_names) == 0 and dest_state['name'] not in ADJACENCY.get(start_state['name'], []):
        return jsonify({"error": "No valid route found between these states."}), 400

    transits = [next(s for s in INDIAN_STATES if s['name'] == name) for name in transit_names]
    
    route_states = []
    if start_state['name'] == dest_state['name']:
        route_states = [
            { "name": start_state['name'], "tax": 'Paid (Home State)', "status": 'green', "type": 'Origin & Destination', "numericTax": 0 }
        ]
    else:
        route_states.append({ "name": start_state['name'], "tax": 'Paid (Home State)', "status": 'green', "type": 'Origin', "numericTax": 0 })
        for t in transits:
            real_tax = calculate_interstate_tax(t['name'], truck_type)
            route_states.append({ "name": t['name'], "tax": f"₹{real_tax:,} / trip", "status": 'yellow', "type": 'Transit', "numericTax": real_tax })
        dest_tax = calculate_interstate_tax(dest_state['name'], truck_type)
        route_states.append({ "name": dest_state['name'], "tax": f"₹{dest_tax:,} / trip", "status": 'red', "type": 'Destination', "numericTax": dest_tax })

    total_tax = sum(s['numericTax'] for s in route_states)
    base_distance = (len(transits) + 1) * 350
    distance_variance = random.randint(0, 150)
    
    tax_breakdown = [
        {
            "state": s['name'],
            "tax": s['numericTax'],
            "type": s['type'],
            "act": get_state_statutory_act(s['name']),
            "vehicleType": truck_type
        }
        for s in route_states if s['numericTax'] > 0
    ]

    route = {
        "states": route_states,
        "totalEstimatedTax": f"₹{total_tax:,}",
        "distance": f"{base_distance + distance_variance} km",
        "duration": f"{(len(transits) + 1) * 7 + random.randint(0, 2)} hrs"
    }
    
    return jsonify({
        "status": "success",
        "route": route,
        "total_tax": total_tax,
        "intermediate_states": transit_names,
        "tax_breakdown": tax_breakdown,
        "vehicle_type": truck_type
    })

@app.route('/api/tax-rates/dataset', methods=['GET'])
def download_state_tax_dataset():
    if not STATE_TAX_DATASET_PATH.is_file():
        return jsonify({"error": "28-state tax dataset file not found"}), 404
    return send_file(
        str(STATE_TAX_DATASET_PATH),
        mimetype='text/csv',
        as_attachment=True,
        download_name='borderpass_28_state_tax_rates.csv',
    )

@app.route('/api/auth/signup', methods=['POST'])
def signup():
    data = request.json or {}
    name = (data.get('name') or '').strip()
    phone = normalize_phone(data.get('phone'))
    vehicle_no = ' '.join((data.get('vehicleNo') or '').upper().split())
    truck_type = data.get('truckType', 'Heavy Wheeler')
    password = data.get('password') or ''

    if not all([name, phone, vehicle_no, password]):
        return jsonify({"error": "Name, phone, password, and vehicle number are required"}), 400

    if len(phone) != 10:
        return jsonify({"error": "Please enter a valid 10-digit mobile number"}), 400

    pw_err = validate_password_strength(password)
    if pw_err:
        return jsonify({"error": pw_err}), 400

    conn = get_db_connection()
    if not conn:
        return jsonify({"error": "Database connection failed (MySQL offline)"}), 500
        
    try:
        cursor = conn.cursor(dictionary=True)
        # Reject registration if mobile number is already registered
        if find_user_by_phone(cursor, phone):
            return jsonify({"error": "This mobile number is already registered. Please sign in with your existing account."}), 409

        # Reject duplicate vehicle registration number
        cursor.execute(
            "SELECT id FROM vehicles WHERE REPLACE(UPPER(vehicle_no), ' ', '') = %s",
            (vehicle_no.replace(' ', ''),)
        )
        if cursor.fetchone():
            return jsonify({"error": "This vehicle registration number is already registered."}), 409

        pw_hash = generate_password_hash(password, method='pbkdf2:sha256:600000')
        # Insert new user with salted PBKDF2 password hash
        cursor.execute(
            "INSERT INTO users (name, phone, password_hash) VALUES (%s, %s, %s)",
            (name, phone, pw_hash)
        )
        user_id = cursor.lastrowid

        # Insert vehicle (new driver registrations start pending RTO fleet review)
        cursor.execute(
            "INSERT INTO vehicles (user_id, vehicle_no, type, approval_status) VALUES (%s, %s, %s, 'pending')",
            (user_id, vehicle_no, truck_type)
        )
        vehicle_id = cursor.lastrowid

        # Seed default documents for new vehicle
        docs = [
            (vehicle_id, 'Vehicle RC', 'invalid', 'Not Uploaded'),
            (vehicle_id, 'Insurance Policy', 'invalid', 'Not Uploaded'),
            (vehicle_id, 'National Permit', 'invalid', 'Not Uploaded')
        ]
        cursor.executemany("INSERT INTO documents (vehicle_id, doc_type, status, expiry_date) VALUES (%s, %s, %s, %s)", docs)

        conn.commit()
        token = issue_driver_token(user_id, phone, name)
        resp = make_response(jsonify({
            "status": "success",
            "token": token,
            "user": {"id": user_id, "name": name, "activeVehicle": vehicle_no, "role": "driver"}
        }))
        return _attach_session_cookie(resp, token)
    except mysql.connector.IntegrityError:
        if conn:
            conn.rollback()
        return jsonify({"error": "This mobile number or vehicle number is already registered."}), 409
    except Exception as e:
        if conn:
            conn.rollback()
        return jsonify({"error": str(e)}), 500
    finally:
        if conn:
            conn.close()

@app.route('/api/auth/login', methods=['POST'])
def login():
    data = request.json or {}
    phone = normalize_phone(data.get('phone'))
    password = data.get('password') or ''
    vehicle_no = ' '.join((data.get('vehicleNo') or '').upper().split())

    if len(phone) != 10:
        return jsonify({"error": "Please enter a valid 10-digit mobile number"}), 400
    if not password:
        return jsonify({"error": "Password is required to sign in"}), 400

    conn = get_db_connection()
    if not conn:
        return jsonify({"error": "Database connection failed (MySQL offline)"}), 500
        
    try:
        cursor = conn.cursor(dictionary=True)
        user = find_user_by_phone(cursor, phone)

        if not user:
            return jsonify({"error": "Invalid mobile number or password"}), 401

        stored_hash = user.get('password_hash') or ''
        if not stored_hash:
            return jsonify({
                "error": "Account password enrollment required. Phone-only login is disabled and no SMS/OTP reset provider is configured; contact your fleet or RTO administrator to enroll a password."
            }), 403

        if not check_password_hash(stored_hash, password):
            return jsonify({"error": "Invalid mobile number or password"}), 401

        # Find vehicles strictly owned by this user
        cursor.execute("SELECT vehicle_no FROM vehicles WHERE user_id = %s", (user['id'],))
        vehicles = cursor.fetchall()
        owned_plates = {v['vehicle_no'].replace(' ', '').upper(): v['vehicle_no'] for v in vehicles}

        if vehicle_no:
            normalized_input_plate = vehicle_no.replace(' ', '').upper()
            if normalized_input_plate not in owned_plates:
                return jsonify({"error": "This vehicle number is not registered under your mobile number."}), 403
            active_v = owned_plates[normalized_input_plate]
        else:
            active_v = vehicles[0]['vehicle_no'] if vehicles else "NO_VEHICLE"

        token = issue_driver_token(user['id'], user['phone'], user['name'])
        resp = make_response(jsonify({
            "status": "success",
            "token": token,
            "user": {
                "id": user['id'],
                "name": user['name'],
                "activeVehicle": active_v,
                "role": "driver"
            }
        }))
        return _attach_session_cookie(resp, token)
    except Exception as e:
        return jsonify({"error": str(e)}), 500
    finally:
        if conn:
            conn.close()

@app.route('/api/auth/reset-password', methods=['POST'])
def request_password_reset():
    return jsonify({
        "error": "Automated password reset is unavailable because no verified SMS/OTP or email provider is configured. Contact your fleet or RTO administrator for verified password enrollment."
    }), 501

@app.route('/api/auth/logout', methods=['POST'])
def logout():
    claims = verify_auth_token(allowed_roles={'DRIVER', 'ADMIN', 'SUPER_ADMIN'})
    if claims and claims.get('jti'):
        conn = get_db_connection()
        if conn:
            try:
                cursor = conn.cursor()
                cursor.execute(
                    "INSERT IGNORE INTO revoked_tokens (jti, expires_at) VALUES (%s, %s)",
                    (claims['jti'], int(claims.get('exp', int(time.time())))),
                )
                conn.commit()
                cursor.close()
            finally:
                conn.close()
    resp = make_response(jsonify({"status": "success", "message": "Signed out and session token revoked."}))
    return _clear_session_cookie(resp)

@app.route('/api/auth/me', methods=['GET'])
@require_authenticated
def get_current_session():
    claims = g.auth_claims
    role = str(claims.get('role', '')).upper()
    conn = get_db_connection()
    if not conn:
        return jsonify({"error": "Database connection failed"}), 500
    try:
        cursor = conn.cursor(dictionary=True)
        if role in ('ADMIN', 'SUPER_ADMIN'):
            cursor.execute(
                "SELECT id, username, name, role, department FROM admins WHERE id = %s",
                (claims.get('id'),),
            )
            admin = cursor.fetchone()
            if not admin:
                return jsonify({"error": "Admin account not found"}), 401
            return jsonify({
                "status": "success",
                "authenticated": True,
                "session": {
                    "id": admin['id'],
                    "username": admin['username'],
                    "name": admin['name'],
                    "role": admin['role'],
                    "department": admin['department'],
                    "isAdmin": True,
                }
            })

        cursor.execute("SELECT id, name FROM users WHERE id = %s", (claims.get('user_id'),))
        user = cursor.fetchone()
        if not user:
            return jsonify({"error": "Driver account not found"}), 401
        cursor.execute("SELECT vehicle_no FROM vehicles WHERE user_id = %s ORDER BY id ASC", (user['id'],))
        vehicles = [r['vehicle_no'] for r in cursor.fetchall()]
        return jsonify({
            "status": "success",
            "authenticated": True,
            "session": {
                "id": user['id'],
                "name": user['name'],
                "role": "driver",
                "isAdmin": False,
                "activeVehicle": vehicles[0] if vehicles else "NO_VEHICLE",
                "vehicles": vehicles,
            }
        })
    finally:
        conn.close()

@app.route('/api/admin/drivers/<int:user_id>/enroll-password', methods=['POST'])
@require_admin
def admin_enroll_driver_password(user_id):
    data = request.json or {}
    new_pw = data.get('password') or ''
    pw_err = validate_password_strength(new_pw)
    if pw_err:
        return jsonify({"error": pw_err}), 400

    conn = get_db_connection()
    if not conn:
        return jsonify({"error": "Database connection failed"}), 500
    try:
        cursor = conn.cursor(dictionary=True)
        cursor.execute("SELECT id, name FROM users WHERE id = %s", (user_id,))
        driver = cursor.fetchone()
        if not driver:
            return jsonify({"error": "Driver account not found"}), 404
        pw_hash = generate_password_hash(new_pw, method='pbkdf2:sha256:600000')
        cursor.execute("UPDATE users SET password_hash = %s WHERE id = %s", (pw_hash, user_id))
        cursor.execute(
            """
            INSERT INTO audit_logs (admin_id, admin_name, action, target_type, target_id, details)
            VALUES (%s, %s, 'DRIVER_PASSWORD_ENROLL', 'user', %s, 'Enrolled driver password')
            """,
            (g.admin_claims.get('id'), g.admin_claims.get('name'), str(user_id)),
        )
        conn.commit()
        return jsonify({"status": "success", "message": "Driver password enrolled successfully."})
    except Exception as e:
        conn.rollback()
        return jsonify({"error": str(e)}), 500
    finally:
        conn.close()

def _parse_positive_finite_amount(raw_amount):
    try:
        amount = float(raw_amount)
    except (TypeError, ValueError):
        return None
    if not math.isfinite(amount) or amount <= 0:
        return None
    return round(amount, 2)

def _db_error_message(exc):
    msg = str(exc)
    if 'Unknown column' in msg:
        return f"{msg} — run 'python migrate_schema.py' in backend/ to update the database schema."
    return msg

@app.route('/api/wallet/balance/<vehicle_no>', methods=['GET'])
@require_driver_vehicle()
def get_wallet_balance(vehicle_no):
    conn = get_db_connection()
    if not conn:
        return jsonify({"error": "Database connection failed"}), 500
    try:
        cursor = conn.cursor(dictionary=True)
        cursor.execute("SELECT id, wallet_balance FROM vehicles WHERE REPLACE(UPPER(vehicle_no), ' ', '') = %s", (normalize_plate(vehicle_no),))
        vehicle = cursor.fetchone()
        if not vehicle:
            return jsonify({"error": "Vehicle not found"}), 404
        
        cursor.execute("SELECT amount, type, description, DATE_FORMAT(created_at, '%Y-%m-%d %H:%i') as time FROM transactions WHERE vehicle_id = %s ORDER BY created_at DESC", (vehicle['id'],))
        transactions = cursor.fetchall()
        
        return jsonify({
            "status": "success",
            "balance": float(vehicle['wallet_balance']),
            "transactions": transactions,
            "paymentProviderConfigured": bool(PAYMENT_WEBHOOK_SECRET),
            "ledgerMode": "live_gateway" if PAYMENT_WEBHOOK_SECRET else "demo_ledger",
        })
    except Exception as e:
        return jsonify({"error": _db_error_message(e)}), 500
    finally:
        conn.close()

def _execute_demo_ledger_credit(vehicle_no, raw_amount, raw_idem_key):
    amount = _parse_positive_finite_amount(raw_amount)
    if amount is None:
        return jsonify({"error": "Amount must be a finite number greater than zero"}), 400

    idem_key = (str(raw_idem_key or '').strip()[:128]) or None
    conn = get_db_connection()
    if not conn:
        return jsonify({"error": "Database connection failed"}), 500
    try:
        conn.start_transaction()
        cursor = conn.cursor(dictionary=True)
        cursor.execute(
            "SELECT id, wallet_balance FROM vehicles WHERE REPLACE(UPPER(vehicle_no), ' ', '') = %s FOR UPDATE",
            (normalize_plate(vehicle_no),),
        )
        vehicle = cursor.fetchone()
        if not vehicle:
            conn.rollback()
            return jsonify({"error": "Vehicle not found"}), 404

        vid = vehicle['id']
        if idem_key:
            cursor.execute(
                "SELECT id FROM transactions WHERE vehicle_id = %s AND idempotency_key = %s",
                (vid, idem_key),
            )
            if cursor.fetchone():
                conn.rollback()
                return jsonify({
                    "status": "success",
                    "duplicate": True,
                    "mode": "demo_ledger",
                    "message": "Duplicate demo credit ignored (idempotent).",
                    "newBalance": float(vehicle['wallet_balance']),
                })

        cursor.execute("UPDATE vehicles SET wallet_balance = wallet_balance + %s WHERE id = %s", (amount, vid))
        cursor.execute(
            "INSERT INTO transactions (vehicle_id, amount, type, description, idempotency_key) VALUES (%s, %s, 'credit', 'Demo Ledger Credit (Simulated)', %s)",
            (vid, amount, idem_key),
        )
        cursor.execute("SELECT wallet_balance FROM vehicles WHERE id = %s", (vid,))
        new_balance = float(cursor.fetchone()['wallet_balance'])
        conn.commit()
        return jsonify({
            "status": "success",
            "mode": "demo_ledger",
            "message": "Demo ledger credit recorded (no real money processed).",
            "newBalance": new_balance,
        })
    except Exception as e:
        conn.rollback()
        return jsonify({"error": str(e)}), 500
    finally:
        conn.close()

@app.route('/api/wallet/demo-credit', methods=['POST'])
@app.route('/api/wallet/topup', methods=['POST'])
@require_driver_vehicle()
def topup_wallet():
    data = request.json or {}
    vehicle_no = data.get('vehicleNo')
    raw_amount = data.get('amount')

    if not vehicle_no or raw_amount is None:
        return jsonify({"error": "Vehicle number and amount are required"}), 400

    if PAYMENT_WEBHOOK_SECRET:
        return jsonify({
            "error": "Direct top-up is disabled when a live payment gateway is configured. Create a payment order and wait for signed webhook confirmation."
        }), 403

    return _execute_demo_ledger_credit(vehicle_no, raw_amount, data.get('idempotencyKey'))

@app.route('/api/wallet/orders', methods=['POST'])
@require_driver_vehicle()
def create_payment_order():
    if not PAYMENT_WEBHOOK_SECRET:
        return jsonify({
            "error": "Live payment gateway is not configured (PAYMENT_WEBHOOK_SECRET unset). Demo/test ledger only."
        }), 501

    data = request.json or {}
    vehicle_no = data.get('vehicleNo')
    amount = _parse_positive_finite_amount(data.get('amount'))
    if not vehicle_no or amount is None:
        return jsonify({"error": "Valid vehicle number and positive amount are required"}), 400

    conn = get_db_connection()
    if not conn:
        return jsonify({"error": "Database connection failed"}), 500
    try:
        cursor = conn.cursor(dictionary=True)
        cursor.execute(
            "SELECT id FROM vehicles WHERE REPLACE(UPPER(vehicle_no), ' ', '') = %s",
            (normalize_plate(vehicle_no),),
        )
        vehicle = cursor.fetchone()
        if not vehicle:
            return jsonify({"error": "Vehicle not found"}), 404
        order_id = f"ord_{secrets.token_hex(12)}"
        cursor.execute(
            "INSERT INTO payment_orders (order_id, vehicle_id, amount, status) VALUES (%s, %s, %s, 'created')",
            (order_id, vehicle['id'], amount),
        )
        conn.commit()
        return jsonify({
            "status": "success",
            "orderId": order_id,
            "amount": amount,
            "orderStatus": "created",
        })
    except Exception as e:
        conn.rollback()
        return jsonify({"error": str(e)}), 500
    finally:
        conn.close()

@app.route('/api/wallet/webhook', methods=['POST'])
def payment_webhook():
    if not PAYMENT_WEBHOOK_SECRET:
        return jsonify({"error": "Payment webhook secret is not configured"}), 501

    raw_body = request.get_data() or b''
    sig_header = request.headers.get('X-Payment-Signature', '').strip()
    expected_sig = hmac.new(PAYMENT_WEBHOOK_SECRET.encode('utf-8'), raw_body, hashlib.sha256).hexdigest()
    if not sig_header or not hmac.compare_digest(sig_header, expected_sig):
        return jsonify({"error": "Invalid payment webhook signature"}), 401

    try:
        payload = json.loads(raw_body.decode('utf-8'))
    except Exception:
        return jsonify({"error": "Invalid webhook JSON payload"}), 400

    order_id = (payload.get('orderId') or '').strip()
    payment_id = (payload.get('paymentId') or '').strip()
    pay_status = (payload.get('status') or '').strip().lower()
    amount = _parse_positive_finite_amount(payload.get('amount'))

    if not order_id or not payment_id:
        return jsonify({"error": "orderId and paymentId are required"}), 400

    conn = get_db_connection()
    if not conn:
        return jsonify({"error": "Database connection failed"}), 500
    try:
        conn.start_transaction()
        cursor = conn.cursor(dictionary=True)
        cursor.execute(
            "SELECT id, vehicle_id, amount, status FROM payment_orders WHERE order_id = %s FOR UPDATE",
            (order_id,),
        )
        order = cursor.fetchone()
        if not order:
            conn.rollback()
            return jsonify({"error": "Payment order not found"}), 404

        if order['status'] == 'paid':
            conn.rollback()
            return jsonify({"status": "success", "duplicate": True, "message": "Callback already processed."})

        if pay_status != 'paid':
            cursor.execute("UPDATE payment_orders SET status = 'failed', payment_id = %s WHERE id = %s", (payment_id, order['id']))
            conn.commit()
            return jsonify({"status": "error", "error": "Payment did not succeed; balance not credited."}), 400

        if amount is None or abs(float(order['amount']) - amount) > 0.01:
            conn.rollback()
            return jsonify({"error": "Payment amount mismatch"}), 400

        vid = order['vehicle_id']
        cursor.execute(
            "SELECT id FROM vehicles WHERE id = %s FOR UPDATE",
            (vid,),
        )
        cursor.fetchone()

        cursor.execute(
            "SELECT id FROM transactions WHERE vehicle_id = %s AND idempotency_key = %s",
            (vid, payment_id),
        )
        if cursor.fetchone():
            conn.rollback()
            return jsonify({"status": "success", "duplicate": True, "message": "Duplicate payment callback ignored."})

        cursor.execute("UPDATE payment_orders SET status = 'paid', payment_id = %s WHERE id = %s", (payment_id, order['id']))
        cursor.execute("UPDATE vehicles SET wallet_balance = wallet_balance + %s WHERE id = %s", (amount, vid))
        cursor.execute(
            "INSERT INTO transactions (vehicle_id, amount, type, description, idempotency_key) VALUES (%s, %s, 'credit', %s, %s)",
            (vid, amount, f"Verified Payment {order_id}", payment_id),
        )
        conn.commit()
        return jsonify({"status": "success", "message": "Verified payment credited."})
    except Exception as e:
        conn.rollback()
        return jsonify({"error": str(e)}), 500
    finally:
        conn.close()

@app.route('/api/toll/deduct', methods=['POST'])
@require_driver_vehicle()
def deduct_toll():
    data = request.json or {}
    vehicle_no = data.get('vehicleNo')
    raw_amount = data.get('amount')
    location = data.get('location', 'Highway Toll Plaza')
    idem_key = (str(data.get('idempotencyKey') or '').strip()[:128]) or None

    if not vehicle_no or raw_amount is None:
        return jsonify({"error": "Vehicle number and amount are required"}), 400

    amount = _parse_positive_finite_amount(raw_amount)
    if amount is None:
        return jsonify({"error": "Toll amount must be a finite number greater than zero"}), 400

    conn = get_db_connection()
    if not conn:
        return jsonify({"error": "Database connection failed"}), 500
    try:
        conn.start_transaction()
        cursor = conn.cursor(dictionary=True)
        cursor.execute(
            "SELECT id, wallet_balance FROM vehicles WHERE REPLACE(UPPER(vehicle_no), ' ', '') = %s FOR UPDATE",
            (normalize_plate(vehicle_no),),
        )
        vehicle = cursor.fetchone()
        if not vehicle:
            conn.rollback()
            return jsonify({"error": "Vehicle not found"}), 404

        vid = vehicle['id']
        if idem_key:
            cursor.execute(
                "SELECT id FROM transactions WHERE vehicle_id = %s AND idempotency_key = %s",
                (vid, idem_key),
            )
            if cursor.fetchone():
                conn.rollback()
                return jsonify({
                    "status": "success",
                    "duplicate": True,
                    "message": "Duplicate toll deduction ignored (idempotent).",
                    "newBalance": float(vehicle['wallet_balance']),
                })

        # Atomic conditional balance deduction guards against race-condition overdrafts.
        cursor.execute(
            "UPDATE vehicles SET wallet_balance = wallet_balance - %s WHERE id = %s AND wallet_balance >= %s",
            (amount, vid, amount),
        )
        if cursor.rowcount != 1:
            conn.rollback()
            return jsonify({"status": "error", "message": "Insufficient balance. Ledger deduction failed."}), 400

        cursor.execute(
            "INSERT INTO transactions (vehicle_id, amount, type, description, idempotency_key) VALUES (%s, %s, 'debit', %s, %s)",
            (vid, amount, f'Demo Checkpost Deduction at {location}', idem_key),
        )
        cursor.execute("SELECT wallet_balance FROM vehicles WHERE id = %s", (vid,))
        new_balance = float(cursor.fetchone()['wallet_balance'])
        conn.commit()
        return jsonify({
            "status": "success",
            "mode": "demo_ledger" if not PAYMENT_WEBHOOK_SECRET else "live_gateway",
            "message": "Ledger deduction completed.",
            "newBalance": new_balance,
        })
    except Exception as e:
        conn.rollback()
        return jsonify({"error": str(e)}), 500
    finally:
        conn.close()


@app.route('/api/trips/start', methods=['POST'])
@require_driver_vehicle()
def start_trip():
    data = request.json or {}
    vehicle_no = data.get('vehicleNo')
    start_loc = data.get('start')
    end_loc = data.get('destination')
    
    conn = get_db_connection()
    if not conn:
        return jsonify({"error": "DB connection failed"}), 500
        
    try:
        cursor = conn.cursor(dictionary=True)
        cursor.execute("SELECT id, type FROM vehicles WHERE REPLACE(UPPER(vehicle_no), ' ', '') = %s", (normalize_plate(vehicle_no),))
        vehicle = cursor.fetchone()
        if not vehicle:
            return jsonify({"error": "Vehicle not found"}), 404

        truck_type = vehicle.get('type') or 'Heavy Wheeler'
        computed_tax = 0.0
        if start_loc and end_loc and start_loc != end_loc:
            transit_names = find_route(start_loc, end_loc)
            for st_name in [*transit_names, end_loc]:
                computed_tax += float(calculate_interstate_tax(st_name, truck_type))

        cursor.execute(
            "INSERT INTO trips (vehicle_id, start_location, end_location, total_tax) VALUES (%s, %s, %s, %s)",
            (vehicle['id'], start_loc, end_loc, computed_tax)
        )
        conn.commit()
        return jsonify({"status": "success", "message": "Trip logged successfully", "total_tax": computed_tax})
    except Exception as e:
        return jsonify({"error": str(e)}), 500
    finally:
        conn.close()

@app.route('/api/driver/verify-face', methods=['POST'])
@require_driver_vehicle()
def verify_driver_face():
    data = request.json or {}
    scanned_vehicle = (data.get('scannedVehicle') or '').strip().upper()
    current_person = (data.get('scannedPerson') or '').strip().lower()
    if not current_person:
        return jsonify({"status": "error", "message": "scannedPerson is required"}), 400
    
    conn = get_db_connection()
    if not conn:
        return jsonify({"error": "Database connection failed"}), 500
        
    try:
        cursor = conn.cursor(dictionary=True)
        # 1. Fetch the vehicle being inspected and its assigned registered driver
        cursor.execute("""
            SELECT v.vehicle_no, u.id as user_id, u.name as driver_name, u.phone as driver_phone
            FROM vehicles v
            JOIN users u ON v.user_id = u.id
            WHERE REPLACE(UPPER(v.vehicle_no), ' ', '') = %s
        """, (normalize_plate(scanned_vehicle),))
        vehicle_info = cursor.fetchone()
        
        if not vehicle_info:
            return jsonify({"status": "error", "message": f"Vehicle {scanned_vehicle} not found"}), 404
            
        registered_driver_name = vehicle_info['driver_name'].strip()
        
        # 2. Check driver assignment record strictly (simulated DB check, not camera biometrics)
        cursor.execute("""
            SELECT v.vehicle_no, u.name as driver_name, u.phone as driver_phone
            FROM vehicles v
            JOIN users u ON v.user_id = u.id
            WHERE LOWER(TRIM(u.name)) = %s OR u.phone = %s
        """, (current_person, current_person))
        person_info = cursor.fetchone()
        
        if person_info:
            bound_vehicle = person_info['vehicle_no'].strip().upper()
            bound_driver = person_info['driver_name'].strip()
            if normalize_plate(bound_vehicle) != normalize_plate(scanned_vehicle):
                return jsonify({
                    "status": "error",
                    "error": "Driver registered to another vehicle",
                    "message": f"Driver {bound_driver} is assigned to vehicle {bound_vehicle}, not {scanned_vehicle} (Registered: {registered_driver_name}).",
                    "registeredVehicle": bound_vehicle,
                    "registeredDriver": bound_driver,
                    "targetVehicle": scanned_vehicle,
                    "targetDriver": registered_driver_name
                }), 400
        elif registered_driver_name.lower() != current_person:
            return jsonify({
                "status": "error",
                "error": "Driver record mismatch",
                "message": f"Driver '{current_person}' does not match registered driver {registered_driver_name} for {scanned_vehicle}.",
                "targetVehicle": scanned_vehicle,
                "targetDriver": registered_driver_name
            }), 400
                
        return jsonify({
            "status": "success",
            "message": f"Driver-vehicle assignment matched: {registered_driver_name} is registered for {vehicle_info['vehicle_no']} (simulated record check).",
            "vehicle": vehicle_info['vehicle_no'],
            "driver": registered_driver_name
        })
    except Exception as e:
        return jsonify({"error": str(e)}), 500
    finally:
        conn.close()


def ensure_document_columns():
    conn = get_db_connection()
    if conn:
        try:
            cursor = conn.cursor()
            try:
                cursor.execute("ALTER TABLE documents ADD COLUMN admin_status VARCHAR(20) DEFAULT 'approved'")
            except Exception:
                pass
            try:
                cursor.execute("ALTER TABLE documents ADD COLUMN rejection_reason VARCHAR(255) DEFAULT NULL")
            except Exception:
                pass
            try:
                cursor.execute("ALTER TABLE documents ADD COLUMN document_number VARCHAR(100) DEFAULT NULL")
            except Exception:
                pass
            try:
                cursor.execute("ALTER TABLE vehicles ADD COLUMN rejection_reason VARCHAR(255) DEFAULT NULL")
            except Exception:
                pass
            conn.commit()
            cursor.close()
        except Exception as e:
            print("Migration note:", e)
        finally:
            conn.close()

try:
    ensure_document_columns()
except Exception:
    pass


def _compute_doc_validity(expiry_date, current_status=None):
    """Evaluate a document's live expiry validity without mixing in admin review state."""
    if expiry_date and 'not uploaded' not in str(expiry_date).lower():
        return determine_document_status(str(expiry_date))
    normalized = str(current_status or '').strip().lower()
    if normalized in ('valid', 'expiring', 'expired', 'invalid'):
        return normalized
    return 'invalid'


@app.route('/api/admin/documents', methods=['GET'])
@require_admin
def get_admin_documents():
    conn = get_db_connection()
    if not conn:
        return jsonify({"error": "Database connection failed"}), 500
    try:
        cursor = conn.cursor(dictionary=True)
        cursor.execute("""
            SELECT d.id, d.vehicle_id, v.vehicle_no, v.type as vehicle_type, 
                   u.name as driver_name, u.phone as driver_phone,
                   d.doc_type as name, d.from_date, d.status, d.expiry_date as expiry,
                   d.file_path, d.admin_status, d.rejection_reason
            FROM documents d
            JOIN vehicles v ON d.vehicle_id = v.id
            JOIN users u ON v.user_id = u.id
            ORDER BY d.id DESC
        """)
        docs = [dict(r) for r in cursor.fetchall()]
        for doc in docs:
            doc['type'] = doc['name']
            doc['doc_type'] = doc['name']
            doc['expiry_date'] = doc['expiry']
            doc['status'] = _compute_doc_validity(doc.get('expiry'), doc.get('status'))
            if not doc.get('admin_status'):
                doc['admin_status'] = 'approved'
        return jsonify({"status": "success", "documents": docs})
    except Exception as e:
        return jsonify({"error": str(e)}), 500
    finally:
        conn.close()

@app.route('/api/admin/documents/<int:doc_id>/action', methods=['POST'])
@require_admin
def review_admin_document(doc_id):
    data = request.json or {}
    action = str(data.get('action') or '').strip().lower()
    reason = str(
        data.get('rejectionReason')
        or data.get('rejection_reason')
        or data.get('reason')
        or data.get('remarks')
        or ''
    ).strip()

    if action not in ('approve', 'reject'):
        return jsonify({"error": "Invalid action. Use 'approve' or 'reject'."}), 400

    conn = get_db_connection()
    if not conn:
        return jsonify({"error": "Database connection failed"}), 500
    try:
        cursor = conn.cursor(dictionary=True)
        cursor.execute("""
            SELECT d.id, d.doc_type, d.expiry_date, d.status,
                   COALESCE(d.admin_status, 'approved') as admin_status,
                   v.vehicle_no
            FROM documents d
            LEFT JOIN vehicles v ON d.vehicle_id = v.id
            WHERE d.id = %s
        """, (doc_id,))
        doc = cursor.fetchone()
        if not doc:
            return jsonify({"error": "Document not found"}), 404

        target_admin_status = 'approved' if action == 'approve' else 'rejected'
        if str(doc.get('admin_status') or '').lower() == target_admin_status:
            return jsonify({"error": f"Document is already {target_admin_status}."}), 409

        # Keep expiry validity strictly independent of the review decision.
        validity = _compute_doc_validity(doc.get('expiry_date'), doc.get('status'))
        if action == 'approve':
            saved_reason = None
            cursor.execute("""
                UPDATE documents 
                SET admin_status = 'approved', status = %s, rejection_reason = NULL 
                WHERE id = %s
            """, (validity, doc_id))
        else:
            saved_reason = reason or 'Document rejected by RTO inspector verification.'
            cursor.execute("""
                UPDATE documents 
                SET admin_status = 'rejected', status = %s, rejection_reason = %s 
                WHERE id = %s
            """, (validity, saved_reason, doc_id))

        admin_id = g.admin_claims.get('id') or g.admin_claims.get('admin_id') or 1
        admin_name = g.admin_claims.get('name') or 'RTO Admin Officer'
        plate = doc.get('vehicle_no') or f"DOC-{doc_id}"
        detail_suffix = f" ({saved_reason})" if saved_reason else (
            " [Validity: Expired]" if validity == 'expired' else ""
        )
        cursor.execute("""
            INSERT INTO audit_logs (admin_id, admin_name, action, target_type, target_id, details)
            VALUES (%s, %s, %s, 'document', %s, %s)
        """, (
            admin_id,
            admin_name,
            f"DOCUMENT_{action.upper()}",
            str(doc_id),
            f"{doc.get('doc_type') or 'Document'} for {plate} {action}d{detail_suffix}."
        ))

        conn.commit()
        return jsonify({
            "status": "success",
            "message": f"Document {action}d successfully",
            "admin_status": target_admin_status,
            "document_status": validity,
            "rejection_reason": saved_reason
        })
    except Exception as e:
        conn.rollback()
        return jsonify({"error": str(e)}), 500
    finally:
        conn.close()

@app.route('/api/trips/<vehicle_no>', methods=['GET'])
@require_driver_vehicle()
def get_trips(vehicle_no):
    conn = get_db_connection()
    if not conn:
        return jsonify({"error": "Database connection failed"}), 500
    try:
        cursor = conn.cursor(dictionary=True)
        cursor.execute("SELECT id FROM vehicles WHERE REPLACE(UPPER(vehicle_no), ' ', '') = %s", (normalize_plate(vehicle_no),))
        vehicle = cursor.fetchone()
        if not vehicle:
            return jsonify({"status": "success", "trips": []})
        cursor.execute("""
            SELECT id, start_location, end_location, total_tax, created_at
            FROM trips
            WHERE vehicle_id = %s
            ORDER BY created_at DESC
        """, (vehicle['id'],))
        trips = []
        for r in cursor.fetchall():
            row = dict(r)
            transits = find_route(row.get('start_location'), row.get('end_location'))
            row['intermediate'] = ' -> '.join(transits) if transits else 'Direct State Border'
            row['checkpoint'] = f"{row.get('end_location')} Border Checkpost" if row.get('end_location') else 'State Checkpost'
            row['status'] = 'Completed'
            trips.append(row)
        return jsonify({"status": "success", "trips": trips})
    except Exception as e:
        return jsonify({"error": str(e)}), 500
    finally:
        conn.close()

@app.route('/api/analytics/tax/<vehicle_no>', methods=['GET'])
@require_driver_vehicle()
def get_tax_analytics(vehicle_no):
    rolling_months = get_rolling_six_months()
    earliest = rolling_months[0]
    window_start = datetime.date(earliest['year'], earliest['month_num'], 1)

    db_state_taxes = {}
    db_tolls = {}
    conn = get_db_connection()
    if conn:
        try:
            cursor = conn.cursor(dictionary=True)
            cursor.execute("SELECT id FROM vehicles WHERE REPLACE(UPPER(vehicle_no), ' ', '') = %s", (normalize_plate(vehicle_no),))
            vehicle = cursor.fetchone()
            if vehicle:
                vid = vehicle['id']
                cursor.execute("""
                    SELECT YEAR(created_at) as y_idx, MONTH(created_at) as m_idx, SUM(total_tax) as total
                    FROM trips
                    WHERE vehicle_id = %s AND created_at >= %s
                    GROUP BY y_idx, m_idx
                """, (vid, window_start))
                for row in cursor.fetchall():
                    db_state_taxes[(row['y_idx'], row['m_idx'])] = int(float(row['total'] or 0))

                cursor.execute("""
                    SELECT YEAR(created_at) as y_idx, MONTH(created_at) as m_idx, SUM(amount) as total
                    FROM transactions
                    WHERE vehicle_id = %s AND type = 'debit' AND created_at >= %s
                    GROUP BY y_idx, m_idx
                """, (vid, window_start))
                for row in cursor.fetchall():
                    db_tolls[(row['y_idx'], row['m_idx'])] = int(float(row['total'] or 0))
        except Exception:
            pass
        finally:
            conn.close()

    analytics = []
    for m_info in rolling_months:
        key = (m_info['year'], m_info['month_num'])
        state_tax = db_state_taxes.get(key, 0)
        toll_charges = db_tolls.get(key, 0)
        analytics.append({
            "month": m_info['month'],
            "fullMonth": m_info['fullMonth'],
            "stateTax": state_tax,
            "tollCharges": toll_charges,
            "total": state_tax + toll_charges
        })
    return jsonify({"status": "success", "analytics": analytics})



# ==============================================================================
# ENTERPRISE ADMIN MANAGEMENT API ENDPOINTS
# ==============================================================================

@app.route('/api/admin/login', methods=['POST'])
def admin_login():
    data = request.json or {}
    username = (data.get('username') or '').strip()
    password = (data.get('password') or '').strip()

    if not username or not password:
        return jsonify({"error": "Admin identifier and password are required"}), 400

    conn = get_db_connection()
    if not conn:
        return jsonify({"error": "Database connection offline"}), 503

    try:
        cursor = conn.cursor(dictionary=True)
        cursor.execute("SELECT id, username, password, role, name, department FROM admins WHERE username = %s", (username,))
        admin = cursor.fetchone()

        stored_pw = admin['password'] if admin else ''
        pw_ok = False
        if admin:
            if stored_pw.startswith(('pbkdf2:', 'scrypt:')):
                pw_ok = check_password_hash(stored_pw, password)
            else:
                pw_ok = hmac.compare_digest(stored_pw, password)

        if not admin or not pw_ok:
            return jsonify({"error": "Invalid administrator credentials or unauthorized clearance level."}), 401

        cursor.execute("""
            INSERT INTO audit_logs (admin_id, admin_name, action, target_type, target_id, details)
            VALUES (%s, %s, 'ADMIN_LOGIN', 'system', %s, 'Administrative session authenticated')
        """, (admin['id'], admin['name'], admin['username']))
        conn.commit()

        token = issue_admin_token(admin)
        resp = make_response(jsonify({
            "status": "success",
            "token": token,
            "admin": {
                "id": admin['id'],
                "username": admin['username'],
                "name": admin['name'],
                "role": admin['role'],
                "department": admin['department']
            }
        }))
        return _attach_session_cookie(resp, token)
    except Exception as e:
        return jsonify({"error": str(e)}), 500
    finally:
        conn.close()


@app.route('/api/admin/dashboard/stats', methods=['GET'])
@require_admin
def get_admin_dashboard_stats():
    conn = get_db_connection()
    if not conn:
        return jsonify({"error": "Database connection offline"}), 503

    try:
        cursor = conn.cursor(dictionary=True)
        cursor.execute("""
            SELECT id, COALESCE(approval_status, 'approved') as approval_status
            FROM vehicles
        """)
        vehicle_rows = cursor.fetchall()
        seen_vehicle_ids = set()
        total_v = 0
        pending_v = 0
        approved_v = 0
        rejected_v = 0
        suspended_v = 0
        for vr in vehicle_rows:
            vid = vr.get('id')
            if vid is not None and vid in seen_vehicle_ids:
                continue
            if vid is not None:
                seen_vehicle_ids.add(vid)
            total_v += 1
            st = str(vr.get('approval_status') or 'approved').strip().lower()
            if st == 'pending':
                pending_v += 1
            elif st == 'rejected':
                rejected_v += 1
            elif st == 'suspended':
                suspended_v += 1
            else:
                approved_v += 1

        cursor.execute("SELECT COUNT(*) as count FROM users")
        total_d = cursor.fetchone()['count']

        cursor.execute("""
            SELECT id, status, expiry_date, COALESCE(admin_status, 'approved') as admin_status
            FROM documents
        """)
        doc_rows = cursor.fetchall()
        seen_doc_ids = set()
        pending_docs = 0
        rejected_docs = 0
        expiring_docs = 0
        expired_docs = 0
        for dr in doc_rows:
            did = dr.get('id')
            if did is not None and did in seen_doc_ids:
                continue
            if did is not None:
                seen_doc_ids.add(did)
            review_st = str(dr.get('admin_status') or 'approved').strip().lower()
            if review_st == 'pending':
                pending_docs += 1
            elif review_st == 'rejected':
                rejected_docs += 1

            validity = _compute_doc_validity(dr.get('expiry_date'), dr.get('status'))
            if validity == 'expired':
                expired_docs += 1
            elif validity == 'expiring':
                expiring_docs += 1

        cursor.execute("SELECT admin_name, action, target_type, target_id, details, created_at FROM audit_logs ORDER BY created_at DESC LIMIT 8")
        activities = [dict(r) for r in cursor.fetchall()]

        cursor.execute("""
            SELECT v.vehicle_no, v.type, u.name as driver_name, u.phone as driver_phone,
                   COALESCE(v.approval_status, 'approved') as approval_status,
                   v.rejection_reason
            FROM vehicles v
            JOIN users u ON v.user_id = u.id
            ORDER BY v.id DESC LIMIT 6
        """)
        recent_vehicles = [dict(r) for r in cursor.fetchall()]

        return jsonify({
            "status": "success",
            "stats": {
                "total_vehicles": total_v,
                "total_drivers": total_d,
                "pending_vehicle_approvals": pending_v,
                "pending_document_approvals": pending_docs,
                "approved_vehicles": approved_v,
                "rejected_vehicles": rejected_v,
                "suspended_vehicles": suspended_v,
                "rejected_documents": rejected_docs,
                "expiring_documents": expiring_docs,
                "expired_documents": expired_docs
            },
            "recent_activities": activities,
            "recent_vehicles": recent_vehicles
        })
    except Exception as e:
        return jsonify({"error": str(e)}), 500
    finally:
        conn.close()


@app.route('/api/admin/vehicles/all', methods=['GET'])
@require_admin
def get_admin_all_vehicles():
    conn = get_db_connection()
    if not conn:
        return jsonify({"error": "Database connection offline"}), 500
    try:
        cursor = conn.cursor(dictionary=True)
        cursor.execute("""
            SELECT v.id, v.vehicle_no, v.type, u.name as driver_name, u.phone as driver_phone,
                   COALESCE(v.approval_status, 'approved') as approval_status,
                   v.rejection_reason,
                   u.identity_status,
                   (SELECT COUNT(*) FROM documents d WHERE d.vehicle_id = v.id) as doc_count,
                   (SELECT COUNT(*) FROM documents d WHERE d.vehicle_id = v.id AND d.admin_status = 'approved') as approved_doc_count,
                   (SELECT COUNT(*) FROM documents d WHERE d.vehicle_id = v.id AND d.admin_status = 'pending') as pending_doc_count
            FROM vehicles v
            JOIN users u ON v.user_id = u.id
            ORDER BY v.id DESC
        """)
        vehicles = [dict(r) for r in cursor.fetchall()]
        return jsonify({"status": "success", "vehicles": vehicles})
    except Exception as e:
        return jsonify({"error": str(e)}), 500
    finally:
        conn.close()


@app.route('/api/admin/vehicles/<vehicle_no>/action', methods=['POST'])
@require_admin
def admin_vehicle_action(vehicle_no):
    data = request.json or {}
    action = str(data.get('action') or '').strip().lower()
    remarks = str(
        data.get('rejectionReason')
        or data.get('rejection_reason')
        or data.get('remarks')
        or data.get('reason')
        or ''
    ).strip()

    status_map = {
        'approve': 'approved',
        'reject': 'rejected',
        'suspend': 'suspended',
        'reactivate': 'approved'
    }

    new_status = status_map.get(action)
    if not new_status:
        return jsonify({"error": "Invalid action. Use 'approve', 'reject', 'suspend', or 'reactivate'."}), 400

    conn = get_db_connection()
    if not conn:
        return jsonify({"error": "Database connection offline"}), 500

    try:
        cursor = conn.cursor(dictionary=True)
        cursor.execute("""
            SELECT id, vehicle_no, COALESCE(approval_status, 'approved') as approval_status
            FROM vehicles
            WHERE REPLACE(UPPER(vehicle_no), ' ', '') = %s
        """, (normalize_plate(vehicle_no),))
        vehicle = cursor.fetchone()
        if not vehicle:
            return jsonify({"error": "Vehicle not found"}), 404

        if str(vehicle.get('approval_status') or '').lower() == new_status:
            return jsonify({"error": f"Vehicle {vehicle['vehicle_no']} is already {new_status}."}), 409

        saved_reason = (remarks or 'Rejected by RTO authority.') if action == 'reject' else None
        cursor.execute(
            "UPDATE vehicles SET approval_status = %s, rejection_reason = %s WHERE id = %s",
            (new_status, saved_reason, vehicle['id'])
        )

        admin_id = g.admin_claims.get('id') or g.admin_claims.get('admin_id') or 1
        admin_name = g.admin_claims.get('name') or 'RTO Admin Officer'
        audit_detail = (
            f"Vehicle {vehicle['vehicle_no']} {action}d"
            + (f": {saved_reason}" if saved_reason else f" ({remarks})" if remarks else " by RTO authority.")
        )
        cursor.execute("""
            INSERT INTO audit_logs (admin_id, admin_name, action, target_type, target_id, details)
            VALUES (%s, %s, %s, 'vehicle', %s, %s)
        """, (admin_id, admin_name, f'VEHICLE_{action.upper()}', vehicle['vehicle_no'], audit_detail))
        conn.commit()
        return jsonify({
            "status": "success",
            "message": f"Vehicle {vehicle['vehicle_no']} {action}d successfully.",
            "approval_status": new_status,
            "rejection_reason": saved_reason
        })
    except Exception as e:
        conn.rollback()
        return jsonify({"error": str(e)}), 500
    finally:
        conn.close()


@app.route('/api/admin/tax-rates', methods=['GET'])
@require_admin
def get_admin_tax_rates():
    conn = get_db_connection()
    if not conn:
        return jsonify({"status": "success", "rates": []})
    try:
        cursor = conn.cursor(dictionary=True)
        cursor.execute("SELECT id, state_name, vehicle_type, tax_amount FROM tax_rates ORDER BY state_name ASC, vehicle_type ASC")
        rates = [dict(r) for r in cursor.fetchall()]
        return jsonify({"status": "success", "rates": rates})
    except Exception as e:
        return jsonify({"error": str(e)}), 500
    finally:
        conn.close()


@app.route('/api/admin/tax-rates', methods=['POST'])
@require_admin
def update_admin_tax_rate():
    data = request.json or {}
    state_name = data.get('state_name')
    vehicle_type = data.get('vehicle_type')
    tax_amount = data.get('tax_amount')
    admin_name = data.get('adminName', 'Tax Administrator')

    if not all([state_name, vehicle_type, tax_amount]):
        return jsonify({"error": "State, vehicle type, and tax amount required"}), 400

    conn = get_db_connection()
    if not conn:
        return jsonify({"error": "Database connection offline"}), 500

    try:
        cursor = conn.cursor(dictionary=True)
        cursor.execute("SELECT id FROM tax_rates WHERE state_name = %s AND vehicle_type = %s", (state_name, vehicle_type))
        existing = cursor.fetchone()

        if existing:
            cursor.execute("UPDATE tax_rates SET tax_amount = %s WHERE id = %s", (tax_amount, existing['id']))
        else:
            cursor.execute("INSERT INTO tax_rates (state_name, vehicle_type, tax_amount) VALUES (%s, %s, %s)", (state_name, vehicle_type, tax_amount))

        cursor.execute("""
            INSERT INTO audit_logs (admin_id, admin_name, action, target_type, target_id, details)
            VALUES (1, %s, 'TAX_RATE_UPDATE', 'tax_rate', %s, %s)
        """, (admin_name, state_name, f'Updated {vehicle_type} tariff to Rs. {tax_amount}'))
        conn.commit()
        return jsonify({"status": "success", "message": f"Tax tariff for {state_name} ({vehicle_type}) updated."})
    except Exception as e:
        conn.rollback()
        return jsonify({"error": str(e)}), 500
    finally:
        conn.close()


@app.route('/api/admin/audit-logs', methods=['GET'])
@require_admin
def get_admin_audit_logs():
    conn = get_db_connection()
    if not conn:
        return jsonify({"status": "success", "logs": []})
    try:
        cursor = conn.cursor(dictionary=True)
        cursor.execute("SELECT id, admin_name, action, target_type, target_id, details, created_at FROM audit_logs ORDER BY created_at DESC LIMIT 50")
        logs = [dict(r) for r in cursor.fetchall()]
        return jsonify({"status": "success", "logs": logs})
    except Exception as e:
        return jsonify({"error": str(e)}), 500
    finally:
        conn.close()

if __name__ == '__main__':
    app.run(debug=True, host='0.0.0.0', port=5000)
