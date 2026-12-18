import assert from "node:assert/strict";
import { test } from "node:test";
import { candidateAccess, candidateNavigationPath, canImportCatalog, canManageStore, canViewAuditLog, canWrite, groupedRoutes, isStoreScoped, navGroups, staffRoutes, visibleRoutes } from "./routes.ts";

test("navigation follows current staff roles", () => {
  assert.equal(visibleRoutes("admin").length, 12);
  assert.deepEqual(visibleRoutes("region-manager").map((route) => route.label), ["Dashboard", "Regionen", "Stores", "Beacons", "Produkte", "Layout Editor", "Änderungsprotokoll"]);
  assert.deepEqual(visibleRoutes("store-manager").map((route) => route.label), ["Dashboard", "Stores", "Beacons", "Produkte", "Layout Editor", "Änderungsprotokoll"]);
  assert.deepEqual(visibleRoutes("unknown"), []);
});

test("every staff route sits in exactly one sidebar group", () => {
  const grouped = navGroups.flatMap((group) => group.paths);
  assert.deepEqual([...grouped].sort(), staffRoutes.map((route) => route.path).sort());
  assert.equal(new Set(grouped).size, grouped.length);
});

test("sidebar groups follow the role and drop empty groups", () => {
  const labels = (role: string) => groupedRoutes(role).map((group) => [group.label, group.routes.map((route) => route.label)]);
  assert.deepEqual(labels("admin"), [
    ["Betrieb", ["Dashboard", "Stores", "Beacons"]],
    ["Katalog", ["Produkte", "Kategorien", "Rezepte", "Layout Editor"]],
    ["Verwaltung", ["Regionen", "Zugänge", "Änderungsprotokoll", "Suchindex", "Diagnose"]]
  ]);
  assert.deepEqual(labels("region-manager"), [["Betrieb", ["Dashboard", "Stores", "Beacons"]], ["Katalog", ["Produkte", "Layout Editor"]], ["Verwaltung", ["Regionen", "Änderungsprotokoll"]]]);
  assert.deepEqual(labels("store-viewer"), [["Betrieb", ["Dashboard", "Stores", "Beacons"]], ["Katalog", ["Produkte", "Layout Editor"]]]);
  assert.deepEqual(groupedRoutes("unknown"), []);
  for (const role of ["admin", "region-manager", "store-manager", "store-editor", "store-viewer"]) {
    assert.deepEqual(groupedRoutes(role).flatMap((group) => group.routes).map((route) => route.path).sort(), visibleRoutes(role).map((route) => route.path).sort(), role);
  }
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
  assert.equal(candidateAccess("/admin/next/stores/offers/", "store-manager", "store-1", "store-1"), "allowed");
  assert.equal(candidateAccess("/admin/next/stores/offers/", "store-manager", "store-2", "store-1"), "forbidden");
  assert.equal(candidateAccess("/admin/next/stores/offers/", "store-manager"), "forbidden");
  assert.equal(candidateAccess("/admin/next/stores/offers", "region-manager", "store-2", null), "allowed");
  assert.equal(candidateAccess("/admin/next/stores/offers/", "admin", "store-1", null), "allowed");
  assert.equal(candidateAccess("/admin/next/stores/offers/", "viewer", "store-1", "store-1"), "forbidden");
  assert.equal(candidateAccess("/admin/next/stores/offers/", "store-editor", "store-1", "store-1"), "forbidden");
  assert.equal(candidateAccess("/admin/next/stores/offers/", "store-viewer", "store-1", "store-1"), "forbidden");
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

test("store staff roles see the routes of the store manager", () => {
  const labels = visibleRoutes("store-manager").map((route) => route.label).filter((label) => label !== "Änderungsprotokoll");
  assert.deepEqual(visibleRoutes("store-editor").map((route) => route.label), labels);
  assert.deepEqual(visibleRoutes("store-viewer").map((route) => route.label), labels);
});

test("store staff roles are scoped to their own store in direct links", () => {
  for (const role of ["store-editor", "store-viewer"]) {
    assert.equal(candidateAccess("/admin/next/stores/detail/", role, "store-1", "store-1"), "allowed");
    assert.equal(candidateAccess("/admin/next/stores/detail/", role, "store-2", "store-1"), "forbidden");
    assert.equal(candidateAccess("/admin/next/stores/detail/", role), "forbidden");
    assert.equal(candidateAccess("/admin/next/stores/readiness/", role, "store-1", "store-1"), "allowed");
    assert.equal(candidateAccess("/admin/next/stores/anchors/", role, "store-2", "store-1"), "forbidden");
    assert.equal(candidateAccess("/admin/next/editor/", role, "store-1", "store-1"), "allowed");
    assert.equal(candidateAccess("/admin/next/editor/", role, "store-2", "store-1"), "forbidden");
    assert.equal(candidateAccess("/admin/next/editor/", role), "forbidden");
    assert.equal(candidateAccess("/admin/next/stores/", role), "allowed");
    assert.equal(candidateAccess("/admin/next/beacons/", role), "allowed");
    assert.equal(candidateAccess("/admin/next/products/", role), "allowed");
    assert.equal(candidateAccess("/admin/next/stores/new/", role), "forbidden");
    assert.equal(candidateAccess("/admin/next/regions/", role), "forbidden");
    assert.equal(candidateAccess("/admin/next/access/", role), "forbidden");
    assert.equal(candidateAccess("/admin/next/categories/", role), "forbidden");
  }
});

test("editor link of store staff roles carries the store id", () => {
  for (const role of ["store-editor", "store-viewer"]) {
    const editor = visibleRoutes(role).find((route) => route.label === "Layout Editor")!;
    assert.equal(candidateNavigationPath(editor, { subject: "s", username: "u", email: null, role, scope: { regionId: null, regionName: null, storeId: "store-1", storeName: "Linz" } }), "/admin/next/editor/?storeId=store-1");
  }
});

test("capability helpers mirror the backend role matrix", () => {
  const table: Array<[string, boolean, boolean, boolean]> = [
    ["admin", false, true, true],
    ["region-manager", false, true, true],
    ["store-manager", true, true, true],
    ["store-editor", true, true, false],
    ["store-viewer", true, false, false],
    ["unknown", false, false, false]
  ];
  for (const [role, scoped, write, manage] of table) {
    assert.equal(isStoreScoped(role), scoped, `${role} isStoreScoped`);
    assert.equal(canWrite(role), write, `${role} canWrite`);
    assert.equal(canManageStore(role), manage, `${role} canManageStore`);
  }
  assert.equal(canWrite(null), false);
  assert.equal(isStoreScoped(undefined), false);
});

test("canImportCatalog is true for the manager roles and denies by default", () => {
  for (const role of ["admin", "region-manager", "store-manager"]) assert.equal(canImportCatalog(role), true, role);
  for (const role of ["store-editor", "store-viewer", "store-owner", null, undefined]) assert.equal(canImportCatalog(role), false, String(role));
});

test("only the three manager roles may open the audit log, editor and viewer must not get a link to it", () => {
  for (const role of ["admin", "region-manager", "store-manager"]) assert.equal(canViewAuditLog(role), true, role);
  for (const role of ["store-editor", "store-viewer", "viewer", "unknown", null, undefined]) assert.equal(canViewAuditLog(role), false, String(role));
  assert.equal(candidateAccess("/admin/next/audit/", "store-viewer"), "forbidden");
  assert.equal(candidateAccess("/admin/next/audit/", "store-editor"), "forbidden");
});
