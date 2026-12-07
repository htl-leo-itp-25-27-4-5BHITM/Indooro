import assert from "node:assert/strict";
import { test } from "node:test";
import { pageTitle, type ShellState } from "./pageTitle.ts";
import { candidateNavigationPath, staffRoutes } from "./routes.ts";

const user = { subject: "s", username: "u", email: null, role: "admin", scope: null };
const SUFFIX = " – Indooro Admin";
const subPages = ["/admin/next/stores/new/", "/admin/next/stores/detail/", "/admin/next/stores/readiness/", "/admin/next/stores/anchors/", "/admin/next/stores/offers/"];
const states: ShellState[] = ["loading", "forbidden", "missing", "unauthorized", "profile-error"];

test("every staff route has its own title", () => {
  const titles = new Map<string, string>();
  for (const route of staffRoutes) {
    const path = candidateNavigationPath(route, user);
    const title = pageTitle(path, "ready");
    assert.ok(title.endsWith(SUFFIX), route.path);
    assert.notEqual(title, pageTitle("/admin/next/nope/", "ready"), `${route.path} has no title entry`);
    assert.ok(!titles.has(title), `${route.path} repeats the title of ${titles.get(title)}`);
    titles.set(title, route.path);
  }
});

test("titles name the page", () => {
  assert.equal(pageTitle("/admin/next/stores/"), "Stores – Indooro Admin");
  assert.equal(pageTitle("/admin/next/regions/"), "Regionen – Indooro Admin");
  assert.equal(pageTitle("/admin/next/"), "Dashboard – Indooro Admin");
  assert.equal(pageTitle("/admin/next/stores/", "forbidden"), "Zugriff verweigert – Indooro Admin");
});

test("store sub-pages, shell states and unknown paths are distinct", () => {
  const all = [...staffRoutes.map((route) => pageTitle(candidateNavigationPath(route, user))), ...subPages.map((path) => pageTitle(path)), ...states.map((state) => pageTitle("/admin/next/stores/", state))];
  assert.equal(new Set(all).size, all.length);
  assert.ok(all.every((title) => title.endsWith(SUFFIX)));
  assert.equal(pageTitle("/admin/next/nope/"), "Seite nicht gefunden – Indooro Admin");
});
