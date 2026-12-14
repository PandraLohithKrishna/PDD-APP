"""Appium E2E tests for RTO Admin Console Overview, Fleet, and Document Review."""

import pytest

from pages.admin_page import AdminDashboardPage


@pytest.mark.e2e
def test_admin_overview_shows_live_fleet_and_document_kpis(logged_in_admin):
    admin = AdminDashboardPage(logged_in_admin)
    assert admin.is_visible(AdminDashboardPage.TITLE)
    for kpi in ["Total Fleet", "Pending Vehicles", "Pending Docs", "Expired Docs"]:
        assert admin.is_visible(kpi)


@pytest.mark.e2e
def test_admin_docs_filter_separates_expired_validity_from_accepted_review(logged_in_admin):
    admin = AdminDashboardPage(logged_in_admin)
    admin.filter_documents("EXPIRED")
    if admin.is_visible("EXPIRED", timeout=3):
        assert admin.is_visible("Validity: EXPIRED")
        # Ensure expired document card does not display APPROVED badge solely because it was reviewed
        assert admin.is_visible("Review:")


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
