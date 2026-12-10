# BorderPass Mobile App (`android/`)

Flutter companion client for BorderPass (`website/` + `backend/`).

## Configuring the API Base URL

`ApiConfig` (`lib/config/api_config.dart`) selects the backend URL via `--dart-define`:

- **Debug default (Android Emulator):** `http://10.0.2.2:5000/api`
- **Release default (Production HTTPS):** `https://borderpass-backend.onrender.com/api`

Override via `--dart-define` without editing source code:

```bash
# Android Emulator (local Flask server)
flutter run --dart-define=API_ENV=emulator

# Physical Android device over USB (`adb reverse tcp:5000 tcp:5000` + `API_ENV=local`)
flutter run --dart-define=API_ENV=local

# Custom HTTPS staging/production endpoint
flutter build apk --release --dart-define=API_BASE_URL=https://<YOUR_HTTPS_HOST>/api
```

## Security & Offline Notes
- `android/app/src/main/res/xml/network_security_config.xml` enforces HTTPS by default and limits cleartext HTTP to loopback/emulator hosts (`localhost`, `127.0.0.1`, `10.0.2.2`).
- Auth tokens and offline-cached document files are encrypted with an `AndroidKeyStore` AES-256-GCM key (`MainActivity.kt` + `SecureVault`), scoped per signed-in user, and cleared on logout.
- Cold-start session restoration verifies the stored token via `GET /api/auth/me`; client flags are never trusted alone.
- Online checkpost QR passes are issued with a 5-minute TTL and single-use `jti` consumption on `/api/checkpost/verify/<vehicle_no>`. Pure offline QR verification cannot prevent replay without server synchronization.
- Wallet operations run against the backend Demo/Test Ledger when no live payment gateway secret is configured.

## Running Checks

```bash
flutter analyze
flutter test
flutter build apk --release
```
