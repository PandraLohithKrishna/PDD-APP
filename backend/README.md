# BorderPass Backend (`backend/`)

## Required Environment Variables

### Production (`BORDERPASS_ENV=production` or `FLASK_ENV=production` or `RENDER=true`)
- `BORDERPASS_SECRET_KEY`: **Required.** Must be at least 32 varied characters. Startup fails immediately with `RuntimeError` if unset or weak. Never place secrets in client builds.
- `DB_HOST`, `DB_PORT`, `DB_USER`, `DB_PASSWORD`, `DB_NAME`: MySQL connection settings (default to `localhost:3306`, `root`, empty password, `borderpass_db`).
- `CORS_ORIGINS`: Optional comma-separated allowed browser origins when hosting frontend/backend on separate origins (`supports_credentials=True` for `HttpOnly` session cookies).
- `ADMIN_INITIAL_PASSWORD`: Optional during `migrate_schema.py` execution; hashed via PBKDF2-SHA256 (`600000` rounds) to seed the initial `admin` record when missing.
- `PAYMENT_WEBHOOK_SECRET`: Optional. When unset, wallet operates explicitly as a **Demo/Test Ledger** (`POST /api/wallet/demo-credit`, live payment orders return `501`). When set, direct balance top-ups are blocked (`403`) and credits occur only after `X-Payment-Signature` HMAC-SHA256 verification on `POST /api/wallet/webhook`.
- `BORDERPASS_TOKEN_TTL_SECONDS`: Optional access token lifetime in seconds (default `1800` = 30 minutes).
- `BORDERPASS_QR_TTL_SECONDS`: Optional QR pass token lifetime in seconds (default `300` = 5 minutes).

## Database Setup & Idempotent Migrations

Both scripts are non-destructive (`CREATE TABLE IF NOT EXISTS`, `SHOW COLUMNS` / `SHOW INDEX` checks) and safe to rerun on existing or fresh databases:

```powershell
# 1. Create database & base tables
python init_db.py

# 2. Apply schema migrations (adds vehicles.wallet_balance, vehicles.approval_status, users.password_hash, revoked_tokens, qr_passes, payment_orders, transactions.idempotency_key)
$env:ADMIN_INITIAL_PASSWORD="YourStrongAdminPassword"
python migrate_schema.py
```

Legacy accounts without `users.password_hash` cannot sign in by phone alone; an authorized admin must enroll their password via `POST /api/admin/drivers/<user_id>/enroll-password` (no SMS/OTP provider is configured for self-service reset).
