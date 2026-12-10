# BorderPass Mobile App (`android/`)

Flutter companion client for BorderPass (`website/` + `backend/`).

## Configuring the API Base URL

`ApiConfig` (`lib/config/api_config.dart`) selects the backend URL via `--dart-define`:

- **USB Physical Phone (`--dart-define=API_ENV=local`):** `http://localhost:5000/api`
- **Debug Default / Android Emulator (`--dart-define=API_ENV=emulator`):** `http://10.0.2.2:5000/api`
- **Release Default (`--release`):** `https://borderpass-backend.onrender.com/api`

Override via `--dart-define` without editing source code:

```powershell
# 1. Physical Android phone over USB (recommended for Android Studio physical device runs)
& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" reverse tcp:5000 tcp:5000
flutter run --dart-define=API_ENV=local

# 2. Android Emulator (local Flask server on host)
flutter run --dart-define=API_ENV=emulator

# 3. Custom staging/production HTTPS endpoint
flutter build apk --release --dart-define=API_BASE_URL=https://<YOUR_HTTPS_HOST>/api
```

### Android Studio Run Configuration (Windows Physical Phone)

1. Enable **Developer options** and **USB debugging** on your Android phone, connect it over USB, and accept the RSA debugging prompt.
2. Start the Flask backend on port `5000` (`python app.py` in `backend/`).
3. In PowerShell, verify your phone is attached and forward port `5000` over USB:
   ```powershell
   & "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" devices
   & "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" reverse tcp:5000 tcp:5000
   ```
   *(Re-run `adb reverse tcp:5000 tcp:5000` whenever you reconnect the USB cable.)*
4. In Android Studio, open **Run -> Edit Configurations...**, select your Flutter configuration (`main.dart`), and set **Additional run args** to:
   ```text
   --dart-define=API_ENV=local
   ```
5. Select your USB phone as the target device and click **Run**.
6. On the login screen (debug builds only), use **Check Server** inside the developer diagnostic card to verify `/api/health` reachability. Release builds hide diagnostics and enforce HTTPS only.

## Features & Format Behavior

- **Document Categories:** Matches the website (`Vehicle RC`, `Insurance Policy`, `National Permit`, `Pollution Under Control (PUC)`, `Fitness Certificate`).
- **PDF & Image Uploads:** Supports system file picking (`PDF / File`), `Gallery`, and `Camera`.
  - **Digital PDFs:** Sends the PDF to `POST /api/documents/extract-dates` (`pypdf`) to look for expiry dates; if no readable date is present, prompts for manual selection.
  - **Images:** Does not run image OCR on Android and does not fake extraction; prompts for manual expiry date selection before upload.
  - Uploaded files enter **Pending Review** until approved by an RTO Admin.

## Security & Offline Notes

- `android/app/src/main/res/xml/network_security_config.xml` enforces HTTPS by default and limits cleartext HTTP solely to `localhost`, `127.0.0.1`, and `10.0.2.2`.
- Auth tokens and offline-cached document files are encrypted with an `AndroidKeyStore` AES-256-GCM key (`MainActivity.kt` + `SecureVault`), scoped per signed-in user, and cleared on logout.
- Cold-start session restoration verifies the stored token via `GET /api/auth/me`; client flags never grant admin access on their own.
- Online checkpost QR passes are issued with a 5-minute TTL and single-use `jti` consumption on `/api/checkpost/verify/<vehicle_no>`.
- Wallet operations run against the backend Demo/Test Ledger when no live payment gateway secret is configured.

## Running Checks

```powershell
flutter analyze
flutter test
flutter build apk --release
```
