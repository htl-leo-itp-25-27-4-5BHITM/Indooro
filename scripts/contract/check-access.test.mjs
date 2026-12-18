import assert from "node:assert/strict";
import test from "node:test";
import { diffAccessClasses } from "./check-access.mjs";

const route = "GET /api/admin/products";
const reviewed = access => ({
  paths: {
    "/api/admin/products": {
      get: { operationId: "listAdminProducts", "x-indooro-access": access },
    },
  },
});

test("role order does not cause access drift", () => {
  const annotations = { [route]: "role:store-editor|admin" };
  assert.deepEqual(diffAccessClasses(reviewed("role:admin|store-editor"), annotations), []);
});

test("missing and different access classes report the route and backend access", () => {
  const annotations = { [route]: "role:admin|store-editor" };
  for (const [access, display] of [[undefined, "<missing>"], ["role:admin", "role:admin"]]) {
    assert.deepEqual(diffAccessClasses(reviewed(access), annotations), [
      `${route} (listAdminProducts): x-indooro-access=${display}, backend=role:admin|store-editor`,
    ]);
  }
});

test("every operation needs a backend match in both directions", () => {
  const extraRoute = "POST /api/admin/products";
  assert.deepEqual(diffAccessClasses(reviewed("role:admin"), { [extraRoute]: "role:admin" }), [
    `${route} (listAdminProducts): no resource method in annotation export`,
    `${extraRoute}: resource method missing from reviewed contract`,
  ]);
});
