import { env } from "./env";
import { tokenFor } from "./auth";
import { call, scopeStoreManagerToNewStore } from "./api";

/** Fails before any spec when the seeded demo identities are not active in the database. */
export default async function globalSetup(): Promise<void> {
  const token = await tokenFor("admin");
  const response = await fetch(`${env.backendUrl}/api/admin/me`, { headers: { Authorization: `Bearer ${token}` } });
  if (response.status === 403) throw new Error("demoAccess placeholder not active: GET /api/admin/me answered 403 for the demo admin.");
  if (!response.ok) throw new Error(`GET /api/admin/me answered ${response.status}`);
  const me = (await response.json()) as { role?: string };
  if (me.role !== "admin") throw new Error(`expected role admin for the demo admin, got ${me.role}`);
  // Workers started after this inherit the variable.
  const managed = await scopeStoreManagerToNewStore();
  process.env.E2E_STORE_MANAGER_STORE_ID = managed.id;
  const manager = await call<{ role?: string }>("store", "GET", "/api/admin/me");
  if (manager.status !== 200 || manager.body.role !== "store-manager") throw new Error(`demo store manager is not usable: /api/admin/me answered ${manager.status}`);
}
