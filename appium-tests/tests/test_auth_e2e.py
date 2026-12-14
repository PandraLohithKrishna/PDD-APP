"""Appium E2E tests for BorderPass Authentication & Role Separation."""

import pytest

from pages.auth_page import AuthPage
from pages.driver_pages import DashboardPage


@pytest.mark.e2e
def test_auth_screen_renders_portals_without_hardcoded_secrets(driver):
    auth = AuthPage(driver)
    assert auth.is_visible("BorderPass")
    assert auth.is_visible("Driver Portal")
    assert auth.is_visible("RTO Admin")
    auth.switch_to_admin_portal()
    assert auth.is_visible("RTO Officer Sign In")
    assert not auth.is_visible("Admin@BorderPass2026", timeout=2)


@pytest.mark.e2e
@pytest.mark.parametrize(
    "phone,password",
    [
        ("", "TestPass123!"),
        ("12345", "TestPass123!"),
        ("9876543210", ""),
        ("9876543210", "WrongPass999"),
    ],
)
def test_driver_login_rejects_invalid_credentials(driver, phone, password):
    auth = AuthPage(driver)
    auth.login_driver(phone, password)
    assert not auth.is_visible(DashboardPage.HERO_TITLE, timeout=3)


@pytest.mark.e2e
def test_forgot_password_shows_reset_unavailable_guidance(driver):
    auth = AuthPage(driver)
    auth.open_signin_tab()
    auth.tap_forgot_password()
    assert auth.is_visible("administrator", timeout=5) or auth.is_visible("OTP", timeout=3)


@pytest.mark.e2e
def test_valid_driver_login_opens_command_center(logged_in_driver):
    dash = DashboardPage(logged_in_driver)
    assert dash.is_visible(DashboardPage.HERO_TITLE)
