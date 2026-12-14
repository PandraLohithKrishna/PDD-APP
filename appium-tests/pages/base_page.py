"""Shared Appium UiAutomator2 wait, tap, input, and scroll helpers for Flutter."""

from appium.webdriver.common.appiumby import AppiumBy
from selenium.common.exceptions import TimeoutException
from selenium.webdriver.support import expected_conditions as EC
from selenium.webdriver.support.ui import WebDriverWait

import config


class BasePage:
    def __init__(self, driver):
        self.driver = driver
        self.wait = WebDriverWait(driver, config.EXPLICIT_WAIT_SECONDS)

    def by_text(self, text: str):
        escaped = text.replace('"', '\\"')
        return (
            AppiumBy.ANDROID_UIAUTOMATOR,
            f'new UiSelector().text("{escaped}")',
        )

    def by_text_contains(self, text: str):
        escaped = text.replace('"', '\\"')
        return (
            AppiumBy.ANDROID_UIAUTOMATOR,
            f'new UiSelector().textContains("{escaped}")',
        )

    def by_desc_contains(self, text: str):
        escaped = text.replace('"', '\\"')
        return (
            AppiumBy.ANDROID_UIAUTOMATOR,
            f'new UiSelector().descriptionContains("{escaped}")',
        )

    def find_any(self, text: str):
        """Find element matching visible text or Flutter semantic contentDescription."""
        escaped = text.replace('"', '\\"')
        xpath = (
            f'//*[@text="{escaped}" or @content-desc="{escaped}" '
            f'or contains(@text, "{escaped}") or contains(@content-desc, "{escaped}")]'
        )
        return self.wait.until(EC.presence_of_element_located((AppiumBy.XPATH, xpath)))

    def tap_text(self, text: str) -> None:
        el = self.find_any(text)
        el.click()

    def is_visible(self, text: str, timeout: int = 4) -> bool:
        escaped = text.replace('"', '\\"')
        xpath = (
            f'//*[@text="{escaped}" or @content-desc="{escaped}" '
            f'or contains(@text, "{escaped}") or contains(@content-desc, "{escaped}")]'
        )
        try:
            WebDriverWait(self.driver, timeout).until(
                EC.presence_of_element_located((AppiumBy.XPATH, xpath))
            )
            return True
        except TimeoutException:
            return False

    def scroll_to_text(self, text: str) -> None:
        escaped = text.replace('"', '\\"')
        selector = (
            'new UiScrollable(new UiSelector().scrollable(true))'
            f'.scrollIntoView(new UiSelector().textContains("{escaped}"))'
        )
        self.driver.find_element(AppiumBy.ANDROID_UIAUTOMATOR, selector)

    def enter_field_by_hint_or_index(self, hint_substr: str, value: str, fallback_index: int = 0) -> None:
        escaped = hint_substr.replace('"', '\\"')
        xpath = f'//android.widget.EditText[contains(@hint, "{escaped}") or contains(@text, "{escaped}")]'
        matches = self.driver.find_elements(AppiumBy.XPATH, xpath)
        target = matches[0] if matches else self.driver.find_elements(AppiumBy.CLASS_NAME, "android.widget.EditText")[fallback_index]
        target.click()
        target.clear()
        if value:
            target.send_keys(value)

    def hide_keyboard_safe(self) -> None:
        try:
            self.driver.hide_keyboard()
        except Exception:
            pass
