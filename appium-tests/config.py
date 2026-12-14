"""Runtime configuration for BorderPass Android Appium E2E tests."""

import os


APPIUM_SERVER_URL = (os.environ.get("APPIUM_SERVER_URL") or "").strip() or "http://127.0.0.1:4723"
ANDROID_PLATFORM_VERSION = (os.environ.get("ANDROID_PLATFORM_VERSION") or "").strip()
ANDROID_DEVICE_NAME = (os.environ.get("ANDROID_DEVICE_NAME") or "").strip() or "Android"
ANDROID_UDID = (os.environ.get("ANDROID_UDID") or "").strip()
ANDROID_APP_PACKAGE = (os.environ.get("ANDROID_APP_PACKAGE") or "").strip() or "com.example.android"
ANDROID_APP_ACTIVITY = (os.environ.get("ANDROID_APP_ACTIVITY") or "").strip() or ".MainActivity"
ANDROID_APK_PATH = (os.environ.get("ANDROID_APK_PATH") or "").strip()

# Test credentials must be supplied via environment variables for live E2E runs.
DRIVER_PHONE = (os.environ.get("BP_TEST_DRIVER_PHONE") or "").strip()
DRIVER_PASSWORD = os.environ.get("BP_TEST_DRIVER_PASSWORD") or ""
DRIVER_VEHICLE = (os.environ.get("BP_TEST_DRIVER_VEHICLE") or "").strip() or "GJ 08 AS 5432"
PENDING_TEST_VEHICLE = (os.environ.get("BP_TEST_PENDING_VEHICLE") or "").strip() or "KA 05 TP 2026"
EXPECTED_TOTAL_FLEET = (os.environ.get("BP_EXPECT_TOTAL_FLEET") or "").strip()

ADMIN_USERNAME = (os.environ.get("BP_TEST_ADMIN_USERNAME") or "").strip()
ADMIN_PASSWORD = os.environ.get("BP_TEST_ADMIN_PASSWORD") or ""

IMPLICIT_WAIT_SECONDS = int(os.environ.get("APPIUM_IMPLICIT_WAIT", "5"))
EXPLICIT_WAIT_SECONDS = int(os.environ.get("APPIUM_EXPLICIT_WAIT", "15"))
