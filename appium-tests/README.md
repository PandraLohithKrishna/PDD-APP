# BorderPass Android — Appium E2E Test Suite & 300+ Case Excel Report

Automated Appium (`UiAutomator2` + `pytest`) end-to-end tests and a comprehensive Excel test case matrix (`344` test cases) covering every screen and workflow of the BorderPass Flutter Android application (`com.example.android`).

## Directory Layout

- `config.py` — Environment-driven Appium capabilities and test credentials (`BP_TEST_*` env vars; no hardcoded secrets).
- `conftest.py` — Pytest session/driver lifecycle hooks + automatic screenshot capture on failure.
- `pages/` — Page Object Models matching actual Flutter Android screen labels:
  - `base_page.py` — UiSelector / semantic text & `UiScrollable` helpers.
  - `auth_page.py` — Driver Sign In, Vehicle Registration, RTO Admin Sign In.
  - `driver_pages.py` — 5-tab `MainScaffold`, `DashboardPage`, `RoutePlannerPage`, `DocumentsPage`, `QrPassPage`, `TransitHistoryPage`.
  - `admin_page.py` — `AdminDashboardPage` (Overview, Fleet, Docs, Taxes, Audit).
- `tests/` — Modular Appium E2E tests + catalog integrity verification:
  - `test_auth_e2e.py`
  - `test_navigation_and_dashboard_e2e.py`
  - `test_route_and_documents_e2e.py`
  - `test_qr_and_ledger_e2e.py`
  - `test_admin_e2e.py`
  - `test_catalog_integrity.py` (offline validation of the 344-case catalog & `.xlsx` workbook)
- `generate_test_catalog_excel.py` — Generates `appium_test_report.xlsx` with 3 sheets (`Test Summary`, `Test Cases (300+)`, `Module Breakdown`).
- `appium_test_report.xlsx` — Pre-generated workbook containing all `344` test cases and summary tables.

## Running Live Appium E2E Tests

1. Start Appium 2 with the UiAutomator2 driver:
   ```powershell
   npm install -g appium
   appium driver install uiautomator2
   appium
   ```
2. Connect an Android device (with USB debugging) or boot an emulator (`adb devices` shows `device`), and build/install the debug APK (`flutter build apk --debug`).
3. Set environment variables and run `pytest`:
   ```powershell
   cd d:\app\appium-tests
   pip install -r requirements.txt
   $env:ANDROID_APK_PATH = "d:\app\android\build\app\outputs\flutter-apk\app-debug.apk"
   $env:BP_TEST_DRIVER_PHONE = "<registered-driver-phone>"
   $env:BP_TEST_DRIVER_PASSWORD = "<driver-password>"
   $env:BP_TEST_ADMIN_USERNAME = "<admin-username>"
   $env:BP_TEST_ADMIN_PASSWORD = "<admin-password>"
   pytest tests/ -v
   ```

## Regenerating the Excel Test Report

```powershell
cd d:\app\appium-tests
python generate_test_catalog_excel.py
pytest tests/test_catalog_integrity.py -v
```
