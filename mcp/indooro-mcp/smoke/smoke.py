#!/usr/bin/env python3
"""Smoke check of the packaged adapter against the running LOCAL stack (MCP over stdio).

Needs KC_ADMIN_WEB_CLIENT_SECRET, KC_DEMO_ADMIN_PASSWORD and KC_DEMO_STORE_PASSWORD (see .env.example).
Setup step, idempotent: gives `indooro-store` a store-manager assignment on DEMO-MITTE if none is active.
Prints no secrets and no tokens.

    python3 -I smoke/smoke.py          read tools, gated preparation, store-manager scope
    python3 -I smoke/smoke.py write    write tools at level full on a TEST- store of its own (cleans up by archiving)
"""
import json
import os
import pathlib
import subprocess
import sys
import urllib.error
import urllib.parse
import urllib.request

BACKEND = "http://127.0.0.1:8080"
KEYCLOAK = "http://127.0.0.1:8180"
CLIENT = "indooro-admin-web"
STORE_USER = "indooro-store"
STORE_SUBJECT = "33333333-3333-3333-3333-333333333333"
OWN, FOREIGN = "DEMO-MITTE", "DEMO-LEER"
ROOT = pathlib.Path(__file__).resolve().parent.parent
JAR = ROOT / "target" / "indooro-mcp-0.1.0-SNAPSHOT-runner.jar"


def http(url, data=None, headers=None):
    opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
    with opener.open(urllib.request.Request(url, data=data, headers=headers or {}), timeout=60) as response:
        body = response.read()
        return json.loads(body) if body else None


def admin_token():
    form = {"grant_type": "password", "client_id": CLIENT, "username": "indooro-admin",
            "client_secret": os.environ["KC_ADMIN_WEB_CLIENT_SECRET"],
            "password": os.environ["KC_DEMO_ADMIN_PASSWORD"]}
    url = KEYCLOAK + "/realms/indooro/protocol/openid-connect/token"
    return http(url, urllib.parse.urlencode(form).encode())["access_token"]


def ensure_store_assignment():
    """Returns the store ids by code, as the admin sees them."""
    auth = {"Authorization": "Bearer " + admin_token()}
    stores = {s["storeCode"]: s["id"] for s in http(BACKEND + "/api/stores?size=100", headers=auth)["content"]}
    assignments = http(BACKEND + "/api/admin/access-assignments", headers=auth)
    if not any(a["keycloakSubject"] == STORE_SUBJECT and a["status"] == "ACTIVE" for a in assignments):
        body = {"keycloakSubject": STORE_SUBJECT, "username": STORE_USER, "role": "store-manager",
                "storeId": stores[OWN]}
        http(BACKEND + "/api/admin/access-assignments", json.dumps(body).encode(),
             dict(auth, **{"Content-Type": "application/json"}))
        print("setup: created store-manager assignment for indooro-store on " + OWN)
    return stores


class Adapter:
    def __init__(self, username, password, allow_prepare=False, level=None, stderr=None):
        env = dict(os.environ, INDOORO_MCP_USERNAME=username, INDOORO_MCP_PASSWORD=password,
                   INDOORO_MCP_CLIENT_SECRET=os.environ["KC_ADMIN_WEB_CLIENT_SECRET"])
        env.pop("INDOORO_MCP_ALLOW_PREPARE", None)
        env.pop("INDOORO_MCP_WRITE_LEVEL", None)
        if allow_prepare:
            env["INDOORO_MCP_ALLOW_PREPARE"] = "true"
        if level:
            env["INDOORO_MCP_WRITE_LEVEL"] = level
        self.process = subprocess.Popen(["java", "-jar", str(JAR)], env=env, text=True,
                                        stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                        stderr=stderr or subprocess.DEVNULL)
        self.next_id = 0
        self.request("initialize", {"protocolVersion": "2025-03-26", "capabilities": {},
                                    "clientInfo": {"name": "smoke", "version": "1"}})
        self.send({"jsonrpc": "2.0", "method": "notifications/initialized"})

    def send(self, message):
        self.process.stdin.write(json.dumps(message) + "\n")
        self.process.stdin.flush()

    def request(self, method, params):
        self.next_id += 1
        self.send({"jsonrpc": "2.0", "id": self.next_id, "method": method, "params": params})
        while True:
            message = json.loads(self.process.stdout.readline())  # any non-JSON stdout line fails here
            if message.get("id") == self.next_id:
                return message

    def tool(self, name, /, **arguments):
        response = self.request("tools/call", {"name": name, "arguments": arguments})
        if "error" in response:  # an unlisted tool is a protocol error, not a tool result
            return True, "protocol error: " + response["error"].get("message", "")
        result = response["result"]
        return result.get("isError", False), " ".join(c["text"] for c in result["content"])

    def data(self, name, /, **arguments):
        """(is_error, summary, data) of a tool call; data is the parsed JSON of the second content block."""
        response = self.request("tools/call", {"name": name, "arguments": arguments})
        if "error" in response:
            return True, "protocol error: " + response["error"].get("message", ""), {}
        result = response["result"]
        texts = [c["text"] for c in result["content"]]
        if result.get("isError", False):
            return True, " ".join(texts), {}
        return False, texts[0], json.loads(texts[1])

    def two_step(self, name, /, **arguments):
        """Preview without token, then execute with the token. Returns (preview, error, summary, data)."""
        error, summary, preview = self.data(name, **arguments)
        if error or not preview.get("preview"):
            return preview, True, summary, preview
        error, summary, data = self.data(name, confirm_token=preview["confirm_token"], **arguments)
        return preview, error, summary, data

    def tool_names(self):
        return [t["name"] for t in self.request("tools/list", {})["result"]["tools"]]

    def close(self):
        self.process.terminate()


def prepare_roundtrip(adapter):
    """Prepares a correction for one unroutable product and returns the product list before and after."""
    before = adapter.tool("search_store_products", store=OWN, limit=50)[1]
    _, text = adapter.tool("find_unroutable_products", store=OWN)
    products = json.loads(text[text.index("{"):]).get("products", [])
    if not products:
        return None, before, before
    first = products[0]
    target = (first.get("candidateShelfCodes") or [first["layoutCode"]])[0]
    error, answer = adapter.tool("prepare_product_import", store=OWN,
                                 corrections=[{"productId": first["productId"], "layoutCode": target}])
    after = adapter.tool("search_store_products", store=OWN, limit=50)[1]
    return (error, answer), before, after


def check_prepare_with(check):
    adapter = Adapter("indooro-admin", os.environ["KC_DEMO_ADMIN_PASSWORD"], allow_prepare=True)
    check("gate on: prepare tool listed", "prepare_product_import" in adapter.tool_names(), "ALLOW_PREPARE=true")
    result, before, after = prepare_roundtrip(adapter)
    adapter.close()
    if result is None:
        check("prepare skipped (no unroutable product)", True, "nothing to prepare")
        return
    error, answer = result
    check("prepare creates a session", not error and '"applied":false' in answer, answer)
    check("products unchanged after preparation", before == after, "search_store_products identical")


def rest(path, token):
    return http(BACKEND + path, headers={"Authorization": "Bearer " + token})


def rest_status(path, token):
    try:
        http(BACKEND + path, headers={"Authorization": "Bearer " + token})
        return 200
    except urllib.error.HTTPError as error:
        return error.code


SMOKE_LAYOUT = {
    "gridSize": {"width": 20, "height": 10},
    "shopName": "TEST Smoke",
    "elements": [
        {"id": 1, "type": "entrance", "x": 0, "y": 4, "width": 1, "height": 3, "color": "#E5E7EB", "label": "Eingang"},
        {"id": 2, "type": "shelf", "x": 6, "y": 2, "width": 6, "height": 1, "color": "#2196F3", "label": "Getraenke",
         "meter": 1, "category": "100/1"},
        {"id": 3, "type": "shelf", "x": 6, "y": 5, "width": 6, "height": 1, "color": "#2196F3", "label": "Saefte",
         "meter": 2, "category": "100/2"},
        {"id": 4, "type": "beacon", "x": 3, "y": 1, "beaconId": "TEST-SMOKE-B1", "beaconUUID": None,
         "beaconMajor": 900, "beaconMinor": None, "identityKey": None},
    ],
}


def _write_smoke(state):
    """Every write tool of level full against the local stack, on a TEST- store of its own."""
    import time
    suffix = str(int(time.time()))[-7:]
    code, minor = "TEST-SMOKE-" + suffix, int(suffix) % 60000
    beacon_uuid = "7d3c1f2a-5b8e-4c9d-a1f0-2e6b9d4c8a13"
    token = admin_token()
    failed, steps = [], []

    def check(label, ok, text=""):
        steps.append(label)
        print(("ok   " if ok else "FAIL ") + label + (": " + text[:140] if text else ""))
        if not ok:
            failed.append(label)

    stderr = open("/private/tmp/indooro-mcp-write-smoke.stderr.log", "w")
    edit = Adapter("indooro-admin", os.environ["KC_DEMO_ADMIN_PASSWORD"], level="edit")
    names = edit.tool_names()
    check("level edit lists create_store, not release_store/delete_product/archive_store",
          "create_store" in names and not {"release_store", "delete_product", "archive_store"} & set(names),
          str(len(names)) + " tools")
    error, text = edit.tool("archive_store", store="DEMO-MITTE")
    check("level edit refuses archive_store on a direct call", error, text)
    edit.close()

    a = Adapter("indooro-admin", os.environ["KC_DEMO_ADMIN_PASSWORD"], level="full", stderr=stderr)
    names = a.tool_names()
    check("level full lists release_store, delete_product, archive_store, get_layout",
          {"release_store", "delete_product", "archive_store", "get_layout"} <= set(names), str(len(names)) + " tools")
    forbidden = [n for n in names if any(w in n for w in ("sql", "shell", "assignment", "role", "region", "retention"))]
    check("no tool for sql, shell, assignments, roles, regions, retention", not forbidden, str(forbidden))

    error, summary, store = a.data("create_store", region="DEMO-REGION", storeCode=code, name="TEST Smoke Markt",
                                   street="Teststrasse 1", zipCode="4060", city="Leonding", country="AT",
                                   latitude=48.28, longitude=14.25)
    check("create_store", not error and store.get("status") == "ACTIVE" and store.get("released") is False, summary)
    sid = store.get("id", "")
    state["sid"] = sid
    if error:
        return 1

    error, summary, data = a.data("update_store", store=code, notes="TEST Notiz")
    check("update_store", not error and "notes" in data.get("changedFields", []), summary)

    cat = 999
    error, summary, data = a.data("create_category", categoryCode=cat, categoryName="TEST Getraenke")
    if error and "409" in summary:
        error, summary, data = a.data("update_category", categoryCode=cat, categoryName="TEST Getraenke")
    check("create_category (or update when it exists)", not error, summary)

    ids = (9900000 + int(suffix) % 90000 * 2 + 1, 9900000 + int(suffix) % 90000 * 2 + 2)
    for index, product in enumerate(ids):
        error, summary, data = a.data("upsert_product", store=code, id=product, name="TEST Wasser %d" % (index + 1),
                                      price=0.99 + index, layoutCode="100/1/1/1")
        check("upsert_product %d" % product, not error and data.get("created") is True, summary)

    error, summary, beacon = a.data("create_beacon", beaconCode="TEST-SMOKE-B" + suffix, uuid=beacon_uuid,
                                    major=900, minor=minor, notes="TEST")
    check("create_beacon", not error, summary)
    bid = beacon.get("id", "")
    error, summary, data = a.data("update_beacon", beacon="TEST-SMOKE-B" + suffix, notes="TEST 2")
    check("update_beacon (found by code)", not error, summary)
    error, summary, data = a.data("assign_beacon", beacon=bid, store=code)
    check("assign_beacon", not error and data.get("currentStoreCode") == code, summary)

    error, summary, current = a.data("get_layout", store=code)
    check("get_layout of a store without layout returns an editable object",
          not error and isinstance(current.get("layout"), dict), summary)
    layout = json.loads(json.dumps(SMOKE_LAYOUT))
    layout["elements"][3].update(beaconId="TEST-SMOKE-B" + suffix, beaconUUID=beacon_uuid, beaconMinor=minor,
                                 identityKey="%s:900:%d" % (beacon_uuid.replace("-", ""), minor))
    error, summary, saved = a.data("save_layout_version", store=code, layout=layout, layoutName="TEST v1",
                                   changeNote="write smoke")
    check("save_layout_version saves a DRAFT and does not activate",
          not error and saved.get("status") == "DRAFT" and saved.get("active") is False, summary)
    check("store has no active layout after save (REST)", rest("/api/stores/" + sid, token)["activeLayout"] is None)
    version = saved.get("versionNo")

    preview, error, summary, data = a.two_step("activate_layout_version", store=code, version=str(version))
    check("activate_layout_version: preview, then token executes",
          not error and preview.get("preview") and data.get("status") == "ACTIVE", summary)
    check("active layout is version %s (REST)" % version,
          rest("/api/stores/" + sid, token)["activeLayout"]["versionNo"] == version)
    error, summary, data = a.data("get_layout", store=code, version=str(version))
    check("get_layout of a version", not error and data["layout"]["elements"], summary)
    preview, error, summary, data = a.two_step("restore_layout_version", store=code, version=str(version))
    check("restore_layout_version creates a new version", not error and data.get("versionNo") == version + 1, summary)

    error, summary, report = a.data("check_store_readiness", store=code)
    check("check_store_readiness answers", not error, summary)
    print("     readiness: " + summary)

    # Two-step safety: the preview changes nothing, a wrong token and a reused token execute nothing.
    error, summary, preview = a.data("release_store", store=code)
    check("release_store preview with readiness and token", not error and preview.get("preview")
          and "readiness" in preview, summary)
    check("preview changed nothing (REST: released is false)", rest("/api/stores/" + sid, token)["released"] is False)
    error, text = a.tool("release_store", store=code, confirm_token="not-a-token")
    check("wrong token refused with a plain code", error and "CONFIRM_TOKEN_UNKNOWN" in text, text)
    error, text = a.tool("release_store", store="DEMO-LEER", confirm_token=preview["confirm_token"])
    check("token for another store refused (MISMATCH)", error and "CONFIRM_TOKEN_MISMATCH" in text, text)
    error, text = a.tool("release_store", store=code, confirm_token=preview["confirm_token"])
    check("burned token cannot be used again", error and "CONFIRM_TOKEN_USED" in text, text)
    check("still not released (REST)", rest("/api/stores/" + sid, token)["released"] is False)

    preview, error, summary, data = a.two_step("release_store", store=code)
    check("release_store executes with a fresh token", not error and data.get("released") is True, summary)
    check("released (REST)", rest("/api/stores/" + sid, token)["released"] is True)
    preview, error, summary, data = a.two_step("withdraw_store", store=code)
    check("withdraw_store", not error and data.get("released") is False, summary)

    # Offers.
    error, summary, offer = a.data("create_offer", store=code, productId=ids[0], label="TEST Aktion",
                                   offerPrice="0.79", validFrom="2026-12-01", validTo="2026-12-31")
    check("create_offer", not error, summary)
    if not error:
        error, summary, data = a.data("update_offer", store=code, offerId=offer["id"], label="TEST Aktion 2")
        check("update_offer", not error and data.get("label") == "TEST Aktion 2", summary)
        preview, error, summary, data = a.two_step("withdraw_offer", store=code, offerId=offer["id"])
        check("withdraw_offer", not error and data.get("status") == "WITHDRAWN", summary)

    # Import: prepare, discard, prepare again, apply (two-step), roll back.
    a.close()
    prep = Adapter("indooro-admin", os.environ["KC_DEMO_ADMIN_PASSWORD"], level="full", stderr=stderr)
    error, summary, session = prep.data("prepare_product_import", store=code,
                                        corrections=[{"productId": ids[0], "layoutCode": "100/9/1/1"}])
    check("prepare_product_import", not error and session.get("applied") is False, summary)
    if not error:
        error, summary, data = prep.data("discard_product_import", store=code, sessionId=session["sessionId"])
        check("discard_product_import", not error, summary)
    prep.close()
    a = Adapter("indooro-admin", os.environ["KC_DEMO_ADMIN_PASSWORD"], level="full", stderr=stderr)
    error, summary, session = a.data("prepare_product_import", store=code,
                                     corrections=[{"productId": ids[0], "layoutCode": "100/2/1/1"}])
    check("prepare_product_import (second, one changed row)", not error and session.get("rows")
          and session["rows"][0].get("action") == "CHANGED", summary)
    print("     rows: " + json.dumps(session.get("rows")))
    if not error:
        sess = session["sessionId"]
        error, summary, data = a.data("apply_product_import", store=code, sessionId=sess)
        check("apply_product_import preview only without token", not error and data.get("preview") is True, summary)
        preview, error, summary, data = a.two_step("apply_product_import", store=code, sessionId=sess)
        check("apply_product_import executes with a token", not error and data.get("executed") is True, summary)
        preview, error, summary, data = a.two_step("rollback_product_import", store=code, sessionId=sess)
        check("rollback_product_import", not error, summary)
        error, summary, data = a.data("search_store_products", store=code, query="TEST")
        check("rollback restored the layout code (REST via read tool)", "100/1/1/1" in str(data) and "100/2/1/1" not in str(data), summary)

    # Cleanup: delete products, archive beacon and store.
    for product in ids:
        preview, error, summary, data = a.two_step("delete_product", store=code, id=product)
        check("delete_product %d" % product, not error and data.get("executed") is True, summary)
    check("product gone (REST)", rest_status("/api/admin/products/%d?storeId=%s" % (ids[0], sid), token) == 404)
    preview, error, summary, data = a.two_step("archive_beacon", beacon=bid)
    check("archive_beacon", not error, summary)
    preview, error, summary, data = a.two_step("archive_store", store=code)
    check("archive_store", not error and data.get("status") == "ARCHIVED", summary)
    check("store archived (REST)", rest("/api/stores/" + sid, token)["status"] == "ARCHIVED")
    a.close()
    stderr.close()

    log = open("/private/tmp/indooro-mcp-write-smoke.stderr.log").read()
    lines = [l for l in log.splitlines() if l.startswith("indooro-mcp write ")]
    check("write log: one line per write, no token", len(lines) >= 30 and "confirm_token" not in log
          and "token=" not in log, "%d lines" % len(lines))
    print("\n%d checks, %d failed. Test store: %s (archived), id %s" % (len(steps), len(failed), code, sid))
    return 1 if failed else 0


def write_smoke():
    """Runs the write smoke; whatever happens, the TEST- store it created ends up archived."""
    state = {}
    try:
        return _write_smoke(state)
    finally:
        sid = state.get("sid")
        if sid:
            token = admin_token()
            if rest("/api/stores/" + sid, token)["status"] != "ARCHIVED":
                request = urllib.request.Request(BACKEND + "/api/stores/%s/archive" % sid, method="PATCH",
                                                 headers={"Authorization": "Bearer " + token})
                urllib.request.build_opener(urllib.request.ProxyHandler({})).open(request, timeout=60)
                print("cleanup: archived the leftover test store " + sid)


def main():
    if len(sys.argv) > 1 and sys.argv[1] == "write":
        return write_smoke()
    stores = ensure_store_assignment()
    failed = []

    def check(label, ok, text):
        print(("ok   " if ok else "FAIL ") + label + ": " + text[:110])
        if not ok:
            failed.append(label)

    admin = Adapter("indooro-admin", os.environ["KC_DEMO_ADMIN_PASSWORD"])
    for name in ("check_store_readiness", "search_store_products", "analyze_store_layout",
                 "check_beacon_configuration", "find_unroutable_products"):
        for code in (OWN, FOREIGN):
            error, text = admin.tool(name, store=code)
            check("admin " + name + " " + code, not error, text)
    error, text = admin.tool("list_stores")
    check("admin list_stores", not error and OWN in text, text)

    check("gate off: prepare tool hidden", "prepare_product_import" not in admin.tool_names(), "default start")
    admin.close()
    check_prepare_with(check)

    manager = Adapter(STORE_USER, os.environ["KC_DEMO_STORE_PASSWORD"])
    error, text = manager.tool("check_store_readiness", store=OWN)
    check("store-manager own store", not error, text)
    for name in ("check_store_readiness", "search_store_products", "analyze_store_layout",
                 "check_beacon_configuration", "find_unroutable_products"):
        error, text = manager.tool(name, store=stores[FOREIGN])  # by id: the backend decides
        check("store-manager foreign " + name, error and "403" in text and FOREIGN not in text, text)
    manager.close()
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
