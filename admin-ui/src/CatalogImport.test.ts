import assert from "node:assert/strict";
import test from "node:test";
import { categoryBulkPayload, categoryImportOutcome, parseCatalogImportText, reviewCatalogImport } from "./CatalogImport";

test("parses JSON arrays and reviews category required values and duplicate codes", () => {
  const rows = parseCatalogImportText('[{"categoryCode":310,"categoryName":"Obst"},{"categoryCode":310,"categoryName":"Gemüse"},{"categoryCode":420,"categoryName":" "}]');
  const review = reviewCatalogImport("category", rows);
  assert.deepEqual([review.total, review.valid, review.invalid], [3, 1, 2]);
  assert.match(review.rows[1].errors.join(" "), /Kategorie-Code 310 kommt mehrfach in der Eingabe vor/);
  assert.match(review.rows[2].errors.join(" "), /Kategoriename \(categoryName\) fehlt/);
});

test("keeps NDJSON syntax failures as row-level errors and flags duplicate codes", () => {
  const rows = parseCatalogImportText('{"categoryCode":7,"categoryName":"Apfel"}\nnot json\n{"categoryCode":7,"categoryName":""}');
  const review = reviewCatalogImport("category", rows);
  assert.deepEqual(review.rows.map((row) => row.row), [1, 2, 3]);
  assert.deepEqual([review.total, review.valid, review.invalid], [3, 1, 2]);
  assert.match(review.rows[1].errors[0], /Zeile 2 ist kein gültiges JSON/);
  assert.match(review.rows[2].errors.join(" "), /Kategorie-Code 7 kommt mehrfach in der Eingabe vor/);
  assert.match(review.rows[2].errors.join(" "), /Kategoriename \(categoryName\) fehlt/);
});

test("rejects malformed JSON arrays and empty input", () => {
  assert.throws(() => parseCatalogImportText("[{bad json}]"), /JSON-Array ist ungültig/);
  assert.deepEqual(parseCatalogImportText(" \n "), []);
});

test("existing category codes become row errors and are not part of the bulk payload", () => {
  const rows = parseCatalogImportText('[{"categoryCode":310,"categoryName":" Obst "},{"categoryCode":420,"categoryName":"Käse"},{"categoryCode":0,"categoryName":"X"}]');
  const review = reviewCatalogImport("category", rows, new Set(["420"]));
  assert.deepEqual([review.valid, review.invalid], [1, 2]);
  assert.match(review.rows[1].errors[0], /Kategorie-Code 420 ist schon vergeben und wird nicht überschrieben/);
  const { sent, body } = categoryBulkPayload(review);
  assert.deepEqual(body, [{ categoryCode: 310, categoryName: "Obst" }]);
  assert.deepEqual(sent.map((row) => row.row), [1]);
});

test("the outcome text counts rows and maps server rows back to the pasted line numbers", () => {
  const sent = [{ row: 1, item: {}, errors: [] }, { row: 4, item: {}, errors: [] }];
  const outcome = categoryImportOutcome(sent, { count: 2, saved: 1, failed: 1, unknown: 0, rows: [
    { row: 1, id: "310", status: "saved" }, { row: 2, id: "330", status: "failed", reason: "kaputt" }] });
  assert.equal(outcome.summary, "1 von 2 Kategorien importiert, 1 fehlgeschlagen.");
  assert.deepEqual(outcome.problems, ["Zeile 4 (Kategorie 330): nicht gespeichert – kaputt"]);
});
