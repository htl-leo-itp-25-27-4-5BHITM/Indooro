// Mock OpenID provider for the admin e2e suite. Node built-ins only; the RSA key lives in memory and is never
// written to disk. Serves discovery and JWKS and mints RS256 access tokens for the three seeded demo identities.
import { createServer } from "node:http";
import { generateKeyPairSync, createSign } from "node:crypto";
import { fileURLToPath } from "node:url";

export const DEMO_IDENTITIES = {
  admin: { sub: "11111111-1111-1111-1111-111111111111", role: "admin", username: "admin" },
  region: { sub: "22222222-2222-2222-2222-222222222222", role: "region-manager", username: "region-manager" },
  store: { sub: "33333333-3333-3333-3333-333333333333", role: "store-manager", username: "store-manager" }
};

const b64url = (input) => Buffer.from(input).toString("base64url");

export function startMockIdp({ port = Number(process.env.E2E_IDP_PORT ?? 4191), ttlSeconds = 300 } = {}) {
  const { publicKey, privateKey } = generateKeyPairSync("rsa", { modulusLength: 2048 });
  const jwk = { ...publicKey.export({ format: "jwk" }), kid: "e2e-1", use: "sig", alg: "RS256" };
  let issuer = "";

  function mint(identity) {
    const now = Math.floor(Date.now() / 1000);
    const header = { alg: "RS256", typ: "JWT", kid: jwk.kid };
    const payload = {
      iss: issuer,
      sub: identity.sub,
      preferred_username: identity.username,
      email: `${identity.username}@indooro.example`,
      azp: "indooro-admin-web",
      iat: now,
      exp: now + ttlSeconds,
      realm_access: { roles: [identity.role] },
      groups: [identity.role]
    };
    const signingInput = `${b64url(JSON.stringify(header))}.${b64url(JSON.stringify(payload))}`;
    const signature = createSign("RSA-SHA256").update(signingInput).sign(privateKey).toString("base64url");
    return `${signingInput}.${signature}`;
  }

  const server = createServer((req, res) => {
    const url = new URL(req.url ?? "/", "http://127.0.0.1");
    const json = (status, body) => {
      res.writeHead(status, { "content-type": "application/json" });
      res.end(JSON.stringify(body));
    };
    const base = `${issuer}/protocol/openid-connect`;
    if (req.method === "GET" && url.pathname === "/realms/indooro/.well-known/openid-configuration") {
      return json(200, {
        issuer,
        jwks_uri: `${base}/certs`,
        authorization_endpoint: `${base}/auth`,
        token_endpoint: `${base}/token`,
        end_session_endpoint: `${base}/logout`,
        response_types_supported: ["code"],
        subject_types_supported: ["public"],
        id_token_signing_alg_values_supported: ["RS256"],
        token_endpoint_auth_methods_supported: ["client_secret_basic", "client_secret_post"]
      });
    }
    if (req.method === "GET" && url.pathname === "/realms/indooro/protocol/openid-connect/certs") return json(200, { keys: [jwk] });
    if (req.method === "POST" && url.pathname === "/e2e/token") {
      const identity = DEMO_IDENTITIES[url.searchParams.get("user") ?? ""];
      if (!identity) return json(400, { error: "unknown user; expected admin, region or store" });
      return json(200, { accessToken: mint(identity) });
    }
    return json(404, { error: "not found" });
  });

  return new Promise((resolve, reject) => {
    server.once("error", reject);
    server.listen(port, "127.0.0.1", () => {
      const actual = server.address().port;
      issuer = `http://127.0.0.1:${actual}/realms/indooro`;
      resolve({ server, port: actual, url: `http://127.0.0.1:${actual}`, issuer, jwk, close: () => new Promise((done) => server.close(done)) });
    });
  });
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const idp = await startMockIdp();
  console.log(`mock idp listening on ${idp.url}`);
  for (const signal of ["SIGTERM", "SIGINT"]) process.on(signal, () => idp.close().then(() => process.exit(0)));
}
