import assert from "node:assert/strict";
import test from "node:test";
import { ApiClientError, createApiClient, SESSION_REDIRECT_MESSAGE } from "./client";

const origin = "https://indooro.example";

function jsonResponse(status: number, value: unknown, onRead?: () => void): Response {
  const response = new Response(JSON.stringify(value), {
    status,
    headers: { "content-type": "application/json" }
  });
  const read = response.text.bind(response);
  response.text = () => {
    onRead?.();
    return read();
  };
  return response;
}

test("sends same-origin cookies and parses a response with one body read", async () => {
  let reads = 0;
  let requestedUrl = "";
  let requestedInit: RequestInit | undefined;
  const client = createApiClient({
    origin,
    fetcher: async (url, init) => {
      requestedUrl = String(url);
      requestedInit = init;
      return jsonResponse(200, { id: "store-1" }, () => reads++);
    }
  });

  const result = await client.get<{ id: string }>("/api/stores/store-1");
  assert.deepEqual(result, { id: "store-1" });
  assert.equal(requestedUrl, `${origin}/api/stores/store-1`);
  assert.equal(requestedInit?.credentials, "same-origin");
  assert.equal((requestedInit?.headers as Headers).get("Accept"), "application/json");
  assert.equal(reads, 1);
});

test("serializes JSON writes without reading the error body twice", async () => {
  let reads = 0;
  let sent: RequestInit | undefined;
  const client = createApiClient({
    origin,
    fetcher: async (_url, init) => {
      sent = init;
      return jsonResponse(409, { error: "Version wurde geändert" }, () => reads++);
    }
  });

  await assert.rejects(client.put("/api/stores/store-1", { name: "Test" }), (error: unknown) => {
    assert.ok(error instanceof ApiClientError);
    assert.equal(error.kind, "conflict");
    assert.equal(error.status, 409);
    assert.equal(error.message, "Version wurde geändert");
    return true;
  });
  assert.equal(sent?.method, "PUT");
  assert.equal(sent?.body, '{"name":"Test"}');
  assert.equal((sent?.headers as Headers).get("Content-Type"), "application/json");
  assert.equal(reads, 1);
});

test("normalizes unauthorized and forbidden responses and notifies the caller", async () => {
  const notified: string[] = [];
  const client = createApiClient({
    origin,
    fetcher: async (url) => jsonResponse(String(url).includes("denied") ? 403 : 401, { error: "raw backend text" }),
    onUnauthorized: () => notified.push("401"),
    onForbidden: () => notified.push("403")
  });

  await assert.rejects(client.get("/api/session"), (error: unknown) => {
    assert.ok(error instanceof ApiClientError);
    assert.equal(error.kind, "unauthorized");
    assert.equal(error.status, 401);
    assert.notEqual(error.message, "raw backend text");
    return true;
  });
  await assert.rejects(client.get("/api/denied"), (error: unknown) => {
    assert.ok(error instanceof ApiClientError);
    assert.equal(error.kind, "forbidden");
    assert.equal(error.status, 403);
    return true;
  });
  assert.deepEqual(notified, ["401", "403"]);
});

test("normalizes backend validation messages and field errors", async () => {
  const client = createApiClient({
    origin,
    fetcher: async () => jsonResponse(400, {
      error: "Eingaben ungültig",
      errors: { name: ["Pflichtfeld"] },
      violations: [{ field: "price", message: "Muss positiv sein" }]
    })
  });

  await assert.rejects(client.post("/api/admin/products", {}), (error: unknown) => {
    assert.ok(error instanceof ApiClientError);
    assert.equal(error.kind, "validation");
    assert.equal(error.message, "Eingaben ungültig");
    assert.deepEqual(error.fieldErrors, { name: ["Pflichtfeld"], price: ["Muss positiv sein"] });
    return true;
  });
});

test("rejects non-API and cross-origin requests before fetch", async () => {
  let calls = 0;
  const client = createApiClient({
    origin,
    fetcher: async () => {
      calls++;
      return jsonResponse(200, {});
    }
  });
  await assert.rejects(client.get("https://another.example/api/stores"), TypeError);
  await assert.rejects(client.get("/admin/"), TypeError);
  assert.equal(calls, 0);
});

test("passes cancellation through without turning it into an API failure", async () => {
  const controller = new AbortController();
  const client = createApiClient({
    origin,
    fetcher: async (_url, init) => new Promise<Response>((_resolve, reject) => {
      init?.signal?.addEventListener("abort", () => reject(new DOMException("Aborted", "AbortError")), { once: true });
    })
  });
  const pending = client.get("/api/stores", { signal: controller.signal });
  controller.abort();
  await assert.rejects(pending, (error: unknown) => error instanceof DOMException && error.name === "AbortError");
});

test("reports malformed successful JSON and network failures distinctly", async () => {
  const malformed = createApiClient({
    origin,
    fetcher: async () => new Response("{broken", { headers: { "content-type": "application/json" } })
  });
  await assert.rejects(malformed.get("/api/stores"), (error: unknown) => error instanceof ApiClientError && error.kind === "invalid-response");

  const network = createApiClient({ origin, fetcher: async () => { throw new TypeError("offline"); } });
  await assert.rejects(network.get("/api/stores"), (error: unknown) => error instanceof ApiClientError && error.kind === "network");
});

function recordingClient(responses: Response[]) {
  const calls: string[] = [];
  const client = createApiClient({
    origin,
    fetcher: async (url, init) => {
      calls.push(`${init?.method} ${String(url)}`);
      return responses[calls.length - 1];
    }
  });
  return { client, calls };
}

for (const status of [201, 204]) {
  test(`post follows Location after ${status} and returns the entity`, async () => {
    // The server may name an internal host; only path and query are used.
    const { client, calls } = recordingClient([
      new Response(null, { status, headers: { location: "http://backend:8080/api/admin/products/7?storeCode=demo" } }),
      jsonResponse(200, { id: 7 })
    ]);

    assert.deepEqual(await client.post("/api/admin/products", { id: 7 }), { id: 7 });
    assert.deepEqual(calls, [`POST ${origin}/api/admin/products`, `GET ${origin}/api/admin/products/7?storeCode=demo`]);
  });
}

test("post returns the JSON body of an older server or an action endpoint without a second request", async () => {
  const { client, calls } = recordingClient([jsonResponse(200, { id: "region-1" })]);

  assert.deepEqual(await client.post("/api/regions", {}), { id: "region-1" });
  assert.equal(calls.length, 1);
});

test("a known error code gives the German table text and keeps the kind", async () => {
  const client = createApiClient({
    origin,
    fetcher: async () => jsonResponse(409, { status: 409, error: "Duplicate key", code: "DUPLICATE" })
  });
  await assert.rejects(client.post("/api/regions", {}), (error: unknown) => {
    assert.ok(error instanceof ApiClientError);
    assert.equal(error.kind, "conflict");
    assert.equal(error.code, "DUPLICATE");
    assert.equal(error.message, "Ein Datensatz mit diesen Angaben existiert bereits.");
    return true;
  });
});

test("a server error shows the reference id and no backend text", async () => {
  const id = "00000000-0000-4000-8000-000000000000";
  const client = createApiClient({
    origin,
    fetcher: async () => jsonResponse(500, { status: 500, error: "secret", code: "INTERNAL_ERROR", correlationId: id })
  });
  await assert.rejects(client.get("/api/x"), (error: unknown) => {
    assert.ok(error instanceof ApiClientError);
    assert.equal(error.correlationId, id);
    assert.ok(error.message.includes("Der Server hat einen Fehler gemeldet") && error.message.includes(`Referenz: ${id}`));
    assert.ok(!error.message.includes("secret"));
    return true;
  });
});

test("an unknown code or an old body keeps the backend text, violations still give field errors", async () => {
  const fetcher = (body: unknown) => async () => jsonResponse(400, body);
  const old = createApiClient({ origin, fetcher: fetcher({ error: "Eingaben ungültig" }) });
  await assert.rejects(old.get("/api/x"), { message: "Eingaben ungültig" });
  const unknown = createApiClient({ origin, fetcher: fetcher({ error: "Neu", code: "SOMETHING_NEW", constructor: 1 }) });
  await assert.rejects(unknown.get("/api/x"), { message: "Neu", code: "SOMETHING_NEW" });
  const proto = createApiClient({ origin, fetcher: fetcher({ error: "Proto", code: "constructor" }) });
  await assert.rejects(proto.get("/api/x"), { message: "Proto" });
  const violations = createApiClient({
    origin,
    fetcher: fetcher({ code: "VALIDATION_FAILED", violations: [{ field: "name", message: "darf nicht leer sein" }] })
  });
  await assert.rejects(violations.get("/api/x"), (error: unknown) => {
    assert.ok(error instanceof ApiClientError);
    assert.equal(error.message, "Bitte prüfen Sie die Eingaben.");
    assert.deepEqual(error.fieldErrors, { name: ["darf nicht leer sein"] });
    return true;
  });
});

test("reports a login redirect as an expired session, not as a network error", async () => {
  let notified = 0;
  let sent: RequestInit | undefined;
  // Browsers answer `redirect: "manual"` with an opaque response of status 0.
  const opaque = { type: "opaqueredirect", status: 0, ok: false } as Response;
  for (const response of [opaque, new Response(null, { status: 302, headers: { location: "https://login.example/" } })]) {
    const client = createApiClient({
      origin,
      fetcher: async (_url, init) => { sent = init; return response; },
      onUnauthorized: () => notified++
    });
    await assert.rejects(client.get("/api/admin/stores"), (error: unknown) => {
      assert.ok(error instanceof ApiClientError);
      assert.equal(error.kind, "unauthorized");
      assert.equal(error.status, null);
      assert.equal(error.message, SESSION_REDIRECT_MESSAGE);
      return true;
    });
    assert.equal(sent?.redirect, "manual");
  }
  assert.equal(notified, 2);
});
