# BorderPass (B-Pass)

Unified interstate commercial vehicle compliance, corridor tax estimation, digital document locker, single-use checkpost pass, and RTO admin verification platform.

Repository layout:

- `backend/` — Python Flask + MySQL REST API (`app.py`, `wsgi.py`)
- `website/` — React + Vite web portal (`src/`)
- `android/` — Flutter Android companion app (`lib/`)

## 1. Database & Backend Setup (`backend/`)

1. Start **MySQL** (e.g., via XAMPP Control Panel or local MySQL service on port `3306`).
2. Create a Python virtual environment and install pinned dependencies:
   ```powershell
   cd backend
   python -m venv .venv
   .\.venv\Scripts\Activate.ps1
   pip install -r requirements.txt
   ```
3. Initialize the database schema and apply non-destructive migrations (safe to rerun on fresh or existing databases):
   ```powershell
   python init_db.py
   $env:ADMIN_INITIAL_PASSWORD="<YOUR_INITIAL_ADMIN_PASSWORD>"
   python migrate_schema.py
   ```
4. Start the Flask development server on port `5000`:
   ```powershell
   python app.py
   ```
   Verify `GET http://127.0.0.1:5000/api/health` responds `200 OK`.

### Environment Variables

Do **not** commit `.env` files, database passwords, or signing keys to source control.

| Variable | Required in Production | Purpose |
| --- | --- | --- |
| `BORDERPASS_ENV` | Yes (`production`) | Enables production security checks (`RENDER=true` also activates production mode) |
| `BORDERPASS_SECRET_KEY` | Yes (>= 32 chars) | HMAC signing key for session & QR tokens; startup fails if missing/weak in production |
| `DB_HOST`, `DB_PORT`, `DB_USER`, `DB_PASSWORD`, `DB_NAME` | Yes | MySQL connection parameters |
| `CORS_ORIGINS` | Recommended | Comma-separated allowed browser origins when frontend and backend are cross-origin |
| `ADMIN_INITIAL_PASSWORD` | Migration only | Password hashed via PBKDF2-SHA256 when `migrate_schema.py` seeds `admin` |
| `PAYMENT_WEBHOOK_SECRET` | Optional | Enables HMAC-verified `/api/wallet/webhook`; otherwise wallet acts strictly as a Demo/Test Ledger |
| `BORDERPASS_TOKEN_TTL_SECONDS` | Optional | Access token TTL in seconds (default `1800`) |
| `BORDERPASS_QR_TTL_SECONDS` | Optional | Single-use QR pass TTL in seconds (default `300`) |

Production start command (used by `backend/render.yaml`):

```bash
gunicorn wsgi:app
```

## 2. Website Setup (`website/`)

The web client is built with React and Vite. In local development, Vite proxies `/api/*` requests directly to `http://127.0.0.1:5000`.

```powershell
cd website
npm install
npm run dev
```

Open the URL printed by Vite (typically `http://localhost:5173`).

Quality checks:

```powershell
npm run lint
npm run build
```

## 3. Android Flutter Setup (`android/`)

Unlike the Vite web dev server, the Android app connects directly to the backend URL configured via `--dart-define`:

- **Physical Android phone via USB:**
  ```powershell
  & "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" reverse tcp:5000 tcp:5000
  cd android
  flutter run --dart-define=API_ENV=local
  ```
- **Android Studio Run Configuration:** Set **Additional run args** to `--dart-define=API_ENV=local` when debugging on a physical USB phone (with `adb reverse tcp:5000 tcp:5000`), or leave empty / use `--dart-define=API_ENV=emulator` for an Android Emulator (`10.0.2.2`).
- **Release APK (HTTPS production endpoint by default, or pass `--dart-define=API_BASE_URL=https://...`):**
  ```powershell
  cd android
  flutter build apk --release
  ```

See [android/README.md](android/README.md) for detailed USB debugging steps and security/offline notes.
