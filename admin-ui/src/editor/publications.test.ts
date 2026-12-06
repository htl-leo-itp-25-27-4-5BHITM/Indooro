import assert from "node:assert/strict";
import test from "node:test";
import { describePublication, type Publication } from "./publications";

const base: Publication = { publicationId: "p1", versionNo: 4, previousVersionNo: 3, kind: "PUBLISH", publishedByLabel: "Max Muster", publishedAt: "2026-10-11T08:30:00Z" };

test("kind labels", () => {
  assert.match(describePublication(base), /Veröffentlicht/);
  assert.match(describePublication({ ...base, kind: "ROLLBACK" }), /Zurückgerollt/);
});

test("description names version, kind, actor and the replaced version", () => {
  const text = describePublication(base);
  assert.match(text, /v4 · Veröffentlicht · Max Muster · ersetzt v3$/);
});

test("description without replaced version and with empty actor", () => {
  const text = describePublication({ ...base, previousVersionNo: null, publishedByLabel: "", kind: "ROLLBACK" });
  assert.match(text, /v4 · Zurückgerollt · –$/);
  assert.doesNotMatch(text, /ersetzt/);
});

test("description does not embed the note (rendered on its own line)", () => {
  assert.doesNotMatch(describePublication({ ...base, note: "Regal 7" }), /Regal 7/);
});
