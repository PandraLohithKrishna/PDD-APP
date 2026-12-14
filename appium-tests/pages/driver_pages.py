"""Page Objects for BorderPass Android Driver Screens (5-Tab Scaffold)."""

from appium.webdriver.common.appiumby import AppiumBy

from pages.base_page import BasePage


class DriverNavScaffold(BasePage):
    TAB_COMMAND = "Command"
    TAB_ROUTE = "Route"
    TAB_LOCKER = "Locker"
    TAB_PASS = "Pass"
    TAB_LEDGER = "Ledger"

    def open_tab(self, tab_label: str) -> None:
        self.tap_text(tab_label)

    def has_wallet_tab(self) -> bool:
        return self.is_visible("Wallet", timeout=2)


class DashboardPage(BasePage):
    HERO_TITLE = "INTERSTATE CORRIDOR STATUS"
    VEHICLE_SPECS = "Vehicle Specifications"
    COMPLIANCE_MATRIX = "Mandatory Compliance Matrix"
    RECENT_CORRIDORS = "Recent Transit Corridors"

    def tap_view_all_documents(self) -> None:
        self.scroll_to_text("View All")
        self.tap_text("View All")

    def tap_full_ledger(self) -> None:
        self.scroll_to_text("Full Ledger")
        self.tap_text("Full Ledger")


class RoutePlannerPage(BasePage):
    HEADER = "Interstate Corridor Route & Tax Planner"
    STATE_COUNT_BADGE = "28 States"
    BTN_ANALYZE = "Analyze Journey"

    def select_origin_state(self, current_label: str, state_name: str) -> None:
        if current_label == state_name:
            return
        self.tap_text(current_label)
        try:
            self.scroll_to_text(state_name)
        except Exception:
            pass
        self.tap_text(state_name)

    def select_destination_state(self, current_label: str, state_name: str) -> None:
        if current_label == state_name:
            return
        matches = self.driver.find_elements(
            AppiumBy.ANDROID_UIAUTOMATOR,
            f'new UiSelector().text("{current_label}")',
        )
        if matches:
            matches[-1].click()
        else:
            self.tap_text(current_label)
        try:
            self.scroll_to_text(state_name)
        except Exception:
            pass
        self.tap_text(state_name)

    def tap_analyze(self) -> None:
        self.tap_text(self.BTN_ANALYZE)

    def has_webview_corridor_map(self) -> bool:
        views = self.driver.find_elements(AppiumBy.CLASS_NAME, "android.webkit.WebView")
        return len(views) > 0


class DocumentsPage(BasePage):
    HEADER = "Digital Document Locker"
    CATEGORIES = [
        "Vehicle RC",
        "Insurance Policy",
        "National Permit",
        "Pollution Under Control (PUC)",
        "Fitness Certificate",
    ]

    def open_upload_sheet(self) -> None:
        self.tap_text("Upload")

    def verify_all_categories_visible(self) -> dict[str, bool]:
        results = {}
        for category in self.CATEGORIES:
            try:
                self.scroll_to_text(category)
            except Exception:
                pass
            results[category] = self.is_visible(category, timeout=3)
        return results


class QrPassPage(BasePage):
    HEADER = "Digital B-Pass & Verification"
    TAB_DRIVER_PASS = "Driver B-Pass Card"
    TAB_CHECKPOST = "Checkpost Terminal"

    def switch_to_driver_pass(self) -> None:
        self.tap_text(self.TAB_DRIVER_PASS)

    def switch_to_checkpost_terminal(self) -> None:
        self.tap_text(self.TAB_CHECKPOST)

    def has_manual_issue_fresh_button(self) -> bool:
        return self.is_visible("Issue Fresh", timeout=2)


class TransitHistoryPage(BasePage):
    HEADER = "Transit History Ledger"
    SEARCH_HINT = "Search state or checkpost..."

    def search_trips(self, query: str) -> None:
        self.enter_field_by_hint_or_index(self.SEARCH_HINT, query, fallback_index=0)
        self.hide_keyboard_safe()

    def select_sort(self, option_label: str) -> None:
        self.tap_text("Newest")
        self.tap_text(option_label)
