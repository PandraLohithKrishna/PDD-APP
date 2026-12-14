"""Appium E2E tests for 5-Tab Driver Navigation and Fleet Command Center."""

import pytest

from pages.driver_pages import (
    DashboardPage,
    DocumentsPage,
    DriverNavScaffold,
    QrPassPage,
    RoutePlannerPage,
    TransitHistoryPage,
)


@pytest.mark.e2e
def test_driver_navigation_matches_five_website_tabs_without_wallet(logged_in_driver):
    nav = DriverNavScaffold(logged_in_driver)
    assert not nav.has_wallet_tab(), "Extra Wallet tab should not exist in driver navigation"

    nav.open_tab(DriverNavScaffold.TAB_ROUTE)
    assert nav.is_visible(RoutePlannerPage.HEADER)

    nav.open_tab(DriverNavScaffold.TAB_LOCKER)
    assert nav.is_visible(DocumentsPage.HEADER)

    nav.open_tab(DriverNavScaffold.TAB_PASS)
    assert nav.is_visible(QrPassPage.HEADER)

    nav.open_tab(DriverNavScaffold.TAB_LEDGER)
    assert nav.is_visible(TransitHistoryPage.HEADER)

    nav.open_tab(DriverNavScaffold.TAB_COMMAND)
    assert nav.is_visible(DashboardPage.HERO_TITLE)


@pytest.mark.e2e
def test_command_center_displays_specs_matrix_and_recent_corridors(logged_in_driver):
    dash = DashboardPage(logged_in_driver)
    assert dash.is_visible(DashboardPage.HERO_TITLE)
    dash.scroll_to_text(DashboardPage.VEHICLE_SPECS)
    assert dash.is_visible(DashboardPage.VEHICLE_SPECS)
    dash.scroll_to_text(DashboardPage.COMPLIANCE_MATRIX)
    assert dash.is_visible(DashboardPage.COMPLIANCE_MATRIX)
    dash.scroll_to_text(DashboardPage.RECENT_CORRIDORS)
    assert dash.is_visible(DashboardPage.RECENT_CORRIDORS)


@pytest.mark.e2e
def test_command_center_quick_links_navigate_to_locker_and_ledger(logged_in_driver):
    dash = DashboardPage(logged_in_driver)
    dash.tap_view_all_documents()
    assert dash.is_visible(DocumentsPage.HEADER)

    DriverNavScaffold(logged_in_driver).open_tab(DriverNavScaffold.TAB_COMMAND)
    dash.tap_full_ledger()
    assert dash.is_visible(TransitHistoryPage.HEADER)
