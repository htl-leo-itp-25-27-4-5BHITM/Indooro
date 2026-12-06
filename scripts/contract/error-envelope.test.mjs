// Golden error bodies must validate against the reviewed contract (design decision 6 of unify-api-error-model).
import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync, readdirSync } from "node:fs";
import Ajv2020 from "ajv/dist/2020.js";
import { parse } from "yaml";

const doc = parse(readFileSync(new URL("../../openspec/specs/shared-api/openapi.yaml", import.meta.url), "utf8"));
const dir = new URL("./fixtures/error-envelope/", import.meta.url);
const ajv = new Ajv2020({ strict: false, allErrors: true, validateFormats: false });
const validatorFor = (name) => ajv.compile({ $ref: `#/components/schemas/${name}`, components: doc.components });
const CASES = ["bad-request", "not-found", "conflict-duplicate", "validation-failed", "rate-limited", "server-error", "catalog-bulk"];

test("fixture directory holds exactly the specified cases", () => {
  const found = readdirSync(dir).filter((f) => f.endsWith(".json")).map((f) => f.replace(/\.json$/, "")).sort();
  assert.deepEqual(found, [...CASES].sort());
});

for (const name of CASES) {
  test(`fixture ${name} validates against the contract`, () => {
    const body = JSON.parse(readFileSync(new URL(`${name}.json`, dir), "utf8"));
    const validate = validatorFor(name === "catalog-bulk" ? "CatalogBulkError" : "ApiErrorResponse");
    assert.ok(validate(body), JSON.stringify(validate.errors));
    assert.equal(body.detail, body.error);
    assert.equal(body.instance, body.path);
  });
}

test("code enumeration equals the set of codes of the specification", () => {
  const expected = [
    "BAD_REQUEST", "UNAUTHORIZED", "FORBIDDEN", "NOT_FOUND", "METHOD_NOT_ALLOWED", "CONFLICT", "PAYLOAD_TOO_LARGE",
    "UNSUPPORTED_MEDIA_TYPE", "RATE_LIMITED", "SERVICE_UNAVAILABLE", "CLIENT_ERROR", "INTERNAL_ERROR",
    "VALIDATION_FAILED", "DUPLICATE", "CATALOG_UNAVAILABLE", "STORE_REQUIRED",
  ];
  assert.deepEqual([...(doc.components.schemas.ApiErrorResponse.properties.code?.enum ?? [])].sort(), expected.sort());
});

test("ViolationReport is gone and ValidationFailed uses ApiErrorResponse only", () => {
  assert.equal(doc.components.schemas.ViolationReport, undefined);
  const schema = doc.components.responses.ValidationFailed.content["application/json"].schema;
  assert.equal(schema.$ref, "#/components/schemas/ApiErrorResponse");
});

test("fixture with an unknown code fails", () => {
  const body = JSON.parse(readFileSync(new URL("bad-request.json", dir), "utf8"));
  assert.equal(validatorFor("ApiErrorResponse")({ ...body, code: "NOPE" }), false);
});
