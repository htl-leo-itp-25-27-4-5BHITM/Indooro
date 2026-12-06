import assert from "node:assert/strict";
import { test } from "node:test";
import { assertDbHostAllowed } from "./guard.ts";

test("local hosts are accepted", () => {
  assert.equal(assertDbHostAllowed({ E2E_DB_HOST: "127.0.0.1" }), "127.0.0.1");
  assert.equal(assertDbHostAllowed({ E2E_DB_HOST: "localhost" }), "localhost");
});

test("a foreign host is refused and the message names host and allow variable", () => {
  assert.throws(() => assertDbHostAllowed({ E2E_DB_HOST: "db.example.org" }), /db\.example\.org.*E2E_ALLOWED_DB_HOSTS/);
});

test("a foreign host is accepted when explicitly allowed", () => {
  assert.equal(assertDbHostAllowed({ E2E_DB_HOST: "db.example.org", E2E_ALLOWED_DB_HOSTS: "a.example.org, db.example.org" }), "db.example.org");
});

test("a missing host is refused and names the variable", () => {
  assert.throws(() => assertDbHostAllowed({}), /E2E_DB_HOST/);
});
