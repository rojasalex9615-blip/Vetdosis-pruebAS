#!/usr/bin/env python3
"""Minimal Appium/LambdaTest session smoke test for the VetDosis beta app.

This verifies session creation, app launch, package identity, and continued
command responsiveness. It does not claim functional QA coverage.
"""
from __future__ import annotations

import os
import sys
import time
from datetime import datetime, timezone

from appium import webdriver
from appium.options.android import UiAutomator2Options

EXPECTED_PACKAGE = "io.github.alexcore123r.vetdosis.beta"
ENDPOINT = os.getenv(
    "LAMBDATEST_APPIUM_ENDPOINT",
    "https://mobile-hub.lambdatest.com/wd/hub",
)
USERNAME = os.environ["LAMBDATEST_USERNAME"]
ACCESS_KEY = os.environ["LAMBDATEST_ACCESS_KEY"]
APP_ID = os.getenv("LAMBDATEST_APP_ID", "lt://APP1016040991796968159803974")
DEVICE = os.getenv("LAMBDATEST_DEVICE_NAME", "Pixel 8")
PLATFORM_VERSION = os.getenv("LAMBDATEST_PLATFORM_VERSION", "14")
HOLD_SECONDS = int(os.getenv("SESSION_HOLD_SECONDS", "360"))
HEARTBEAT_SECONDS = 45


def main() -> int:
    if not 60 <= HOLD_SECONDS <= 900:
        raise ValueError("SESSION_HOLD_SECONDS must be between 60 and 900")

    lt_options = {
        "username": USERNAME,
        "accessKey": ACCESS_KEY,
        "app": APP_ID,
        "deviceName": DEVICE,
        "platformName": "Android",
        "platformVersion": PLATFORM_VERSION,
        "isRealMobile": True,
        "build": "VetDosis Appium runner - manual smoke",
        "name": "VetDosis beta session keepalive smoke",
        "project": "VetDosis Pruebas",
        "idleTimeout": 300,
        "newCommandTimeout": 0,
        "w3c": True,
        "video": False,
        "network": False,
        "devicelog": False,
        "appiumVersion": "2.2.1",
    }

    options = UiAutomator2Options()
    options.set_capability("appium:automationName", "UiAutomator2")
    options.set_capability("lt:options", lt_options)

    driver = None
    try:
        print(f"[{datetime.now(timezone.utc).isoformat()}] Creating remote Appium session.")
        driver = webdriver.Remote(command_executor=ENDPOINT, options=options)
        print(f"SESSION_CREATED id={driver.session_id}")

        package = driver.current_package
        activity = driver.current_activity
        print(f"APP_LAUNCHED package={package} activity={activity}")

        if package != EXPECTED_PACKAGE:
            raise RuntimeError(
                f"Unexpected package: expected {EXPECTED_PACKAGE}, received {package}"
            )

        deadline = time.monotonic() + HOLD_SECONDS
        heartbeat = 0
        while time.monotonic() < deadline:
            time.sleep(min(HEARTBEAT_SECONDS, max(0, deadline - time.monotonic())))
            if time.monotonic() >= deadline:
                break
            size = driver.get_window_size()
            heartbeat += 1
            print(
                f"HEARTBEAT {heartbeat}: session responsive; "
                f"viewport={size.get('width')}x{size.get('height')}"
            )

        print(f"SMOKE_PASS package={package} heartbeats={heartbeat}")
        return 0
    except Exception as exc:
        # Avoid printing environment values or the remote URL with credentials.
        print(f"SMOKE_FAIL {type(exc).__name__}: {exc}", file=sys.stderr)
        return 1
    finally:
        if driver is not None:
            try:
                driver.quit()
                print("SESSION_CLOSED cleanly")
            except Exception as exc:
                print(f"SESSION_CLOSE_WARNING {type(exc).__name__}: {exc}", file=sys.stderr)


if __name__ == "__main__":
    raise SystemExit(main())
