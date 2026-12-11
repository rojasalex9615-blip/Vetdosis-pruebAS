#!/usr/bin/env python3
"""Login-only preflight for the VetDosis beta on a real LambdaTest device.

Never prints or writes QA credentials. Saves only screenshots and a redacted
result summary. This is a gate before any patient or clinical test data is made.
"""
from __future__ import annotations

import json
import os
import sys
import time
from pathlib import Path

from appium import webdriver
from appium.options.android import UiAutomator2Options
from appium.webdriver.common.appiumby import AppiumBy

EXPECTED_PACKAGE = "io.github.alexcore123r.vetdosis.beta"
ENDPOINT = os.getenv(
    "LAMBDATEST_APPIUM_ENDPOINT",
    "https://mobile-hub.lambdatest.com/wd/hub",
)
USERNAME = os.environ["LAMBDATEST_USERNAME"]
ACCESS_KEY = os.environ["LAMBDATEST_ACCESS_KEY"]
APP_ID = os.getenv("LAMBDATEST_APP_ID", "lt://APP1016040991796968159803974")
EMAIL = os.environ["VETDOSIS_QA_EMAIL"]
PASSWORD = os.environ["VETDOSIS_QA_PASSWORD"]
ARTIFACT_DIR = Path(os.getenv("QA_ARTIFACT_DIR", "artifacts/login-preflight"))
DEVICE = os.getenv("LAMBDATEST_DEVICE_NAME", "Pixel 8")
PLATFORM_VERSION = os.getenv("LAMBDATEST_PLATFORM_VERSION", "14")

ERROR_MARKERS = {
    "invalid_credentials": "El correo o la contraseña no son correctos.",
    "email_not_confirmed": "Confirma tu correo electrónico antes de iniciar sesión.",
    "account_unavailable": "Esta cuenta no puede iniciar sesión.",
    "rate_limited": "Hay demasiados intentos.",
    "invalid_api_key": "clave de acceso inválida",
    "network_error": "No se pudo conectar con el servicio.",
    "membership_or_access_error": "No se pudo verificar tu acceso.",
}
SIGNED_IN_MARKERS = (
    "Usar mi área de trabajo personal",
    "Crear clínica",
    "Unirme a una clínica",
    "Pacientes",
    "Agenda",
)


def save_screenshot(driver: webdriver.Remote, name: str) -> str:
    ARTIFACT_DIR.mkdir(parents=True, exist_ok=True)
    path = ARTIFACT_DIR / name
    if not driver.get_screenshot_as_file(str(path)):
        raise RuntimeError("screenshot_capture_failed")
    return str(path)


def classify_screen(source: str) -> tuple[str, str | None]:
    for category, marker in ERROR_MARKERS.items():
        if marker.casefold() in source.casefold():
            return "login_or_access_error", category
    if any(marker.casefold() in source.casefold() for marker in SIGNED_IN_MARKERS):
        return "signed_in", None
    return "unresolved", None


def main() -> int:
    if not EMAIL.strip() or not PASSWORD:
        raise RuntimeError("missing_qa_account_secret")

    lt_options = {
        "username": USERNAME,
        "accessKey": ACCESS_KEY,
        "app": APP_ID,
        "deviceName": DEVICE,
        "platformName": "Android",
        "platformVersion": PLATFORM_VERSION,
        "isRealMobile": True,
        "build": "VetDosis login preflight - diagnostic",
        "name": "VetDosis beta login-only preflight",
        "project": "VetDosis Pruebas",
        "idleTimeout": 300,
        "newCommandTimeout": 120,
        "w3c": True,
        "video": True,
        "network": False,
        "devicelog": True,
        "appiumVersion": "2.2.1",
    }
    options = UiAutomator2Options()
    options.set_capability("appium:automationName", "UiAutomator2")
    options.set_capability("appium:skipLogcatCapture", False)
    options.set_capability("lt:options", lt_options)

    driver = None
    result = {
        "test": "login-only-preflight",
        "device": DEVICE,
        "platform_version": PLATFORM_VERSION,
        "expected_package": EXPECTED_PACKAGE,
        "outcome": "not_started",
        "diagnostic_category": None,
        "screenshots": [],
    }
    try:
        driver = webdriver.Remote(command_executor=ENDPOINT, options=options)
        package = driver.current_package
        result["actual_package"] = package
        if package != EXPECTED_PACKAGE:
            raise RuntimeError("unexpected_app_package")

        result["screenshots"].append(save_screenshot(driver, "00-login-screen.png"))
        fields = driver.find_elements(AppiumBy.CLASS_NAME, "android.widget.EditText")
        if len(fields) < 2:
            raise RuntimeError("login_fields_not_found")

        fields[0].click()
        fields[0].send_keys(EMAIL)
        fields[1].click()
        fields[1].send_keys(PASSWORD)
        try:
            driver.hide_keyboard()
        except Exception:
            pass

        login = driver.find_element(
            AppiumBy.XPATH,
            "//*[@text='Ingresar' or @content-desc='Ingresar']",
        )
        login.click()

        deadline = time.monotonic() + 45
        last_source = ""
        while time.monotonic() < deadline:
            time.sleep(2)
            last_source = driver.page_source
            outcome, category = classify_screen(last_source)
            if outcome != "unresolved":
                result["outcome"] = outcome
                result["diagnostic_category"] = category
                break

        result["screenshots"].append(save_screenshot(driver, "01-after-login.png"))
        if result["outcome"] == "not_started":
            result["outcome"] = "unresolved"
        if result["outcome"] == "unresolved":
            print("LOGIN_PREFLIGHT_UNRESOLVED: no recognized post-login state.")
            return 3
        if result["outcome"] == "login_or_access_error":
            print(f"LOGIN_PREFLIGHT_BLOCKED category={result['diagnostic_category']}")
            return 2

        print("LOGIN_PREFLIGHT_PASS: authenticated screen detected.")
        return 0
    except Exception as exc:
        # Do not print exception strings: remote errors can contain request data.
        result["outcome"] = "runner_error"
        result["diagnostic_category"] = type(exc).__name__
        print(f"LOGIN_PREFLIGHT_ERROR type={type(exc).__name__}", file=sys.stderr)
        return 1
    finally:
        ARTIFACT_DIR.mkdir(parents=True, exist_ok=True)
        (ARTIFACT_DIR / "result.json").write_text(
            json.dumps(result, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
        )
        if driver is not None:
            try:
                driver.quit()
            except Exception:
                print("SESSION_CLOSE_WARNING", file=sys.stderr)


if __name__ == "__main__":
    raise SystemExit(main())
