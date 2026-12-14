"""Appium E2E tests for RTO Admin Console Overview, Fleet, and Document Review."""

import pytest

import config
from pages.admin_page import AdminDashboardPage


@pytest.mark.e2e
def test_admin_overview_shows_live_fleet_and_document_kpis(logged_in_admin):
    admin = AdminDashboardPage(logged_in_admin)
    assert admin.is_visible(AdminDashboardPage.TITLE)
    counts = {}
    for kpi in ["Total Fleet", "Pending Vehicles", "Pending Docs", "Expired Docs"]:
        assert admin.is_visible(kpi)
        counts[kpi] = admin.get_kpi_count(kpi)
        assert counts[kpi] >= 0

    if config.EXPECTED_TOTAL_FLEET:
        assert counts["Total Fleet"] == int(config.EXPECTED_TOTAL_FLEET)
        assert counts["Pending Vehicles"] >= 1
        assert counts["Pending Docs"] >= 1
        assert counts["Expired Docs"] >= 1


@pytest.mark.e2e
def test_admin_fleet_approve_and_reject_persists_status_and_reason(logged_in_admin):
    admin = AdminDashboardPage(logged_in_admin)
    target_plate = config.PENDING_TEST_VEHICLE or config.DRIVER_VEHICLE
    admin.search_fleet(target_plate)
    assert admin.is_visible(target_plate, timeout=5)

    rejection_reason = "Mismatched chassis permit"
    admin.reject_first_vehicle(rejection_reason)
    assert admin.is_visible("REJECTED", timeout=8)
    assert admin.is_visible(f"Rejection reason: {rejection_reason}", timeout=5)

    admin.approve_first_vehicle()
    assert admin.is_visible("APPROVED", timeout=8)


@pytest.mark.e2e
def test_admin_docs_approve_reject_and_expired_status_separation(logged_in_admin):
    admin = AdminDashboardPage(logged_in_admin)

    # Expired document must remain clearly flagged EXPIRED regardless of review status.
    admin.filter_documents("EXPIRED")
    assert admin.is_visible("Validity: EXPIRED", timeout=6)
    assert admin.is_visible("EXPIRED", timeout=4)
    assert admin.is_visible("Review:", timeout=4)

    # Pending document rejection preserves reason, and re-approval marks Accepted.
    admin.filter_documents("PENDING")
    assert admin.is_visible("Approve", timeout=6)
    rejection_reason = "Illegible seal on scan"
    admin.reject_first_document(rejection_reason)

    admin.filter_documents("REJECTED")
    assert admin.is_visible(f"Rejection reason: {rejection_reason}", timeout=6)
    admin.approve_first_document()
    admin.filter_documents("APPROVED")
    assert admin.is_visible("ACCEPTED", timeout=6)


@pytest.mark.e2e
def test_admin_tabs_navigation_fleet_docs_taxes_audit(logged_in_admin):
    admin = AdminDashboardPage(logged_in_admin)
    admin.open_tab(AdminDashboardPage.TAB_FLEET)
    assert admin.is_visible("Search vehicle plate")

    admin.open_tab(AdminDashboardPage.TAB_DOCS)
    assert admin.is_visible("EXPIRED")

    admin.open_tab(AdminDashboardPage.TAB_TAXES)
    assert admin.is_visible("Filter state or vehicle class")

    admin.open_tab(AdminDashboardPage.TAB_AUDIT)
    assert admin.is_visible(AdminDashboardPage.TAB_AUDIT)
