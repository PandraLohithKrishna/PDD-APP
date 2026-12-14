"""Pytest fixtures and Appium UiAutomator2 session lifecycle."""

import os
from pathlib import Path
import sys
import pytest

TESTS_ROOT = Path(__file__).resolve().parent
if str(TESTS_ROOT) not in sys.path:
    sys.path.insert(0, str(TESTS_ROOT))

import config  # noqa: E402


def _require_ci_mode() -> bool:
    raw = os.environ.get("BP_REQUIRE_E2E_CREDENTIALS", os.environ.get("CI", ""))
    return raw.strip().lower() in ("1", "true", "yes")


@pytest.fixture(scope="session")
def appium_options():
    from appium.options.android import UiAutomator2Options

    options = UiAutomator2Options()
    options.platform_name = "Android"
    options.automation_name = "UiAutomator2"
    options.device_name = config.ANDROID_DEVICE_NAME
    options.app_package = config.ANDROID_APP_PACKAGE
    options.app_activity = config.ANDROID_APP_ACTIVITY
    options.no_reset = False
    options.new_command_timeout = 180

    if config.ANDROID_PLATFORM_VERSION:
        options.platform_version = config.ANDROID_PLATFORM_VERSION
    if config.ANDROID_UDID:
        options.udid = config.ANDROID_UDID
    if config.ANDROID_APK_PATH:
        options.app = config.ANDROID_APK_PATH
    return options


@pytest.fixture(scope="function")
def driver(appium_options, request):
    from appium import webdriver

    drv = webdriver.Remote(config.APPIUM_SERVER_URL, options=appium_options)
    drv.implicitly_wait(config.IMPLICIT_WAIT_SECONDS)
    yield drv

    rep_call = getattr(request.node, "rep_call", None)
    if rep_call and rep_call.failed:
        shots_dir = TESTS_ROOT / "screenshots"
        shots_dir.mkdir(parents=True, exist_ok=True)
        safe_name = request.node.name.replace("/", "_").replace(":", "_")
        try:
            drv.save_screenshot(str(shots_dir / f"{safe_name}.png"))
        except Exception:
            pass
    drv.quit()


@pytest.hookimpl(hookwrapper=True, tryfirst=True)
def pytest_runtest_makereport(item, call):
    outcome = yield
    rep = outcome.get_result()
    setattr(item, f"rep_{rep.when}", rep)


@pytest.fixture
def logged_in_driver(driver):
    from pages.auth_page import AuthPage

    if not config.DRIVER_PHONE or not config.DRIVER_PASSWORD:
        msg = (
            "Missing protected driver E2E credentials: configure GitHub Actions secrets "
            "BP_TEST_DRIVER_PHONE and BP_TEST_DRIVER_PASSWORD (do not hardcode or skip silently)."
        )
        if _require_ci_mode():
            pytest.fail(msg)
        pytest.skip(msg)
    auth = AuthPage(driver)
    auth.login_driver(config.DRIVER_PHONE, config.DRIVER_PASSWORD, config.DRIVER_VEHICLE)
    return driver


@pytest.fixture
def logged_in_admin(driver):
    from pages.auth_page import AuthPage

    if not config.ADMIN_USERNAME or not config.ADMIN_PASSWORD:
        msg = (
            "Missing protected admin E2E credentials: configure GitHub Actions secrets "
            "BP_TEST_ADMIN_USERNAME and BP_TEST_ADMIN_PASSWORD (do not hardcode or skip silently)."
        )
        if _require_ci_mode():
            pytest.fail(msg)
        pytest.skip(msg)
    auth = AuthPage(driver)
    auth.login_admin(config.ADMIN_USERNAME, config.ADMIN_PASSWORD)
    return driver
