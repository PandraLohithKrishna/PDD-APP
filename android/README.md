# BorderPass Mobile App (`android/`)

Flutter companion client for BorderPass (`website/` + `backend/`).

## Configuring the API Base URL

`ApiConfig` (`lib/config/api_config.dart`) selects the backend URL via `--dart-define`:

- **USB Physical Phone (`--dart-define=API_ENV=local`):** `http://localhost:5000/api`
- **Debug Default / Android Emulator (`--dart-define=API_ENV=emulator`):** `http://10.0.2.2:5000/api`
- **Release Default (`--release`):** `https://borderpass-backend.onrender.com/api`

### Precedence Rules

`ApiConfig.resolveBaseUrl` evaluates configuration in this exact order:

1. `API_ENV=local` -> always `http://localhost:5000/api` (prevents a lingering `--dart-define=API_BASE_URL=...` from accidentally breaking USB-local debugging).
2. Explicit `API_BASE_URL` -> used for custom staging/production HTTPS endpoints when `API_ENV` is not `local`.
3. `API_ENV=emulator` (`http://10.0.2.2:5000/api`) or `API_ENV=prod` (`https://borderpass-backend.onrender.com/api`).
4. Build-mode default -> Release builds use HTTPS production; Debug builds without `--dart-define` use Emulator `http://10.0.2.2:5000/api`.

> Never point debug or release configs at an arbitrary LAN IP like `http://192.168.x.x:5000/api`: LAN IPs change across networks and Android network security intentionally blocks arbitrary cleartext LAN HTTP.

## Windows + Android Studio Physical Phone Setup (Recommended)

Do the one-time setup once; you do **not** need to edit any URL in code or Android Studio between normal runs.

### One-Time Android Studio Configuration

1. On your Android phone, enable **Developer options** and **USB debugging**, plug in a data-capable USB cable, and accept the **"Allow USB debugging?"** RSA prompt.
2. Open the `android/` project in Android Studio (`Run -> Edit Configurations...` -> `main.dart`).
3. Ensure **Additional run args** is set to:
   ```text
   --dart-define=API_ENV=local
   ```
   Remove any old `--dart-define=API_BASE_URL=http://192.168...` value if present. *(The local project configuration `.idea/runConfigurations/main_dart.xml` is already pre-set to `--dart-define=API_ENV=local`, plus a separate `Emulator (10.0.2.2)` configuration using `--dart-define=API_ENV=emulator`.)*

### Normal Daily Run Steps

1. Start MySQL and the Flask backend on port `5000` (`python app.py` inside `backend/`).
2. Either click **Run** in Android Studio **or** run the Windows helper script from `android/`:
   ```powershell
   .\scripts\run_usb_local.ps1
   ```
   - `.\scripts\run_usb_local.ps1` dynamically locates `adb` and `flutter`, checks that your phone is authorized, sets and confirms `adb reverse tcp:5000 tcp:5000`, checks `http://127.0.0.1:5000/api/health`, and launches `flutter run --dart-define=API_ENV=local`.
   - If you prefer clicking **Run** inside Android Studio directly after plugging in your phone, run:
     ```powershell
     .\scripts\run_usb_local.ps1 -SetupOnly
     ```
     to restore and verify `adb reverse tcp:5000 tcp:5000` first.
3. On the mobile login screen (debug builds only), expand/inspect the developer diagnostic card and tap **Check Server** to confirm the effective `API Base URL` (`http://localhost:5000/api`) and backend reachability. Debug diagnostics are hidden automatically in release builds.

### Reconnect / Reboot Behavior (`adb reverse`)

- The `Additional run args` (`--dart-define=API_ENV=local`) in Android Studio **persists permanently**.
- However, **`adb reverse tcp:5000 tcp:5000` is session-scoped in ADB**: Android clears reverse port forwarding whenever the USB cable disconnects, ADB restarts, or the phone/computer reboots.
- After any USB disconnect or reboot, simply run `.\scripts\run_usb_local.ps1 -SetupOnly` (if launching from Android Studio) or `.\scripts\run_usb_local.ps1` (to setup + launch in one step). You still never edit the URL.

## Other Environment Commands

```powershell
# Android Emulator (local Flask server on host)
flutter run --dart-define=API_ENV=emulator

# Custom HTTPS staging/production release APK
flutter build apk --release --dart-define=API_BASE_URL=https://<YOUR_HTTPS_HOST>/api

# Production release APK (default HTTPS endpoint)
flutter build apk --release
```

## Features & Format Behavior

- **Document Categories:** Matches the website (`Vehicle RC`, `Insurance Policy`, `National Permit`, `Pollution Under Control (PUC)`, `Fitness Certificate`).
- **PDF & Image Uploads:** Supports system file picking (`PDF / File`), `Gallery`, and `Camera`.
  - **Digital PDFs:** Sends the PDF to `POST /api/documents/extract-dates` (`pypdf`) to look for expiry dates; if no readable date is present, prompts for manual selection.
  - **Images:** Does not run image OCR on Android and does not fake extraction; prompts for manual expiry date selection before upload.
  - Uploaded files enter **Pending Review** until approved by an RTO Admin.

## Security & Offline Notes

- `android/app/src/main/res/xml/network_security_config.xml` enforces HTTPS by default (`cleartextTrafficPermitted="false"`) and limits cleartext HTTP solely to `localhost`, `127.0.0.1`, and `10.0.2.2`.
- Auth tokens and offline-cached document files/metadata are encrypted with an `AndroidKeyStore` AES-256-GCM key (`MainActivity.kt` + `SecureVault`), scoped per signed-in user, and cleared on logout.
- Cold-start session restoration verifies the stored token via `GET /api/auth/me`; client flags never grant admin access on their own.
- Online checkpost QR passes are issued with a 5-minute TTL and single-use `jti` consumption on `/api/checkpost/verify/<vehicle_no>`.
- Wallet operations run against the backend Demo/Test Ledger when no live payment gateway secret is configured.

## Running Checks

```powershell
flutter analyze
flutter test
flutter build apk --release
```
