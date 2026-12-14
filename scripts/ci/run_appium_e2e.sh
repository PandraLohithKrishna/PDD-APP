#!/usr/bin/env bash
set -euo pipefail

export BORDERPASS_SECRET_KEY
BORDERPASS_SECRET_KEY=$(python3 -c "import secrets; print(secrets.token_hex(32))")

(cd backend && python3 -c "from app import app; app.run(host='127.0.0.1', port=5000, debug=False)") > /tmp/backend-e2e.log 2>&1 &
BACKEND_PID=$!

appium --port 4723 --relaxed-security > /tmp/appium.log 2>&1 &
APPIUM_PID=$!

cleanup() {
  kill "$BACKEND_PID" "$APPIUM_PID" >/dev/null 2>&1 || true
}
trap cleanup EXIT

READY=0
for _ in $(seq 1 30); do
  if curl -fsS http://127.0.0.1:5000/api/health >/dev/null 2>&1 && curl -fsS http://127.0.0.1:4723/status >/dev/null 2>&1; then
    READY=1
    break
  fi
  sleep 2
done

if [ "$READY" -ne 1 ]; then
  echo "ERROR: Local backend or Appium failed to reach ready state."
  echo "--- Backend Log ---"
  cat /tmp/backend-e2e.log || true
  echo "--- Appium Log ---"
  cat /tmp/appium.log || true
  exit 1
fi

adb reverse tcp:5000 tcp:5000 || true
adb install -r "$ANDROID_APK_PATH"

cd appium-tests
python3 seed_e2e_db.py || true

set +e
pytest tests/test_auth_e2e.py \
  tests/test_navigation_and_dashboard_e2e.py \
  tests/test_route_and_documents_e2e.py \
  tests/test_qr_and_ledger_e2e.py \
  tests/test_admin_e2e.py \
  -v --junitxml=appium-e2e-results.xml
PYTEST_EXIT=$?
set -e

if [ "$PYTEST_EXIT" -ne 0 ]; then
  echo "--- Backend Log (tail) ---"
  tail -n 60 /tmp/backend-e2e.log || true
  echo "--- Appium Log (tail) ---"
  tail -n 60 /tmp/appium.log || true
  exit "$PYTEST_EXIT"
fi
