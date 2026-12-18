#!/usr/bin/env python3
"""Legt eine dicht befuellte Demo-Filiale fuer die Admin-Dichtemessung an (nur lokal).

Ueber die Admin-API entstehen in der Region DEMO-REGION:
  * Store DEMO-DICHT mit aktivem Layout (10 Regale, 15 Beacons)
  * 48 Produkte, davon 6 ohne Regal (blockierende Befunde)
  * 15 zugeordnete und 5 nicht zugeordnete Beacons

Wiederholtes Ausfuehren ist sicher (wie seed_readiness_demo.py). Die Filiale ist getrennt
von DEMO-MITTE, damit deren 12 Produkte unveraendert bleiben.

Umgebungsvariablen und Regeln wie in seed_readiness_demo.py. Passwoerter werden nie ausgegeben.

Aufruf:  python3 scripts/dev/seed_density_demo.py
"""

import sys
import urllib.request

import seed_readiness_demo as base

STORE = {
    "storeCode": "DEMO-DICHT",
    "name": "Demo Markt Dicht",
    "street": "Landstrasse 12",
    "zipCode": "4020",
    "city": "Linz",
    "country": "Oesterreich",
    "latitude": 48.3069,
    "longitude": 14.2858,
    "notes": "Demodaten fuer die Dichtemessung (scripts/dev/seed_density_demo.py).",
}

BEACON_MAJOR = 200
ASSIGNED = 15
UNASSIGNED = 5
GRID = {"width": 40, "height": 24}

# (category, label)
CATEGORIES = [
    ("610/1", "Molkerei"), ("610/2", "Kaese"), ("620/1", "Obst"), ("620/2", "Gemuese"),
    ("630/1", "Brot"), ("630/2", "Fruehstueck"), ("640/1", "Getraenke"), ("640/2", "Saefte"),
    ("650/1", "Suesswaren"), ("650/2", "Haushalt"),
]

NAMES = [
    "Vollmilch", "Sauerrahm", "Topfen", "Gouda", "Emmentaler", "Frischkaese", "Aepfel", "Birnen",
    "Zitronen", "Tomaten", "Gurken", "Paprika", "Bauernbrot", "Semmeln", "Toastbrot", "Haferflocken",
    "Muesli", "Honig", "Mineralwasser", "Cola", "Limonade", "Orangensaft", "Apfelsaft", "Multisaft",
    "Schokolade", "Kekse", "Gummibaeren", "Spuelmittel", "Kuechenrolle", "Waschmittel",
]


def products():
    items = []
    for i in range(48):
        name = f"{NAMES[i % len(NAMES)]} {('Klassik', 'Bio')[(i // len(NAMES)) % 2]}"
        if i >= 42:  # ohne Regal: Kategorie existiert im Layout nicht
            code = f"690/{i - 41}/1/1"
        else:
            code = f"{CATEGORIES[i % len(CATEGORIES)][0]}/{i // len(CATEGORIES) + 1}/1"
        items.append((9200001 + i, name, round(0.79 + (i % 17) * 0.4, 2), code))
    return items


def beacons():
    total = ASSIGNED + UNASSIGNED
    return [(f"DEMO-DICHT-B{n:02d}", n, 3 + ((n - 1) % 5) * 8, 2 + ((n - 1) // 5) * 9) for n in range(1, total + 1)]


def ensure_beacons(api, store):
    existing = {b["beaconCode"]: b for b in (api.call("GET", "/api/beacons") or [])}
    for index, (code, minor, _x, _y) in enumerate(beacons()):
        beacon = existing.get(code)
        if beacon is None:
            beacon = api.call("POST", "/api/beacons", {
                "beaconCode": code, "uuid": base.BEACON_UUID, "major": BEACON_MAJOR, "minor": minor,
                "notes": "Demo-Beacon (scripts/dev/seed_density_demo.py)",
            })
        if index >= ASSIGNED or beacon.get("currentStore"):
            continue
        api.call("POST", f"/api/beacons/{beacon['id']}/assign", {"storeId": store["id"]})


def layout():
    elements = [{"id": 1, "type": "entrance", "category": None, "x": 0, "y": 11, "width": 1,
                 "height": 3, "label": "Eingang", "color": "#E5E7EB"}]
    for i, (category, label) in enumerate(CATEGORIES):
        elements.append({"id": 2 + i, "type": "shelf", "category": category, "x": 4 + (i % 5) * 7,
                         "y": 6 + (i // 5) * 9, "width": 5, "height": 1, "label": label,
                         "color": "#2196F3", "meter": int(category.split("/")[1])})
    plain = base.BEACON_UUID.replace("-", "")
    for i, (code, minor, x, y) in enumerate(beacons()[:ASSIGNED]):
        elements.append({"id": 20 + i, "type": "beacon", "x": x, "y": y, "beaconId": code,
                         "beaconUUID": base.BEACON_UUID, "beaconMajor": BEACON_MAJOR,
                         "beaconMinor": minor, "identityKey": f"{plain}:{BEACON_MAJOR}:{minor}"})
    return {"shopName": STORE["name"], "gridSize": dict(GRID), "elements": elements}


def main():
    for url in (base.KEYCLOAK_URL, base.BACKEND_URL, base.OPENSEARCH_URL):
        base.require_local(url)
    api = base.Api(base.BACKEND_URL, base.fetch_token())
    region = base.ensure_region(api)
    store = base.ensure_store(api, region, STORE)
    ensure_beacons(api, store)

    base.ensure_products_index()
    for product_id, name, price, code in products():
        api.call("POST", "/api/admin/products", {
            "id": product_id, "name": name, "price": price, "layoutCode": code,
            "storeId": store["id"], "storeCode": store["storeCode"],
        })
    refresh = urllib.request.Request(f"{base.OPENSEARCH_URL}/{base.PRODUCTS_INDEX}/_refresh", data=b"", method="POST")
    with urllib.request.urlopen(refresh, timeout=30) as response:
        response.read()

    versions = api.call("GET", f"/api/stores/{store['id']}/layout/versions") or []
    if not any(v.get("status") == "ACTIVE" for v in versions):
        api.call("POST", f"/api/stores/{store['id']}/layout/versions", {
            "layoutName": "Demo Layout Dicht", "changeNote": "Demodaten Dichtemessung",
            "activate": True, "layout": layout(),
        })
    base.print_report(store, base.fetch_readiness(api, store))


if __name__ == "__main__":
    try:
        main()
    except base.SeedError as error:
        print(f"Fehler: {error}", file=sys.stderr)
        sys.exit(1)
