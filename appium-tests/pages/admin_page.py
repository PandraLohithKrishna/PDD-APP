"""Page Object for BorderPass RTO Admin Console."""

from pages.base_page import BasePage


class AdminDashboardPage(BasePage):
    TITLE = "RTO Admin Console"
    TAB_OVERVIEW = "Overview"
    TAB_FLEET = "Fleet"
    TAB_DOCS = "Docs"
    TAB_TAXES = "Taxes"
    TAB_AUDIT = "Audit"

    def open_tab(self, tab_name: str) -> None:
        self.tap_text(tab_name)

    def search_fleet(self, query: str) -> None:
        self.open_tab(self.TAB_FLEET)
        self.enter_field_by_hint_or_index("Search vehicle plate", query, fallback_index=0)
        self.hide_keyboard_safe()

    def approve_first_vehicle(self) -> None:
        self.tap_text("Approve")

    def reject_first_vehicle(self, reason: str) -> None:
        self.tap_text("Reject")
        if self.is_visible("Confirm Reject", timeout=3):
            self.enter_field_by_hint_or_index("reason", reason, fallback_index=0)
            self.tap_text("Confirm Reject")

    def filter_documents(self, chip_label: str) -> None:
        self.open_tab(self.TAB_DOCS)
        self.tap_text(chip_label.upper())

    def reject_first_document(self, reason: str) -> None:
        self.tap_text("Reject")
        self.enter_field_by_hint_or_index("Blurry image", reason, fallback_index=0)
        self.tap_text("Confirm Reject")
