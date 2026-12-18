import assert from "node:assert/strict";
import test from "node:test";
import { ApiClientError, type ApiClient } from "./api/client";
import {
  buildApplyRequest, canApply, createSession, isMassRemoval, newestApplied, pollSession, progressPercent,
  rowsPath, sessionErrorText, tabCounts, type ImportSession, type ImportSummary
} from "./catalogImportSession";

const summary = (over: Partial<ImportSummary> = {}): ImportSummary => ({ rows: 10, new: 2, changed: 3, unchanged: 0, missing: 5, rejected: 0, ...over });
const session = (over: Partial<ImportSession> = {}): ImportSession => ({
  id: "s1", storeId: "st", status: "OPEN", createdAt: "2026-12-05T10:00:00Z", summary: summary(), ...over
});
const choice = { removeMissing: false, skipRejected: false, removalConfirmation: "", massRemovalConfirmed: false };

test("tab counts follow the summary and default to zero", () => {
  assert.deepEqual(tabCounts(summary()), { NEW: 2, CHANGED: 3, UNCHANGED: 0, MISSING: 5, REJECTED: 0 });
  assert.deepEqual(tabCounts(undefined), { NEW: 0, CHANGED: 0, UNCHANGED: 0, MISSING: 0, REJECTED: 0 });
});

test("apply confirmations come from the preview, removal only when chosen", () => {
  assert.deepEqual(buildApplyRequest(summary(), choice), { removeMissing: false, skipRejected: false, confirmChanged: 3 });
  assert.deepEqual(
    buildApplyRequest(summary(), { ...choice, removeMissing: true, massRemovalConfirmed: true }),
    { removeMissing: true, skipRejected: false, confirmChanged: 3, confirmRemoved: 5, confirmMassRemoval: true }
  );
});

test("a wrong typed removal count blocks apply, the right one releases it", () => {
  const open = session();
  assert.equal(canApply(open, { ...choice, removeMissing: true, removalConfirmation: "4" }, 100), false);
  assert.equal(canApply(open, { ...choice, removeMissing: true, removalConfirmation: "5" }, 100), true);
  assert.equal(canApply(open, choice, 100), true);
});

test("mass removal needs its own confirmation", () => {
  const open = session();
  assert.equal(isMassRemoval(open.summary, 8), true);
  assert.equal(canApply(open, { ...choice, removeMissing: true, removalConfirmation: "5" }, 8), false);
  assert.equal(canApply(open, { ...choice, removeMissing: true, removalConfirmation: "5", massRemovalConfirmed: true }, 8), true);
});

test("rejected rows block apply until they are skipped; non-open sessions never apply", () => {
  const rejected = session({ summary: summary({ rejected: 2 }) });
  assert.equal(canApply(rejected, choice, 100), false);
  assert.equal(canApply(rejected, { ...choice, skipRejected: true }, 100), true);
  assert.equal(canApply(session({ status: "STALE" }), choice, 100), false);
  assert.equal(canApply(null, choice, 100), false);
});

test("nothing to write disables apply", () => {
  assert.equal(canApply(session({ summary: summary({ new: 0, changed: 0, missing: 0, unchanged: 10 }) }), choice, 100), false);
});

test("server error codes are translated, unknown ones keep the server text", () => {
  assert.match(sessionErrorText(new ApiClientError("conflict", 409, "SESSION_STALE: Neue Vorschau erstellen.")), /seit der Vorschau geändert/);
  assert.equal(sessionErrorText(new ApiClientError("validation", 422, "FOO_BAR: Eigener Text.")), "Eigener Text.");
  assert.equal(sessionErrorText(new ApiClientError("forbidden", 403, "Für diese Aktion fehlt Ihnen die Berechtigung.")), "Für diese Aktion fehlt Ihnen die Berechtigung.");
  assert.equal(sessionErrorText(new Error("kaputt")), "kaputt");
});

test("rows path carries action, page and size", () => {
  assert.equal(rowsPath("a b", "s1", "CHANGED", 2), "/api/stores/a%20b/catalog/import-sessions/s1/rows?action=CHANGED&page=2&size=50");
});

test("createSession posts rows with an idempotency key", async () => {
  const calls: Array<{ path: string; json: unknown; headers: unknown }> = [];
  const api = { post: async (path: string, json: unknown, options: { headers?: unknown }) => { calls.push({ path, json, headers: options.headers }); return session(); } } as unknown as ApiClient;
  await createSession(api, "st", { fileName: "a.csv", rows: [{ line: 2, name: "Milch", layoutCode: "520/1/1/1", price: 1.2 }] }, "key-1");
  assert.equal(calls[0].path, "/api/stores/st/catalog/import-sessions");
  assert.deepEqual(calls[0].headers, { "Idempotency-Key": "key-1" });
  assert.deepEqual((calls[0].json as { rows: unknown[] }).rows, [{ line: 2, name: "Milch", layoutCode: "520/1/1/1", price: 1.2 }]);
});

test("polling stops on a terminal status", async () => {
  const states: ImportSession["status"][] = ["APPLYING", "APPLYING", "APPLIED"];
  const seen: string[] = [];
  const result = await pollSession(async () => session({ status: states.shift()! }), {
    signal: new AbortController().signal, onUpdate: (s) => seen.push(s.status), sleep: async () => {}
  });
  assert.equal(result?.status, "APPLIED");
  assert.deepEqual(seen, ["APPLYING", "APPLYING", "APPLIED"]);
});

test("polling stops when aborted and does not report the late answer", async () => {
  const controller = new AbortController();
  let calls = 0;
  const seen: string[] = [];
  const result = await pollSession(async () => { calls += 1; controller.abort(); return session({ status: "APPLYING" }); }, {
    signal: controller.signal, onUpdate: (s) => seen.push(s.status), sleep: async () => {}
  });
  assert.equal(result, null);
  assert.equal(calls, 1);
  assert.deepEqual(seen, []);
});

test("polling surfaces a failed request", async () => {
  await assert.rejects(pollSession(async () => { throw new Error("offline"); }, { signal: new AbortController().signal, onUpdate: () => {}, sleep: async () => {} }), /offline/);
});

test("progress percent and newest applied session", () => {
  assert.equal(progressPercent({ total: 10, saved: 4, failed: 1, unknown: 0, pending: 5 }), 50);
  assert.equal(progressPercent(null), 0);
  const a = session({ id: "a", status: "APPLIED", appliedAt: "2026-12-05T10:00:00Z" });
  const b = session({ id: "b", status: "APPLIED", appliedAt: "2026-12-05T11:00:00Z" });
  assert.equal(newestApplied([a, session({ id: "c" }), b])?.id, "b");
  assert.equal(newestApplied([session()]), null);
});

test("changeLabels names key adoption and shelf moves in German", async () => {
  const { changeLabels } = await import("./catalogImportSession");
  assert.deepEqual(changeLabels({ changedFields: ["productKey"], before: { id: 1, name: "A" } }), ["Schlüssel übernommen"]);
  assert.deepEqual(changeLabels({ changedFields: ["layoutCode", "price"], before: { id: 1, name: "A", productKey: "K" } }), ["Regal geändert", "Preis"]);
  assert.deepEqual(changeLabels({ changedFields: ["productKey"], before: { id: 1, name: "A", productKey: "K" } }), ["Schlüssel geändert"]);
  assert.deepEqual(changeLabels({ changedFields: null, before: null }), []);
});
