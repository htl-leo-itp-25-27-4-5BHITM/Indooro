import assert from "node:assert/strict";
import { createPublicKey, createVerify } from "node:crypto";
import { after, before, test } from "node:test";
// @ts-expect-error plain ESM module without type declarations
import { startMockIdp } from "./mock-idp.mjs";

type Idp = { url: string; issuer: string; server: { address(): { address: string } }; close(): Promise<void> };
let idp: Idp;

before(async () => { idp = await startMockIdp({ port: 0 }); });
after(async () => { await idp.close(); });

const decode = (part: string) => JSON.parse(Buffer.from(part, "base64url").toString("utf8"));

test("discovery document names the issuer and the key set", async () => {
  const doc = await (await fetch(`${idp.url}/realms/indooro/.well-known/openid-configuration`)).json();
  assert.equal(doc.issuer, `${idp.url}/realms/indooro`);
  assert.ok(doc.jwks_uri);
});

test("a minted token verifies with the published JWK and carries role claims", async () => {
  const res = await fetch(`${idp.url}/e2e/token?user=store`, { method: "POST" });
  assert.equal(res.status, 200);
  const { accessToken } = await res.json();
  const [h, p, s] = accessToken.split(".");
  const jwks = await (await fetch(`${idp.url}/realms/indooro/protocol/openid-connect/certs`)).json();
  const key = createPublicKey({ key: jwks.keys[0], format: "jwk" });
  assert.equal(createVerify("RSA-SHA256").update(`${h}.${p}`).verify(key, Buffer.from(s, "base64url")), true);
  const claims = decode(p);
  assert.equal(decode(h).kid, jwks.keys[0].kid);
  assert.equal(claims.sub, "33333333-3333-3333-3333-333333333333");
  assert.deepEqual(claims.realm_access.roles, ["store-manager"]);
  assert.deepEqual(claims.groups, ["store-manager"]);
  assert.equal(claims.iss, `${idp.url}/realms/indooro`);
  const lifetime = claims.exp - Math.floor(Date.now() / 1000);
  assert.ok(lifetime > 290 && lifetime <= 300, `lifetime ${lifetime}`);
});

test("unknown user answers 400", async () => {
  const res = await fetch(`${idp.url}/e2e/token?user=mallory`, { method: "POST" });
  assert.equal(res.status, 400);
});

test("the server binds 127.0.0.1 only", () => {
  assert.equal(idp.server.address().address, "127.0.0.1");
});
