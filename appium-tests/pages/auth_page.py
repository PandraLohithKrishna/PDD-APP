"""Page Object for BorderPass AuthScreen (Driver Login/Signup & RTO Admin Login)."""

from pages.base_page import BasePage


class AuthPage(BasePage):
    PORTAL_DRIVER = "Driver Portal"
    PORTAL_ADMIN = "RTO Admin"
    MODE_SIGNIN = "Sign In Existing Driver"
    MODE_SIGNUP = "Register New Vehicle"
    BTN_DRIVER_SIGNIN = "Sign In to Driver Fleet"
    BTN_DRIVER_SIGNUP = "Register & Enter Fleet"
    BTN_FORGOT = "Forgot password or legacy phone account?"
    BTN_ADMIN_SIGNIN = "Authenticate Admin Authority"

    def switch_to_driver_portal(self) -> None:
        self.tap_text(self.PORTAL_DRIVER)

    def switch_to_admin_portal(self) -> None:
        self.tap_text(self.PORTAL_ADMIN)

    def open_signup_tab(self) -> None:
        self.switch_to_driver_portal()
        self.tap_text(self.MODE_SIGNUP)

    def open_signin_tab(self) -> None:
        self.switch_to_driver_portal()
        self.tap_text(self.MODE_SIGNIN)

    def login_driver(self, phone: str, password: str, vehicle_no: str = "") -> None:
        self.open_signin_tab()
        self.enter_field_by_hint_or_index("9876543210", phone, fallback_index=0)
        self.enter_field_by_hint_or_index("password", password, fallback_index=1)
        if vehicle_no:
            self.enter_field_by_hint_or_index("GJ 08", vehicle_no, fallback_index=2)
        self.hide_keyboard_safe()
        self.tap_text(self.BTN_DRIVER_SIGNIN)

    def signup_driver(self, name: str, phone: str, password: str, vehicle_no: str) -> None:
        self.open_signup_tab()
        self.enter_field_by_hint_or_index("Ramesh", name, fallback_index=0)
        self.enter_field_by_hint_or_index("9876543210", phone, fallback_index=1)
        self.enter_field_by_hint_or_index("password", password, fallback_index=2)
        self.enter_field_by_hint_or_index("GJ 08", vehicle_no, fallback_index=3)
        self.hide_keyboard_safe()
        self.tap_text(self.BTN_DRIVER_SIGNUP)

    def login_admin(self, username: str, password: str) -> None:
        self.switch_to_admin_portal()
        self.enter_field_by_hint_or_index("admin", username, fallback_index=0)
        self.enter_field_by_hint_or_index("security password", password, fallback_index=1)
        self.hide_keyboard_safe()
        self.tap_text(self.BTN_ADMIN_SIGNIN)

    def tap_forgot_password(self) -> None:
        self.tap_text(self.BTN_FORGOT)
