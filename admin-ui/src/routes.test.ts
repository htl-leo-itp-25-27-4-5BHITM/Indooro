import assert from "node:assert/strict";
import { test } from "node:test";
import { candidateAccess, candidateNavigationPath, visibleRoutes } from "./routes.ts";

test("navigation follows current staff roles", () => {
  assert.equal(visibleRoutes("admin").length, 12);
  assert.deepEqual(visibleRoutes("region-manager").map((route) => route.label), ["Dashboard", "Regionen", "Stores", "Beacons", "Produkte", "Layout Editor", "Änderungsprotokoll"]);
  assert.deepEqual(visibleRoutes("store-manager").map((route) => route.label), ["Dashboard", "Stores", "Beacons", "Produkte", "Layout Editor", "Änderungsprotokoll"]);
  assert.deepEqual(visibleRoutes("unknown"), []);
});

test("candidate direct links deny unknown roles and unknown paths", () => {
  assert.equal(candidateAccess("/admin/next/stores/detail/", "store-manager", "store-1", "store-1"), "allowed");
  assert.equal(candidateAccess("/admin/next/stores/detail/", "store-manager", "store-2", "store-1"), "forbidden");
  assert.equal(candidateAccess("/admin/next/stores/detail/", "viewer"), "forbidden");
  assert.equal(candidateAccess("/admin/next/stores/readiness/", "store-manager", "store-1", "store-1"), "allowed");
  assert.equal(candidateAccess("/admin/next/stores/readiness/", "store-manager", "store-2", "store-1"), "forbidden");
  assert.equal(candidateAccess("/admin/next/stores/readiness/", "store-manager"), "forbidden");
  assert.equal(candidateAccess("/admin/next/stores/readiness/", "region-manager", "store-2", null), "allowed");
  assert.equal(candidateAccess("/admin/next/stores/readiness/", "viewer", "store-1", "store-1"), "forbidden");
  assert.equal(candidateAccess("/admin/next/stores/", "region-manager"), "allowed");
  assert.equal(candidateAccess("/admin/next/regions/", "region-manager"), "allowed");
  assert.equal(candidateAccess("/admin/next/regions/", "store-manager"), "forbidden");
  assert.equal(candidateAccess("/admin/next/beacons/", "store-manager"), "allowed");
  assert.equal(candidateAccess("/admin/next/recipes/", "region-manager"), "forbidden");
  assert.equal(candidateAccess("/admin/next/server-logs/", "store-manager"), "forbidden");
  assert.equal(candidateAccess("/admin/next/search-index/", "admin"), "allowed");
  assert.equal(candidateAccess("/admin/next/search-index", "admin"), "allowed");
  assert.equal(candidateAccess("/admin/next/search-index/", "region-manager"), "forbidden");
  assert.equal(candidateAccess("/admin/next/search-index/", "store-manager"), "forbidden");
  assert.equal(candidateAccess("/admin/next/search-index/", "viewer"), "forbidden");
  assert.equal(candidateAccess("/admin/next/products/", "admin"), "allowed");
  assert.equal(candidateAccess("/admin/next/products/", "region-manager"), "allowed");
  assert.equal(candidateAccess("/admin/next/products/", "store-manager"), "allowed");
  assert.equal(candidateAccess("/admin/next/products/", "viewer"), "forbidden");
  assert.equal(candidateAccess("/admin/next/categories/", "admin"), "allowed");
  assert.equal(candidateAccess("/admin/next/editor/", "store-manager", "store-2", "store-1"), "forbidden");
  assert.equal(candidateAccess("/admin/next/editor/", "admin"), "allowed");
  assert.equal(candidateAccess("/admin/next/editor/", "region-manager"), "forbidden");
  assert.equal(candidateAccess("/admin/next/other/", "admin"), "missing");
});

test("candidate navigation keeps staff inside the new shell and scopes editor links", () => {
  const editor = visibleRoutes("store-manager").find((route) => route.label === "Layout Editor")!;
  assert.equal(candidateNavigationPath(editor, { subject: "store-1", username: "manager", email: null, role: "store-manager", scope: { regionId: null, regionName: null, storeId: "store-1", storeName: "Linz" } }), "/admin/next/editor/?storeId=store-1");
  const products = visibleRoutes("admin").find((route) => route.label === "Produkte")!;
  assert.equal(candidateNavigationPath(products, { subject: "admin-1", username: "admin", email: null, role: "admin", scope: null }), "/admin/next/products/");
});

test("search index is an admin-only entry inside the new shell", () => {
  assert.ok(visibleRoutes("admin").some((route) => route.label === "Suchindex"));
  assert.ok(!visibleRoutes("region-manager").some((route) => route.label === "Suchindex"));
  assert.ok(!visibleRoutes("store-manager").some((route) => route.label === "Suchindex"));
  const route = visibleRoutes("admin").find((entry) => entry.label === "Suchindex")!;
  assert.equal(candidateNavigationPath(route, { subject: "a", username: "admin", email: null, role: "admin", scope: null }), "/admin/next/search-index/");
});

test("QR anchor print page follows the store detail access rules", () => {
  assert.equal(candidateAccess("/admin/next/stores/anchors/", "store-manager", "store-1", "store-1"), "allowed");
  assert.equal(candidateAccess("/admin/next/stores/anchors/", "store-manager", "store-2", "store-1"), "forbidden");
  assert.equal(candidateAccess("/admin/next/stores/anchors/", "store-manager"), "forbidden");
  assert.equal(candidateAccess("/admin/next/stores/anchors/", "region-manager", "store-2"), "allowed");
  assert.equal(candidateAccess("/admin/next/stores/anchors", "admin"), "allowed");
  assert.equal(candidateAccess("/admin/next/stores/anchors/", "viewer"), "forbidden");
});

test("access assignments are an admin-only entry inside the new shell", () => {
  const route = visibleRoutes("admin").find((entry) => entry.label === "Zugänge")!;
  assert.equal(candidateNavigationPath(route, { subject: "a", username: "admin", email: null, role: "admin", scope: null }), "/admin/next/access/");
  assert.ok(!visibleRoutes("region-manager").some((entry) => entry.label === "Zugänge"));
  assert.ok(!visibleRoutes("store-manager").some((entry) => entry.label === "Zugänge"));
  assert.equal(candidateAccess("/admin/next/access/", "admin"), "allowed");
  assert.equal(candidateAccess("/admin/next/access", "admin"), "allowed");
  assert.equal(candidateAccess("/admin/next/access/", "region-manager"), "forbidden");
  assert.equal(candidateAccess("/admin/next/access/", "store-manager"), "forbidden");
  assert.equal(candidateAccess("/admin/next/access/", "viewer"), "forbidden");
});

test("the audit page is open to all three staff roles inside the new shell", () => {
  for (const role of ["admin", "region-manager", "store-manager"]) {
    assert.ok(visibleRoutes(role).some((route) => route.label === "Änderungsprotokoll"), role);
    assert.equal(candidateAccess("/admin/next/audit/", role), "allowed", role);
    assert.equal(candidateAccess("/admin/next/audit", role), "allowed", role);
  }
  assert.equal(candidateAccess("/admin/next/audit/", "viewer"), "forbidden");
  assert.equal(candidateAccess("/admin/next/audit/", "unknown"), "forbidden");
  const route = visibleRoutes("store-manager").find((entry) => entry.label === "Änderungsprotokoll")!;
  assert.equal(route.path, "/admin/audit/");
  assert.equal(candidateNavigationPath(route, { subject: "s", username: "m", email: null, role: "store-manager", scope: null }), "/admin/next/audit/");
});
