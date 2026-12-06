import assert from "node:assert/strict";
import test from "node:test";
import {
  availabilityLabel,
  availabilityPath,
  availabilityRowError,
  buildAvailabilityRequest,
  draftOf,
  validateAvailabilityDraft
} from "./productAvailability";

test("labels name the state, the reason and the temporary shelf; available products have none", () => {
  assert.equal(availabilityLabel({}), "");
  assert.equal(availabilityLabel({ availability: null }), "");
  assert.equal(availabilityLabel({ availability: "UNAVAILABLE", availabilityReason: "OUT_OF_STOCK" }), "Nicht verfügbar – ausverkauft");
  assert.equal(availabilityLabel({ availability: "UNAVAILABLE", availabilityReason: "DISCONTINUED" }), "Nicht verfügbar – ausgelistet");
  assert.equal(availabilityLabel({ availability: "RELOCATED", relocatedLayoutCode: "310/2/1/1" }), "Verlegt nach 310/2/1/1");
});

test("buildAvailabilityRequest sends only the fields of the chosen status", () => {
  assert.deepEqual(buildAvailabilityRequest(12, { status: "AVAILABLE", reason: "OUT_OF_STOCK", target: "310/2/1/1" }), [{ id: 12, availability: "AVAILABLE" }]);
  assert.deepEqual(buildAvailabilityRequest(12, { status: "UNAVAILABLE", reason: "DISCONTINUED", target: "310/2/1/1" }), [{ id: 12, availability: "UNAVAILABLE", reason: "DISCONTINUED" }]);
  assert.deepEqual(buildAvailabilityRequest(12, { status: "RELOCATED", reason: "OUT_OF_STOCK", target: " 310/2/1/1 " }), [{ id: 12, availability: "RELOCATED", relocatedLayoutCode: "310/2/1/1" }]);
});

test("validateAvailabilityDraft requires a reason and a well-formed target only where they apply", () => {
  assert.deepEqual(validateAvailabilityDraft({ status: "AVAILABLE", reason: "", target: "" }), {});
  assert.deepEqual(validateAvailabilityDraft({ status: "UNAVAILABLE", reason: "OUT_OF_STOCK", target: "" }), {});
  assert.ok(validateAvailabilityDraft({ status: "UNAVAILABLE", reason: "", target: "" }).reason);
  assert.ok(validateAvailabilityDraft({ status: "RELOCATED", reason: "", target: "" }).target);
  assert.ok(validateAvailabilityDraft({ status: "RELOCATED", reason: "", target: "310/2/1" }).target);
  assert.ok(validateAvailabilityDraft({ status: "RELOCATED", reason: "", target: "abc" }).target);
  assert.deepEqual(validateAvailabilityDraft({ status: "RELOCATED", reason: "", target: "310/2/1/1" }), {});
});

test("draftOf starts from the stored state and defaults to available", () => {
  assert.deepEqual(draftOf({}), { status: "AVAILABLE", reason: "OUT_OF_STOCK", target: "" });
  assert.deepEqual(draftOf({ availability: "RELOCATED", relocatedLayoutCode: "520/2/3/1" }), { status: "RELOCATED", reason: "OUT_OF_STOCK", target: "520/2/3/1" });
});

test("availabilityPath carries the store scope", () => {
  assert.equal(availabilityPath({ id: "s-1", storeCode: "SPAR-1" }), "/api/admin/products/availability?storeCode=SPAR-1&storeId=s-1");
});

test("availabilityRowError shows the German text of a failed row and nothing for a saved row", () => {
  assert.equal(availabilityRowError({ rows: [{ status: "saved" }] }), "");
  assert.equal(availabilityRowError({ rows: [{ status: "failed", reason: "TARGET_INVALID: Zielregal \"x\" ist kein gültiger Layout-Code des Marktes." }] }), "Zielregal \"x\" ist kein gültiger Layout-Code des Marktes.");
  assert.equal(availabilityRowError({ rows: [{ status: "unknown", reason: null }] }), "Speichern fehlgeschlagen.");
  assert.equal(availabilityRowError({}), "Speichern fehlgeschlagen.");
});
