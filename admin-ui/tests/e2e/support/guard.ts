/** Refuses database hosts that are not the local throwaway database. */
const LOCAL_HOSTS = ["127.0.0.1", "localhost"];

export function assertDbHostAllowed(source: NodeJS.ProcessEnv = process.env): string {
  const host = source.E2E_DB_HOST?.trim();
  if (!host) throw new Error("E2E_DB_HOST is not set. Point it at a throwaway PostgreSQL (for example 127.0.0.1).");
  const allowed = [...LOCAL_HOSTS, ...(source.E2E_ALLOWED_DB_HOSTS ?? "").split(",").map((entry) => entry.trim()).filter(Boolean)];
  if (!allowed.includes(host)) {
    throw new Error(`E2E_DB_HOST "${host}" is not allowed. Only 127.0.0.1 and localhost are accepted; add the host to E2E_ALLOWED_DB_HOSTS to override.`);
  }
  return host;
}
