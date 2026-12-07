import assert from "node:assert/strict";
import test from "node:test";
import { errorMessages } from "./errorMessages";
import type { components } from "./generated/schema";

type ErrorCode = components["schemas"]["ApiErrorResponse"]["code"];

// Compile time: a new contract code must be added here, as "table" (German text) or "status" (status text/detail).
const coverage: Record<ErrorCode, "table" | "status"> = {
  BAD_REQUEST: "status", UNAUTHORIZED: "status", FORBIDDEN: "status", NOT_FOUND: "status",
  METHOD_NOT_ALLOWED: "status", CONFLICT: "status", PAYLOAD_TOO_LARGE: "status", UNSUPPORTED_MEDIA_TYPE: "status",
  SERVICE_UNAVAILABLE: "status", CLIENT_ERROR: "status", INTERNAL_ERROR: "status",
  RATE_LIMITED: "table", VALIDATION_FAILED: "table", DUPLICATE: "table", CATALOG_UNAVAILABLE: "table",
  STORE_REQUIRED: "table",
  // Offers: the backend detail is German and names the other period (OFFER_OVERLAP); the offers page maps the codes itself.
  OFFER_PRODUCT_UNKNOWN: "status", OFFER_PERIOD_INVALID: "status", OFFER_PRICE_INVALID: "status", OFFER_LABEL_INVALID: "status",
  OFFER_OVERLAP: "status", PLACEMENT_NO_SHELF: "status", NO_ACTIVE_LAYOUT: "status"
};

test("the message table holds exactly the codes marked as table", () => {
  const tabled = Object.entries(coverage).filter(([, kind]) => kind === "table").map(([code]) => code).sort();
  assert.deepEqual(Object.keys(errorMessages).sort(), tabled);
  assert.ok(Object.values(errorMessages).every((text) => text.trim().length > 0));
});
