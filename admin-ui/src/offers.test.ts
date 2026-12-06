import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { ApiClientError } from "./api/client";
import {
  deriveState,
  describeOfferError,
  FILTER_OPTIONS,
  formatDay,
  formatPrice,
  normalizePriceInput,
  parsePriceCents,
  REASON_TEXT,
  storeToday,
  validateOfferForm,
  warningTexts
} from "./offers";

interface Case { name: string; today: string; input: { label: string; offerPrice: string | number | null; validFrom: string | null; validTo: string | null }; expected: string }
const fixture = JSON.parse(readFileSync(new URL("./fixtures/offers-cases.json", import.meta.url), "utf8")) as { cases: Case[] };

test("the shared fixture has at least 25 cases", () => {
  assert.ok(fixture.cases.length >= 25);
});

for (const testCase of fixture.cases) {
  test(`fixture case: ${testCase.name}`, () => {
    assert.equal(validateOfferForm(testCase.input, testCase.today) ?? "ok", testCase.expected);
  });
}

test("deriveState uses the day inclusively and withdrawn wins", () => {
  const offer = { status: "ACTIVE", validFrom: "2026-12-07", validTo: "2026-12-13" };
  assert.equal(deriveState(offer, "2026-12-06"), "UPCOMING");
  assert.equal(deriveState(offer, "2026-12-07"), "VALID");
  assert.equal(deriveState(offer, "2026-12-13"), "VALID");
  assert.equal(deriveState(offer, "2026-12-14"), "EXPIRED");
  assert.equal(deriveState({ ...offer, status: "WITHDRAWN" }, "2026-12-08"), "WITHDRAWN");
});

test("storeToday follows the Vienna day boundary, also in summer time", () => {
  assert.equal(storeToday(new Date("2026-12-13T22:30:00Z")), "2026-12-13");
  assert.equal(storeToday(new Date("2026-12-13T23:30:00Z")), "2026-12-14");
  assert.equal(storeToday(new Date("2026-07-15T21:59:00Z")), "2026-07-15");
  assert.equal(storeToday(new Date("2026-07-15T22:00:00Z")), "2026-07-16");
});

test("price input accepts a decimal comma and rejects what the backend rejects", () => {
  assert.equal(normalizePriceInput(" 1,49 "), "1.49");
  assert.equal(parsePriceCents(normalizePriceInput("1,49")), 149);
  assert.equal(parsePriceCents("99999.99"), 9_999_999);
  assert.equal(parsePriceCents("1.5"), 150);
  assert.equal(parsePriceCents("0"), null);
  assert.equal(parsePriceCents("1.499"), null);
  assert.equal(parsePriceCents(null), null);
});

test("every reason code and warning has a German text", () => {
  for (const code of ["OFFER_LABEL_INVALID", "OFFER_PRICE_INVALID", "OFFER_PERIOD_INVALID", "OFFER_PRODUCT_UNKNOWN", "OFFER_OVERLAP", "PLACEMENT_NO_SHELF", "NO_ACTIVE_LAYOUT"]) {
    assert.ok(REASON_TEXT[code], code);
  }
  assert.deepEqual(warningTexts(["OFFER_NOT_CHEAPER"]).length, 1);
  assert.deepEqual(warningTexts(["UNKNOWN_CODE"]), ["UNKNOWN_CODE"]);
  assert.deepEqual(warningTexts(undefined), []);
});

test("overlap message keeps the backend text that names the other period", () => {
  const backend = "Für dieses Produkt gibt es bereits ein Angebot im Zeitraum 2026-12-07 bis 2026-12-13 (Angebot 1).";
  const error = new ApiClientError("conflict", 409, backend, {}, undefined, "OFFER_OVERLAP");
  assert.equal(describeOfferError(error), backend);
});

test("other reason codes use the fixed German text, other errors their own message", () => {
  assert.equal(describeOfferError(new ApiClientError("validation", 400, "x", {}, undefined, "OFFER_PERIOD_INVALID")), REASON_TEXT.OFFER_PERIOD_INVALID);
  assert.equal(describeOfferError(new ApiClientError("validation", 400, "x", {}, undefined, "NO_ACTIVE_LAYOUT")), REASON_TEXT.NO_ACTIVE_LAYOUT);
  assert.match(describeOfferError(new ApiClientError("forbidden", 403, "x")), /Berechtigung/);
  assert.match(describeOfferError(new ApiClientError("server", 503, "Der Produktkatalog ist nicht erreichbar.", {}, undefined, "CATALOG_UNAVAILABLE")), /nicht erreichbar/);
  assert.match(describeOfferError(new Error("boom")), /nicht gespeichert/);
});

test("formatting and filter options", () => {
  assert.equal(formatPrice(1.5), "1,50 €");
  assert.equal(formatPrice(null), "–");
  assert.equal(formatDay("2026-12-07"), "07.12.2026");
  assert.deepEqual(FILTER_OPTIONS.map((option) => option.value), ["all", "valid", "upcoming", "expired", "withdrawn"]);
});
