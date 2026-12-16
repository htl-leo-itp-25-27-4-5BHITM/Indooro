#!/usr/bin/env python3
"""Measure admin UI density (design D6 of restructure-admin-workspace-density). Local only.

Needs: running backend (:8080) and Keycloak, seed_density_demo.py, and the dev server:
    cd admin-ui && npx vite --config ../scripts/dev/admin-density.vite.config.mjs
Run:
    INDOORO_ADMIN_PASSWORD=... python3 scripts/dev/measure_admin_density.py \
        --captures DIR --json FILE [--review DIR]
Needs the `playwright` Python package; CHROMIUM_PATH overrides the browser binary.

Definitions (CSS px, measured from the top of the document):
  h      page height (document scrollHeight)
  first  top of the first data row, of the first finding on readiness, of the first open set-up step
         (or else the first beacon row) on store detail
  canvas area of the editor canvas (.le-canvas) in px^2; the editor page scrolls inside, h stays the viewport
  rows   rows fully inside the first viewport
  Workflows count one click per button or link and two per select; typing is free.
  scroll is the total vertical distance needed to bring each target into the viewport.
  Submitting clicks (assign, save, file chooser) are counted but never executed.
"""

import argparse
import json
import os
import sys
import urllib.parse
from pathlib import Path

from playwright.sync_api import sync_playwright

BACKEND = os.environ.get("INDOORO_BACKEND_URL", "http://localhost:8080").replace("127.0.0.1", "localhost")
UI = os.environ.get("INDOORO_UI_URL", "http://localhost:5181").rstrip("/") + "/admin/next/"
STORE_CODE = "DEMO-DICHT"
VIEWPORTS = [(1440, 900), (1920, 1080)]
THEMES = ["light", "dark"]
REVIEW = ("store-detail", "readiness", "products", "beacons")

# name: (path, selector of data rows)
PAGES = {
    "dashboard": ("", "main tbody tr, main li"),
    "regions": ("regions/", "main tbody tr"),
    "stores": ("stores/", "main tbody tr"),
    "store-new": ("stores/new/", "main form label"),
    "store-detail": ("stores/detail/?storeId={id}", "main ol.setup-steps > li, main .data-table tbody tr"),
    "readiness": ("stores/readiness/?storeId={id}", "main ul.readiness-findings > li"),
    "offers": ("stores/offers/?storeId={id}", "main tbody tr, main li"),
    "anchors": ("stores/anchors/?storeId={id}", "main tbody tr, main li"),
    "beacons": ("beacons/", "main tbody tr"),
    "products": ("products/", "main tbody tr"),
    "categories": ("categories/", "main tbody tr"),
    "recipes": ("recipes/", "main tbody tr"),
    "editor": ("editor/?storeId={id}", "main tbody tr"),  # also reports the canvas area
    "search-index": ("search-index/", "main tbody tr, main li"),
    "server-logs": ("server-logs/", "main tbody tr, main li"),
    "access": ("access/", "main tbody tr"),
    "audit": ("audit/", "main tbody tr, main li"),
}

METRICS = """(selector) => {
  const rows = [...document.querySelectorAll(selector)].map(e => e.getBoundingClientRect()).filter(r => r.height > 0);
  return { h: document.documentElement.scrollHeight,
    first: rows.length ? Math.round(rows[0].top + scrollY) : null,
    rows: rows.filter(r => r.top + scrollY >= 0 && r.bottom + scrollY <= innerHeight).length,
    total: rows.length,
    canvas: (c => c ? Math.round(c.width * c.height) : null)(document.querySelector('.le-canvas')?.getBoundingClientRect()) };
}"""


def settle(page):
    page.wait_for_load_state("networkidle")
    page.wait_for_timeout(800)


def open_page(page, name, store_id):
    path, _ = PAGES[name]
    page.goto(UI + path.format(id=store_id))
    settle(page)
    if name == "products":
        page.locator("main select").first.select_option(store_id)
        settle(page)
    page.evaluate("window.scrollTo(0, 0)")


def login(context):
    page = context.new_page()
    page.goto(BACKEND + "/admin/")
    page.fill("#username", os.environ.get("INDOORO_ADMIN_USER", "indooro-admin"))
    page.fill("#password", os.environ["INDOORO_ADMIN_PASSWORD"])
    page.click("#kc-login")
    page.wait_for_url(BACKEND + "/admin/**")
    settle(page)
    return page


class Walk:
    def __init__(self, page):
        self.page, self.clicks, self.scroll = page, 0, 0

    def reach(self, locator):
        locator = locator.first
        locator.wait_for()
        before = self.page.evaluate("scrollY")
        locator.evaluate("e => e.scrollIntoView({block: 'nearest'})")
        self.scroll += abs(self.page.evaluate("scrollY") - before)
        return locator

    def click(self, locator, execute=True):
        target = self.reach(locator)
        self.clicks += 1
        if execute:
            target.click()
            settle(self.page)

    def select(self, locator, value=None, index=None):
        target = self.reach(locator)
        self.clicks += 2
        target.select_option(value) if value else target.select_option(index=index)
        settle(self.page)

    def result(self):
        return {"clicks": self.clicks, "scroll": round(self.scroll)}


def workflows(page, store_id):
    out = {}

    def run(name, start, steps):
        open_page(page, start, store_id) if start != "products" else (page.goto(UI + "products/"), settle(page))
        walk = Walk(page)
        try:
            steps(walk)
            out[name] = walk.result()
        except Exception as exc:  # report a broken path instead of losing the other results
            out[name] = {"error": str(exc).splitlines()[0][:200]}

    def button(text):
        return page.locator("main").get_by_role("button", name=text)

    def link(text):
        return page.locator("main").get_by_role("link", name=text)

    def market(walk):
        walk.select(page.locator("main select"), store_id)

    def blocking(walk):
        walk.click(link("Pilot-Bereitschaft"))
        walk.click(link("Produkt suchen"))
        if page.locator("main tbody tr").count() == 0:
            market(walk)
        walk.click(page.locator("main tbody tr").first.get_by_role("button", name="Bearbeiten"))

    def beacon(walk):
        walk.select(page.get_by_label("Freien Beacon zuordnen"), index=1)
        walk.click(button("Zuordnen"), execute=False)

    def product(walk):
        market(walk)
        walk.click(page.locator("main tbody tr").nth(9).get_by_role("button", name="Bearbeiten"))
        walk.click(button("Speichern"), execute=False)

    def csv(walk):
        market(walk)
        walk.click(button("CSV-Import"))  # opens the panel
        walk.click(page.locator("main input[type=file]"), execute=False)  # opens the file chooser

    def editor(walk):
        walk.click(page.locator("main a[href*='/editor/']"), execute=False)

    run("blocking-product", "store-detail", blocking)
    run("assign-beacon", "store-detail", beacon)
    run("correct-product", "products", product)
    run("start-csv-import", "products", csv)
    run("store-to-editor", "store-detail", editor)
    return out


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--captures", type=Path, required=True, help="full-page PNGs (keep outside git)")
    parser.add_argument("--json", type=Path, required=True)
    parser.add_argument("--review", type=Path, help="small first-view JPEGs for review pairs")
    args = parser.parse_args()
    if urllib.parse.urlparse(BACKEND).hostname != "localhost" or urllib.parse.urlparse(UI).hostname != "localhost":
        sys.exit("only localhost is allowed")
    args.captures.mkdir(parents=True, exist_ok=True)
    args.json.parent.mkdir(parents=True, exist_ok=True)
    result = {"store": STORE_CODE, "pages": {}, "workflows": {}, "errors": []}

    with sync_playwright() as playwright:
        browser = playwright.chromium.launch(executable_path=os.environ.get("CHROMIUM_PATH") or None)
        for width, height in VIEWPORTS:
            for theme in THEMES:
                context = browser.new_context(viewport={"width": width, "height": height}, color_scheme=theme)
                page = login(context)
                found = page.evaluate(
                    "async c => (await (await fetch('/api/stores?size=100&query=' + c)).json()).content", STORE_CODE)
                store_id = found[0]["id"]
                for name, (_, selector) in PAGES.items():
                    key = f"{name}@{width}"
                    try:
                        open_page(page, name, store_id)
                        metrics = page.evaluate(METRICS, selector)
                        page.screenshot(path=args.captures / f"{name}-{width}-{theme}.png", full_page=True)
                        if theme == "light":
                            result["pages"][key] = metrics
                            if args.review and width == 1440 and name in REVIEW:
                                args.review.mkdir(parents=True, exist_ok=True)
                                page.screenshot(path=args.review / f"{name}-{width}.jpg", type="jpeg", quality=45)
                        elif metrics["h"] != result["pages"].get(key, {}).get("h"):
                            result["errors"].append(f"{key}: dark height {metrics['h']} differs")
                    except Exception as exc:
                        result["errors"].append(f"{key} {theme}: {str(exc).splitlines()[0][:200]}")
                if theme == "light":
                    result["workflows"][str(width)] = workflows(page, store_id)
                context.close()
        browser.close()

    text = json.dumps(result, separators=(",", ":"), sort_keys=True).replace('},"', '},\n"')
    args.json.write_text(text + "\n", encoding="utf-8")
    print(text)


if __name__ == "__main__":
    main()
