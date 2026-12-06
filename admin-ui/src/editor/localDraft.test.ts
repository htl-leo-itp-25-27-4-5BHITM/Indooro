import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { documentSignature, type LayoutDocument } from "./model";
import {
  DRAFT_FORMAT, MAX_DRAFT_CHARS, clearDraft, decideDraftOffer, draftKey, pruneDrafts, readDraft, writeDraft,
  type DraftStorage, type LocalDraftRecord
} from "./localDraft";

const fixture = JSON.parse(readFileSync(new URL("./fixtures/store-layout.json", import.meta.url), "utf8")) as LayoutDocument;
const NOW = new Date("2026-12-06T12:00:00Z");
const DAY = 24 * 60 * 60 * 1000;

function fakeStorage(initial: Record<string, string> = {}): DraftStorage & { data: Map<string, string> } {
  const data = new Map(Object.entries(initial));
  return {
    data,
    get length() { return data.size; },
    key: (index) => [...data.keys()][index] ?? null,
    getItem: (key) => data.get(key) ?? null,
    setItem: (key, value) => { data.set(key, value); },
    removeItem: (key) => { data.delete(key); }
  };
}
const throwing = (): DraftStorage => {
  const fail = () => { throw new Error("blocked"); };
  return { get length(): number { return fail(); }, key: fail, getItem: fail, setItem: fail, removeItem: fail };
};
const record = (savedAt: Date = NOW, document: LayoutDocument = fixture, baseSignature = documentSignature(fixture)): LocalDraftRecord =>
  ({ format: DRAFT_FORMAT, savedAt: savedAt.toISOString(), baseSignature, document });
const moved = (): LayoutDocument => { const copy = structuredClone(fixture); copy.elements[1] = { ...copy.elements[1], x: copy.elements[1].x + 1 }; return copy; };

test("draftKey contains the scope", () => {
  assert.equal(draftKey("store:abc"), "indooro.admin.editor.draft.v1:store:abc");
  assert.equal(draftKey("legacy"), "indooro.admin.editor.draft.v1:legacy");
});

test("write and read round trip", () => {
  const storage = fakeStorage();
  assert.equal(writeDraft(storage, "store:1", record(NOW, moved())), "ok");
  const result = readDraft(storage, "store:1", NOW);
  assert.ok(result.record);
  assert.equal(documentSignature(result.record.document), documentSignature(moved()));
  assert.equal(storage.data.size, 1);
});

test("read reports none for an absent record", () => {
  assert.deepEqual(readDraft(fakeStorage(), "legacy", NOW), { record: null, reason: "none" });
});

test("clearDraft removes only the scope record", () => {
  const storage = fakeStorage({ other: "x" });
  writeDraft(storage, "legacy", record());
  clearDraft(storage, "legacy");
  assert.equal(storage.getItem(draftKey("legacy")), null);
  assert.equal(storage.getItem("other"), "x");
});

test("expiry: 29 days kept, 31 days removed", () => {
  const storage = fakeStorage();
  writeDraft(storage, "a", record(new Date(NOW.getTime() - 29 * DAY)));
  assert.ok(readDraft(storage, "a", NOW).record);
  writeDraft(storage, "b", record(new Date(NOW.getTime() - 31 * DAY)));
  assert.deepEqual(readDraft(storage, "b", NOW), { record: null, reason: "expired" });
  assert.equal(storage.getItem(draftKey("b")), null);
});

test("invalid JSON, unknown format and failing import validation are removed", () => {
  const bad = structuredClone(fixture); bad.gridSize = { width: 0, height: 0 };
  const storage = fakeStorage({
    [draftKey("json")]: "{nope",
    [draftKey("format")]: JSON.stringify({ ...record(), format: "other/9" }),
    [draftKey("grid")]: JSON.stringify(record(NOW, bad))
  });
  for (const scope of ["json", "format", "grid"]) {
    assert.deepEqual(readDraft(storage, scope, NOW), { record: null, reason: "invalid" }, scope);
    assert.equal(storage.getItem(draftKey(scope)), null, scope);
  }
});

test("a record above the size cap is not written", () => {
  const storage = fakeStorage();
  const big = structuredClone(fixture); big.shopName = "x".repeat(MAX_DRAFT_CHARS + 1);
  assert.equal(writeDraft(storage, "s", record(NOW, big)), "too-large");
  assert.equal(storage.data.size, 0);
});

test("a throwing or missing storage never throws", () => {
  const blocked = throwing();
  assert.equal(writeDraft(blocked, "s", record()), "unavailable");
  assert.deepEqual(readDraft(blocked, "s", NOW), { record: null, reason: "unavailable" });
  assert.doesNotThrow(() => clearDraft(blocked, "s"));
  assert.equal(pruneDrafts(blocked, NOW), 0);
  assert.equal(writeDraft(null, "s", record()), "unavailable");
  assert.deepEqual(readDraft(null, "s", NOW), { record: null, reason: "unavailable" });
  assert.doesNotThrow(() => clearDraft(null, "s"));
  assert.equal(pruneDrafts(null, NOW), 0);
});

test("pruneDrafts removes only prefixed expired or unparsable records", () => {
  const storage = fakeStorage({ foreign: "keep", "indooro.admin.theme": "dark" });
  writeDraft(storage, "fresh", record());
  writeDraft(storage, "old", record(new Date(NOW.getTime() - 40 * DAY)));
  storage.setItem(draftKey("junk"), "not json");
  assert.equal(pruneDrafts(storage, NOW), 2);
  assert.deepEqual([...storage.data.keys()].sort(), [draftKey("fresh"), "foreign", "indooro.admin.theme"].sort());
});

test("decideDraftOffer: none for absent, identical for equal document, offer otherwise", () => {
  assert.deepEqual(decideDraftOffer(null, fixture), { kind: "none" });
  assert.deepEqual(decideDraftOffer(record(), fixture), { kind: "identical" });
  const withExportDate = { ...structuredClone(fixture), exportDate: "2030-01-01T00:00:00Z" };
  assert.deepEqual(decideDraftOffer(record(NOW, withExportDate), fixture), { kind: "identical" });
  assert.deepEqual(decideDraftOffer(record(NOW, moved()), fixture), { kind: "offer", baseChanged: false });
});

test("decideDraftOffer flags a changed base", () => {
  const newer = moved();
  assert.deepEqual(decideDraftOffer(record(NOW, structuredClone(fixture), "other-base"), newer), { kind: "offer", baseChanged: true });
});
