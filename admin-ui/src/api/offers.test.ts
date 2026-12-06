import assert from "node:assert/strict";
import test from "node:test";
import { ApiClientError, createApiClient } from "./client";
import { createOffer, fetchOffers, offersPath, updateOffer, withdrawOffer } from "./offers";

const origin = "https://indooro.example";
const STORE = "11111111-1111-1111-1111-111111111111";
const OFFER = "22222222-2222-2222-2222-222222222222";

interface Seen { url: string; method: string; body: unknown }

function clientWith(status: number, payload: unknown, seen: Seen[], headers: Record<string, string> = {}) {
  return createApiClient({
    origin,
    fetcher: async (url, init) => {
      seen.push({ url: String(url), method: init?.method ?? "GET", body: init?.body ? JSON.parse(String(init.body)) : undefined });
      return new Response(payload === undefined ? null : JSON.stringify(payload), { status, headers: { "content-type": "application/json", ...headers } });
    }
  });
}

const request = { productId: 17, label: "Wochenangebot", offerPrice: "1.49", validFrom: "2026-12-07", validTo: "2026-12-13", placementLayoutCode: null, routeStop: false };

test("list builds state, page and size", async () => {
  const seen: Seen[] = [];
  await fetchOffers(clientWith(200, { content: [], page: 1, size: 50, totalElements: 0 }, seen), STORE, "upcoming", 1);
  assert.equal(seen[0].url, `${origin}/api/stores/${STORE}/offers?state=upcoming&page=1&size=50`);
  assert.equal(seen[0].method, "GET");
  assert.equal(offersPath("a b"), "/api/stores/a%20b/offers?state=all&page=0&size=50");
});

test("create posts the request and returns the body of the 201", async () => {
  const seen: Seen[] = [];
  const result = await createOffer(clientWith(201, { id: OFFER, state: "VALID" }, seen, { location: `/api/stores/${STORE}/offers/${OFFER}` }), STORE, request);
  assert.equal(seen.length, 1);
  assert.equal(seen[0].method, "POST");
  assert.deepEqual(seen[0].body, request);
  assert.equal(result.id, OFFER);
});

test("update puts to the offer path", async () => {
  const seen: Seen[] = [];
  await updateOffer(clientWith(200, { id: OFFER }, seen), STORE, OFFER, request);
  assert.equal(seen[0].url, `${origin}/api/stores/${STORE}/offers/${OFFER}`);
  assert.equal(seen[0].method, "PUT");
});

test("withdraw posts an empty object to the withdraw path", async () => {
  const seen: Seen[] = [];
  await withdrawOffer(clientWith(200, { id: OFFER, status: "WITHDRAWN" }, seen), STORE, OFFER);
  assert.equal(seen[0].url, `${origin}/api/stores/${STORE}/offers/${OFFER}/withdraw`);
  assert.equal(seen[0].method, "POST");
  assert.deepEqual(seen[0].body, {});
});

test("errors keep status, reason code and backend message", async () => {
  const seen: Seen[] = [];
  const overlap = { status: 409, error: "Für dieses Produkt gibt es bereits ein Angebot im Zeitraum 2026-12-07 bis 2026-12-13 (Angebot x).", code: "OFFER_OVERLAP" };
  await assert.rejects(createOffer(clientWith(409, overlap, seen), STORE, request), (error: unknown) => {
    assert.ok(error instanceof ApiClientError);
    assert.equal(error.kind, "conflict");
    assert.equal(error.code, "OFFER_OVERLAP");
    assert.match(error.message, /2026-12-07 bis 2026-12-13/);
    return true;
  });
  await assert.rejects(createOffer(clientWith(400, { status: 400, error: "x", code: "OFFER_PERIOD_INVALID" }, seen), STORE, request), (error: unknown) => {
    assert.ok(error instanceof ApiClientError);
    assert.equal(error.kind, "validation");
    assert.equal(error.code, "OFFER_PERIOD_INVALID");
    return true;
  });
  await assert.rejects(withdrawOffer(clientWith(404, { status: 404, error: "Angebot nicht gefunden." }, seen), STORE, OFFER), (error: unknown) => error instanceof ApiClientError && error.status === 404);
});
