"""Page Object for BorderPass RTO Admin Console."""

import re
import time
from appium.webdriver.common.appiumby import AppiumBy

from pages.base_page import BasePage


class AdminDashboardPage(BasePage):
    TITLE = "RTO Admin Console"
    TAB_OVERVIEW = "Overview"
    TAB_FLEET = "Fleet"
    TAB_DOCS = "Docs"
    TAB_TAXES = "Taxes"
    TAB_AUDIT = "Audit"

    def wait_ready(self) -> None:
        self.find_any(self.TITLE)
        # Ensure loading spinner has finished so Overview/Fleet/Docs/Taxes/Audit IndexedStack is mounted.
        self.find_any("Overview")

    def open_tab(self, tab_name: str) -> None:
        self.tap_tab(tab_name)
        time.sleep(0.3)

    def get_kpi_count(self, label: str) -> int:
        """Read integer KPI count displayed on an Overview KPI card."""
        self.open_tab(self.TAB_OVERVIEW)
        card = self.find_any(label)
        raw = (card.get_attribute("content-desc") or card.get_attribute("text") or "").strip()
        m = re.search(r'\d+', raw)
        if m:
            return int(m.group(0))
        # Fallback when label and value are separate sibling nodes rather than a merged semantics container.
        xpath = (
            f'//*[contains(@text, "{label}") or contains(@content-desc, "{label}")]'
            '/following-sibling::*[1]'
        )
        els = self.driver.find_elements(AppiumBy.XPATH, xpath)
        for el in els:
            sib_raw = (el.get_attribute("text") or el.get_attribute("content-desc") or "").strip()
            m2 = re.search(r'\d+', sib_raw)
            if m2:
                return int(m2.group(0))
        raise AssertionError(f"Could not parse integer KPI count for '{label}' (raw='{raw}')")

    def search_fleet(self, query: str) -> None:
        self.open_tab(self.TAB_FLEET)
        self.enter_field_by_hint_or_index("Search vehicle plate", query, fallback_index=0)
        self.hide_keyboard_safe()

    def approve_first_vehicle(self) -> None:
        self.tap_text("Approve")

    def reject_first_vehicle(self, reason: str) -> None:
        self.tap_text("Reject")
        if self.is_visible("Confirm Reject", timeout=4):
            self.enter_field_by_hint_or_index("Incomplete", reason, fallback_index=0)
            self.hide_keyboard_safe()
            self.tap_text("Confirm Reject")

    def filter_documents(self, chip_label: str) -> None:
        self.open_tab(self.TAB_DOCS)
        self.find_any("ALL")
        self.tap_exact(chip_label.upper(), prefer_last=False)
        time.sleep(0.3)

    def approve_first_document(self) -> None:
        self.tap_text("Approve")

    def reject_first_document(self, reason: str) -> None:
        self.tap_text("Reject")
        self.enter_field_by_hint_or_index("Blurry image", reason, fallback_index=0)
        self.hide_keyboard_safe()
        self.tap_text("Confirm Reject")
