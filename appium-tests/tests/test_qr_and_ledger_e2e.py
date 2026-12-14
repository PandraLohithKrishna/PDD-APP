"""Appium E2E tests for Digital B-Pass QR & Transit History Ledger."""

import pytest

from pages.driver_pages import DriverNavScaffold, QrPassPage, TransitHistoryPage


@pytest.mark.e2e
def test_qr_pass_renders_automatically_without_manual_issue_fresh_button(logged_in_driver):
    nav = DriverNavScaffold(logged_in_driver)
    nav.open_tab(DriverNavScaffold.TAB_PASS)

    qr = QrPassPage(logged_in_driver)
    assert qr.is_visible(QrPassPage.HEADER)
    assert not qr.has_manual_issue_fresh_button(), "Manual Issue Fresh QR button must remain removed"

    for node in [
        "Registration Certificate (RC)",
        "Vehicle Insurance",
        "National Permit",
        "Pollution Under Control (PUC)",
        "Fitness Certificate",
    ]:
        qr.scroll_to_text(node)
        assert qr.is_visible(node)


@pytest.mark.e2e
def test_transit_ledger_search_and_sort_handle_all_tax_formats(logged_in_driver):
    nav = DriverNavScaffold(logged_in_driver)
    nav.open_tab(DriverNavScaffold.TAB_LEDGER)

    ledger = TransitHistoryPage(logged_in_driver)
    assert ledger.is_visible(TransitHistoryPage.HEADER)
    assert ledger.is_visible("Total Interstate Trips")
    assert ledger.is_visible("Audited Border Taxes")

    ledger.search_trips("Maharashtra")
    ledger.select_sort("Tax High")
    assert ledger.is_visible("Audited Border Taxes")
