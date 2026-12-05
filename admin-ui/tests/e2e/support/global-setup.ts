import { env } from "./env";
import { tokenFor } from "./auth";

/** Fails before any spec when the seeded demo identities are not active in the database. */
export default async function globalSetup(): Promise<void> {
  const token = await tokenFor("admin");
  const response = await fetch(`${env.backendUrl}/api/admin/me`, { headers: { Authorization: `Bearer ${token}` } });
  if (response.status === 403) throw new Error("demoAccess placeholder not active: GET /api/admin/me answered 403 for the demo admin.");
  if (!response.ok) throw new Error(`GET /api/admin/me answered ${response.status}`);
  const me = (await response.json()) as { role?: string };
  if (me.role !== "admin") throw new Error(`expected role admin for the demo admin, got ${me.role}`);
}
