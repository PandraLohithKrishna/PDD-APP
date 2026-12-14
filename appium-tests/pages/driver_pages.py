"""Page Objects for BorderPass Android Driver Screens (5-Tab Scaffold)."""

import time
from appium.webdriver.common.appiumby import AppiumBy

from pages.base_page import BasePage


class DriverNavScaffold(BasePage):
    TAB_COMMAND = "Command"
    TAB_ROUTE = "Route"
    TAB_LOCKER = "Locker"
    TAB_PASS = "Pass"
    TAB_LEDGER = "Ledger"

    def open_tab(self, tab_label: str) -> None:
        self.tap_tab(tab_label)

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

    def _open_dropdown_above_analyze(self, current_label: str, pick_last: bool = False) -> None:
        escaped = current_label.replace('"', '\\"')
        xpath = f'//*[@text="{escaped}" or @content-desc="{escaped}" or contains(@text, "{escaped}") or contains(@content-desc, "{escaped}")]'
        matches = self.wait.until(lambda d: d.find_elements(AppiumBy.XPATH, xpath) or False)
        analyze_els = self.driver.find_elements(
            AppiumBy.XPATH,
            f'//*[contains(@text, "{self.BTN_ANALYZE}") or contains(@content-desc, "{self.BTN_ANALYZE}")]',
        )
        if analyze_els:
            max_y = analyze_els[0].location.get("y", 99999)
            above = [el for el in matches if el.location.get("y", 99999) < max_y]
            if above:
                matches = above
        target = matches[-1] if pick_last else matches[0]
        target.click()
        time.sleep(0.3)

    def _pick_state_from_menu(self, state_name: str, before_count: int = 0) -> None:
        escaped = state_name.replace('"', '\\"')
        exact_xpath = f'//*[@text="{escaped}" or @content-desc="{escaped}"]'
        if len(self.driver.find_elements(AppiumBy.XPATH, exact_xpath)) <= before_count:
            try:
                self.scroll_to_text(state_name)
            except Exception:
                pass
        if len(self.driver.find_elements(AppiumBy.XPATH, exact_xpath)) <= before_count:
            for _ in range(4):
                try:
                    self.driver.execute_script(
                        "mobile: scrollGesture",
                        {"left": 200, "top": 400, "width": 600, "height": 800, "direction": "up", "percent": 0.8},
                    )
                except Exception:
                    break
                if len(self.driver.find_elements(AppiumBy.XPATH, exact_xpath)) > before_count:
                    break
        self.tap_exact(state_name, prefer_last=True)
        time.sleep(0.3)

    def select_origin_state(self, current_label: str, state_name: str) -> None:
        if current_label == state_name:
            return
        escaped = state_name.replace('"', '\\"')
        before_count = len(
            self.driver.find_elements(
                AppiumBy.XPATH, f'//*[@text="{escaped}" or @content-desc="{escaped}"]'
            )
        )
        self._open_dropdown_above_analyze(current_label, pick_last=False)
        self._pick_state_from_menu(state_name, before_count=before_count)

    def select_destination_state(self, current_label: str, state_name: str) -> None:
        if current_label == state_name:
            return
        escaped = state_name.replace('"', '\\"')
        before_count = len(
            self.driver.find_elements(
                AppiumBy.XPATH, f'//*[@text="{escaped}" or @content-desc="{escaped}"]'
            )
        )
        self._open_dropdown_above_analyze(current_label, pick_last=True)
        self._pick_state_from_menu(state_name, before_count=before_count)

    def tap_analyze(self) -> None:
        self.tap_text(self.BTN_ANALYZE)
        self.is_visible("Google Maps Corridor", timeout=10)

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
        self.scroll_to_top()
        self.tap_exact("Upload")

    def verify_all_categories_visible(self) -> dict[str, bool]:
        results = {}
        for category in self.CATEGORIES:
            try:
                self.scroll_to_text(category)
            except Exception:
                pass
            results[category] = self.is_visible(category, timeout=5)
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
