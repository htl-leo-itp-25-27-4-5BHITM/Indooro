import { env } from "./env";
import { tokenFor, type DemoUser } from "./auth";

let counter = 0;

/** Run-unique code `E2E-<runid>-<n>`; the process id keeps parallel workers apart. */
export function uniqueCode(prefix = "E2E"): string {
  counter += 1;
  return `${prefix}-${env.runId}-${process.pid.toString(36)}${counter}`.toUpperCase();
}

export interface ApiResult<T = unknown> {
  status: number;
  location: string | null;
  body: T;
}

export async function call<T = unknown>(user: DemoUser | null, method: string, path: string, body?: unknown): Promise<ApiResult<T>> {
  const headers: Record<string, string> = {};
  if (user) headers.Authorization = `Bearer ${await tokenFor(user)}`;
  if (body !== undefined) headers["Content-Type"] = "application/json";
  const response = await fetch(`${env.backendUrl}${path}`, { method, headers, body: body === undefined ? undefined : JSON.stringify(body) });
  const text = await response.text();
  let parsed: unknown = text;
  try { parsed = text ? JSON.parse(text) : null; } catch { /* keep the text */ }
  return { status: response.status, location: response.headers.get("location"), body: parsed as T };
}

async function must<T>(result: ApiResult<T>, expected: number, what: string): Promise<ApiResult<T>> {
  if (result.status !== expected) throw new Error(`${what}: expected ${expected}, got ${result.status} ${JSON.stringify(result.body)}`);
  return result;
}

const idFromLocation = (location: string | null) => (location ?? "").split("/").pop() ?? "";

export interface StoreDetail {
  id: string;
  storeCode: string;
  name: string;
  street: string;
  zipCode: string;
  city: string;
  country: string;
  status: string;
  released: boolean;
  region: { id: string; code: string; name: string };
}

export async function createRegion(): Promise<{ id: string; code: string; name: string }> {
  const code = uniqueCode("R");
  const result = await must(await call("admin", "POST", "/api/regions", { code, name: `Region ${code}`, description: null }), 201, "create region");
  return { id: idFromLocation(result.location), code, name: `Region ${code}` };
}

export async function createStore(overrides: Record<string, unknown> = {}): Promise<StoreDetail> {
  const region = await createRegion();
  const code = uniqueCode("S");
  const request = { regionId: region.id, storeCode: code, name: `Store ${code}`, street: "Testweg 1", zipCode: "4020", city: "Linz", country: "AT", latitude: null, longitude: null, notes: null, ...overrides };
  const created = await must(await call("admin", "POST", "/api/stores", request), 201, "create store");
  return getStore(idFromLocation(created.location));
}

export async function getStore(id: string): Promise<StoreDetail> {
  return (await must(await call<StoreDetail>("admin", "GET", `/api/stores/${id}`), 200, "get store")).body;
}

export interface LayoutVersion { layoutId: string; versionNo: number; layoutName: string; status: string }

export async function listVersions(storeId: string): Promise<LayoutVersion[]> {
  return (await must(await call<LayoutVersion[]>("admin", "GET", `/api/stores/${storeId}/layout/versions`), 200, "list versions")).body;
}

export async function getVersion(storeId: string, layoutId: string): Promise<{ layout: { elements: Array<Record<string, unknown>> } }> {
  return (await must(await call<{ layout: { elements: Array<Record<string, unknown>> } }>("admin", "GET", `/api/stores/${storeId}/layout/versions/${layoutId}`), 200, "get version")).body;
}

/** Entrance plus one shelf `310/1`, the smallest layout the editor and the catalogue import accept. */
export function smallLayout() {
  return {
    shopName: "E2E Markt",
    gridSize: { width: 40, height: 60 },
    elements: [
      { id: 1, type: "entrance", x: 4, y: 0, width: 3, height: 1, label: "Haupteingang" },
      { id: 2, type: "shelf", x: 9, y: 8, width: 4, height: 8, category: "310/1", meter: 1, label: "Obst & Gemüse", color: "#4CAF50", rotation: 0, accessAngle: 90, productPositions: [] }
    ],
    navigationMetadata: { schema: "existing-v1", routeNodeIds: ["entrance-main", "fruit"] }
  };
}

export async function publishLayout(storeId: string, layout: unknown = smallLayout()): Promise<void> {
  await must(await call("admin", "POST", `/api/stores/${storeId}/layout/versions`, { layoutName: "E2E Layout", activate: true, layout }), 201, "publish layout");
}

/** Anonymous, as the mobile app calls it. */
export async function listMobileStores(): Promise<Array<{ id: string }>> {
  return (await must(await call<Array<{ id: string }>>(null, "GET", "/api/mobile/stores"), 200, "list mobile stores")).body;
}

export async function mobileCurrentLayout(storeId: string): Promise<{ layout: { elements: Array<Record<string, unknown>> } }> {
  return (await must(await call<{ layout: { elements: Array<Record<string, unknown>> } }>(null, "GET", `/api/mobile/stores/${storeId}/layout/current`), 200, "mobile layout")).body;
}

export async function listProducts(storeId: string): Promise<Array<Record<string, unknown>>> {
  const page = (await must(await call<{ content: Array<Record<string, unknown>> }>("admin", "GET", `/api/admin/products?storeId=${storeId}&page=0&size=100`), 200, "list products")).body;
  return page.content;
}

const STORE_MANAGER_SUBJECT = "33333333-3333-3333-3333-333333333333";

/**
 * The seed migrations scope the demo store manager to the store `SPAR-Leonding-001`, which a database without
 * dev data does not have, so the role would be denied everywhere. The global setup therefore points the active
 * store-manager assignment at a store of this run. Runs against one database must not overlap.
 */
export async function scopeStoreManagerToNewStore(): Promise<StoreDetail> {
  const listed = await must(await call<unknown>("admin", "GET", "/api/admin/access-assignments"), 200, "list access assignments");
  const rows = (Array.isArray(listed.body) ? listed.body : ((listed.body as { content?: unknown[] }).content ?? [])) as Array<{ id: string; keycloakSubject: string; status: string }>;
  for (const row of rows.filter((entry) => entry.keycloakSubject === STORE_MANAGER_SUBJECT && entry.status === "ACTIVE")) {
    await must(await call("admin", "PATCH", `/api/admin/access-assignments/${row.id}/deactivate`), 200, "deactivate store manager assignment");
  }
  const store = await createStore();
  await must(await call("admin", "POST", "/api/admin/access-assignments", {
    keycloakSubject: STORE_MANAGER_SUBJECT, username: "indooro-store", email: null, role: "store-manager", regionId: null, storeId: store.id
  }), 201, "create store manager assignment");
  return store;
}
