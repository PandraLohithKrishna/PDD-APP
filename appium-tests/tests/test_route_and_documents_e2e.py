"""Appium E2E tests for Route Planner (28 states + WebView map) and Document Locker."""

import pytest

from pages.driver_pages import DocumentsPage, DriverNavScaffold, RoutePlannerPage


@pytest.mark.e2e
@pytest.mark.parametrize(
    "origin,destination",
    [
        ("Gujarat", "Maharashtra"),
        ("Punjab", "Kerala"),
        ("Rajasthan", "West Bengal"),
        ("Assam", "Tamil Nadu"),
    ],
)
def test_route_planner_analyzes_corridors_and_renders_webview_map(logged_in_driver, origin, destination):
    nav = DriverNavScaffold(logged_in_driver)
    nav.open_tab(DriverNavScaffold.TAB_ROUTE)

    route = RoutePlannerPage(logged_in_driver)
    assert route.is_visible(RoutePlannerPage.STATE_COUNT_BADGE)
    route.select_origin_state("Gujarat", origin)
    route.select_destination_state("Maharashtra", destination)
    route.tap_analyze()

    assert route.is_visible("Google Maps Corridor", timeout=10)
    assert route.has_webview_corridor_map(), "Google Maps iframe WebView should render after Analyze Journey"
    route.scroll_to_text("OFFICIAL STATE ENTRY TAX")
    assert route.is_visible("₹", timeout=8)


@pytest.mark.e2e
def test_route_planner_rejects_same_origin_and_destination(logged_in_driver):
    nav = DriverNavScaffold(logged_in_driver)
    nav.open_tab(DriverNavScaffold.TAB_ROUTE)

    route = RoutePlannerPage(logged_in_driver)
    route.select_destination_state("Maharashtra", "Gujarat")
    assert route.is_visible("two distinct states", timeout=5)


@pytest.mark.e2e
def test_document_locker_displays_all_five_categories_and_upload_controls(logged_in_driver):
    nav = DriverNavScaffold(logged_in_driver)
    nav.open_tab(DriverNavScaffold.TAB_LOCKER)

    docs = DocumentsPage(logged_in_driver)
    visibility = docs.verify_all_categories_visible()
    assert all(visibility.values()), f"Missing document categories: {visibility}"

    docs.open_upload_sheet()
    assert docs.is_visible("Upload Commercial Certificate")
    assert docs.is_visible("PDF / File")
    assert docs.is_visible("Gallery")
    assert docs.is_visible("Camera")
    assert docs.is_visible("Expiry Date (YYYY-MM-DD) *")
