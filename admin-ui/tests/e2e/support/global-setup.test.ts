import assert from "node:assert/strict";
import { afterEach, test } from "node:test";
import globalSetup from "./global-setup";

const realFetch = globalThis.fetch;
afterEach(() => { globalThis.fetch = realFetch; });

/** Answers the mock identity provider with a token and the backend with the given status for /api/admin/me. */
function stubFetch(meStatus: number, meBody: unknown = {}) {
  const calls: string[] = [];
  globalThis.fetch = (async (input: string | URL | Request) => {
    const url = String(input instanceof Request ? input.url : input);
    calls.push(url);
    if (url.includes("/e2e/token")) return new Response(JSON.stringify({ accessToken: "t" }), { status: 200 });
    return new Response(JSON.stringify(meBody), { status: meStatus, headers: { "content-type": "application/json" } });
  }) as typeof fetch;
  return calls;
}

test("missing demo access stops the run before any spec with the demoAccess message", async () => {
  const calls = stubFetch(403);
  await assert.rejects(globalSetup(), /demoAccess placeholder not active/);
  assert.ok(calls.some((u) => u.endsWith("/api/admin/me")), "the check calls GET /api/admin/me");
  assert.equal(calls.filter((u) => !u.includes("/e2e/token") && !u.endsWith("/api/admin/me")).length, 0, "nothing else was called");
});

test("another failure status of /api/admin/me is reported with its status", async () => {
  stubFetch(500);
  await assert.rejects(globalSetup(), /GET \/api\/admin\/me answered 500/);
});

test("a demo identity that is not admin is reported", async () => {
  stubFetch(200, { role: "store-manager" });
  await assert.rejects(globalSetup(), /expected role admin for the demo admin, got store-manager/);
});
