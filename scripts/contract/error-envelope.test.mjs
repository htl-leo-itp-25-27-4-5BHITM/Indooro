// Golden error bodies against the reviewed contract (EP-50). The backend counterpart is
// ApiErrorEnvelopeContractTest, which compares live mapper output with the same fixtures.
import assert from "node:assert/strict";
import { readFileSync, readdirSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import test from "node:test";
import Ajv2020 from "ajv/dist/2020.js";
import { parse } from "yaml";

const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, "..", "..");
const fixtureDir = join(here, "fixtures", "error-envelope");
const doc = parse(readFileSync(join(root, "openspec/specs/shared-api/openapi.yaml"), "utf8"));
const ajv = new Ajv2020({ strict: false, allErrors: true, validateFormats: false });

const CASES = ["bad-request", "not-found", "conflict-duplicate", "validation-failed", "rate-limited", "server-error", "catalog-bulk"];
// Codes are append-only (spec "Errors carry a stable machine code"): this list pins them against renames.
const PINNED_CODES = [
  "BAD_REQUEST", "UNAUTHORIZED", "FORBIDDEN", "NOT_FOUND", "METHOD_NOT_ALLOWED", "CONFLICT", "PAYLOAD_TOO_LARGE",
  "UNSUPPORTED_MEDIA_TYPE", "RATE_LIMITED", "SERVICE_UNAVAILABLE", "CLIENT_ERROR", "INTERNAL_ERROR",
  "VALIDATION_FAILED", "DUPLICATE", "CATALOG_UNAVAILABLE", "STORE_REQUIRED",
  // appended by add-offers-and-promotion-placements (EP-45)
  "OFFER_PRODUCT_UNKNOWN", "OFFER_PERIOD_INVALID", "OFFER_PRICE_INVALID", "OFFER_LABEL_INVALID", "OFFER_OVERLAP",
  "PLACEMENT_NO_SHELF", "NO_ACTIVE_LAYOUT",
];

const load = name => JSON.parse(readFileSync(join(fixtureDir, `${name}.json`), "utf8"));
const validatorFor = schemaName => ajv.compile({ $ref: `#/components/schemas/${schemaName}`, components: doc.components });

test("fixture directory holds exactly the specified cases", () => {
  const found = readdirSync(fixtureDir).filter(f => f.endsWith(".json")).map(f => f.replace(/\.json$/, "")).sort();
  assert.deepEqual(found, [...CASES].sort());
});

for (const name of CASES) {
  test(`fixture ${name} validates against the contract`, () => {
    const schema = name === "catalog-bulk" ? "CatalogBulkError" : "ApiErrorResponse";
    const validate = validatorFor(schema);
    const body = load(name);
    assert.ok(validate(body), `${name}: ${JSON.stringify(validate.errors)}`);
    assert.equal(body.detail, body.error, "detail is an alias of error");
    assert.equal(body.instance, body.path, "instance is an alias of path");
    assert.equal(body.type, "about:blank");
    assert.equal(body.violations !== undefined, body.code === "VALIDATION_FAILED");
    assert.equal(body.correlationId !== undefined, body.status >= 500);
  });
}

test("a fixture with an unknown code is rejected", () => {
  const validate = validatorFor("ApiErrorResponse");
  assert.equal(validate({ ...load("not-found"), code: "MADE_UP" }), false);
});

test("a body with only an error member is rejected", () => {
  assert.equal(validatorFor("ApiErrorResponse")({ error: "x" }), false);
});

test("code enumeration equals the pinned list and ApiErrorCode.java", () => {
  const codes = doc.components.schemas.ApiErrorResponse.properties.code.enum;
  assert.deepEqual([...codes].sort(), [...PINNED_CODES].sort());
  const java = readFileSync(join(root, "backend/indooro_server/src/main/java/at/htl/resource/admin/ApiErrorCode.java"), "utf8");
  const start = java.indexOf("enum ApiErrorCode {") + "enum ApiErrorCode {".length;
  const body = java.slice(start, java.indexOf(";", start));
  const names = [...body.matchAll(/\b([A-Z][A-Z_]+)\b/g)].map(m => m[1]);
  assert.deepEqual([...new Set(names)].sort(), [...PINNED_CODES].sort());
});

test("ViolationReport is gone and ValidationFailed uses ApiErrorResponse only", () => {
  assert.equal(doc.components.schemas.ViolationReport, undefined);
  const schema = doc.components.responses.ValidationFailed.content["application/json"].schema;
  assert.deepEqual(schema, { $ref: "#/components/schemas/ApiErrorResponse" });
});

test("upsell POST operations document 429 with Retry-After", () => {
  for (const path of ["suggestions", "plan", "events", "dismiss"]) {
    const op = doc.paths[`/api/mobile/upsell/${path}`].post;
    const ref = op.responses["429"]?.$ref;
    assert.ok(ref, `${path} lacks 429`);
    const response = doc.components.responses[ref.split("/").pop()];
    assert.ok(response.headers["Retry-After"], `${path}: Retry-After header`);
  }
});
