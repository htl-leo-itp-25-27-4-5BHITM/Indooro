import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { findingLabel, isKnownFindingCode, isKnownReasonCode, reasonLabel, UNKNOWN_FINDING_LABEL, UNKNOWN_REASON_LABEL } from "./findingCodes";
import { BEACON_CONSISTENCY_CODES, REACHABILITY_CODES } from "./readiness";

test("known codes get a German label without the raw code", () => {
  assert.equal(findingLabel("PRODUCT_NO_SHELF"), "Produkt ohne passendes Regal");
  assert.equal(findingLabel("LOW_BEACON_COVERAGE"), "Zu wenig Beacon-Abdeckung");
  assert.ok(!/[A-Z]_[A-Z]/.test(findingLabel("NO_ACTIVE_LAYOUT")));
});

test("an unknown code falls back to the generic label, also for inherited property names", () => {
  assert.equal(findingLabel("SOMETHING_NEW"), UNKNOWN_FINDING_LABEL);
  assert.equal(findingLabel("toString"), UNKNOWN_FINDING_LABEL);
  assert.equal(isKnownFindingCode("constructor"), false);
});

test("the reachability and beacon registry code lists are fully labelled", () => {
  for (const code of [...REACHABILITY_CODES, ...BEACON_CONSISTENCY_CODES]) assert.ok(isKnownFindingCode(code), code);
});

test("every code the backend evaluators emit has a label", () => {
  const root = new URL("../../backend/indooro_server/src/main/java/at/htl/admin/readiness/", import.meta.url);
  const codes = new Set<string>();
  for (const file of ["StoreReadinessEvaluator.java", "LayoutReachabilityAnalyzer.java"]) {
    const source = readFileSync(new URL(file, root), "utf8");
    for (const match of source.matchAll(/(?:finding\(Severity\.\w+,\s*|[A-Z_]{6,}\s*=\s*)"([A-Z][A-Z_]{4,})"/g)) codes.add(match[1]);
  }
  assert.ok(codes.size >= 25, `found only ${codes.size} codes`);
  for (const code of codes) assert.ok(isKnownFindingCode(code), `no label for ${code}`);
});

test("rejection reasons: known codes are labelled, unknown codes fall back, every backend enum value has a label", () => {
  assert.equal(reasonLabel("SHELF_NOT_FOUND"), "Kein passendes Regal im Layout");
  assert.equal(reasonLabel("NEW_REASON"), UNKNOWN_REASON_LABEL);
  assert.equal(reasonLabel("hasOwnProperty"), UNKNOWN_REASON_LABEL);
  const source = readFileSync(new URL("../../backend/indooro_server/src/main/java/at/htl/admin/catalogimport/ReasonCode.java", import.meta.url), "utf8");
  const codes = [...source.matchAll(/^\s+([A-Z][A-Z_]+),?\s*$/gm)].map((match) => match[1]);
  assert.ok(codes.length >= 20, `found only ${codes.length} codes`);
  for (const code of codes) assert.ok(isKnownReasonCode(code), `no label for ${code}`);
});
