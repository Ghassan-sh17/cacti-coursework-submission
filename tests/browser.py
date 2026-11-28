"""Authenticated Chromium tests for the two coursework features. Runs against local lab only."""
from pathlib import Path
import os
from playwright.sync_api import sync_playwright, expect

ROOT = Path(__file__).resolve().parents[1]
URL = "http://127.0.0.1:" + str(int(os.getenv("LAB_WEB_PORT", "8765")))
log = (ROOT / "cacti/CHANGELOG").read_text()
password = os.getenv("LAB_TEST_PASSWORD") or (ROOT / ".lab/admin-password").read_text().strip()

def choose(page, field, text):
    page.locator("#" + field + "-button").click()
    page.locator("#" + field + "-menu .ui-menu-item").get_by_text(text, exact=True).click()

def compare(page, old, new, expected):
    choose(page, "from_version", old)
    choose(page, "to_version", new)
    page.get_by_role("button", name="Compare", exact=True).click()
    page.wait_for_load_state("networkidle")
    rows = page.locator(".release-entry")
    actual = rows.evaluate_all("els => els.map(el => [el.dataset.release, el.textContent])")
    wanted = []
    for release in expected:
        start = log.index("\n" + release + "\n") + len(release) + 2
        entries = log[start:].split("\n\n", 1)[0].splitlines()
        wanted.extend([[release, entry] for entry in entries])
    assert actual == wanted, (len(actual), len(wanted))
    print(f"PASS {old} to {new}: {len(actual)} exact changelog entries")

with sync_playwright() as pw:
    browser = pw.chromium.launch(executable_path=os.getenv("LAB_CHROMIUM") or None)
    page = browser.new_page(viewport={"width": 1440, "height": 960})
    page.set_default_timeout(8000)
    page.goto(URL)
    page.fill("#login_username", "admin")
    page.fill("#login_password", password)
    page.locator("#login input[type=submit]").click()
    page.wait_for_load_state("networkidle")
    expect(page.locator("body")).to_contain_text("Logged in as admin")
    print("PASS Cacti login")
    page.goto(URL + "/graphs.php")
    check = page.locator('input[name^=chk_]').first
    check.check(force=True)
    choose(page, "drp_action", "Change Device")
    page.locator("#submit").click()
    search = page.locator("#device-query")
    expect(search).to_be_visible()
    options = page.locator("#host_id option")
    initial = options.all_text_contents()
    assert sum("-Lab-" in name for name in initial) == 100
    print("PASS 100 device records on Change Device form")
    search.fill("lAb-12")
    expect(options).to_have_count(6)  # five campuses and the explicit placeholder
    expected = "Nablus-Lab-12-Switch (192.0.2.12)"
    choose(page, "host_id", expected)
    selected = page.locator("#host_id").input_value()
    assert selected.isdecimal() and int(selected) > 0
    assert page.locator('#host_id').evaluate("e => new FormData(e.form).get('host_id')") == selected
    expect(page.get_by_role("button", name="Continue")).to_be_enabled()
    page.get_by_role("button", name="Continue").click(trial=True)
    print("PASS middle substring, mixed case, five matches, correct form ID")
    search.fill("12 Nablus")
    expect(options).to_have_count(2)
    expect(options.last).to_have_text(expected)
    expect(page.locator("#host_id")).to_have_value(selected)
    print("PASS out-of-order search terms, retained explicit selection")
    search.fill("no-such-device")
    expect(options).to_have_count(1)
    expect(page.get_by_role("button", name="Continue")).to_be_disabled()
    search.fill("")
    assert options.all_text_contents() == initial
    print("PASS no matches, disabled confirmation, clearing restores original options")
    page.goto(URL + "/utilities.php?action=view_tech&tab=compare")
    compare(page, "1.2.29", "1.2.31", ["1.2.31", "1.2.30"])
    compare(page, "1.2.30", "1.2.31", ["1.2.31"])
    compare(page, "1.2.31", "1.2.31", [])
    expect(page.locator("body")).to_contain_text("No releases between these versions")
    compare(page, "1.2.31", "1.2.29", [])
    expect(page.locator("body")).to_contain_text("Choose a destination version")
    page.goto(URL + "/utilities.php?action=view_tech&tab=compare&from_version=missing&to_version=1.2.31")
    expect(page.locator("body")).to_contain_text("Choose two listed versions")
    print("PASS same, reversed and unknown version messages")
    browser.close()
