#!/usr/bin/env python3
"""Smoke check of the packaged adapter against the running LOCAL stack (MCP over stdio).

Needs KC_ADMIN_WEB_CLIENT_SECRET, KC_DEMO_ADMIN_PASSWORD and KC_DEMO_STORE_PASSWORD (see .env.example).
Setup step, idempotent: gives `indooro-store` a store-manager assignment on DEMO-MITTE if none is active.
Prints no secrets and no tokens.
"""
import json
import os
import pathlib
import subprocess
import sys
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
    def __init__(self, username, password, allow_prepare=False):
        env = dict(os.environ, INDOORO_MCP_USERNAME=username, INDOORO_MCP_PASSWORD=password,
                   INDOORO_MCP_CLIENT_SECRET=os.environ["KC_ADMIN_WEB_CLIENT_SECRET"])
        env.pop("INDOORO_MCP_ALLOW_PREPARE", None)
        if allow_prepare:
            env["INDOORO_MCP_ALLOW_PREPARE"] = "true"
        self.process = subprocess.Popen(["java", "-jar", str(JAR)], env=env, text=True,
                                        stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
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

    def tool(self, name, **arguments):
        result = self.request("tools/call", {"name": name, "arguments": arguments})["result"]
        return result.get("isError", False), " ".join(c["text"] for c in result["content"])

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


def main():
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
