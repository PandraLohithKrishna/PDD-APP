"""Shared Appium UiAutomator2 wait, tap, input, and scroll helpers for Flutter."""

import time

from appium.webdriver.common.appiumby import AppiumBy
from selenium.common.exceptions import NoSuchElementException, TimeoutException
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
            AppiumBy.XPATH,
            f'//*[@text="{escaped}" or @content-desc="{escaped}"]',
        )

    def by_text_contains(self, text: str):
        escaped = text.replace('"', '\\"')
        return (
            AppiumBy.XPATH,
            f'//*[contains(@text, "{escaped}") or contains(@content-desc, "{escaped}")]',
        )

    def by_desc_contains(self, text: str):
        escaped = text.replace('"', '\\"')
        return (
            AppiumBy.XPATH,
            f'//*[contains(@content-desc, "{escaped}")]',
        )

    def find_any(self, text: str):
        """Find element matching visible text, semantic contentDescription, or EditText hint."""
        escaped = text.replace('"', '\\"')
        xpath = (
            f'//*[@text="{escaped}" or @content-desc="{escaped}" or @hint="{escaped}" '
            f'or contains(@text, "{escaped}") or contains(@content-desc, "{escaped}") or contains(@hint, "{escaped}")]'
        )
        return self.wait.until(EC.presence_of_element_located((AppiumBy.XPATH, xpath)))

    def tap_text(self, text: str) -> None:
        el = self.find_any(text)
        el.click()

    def tap_exact(self, text: str, prefer_last: bool = False) -> None:
        """Tap an element matching exact text/content-desc (or Flutter tab 'Label\\nTab X of Y')."""
        escaped = text.replace('"', '\\"')
        xpath = (
            f'//*[@text="{escaped}" or @content-desc="{escaped}" '
            f'or starts-with(@content-desc, "{escaped}\n")]'
        )
        matches = self.wait.until(lambda d: d.find_elements(AppiumBy.XPATH, xpath) or False)
        target = matches[-1] if prefer_last else matches[0]
        target.click()

    def tap_tab(self, tab_label: str) -> None:
        """Tap a bottom navigation tab without matching substrings like 'BorderPass' or 'Total Fleet'."""
        self.tap_exact(tab_label, prefer_last=True)
        time.sleep(0.3)

    def is_visible(self, text: str, timeout: int | None = None) -> bool:
        wait_seconds = config.EXPLICIT_WAIT_SECONDS if timeout is None else timeout
        escaped = text.replace('"', '\\"')
        xpath = (
            f'//*[@text="{escaped}" or @content-desc="{escaped}" or @hint="{escaped}" '
            f'or contains(@text, "{escaped}") or contains(@content-desc, "{escaped}") or contains(@hint, "{escaped}")]'
        )
        try:
            WebDriverWait(self.driver, wait_seconds).until(
                EC.presence_of_element_located((AppiumBy.XPATH, xpath))
            )
            return True
        except TimeoutException:
            return False

    def scroll_to_top(self) -> None:
        try:
            self.driver.find_element(
                AppiumBy.XPATH,
                '//*[@scrollable="true"]',
            )
            for _ in range(3):
                try:
                    self.driver.execute_script(
                        "mobile: scrollGesture",
                        {"left": 100, "top": 400, "width": 600, "height": 800, "direction": "up", "percent": 0.9},
                    )
                except Exception:
                    break
        except Exception:
            pass

    def scroll_to_text(self, text: str) -> None:
        if self.is_visible(text, timeout=2):
            return
        escaped = text.replace('"', '\\"')
        xpath = (
            f'//*[@text="{escaped}" or @content-desc="{escaped}" or @hint="{escaped}" '
            f'or contains(@text, "{escaped}") or contains(@content-desc, "{escaped}") or contains(@hint, "{escaped}")]'
        )
        size = self.driver.get_window_size()
        w = max(320, int(size.get("width", 1080)))
        h = max(640, int(size.get("height", 2400)))
        # Alternate between the upper form band and the 16dp outer padding strip so embedded
        # WebViews with EagerGestureRecognizer (e.g. RouteCorridorMap) never hijack scroll drags.
        regions = (
            {"left": int(w * 0.15), "top": int(h * 0.18), "width": int(w * 0.65), "height": int(h * 0.24)},
            {"left": 4, "top": int(h * 0.30), "width": 28, "height": int(h * 0.48)},
        )
        for attempt in range(6):
            region = regions[attempt % len(regions)]
            try:
                self.driver.execute_script(
                    "mobile: scrollGesture",
                    {**region, "direction": "down", "percent": 0.9},
                )
            except Exception:
                pass
            if len(self.driver.find_elements(AppiumBy.XPATH, xpath)) > 0:
                return
        raise NoSuchElementException(f"Could not scroll to text or content-desc containing '{text}'")

    def _locate_edit_field(self, hint_substr: str, fallback_index: int):
        escaped = hint_substr.replace('"', '\\"')
        xpath = f'//android.widget.EditText[contains(@hint, "{escaped}") or contains(@text, "{escaped}")]'

        def _finder(drv):
            matches = drv.find_elements(AppiumBy.XPATH, xpath)
            if matches:
                return matches[0]
            fields = drv.find_elements(AppiumBy.CLASS_NAME, "android.widget.EditText")
            if len(fields) > fallback_index:
                return fields[fallback_index]
            return False

        return self.wait.until(_finder)

    def enter_field_by_hint_or_index(self, hint_substr: str, value: str, fallback_index: int = 0) -> None:
        target = self._locate_edit_field(hint_substr, fallback_index)
        target.click()
        time.sleep(0.15)
        target = self._locate_edit_field(hint_substr, fallback_index)
        current_text = (target.get_attribute("text") or "").strip()
        hint_text = (target.get_attribute("hint") or "").strip()
        if current_text and current_text != hint_text:
            target.clear()
            time.sleep(0.1)
        if value:
            target.send_keys(value)

    def hide_keyboard_safe(self) -> None:
        try:
            self.driver.hide_keyboard()
        except Exception:
            pass
