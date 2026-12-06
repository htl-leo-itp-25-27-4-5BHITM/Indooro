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
  STORE_REQUIRED: "table"
};

test("the message table holds exactly the codes marked as table", () => {
  const tabled = Object.entries(coverage).filter(([, kind]) => kind === "table").map(([code]) => code).sort();
  assert.deepEqual(Object.keys(errorMessages).sort(), tabled);
  assert.ok(Object.values(errorMessages).every((text) => text.trim().length > 0));
});
