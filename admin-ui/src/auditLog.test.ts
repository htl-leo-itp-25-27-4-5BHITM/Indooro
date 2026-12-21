import assert from "node:assert/strict";
import { test } from "node:test";
import {
  actionLabel, buildListPath, detailPath, emptyFilters, entityTypeLabel, filtersFromSearch, snapshotText, toInstant,
  truncationNotice, validateRange
} from "./auditLog.ts";

test("empty filters are omitted and the limit is always sent", () => {
  assert.equal(buildListPath(emptyFilters), "/api/admin/audit-events?limit=25");
  assert.equal(buildListPath({ ...emptyFilters, actor: "   " }), "/api/admin/audit-events?limit=25");
});

test("filters become query parameters with ISO instants", () => {
  const path = buildListPath({
    storeId: "11111111-1111-1111-1111-111111111111", entityType: "BEACON", action: "ASSIGN", actor: " erik ",
    from: "2026-12-01T00:00:00.000Z", to: "2026-12-07T00:00:00.000Z"
  }, null, 10);
  const url = new URL(path, "https://x.test");
  assert.equal(url.pathname, "/api/admin/audit-events");
  assert.equal(url.searchParams.get("storeId"), "11111111-1111-1111-1111-111111111111");
  assert.equal(url.searchParams.get("entityType"), "BEACON");
  assert.equal(url.searchParams.get("action"), "ASSIGN");
  assert.equal(url.searchParams.get("actor"), "erik");
  assert.equal(url.searchParams.get("from"), "2026-12-01T00:00:00.000Z");
  assert.equal(url.searchParams.get("to"), "2026-12-07T00:00:00.000Z");
  assert.equal(url.searchParams.get("limit"), "10");
  assert.equal(url.searchParams.has("cursor"), false);
});

test("the cursor of the previous page is appended and encoded", () => {
  const path = buildListPath({ ...emptyFilters, entityType: "STORE" }, "abc_-DEF");
  assert.equal(new URL(path, "https://x.test").searchParams.get("cursor"), "abc_-DEF");
  assert.ok(path.includes("entityType=STORE"));
  assert.equal(detailPath("a/b"), "/api/admin/audit-events/a%2Fb");
});

test("known entity types and actions are German, unknown values fall back to the raw value", () => {
  assert.equal(entityTypeLabel("STORE"), "Store");
  assert.equal(entityTypeLabel("SEARCH_INDEX"), "Suchindex");
  assert.equal(entityTypeLabel("OFFER"), "Angebot");
  assert.equal(entityTypeLabel("SOMETHING_NEW"), "SOMETHING_NEW");
  assert.equal(actionLabel("IMPORT_SESSION_ROLLBACK"), "Import zurückgerollt");
  assert.equal(actionLabel("ASSIGN"), "Zugeordnet");
  assert.equal(actionLabel("SOMETHING_NEW"), "SOMETHING_NEW");
});

test("the truncation notice names the side and the limit", () => {
  assert.equal(truncationNotice("Vorher"), "Der Vorher-Stand ist größer als 64 KiB und wird hier nicht angezeigt.");
  assert.equal(truncationNotice("Nachher"), "Der Nachher-Stand ist größer als 64 KiB und wird hier nicht angezeigt.");
});

test("a range needs from before to", () => {
  assert.equal(validateRange("", ""), null);
  assert.equal(validateRange("2026-12-01T00:00:00.000Z", ""), null);
  assert.equal(validateRange("2026-12-01T00:00:00.000Z", "2026-12-02T00:00:00.000Z"), null);
  assert.ok(validateRange("2026-12-02T00:00:00.000Z", "2026-12-01T00:00:00.000Z"));
  assert.ok(validateRange("2026-12-01T00:00:00.000Z", "2026-12-01T00:00:00.000Z"));
});

test("datetime-local values become instants and invalid values become empty", () => {
  assert.equal(toInstant(""), "");
  assert.equal(toInstant("nonsense"), "");
  assert.match(toInstant("2026-12-06T10:30"), /^2026-12-06T\d\d:30:00\.000Z$/);
});

test("the store filter of the page link is accepted only as a uuid", () => {
  assert.equal(filtersFromSearch("?storeId=11111111-1111-1111-1111-111111111111").storeId, "11111111-1111-1111-1111-111111111111");
  assert.equal(filtersFromSearch("?storeId=<script>").storeId, "");
  assert.equal(filtersFromSearch("").storeId, "");
});

test("snapshots are pretty-printed text and never markup", () => {
  assert.equal(snapshotText(null), null);
  assert.equal(snapshotText(undefined), null);
  assert.equal(snapshotText({ name: "<b>x</b>" }), "{\n  \"name\": \"<b>x</b>\"\n}");
});
