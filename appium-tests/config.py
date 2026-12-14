"""Runtime configuration for BorderPass Android Appium E2E tests."""

import os


APPIUM_SERVER_URL = os.environ.get("APPIUM_SERVER_URL", "http://127.0.0.1:4723")
ANDROID_PLATFORM_VERSION = os.environ.get("ANDROID_PLATFORM_VERSION", "")
ANDROID_DEVICE_NAME = os.environ.get("ANDROID_DEVICE_NAME", "Android")
ANDROID_UDID = os.environ.get("ANDROID_UDID", "")
ANDROID_APP_PACKAGE = os.environ.get("ANDROID_APP_PACKAGE", "com.example.android")
ANDROID_APP_ACTIVITY = os.environ.get("ANDROID_APP_ACTIVITY", ".MainActivity")
ANDROID_APK_PATH = os.environ.get("ANDROID_APK_PATH", "")

# Test credentials must be supplied via environment variables for live E2E runs.
DRIVER_PHONE = os.environ.get("BP_TEST_DRIVER_PHONE", "")
DRIVER_PASSWORD = os.environ.get("BP_TEST_DRIVER_PASSWORD", "")
DRIVER_VEHICLE = os.environ.get("BP_TEST_DRIVER_VEHICLE", "GJ 08 AS 5432")
PENDING_TEST_VEHICLE = os.environ.get("BP_TEST_PENDING_VEHICLE", "KA 05 TP 2026")
EXPECTED_TOTAL_FLEET = os.environ.get("BP_EXPECT_TOTAL_FLEET", "")

ADMIN_USERNAME = os.environ.get("BP_TEST_ADMIN_USERNAME", "")
ADMIN_PASSWORD = os.environ.get("BP_TEST_ADMIN_PASSWORD", "")

IMPLICIT_WAIT_SECONDS = int(os.environ.get("APPIUM_IMPLICIT_WAIT", "5"))
EXPLICIT_WAIT_SECONDS = int(os.environ.get("APPIUM_EXPLICIT_WAIT", "15"))
