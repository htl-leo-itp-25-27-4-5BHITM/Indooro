import assert from "node:assert/strict";
import test from "node:test";
import { canApply, inventoryTemplate, MAX_INVENTORY_ROWS, parseInventoryCsv, reasonText, summariseResult } from "./beaconInventoryCsv";

const UUID = "11111111-2222-3333-4444-555555555555";

function ok(text: string) {
  const result = parseInventoryCsv(text);
  assert.ok(result.ok, result.ok ? "" : result.message);
  return result;
}

test("canonical header, semicolon, line numbers start at 2", () => {
  const result = ok(`beaconCode;uuid;major;minor;notes;txPowerDbm;advIntervalMs\nB-1;${UUID};1;2;Eingang;-12;100\n\nB-2;${UUID};1;3;;;\n`);
  assert.equal(result.rows.length, 2);
  assert.deepEqual(result.rows[0], { line: 2, beaconCode: "B-1", uuid: UUID, major: 1, minor: 2, notes: "Eingang", txPowerDbm: -12, advIntervalMs: 100 });
  assert.equal(result.rows[1].line, 4);
});

test("aliases, comma and tab separators, BOM, quoted fields", () => {
  const comma = ok(`${String.fromCharCode(0xfeff)}Code,Proximity UUID,Major,Minor,Notizen\n"B-1","${UUID}",1,2,"a, b"\n`);
  assert.deepEqual(comma.rows[0], { line: 2, beaconCode: "B-1", uuid: UUID, major: 1, minor: 2, notes: "a, b", txPowerDbm: null, advIntervalMs: null });
  const tab = ok(`name\tuuid\tbemerkung\tTX Power\tinterval\nB-1\t${UUID}\tx\t-4\t250\n`);
  assert.equal(tab.rows[0].notes, "x");
  assert.equal(tab.rows[0].txPowerDbm, -4);
  assert.equal(tab.rows[0].advIntervalMs, 250);
  assert.equal(tab.rows[0].major, null);
});

test("unknown columns are listed, missing required columns stop", () => {
  assert.deepEqual(ok(`beaconCode;uuid;Farbe\nB-1;${UUID};rot\n`).ignoredColumns, ["Farbe"]);
  const noCode = parseInventoryCsv(`uuid;major\n${UUID};1\n`);
  assert.equal(noCode.ok, false);
  assert.match(noCode.ok ? "" : noCode.message, /beaconCode/);
  const noUuid = parseInventoryCsv("beaconCode;major\nB-1;1\n");
  assert.match(noUuid.ok ? "" : noUuid.message, /uuid/);
});

test("numbers: empty is null, text is kept invalid for the server", () => {
  const row = ok(`beaconCode;uuid;major;minor;txPowerDbm;advIntervalMs\nB-1;${UUID};12a;;x;y\n`).rows[0];
  assert.equal(row.major, -1);
  assert.equal(row.minor, null);
  assert.equal(row.txPowerDbm, -1000);
  assert.equal(row.advIntervalMs, -1);
  // Zahlen jenseits von Java-int duerfen nicht als JSON-Zahl zum Server gehen (sonst generisches 400 fuer die ganze Datei).
  assert.equal(ok(`beaconCode;uuid;major;minor\nB-1;${UUID};99999999999;1\n`).rows[0].major, -1);
});

test("empty file and more than 1000 rows are refused before the call", () => {
  assert.equal(parseInventoryCsv("beaconCode;uuid\n").ok, false);
  const lines = ["beaconCode;uuid"];
  for (let i = 0; i < MAX_INVENTORY_ROWS + 1; i += 1) lines.push(`B-${i};${UUID}`);
  const result = parseInventoryCsv(lines.join("\n"));
  assert.equal(result.ok, false);
  assert.match(result.ok ? "" : result.message, /1000/);
  assert.equal(parseInventoryCsv(lines.slice(0, MAX_INVENTORY_ROWS + 1).join("\n")).ok, true);
});

test("template round-trips through the parser", () => {
  const result = ok(inventoryTemplate());
  assert.equal(result.rows.length, 2);
  assert.equal(result.rows[0].beaconCode, "B-001");
  assert.equal(result.rows[0].major, 1);
  assert.equal(result.rows[1].minor, 2);
  assert.deepEqual(result.ignoredColumns, []);
});

test("reasonText has a German text for every code of the spec", () => {
  for (const code of ["CODE_MISSING", "CODE_TOO_LONG", "CODE_DUPLICATE_IN_FILE", "CODE_TAKEN", "UUID_INVALID", "IDENTITY_INCOMPLETE", "NUMBER_OUT_OF_RANGE", "IDENTITY_DUPLICATE_IN_FILE", "IDENTITY_TAKEN", "NOTES_TOO_LONG", "RADIO_OUT_OF_RANGE", "RADIO_NOT_STORED", "UUID_ALL_ZERO"]) {
    assert.notEqual(reasonText(code), code, code);
  }
  assert.equal(reasonText(null), "");
});

test("summary and the enable rule of the apply button", () => {
  const clean = { dryRun: true, applied: false, total: 3, newCount: 2, unchangedCount: 1, rejectedCount: 0 };
  const bad = { ...clean, newCount: 1, rejectedCount: 1 };
  assert.match(summariseResult(clean), /2 neu, 1 unverändert, 0 abgelehnt/);
  assert.match(summariseResult(bad), /nichts angelegt/);
  assert.equal(canApply(clean, "a", "a"), true);
  assert.equal(canApply(clean, "a", "b"), false);
  assert.equal(canApply(bad, "a", "a"), false);
  assert.equal(canApply(null, null, "a"), false);
  assert.equal(canApply({ ...clean, dryRun: false }, "a", "a"), false);
});
