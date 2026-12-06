// Starts the packaged Quarkus backend for the e2e suite. Configuration only through environment variables and
// -D flags; application.properties is never changed. Run through Playwright `webServer`.
import { spawn } from "node:child_process";
import { existsSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { resolve } from "node:path";

// The guard is TypeScript; the same rule is duplicated here only as a call into the tsx-loaded module.
const { assertDbHostAllowed } = await import("./guard.ts");

const adminUiDir = resolve(fileURLToPath(new URL("../../..", import.meta.url)));
const jar = process.env.E2E_BACKEND_JAR ?? resolve(adminUiDir, "../backend/indooro_server/target/opensearch-api-1.0.0-SNAPSHOT-runner.jar");

let dbHost;
try {
  dbHost = assertDbHostAllowed(process.env);
} catch (error) {
  console.error(`[e2e] ${error.message}`);
  process.exit(2);
}
if (!existsSync(jar)) {
  console.error(`[e2e] Backend jar not found: ${jar}. Build it with "mvn -B package -DskipTests" in backend/indooro_server or set E2E_BACKEND_JAR.`);
  process.exit(2);
}

const port = process.env.E2E_BACKEND_PORT ?? "8089";
const idpPort = process.env.E2E_IDP_PORT ?? "4191";
const osPort = process.env.E2E_OPENSEARCH_PORT ?? "9200";
const withOpenSearch = process.env.E2E_WITH_OPENSEARCH === "true";

const args = [
  "-Xmx512m",
  `-D%prod.opensearch.host=${process.env.E2E_OPENSEARCH_HOST ?? "127.0.0.1"}`,
  "-Dquarkus.flyway.placeholders.demoAccess=true",
  `-Dindooro.opensearch.startup-prepare.enabled=${withOpenSearch}`,
  "-jar",
  jar
];

const child = spawn("java", args, {
  stdio: ["ignore", "pipe", "pipe"],
  env: {
    ...process.env,
    QUARKUS_HTTP_PORT: port,
    QUARKUS_HTTP_HOST: "127.0.0.1",
    OIDC_AUTH_SERVER_URL: `http://127.0.0.1:${idpPort}/realms/indooro`,
    OIDC_CLIENT_SECRET: "e2e-only-not-a-secret",
    DB_HOST: dbHost,
    DB_PORT: process.env.E2E_DB_PORT ?? "5432",
    DB_NAME: process.env.E2E_DB_NAME ?? "indooro",
    DB_USERNAME: process.env.E2E_DB_USER ?? "indooro",
    DB_PASSWORD: process.env.E2E_DB_PASSWORD ?? "e2e-only",
    OPENSEARCH_PORT: osPort
  }
});

const tail = [];
const forward = (stream) => stream.on("data", (chunk) => {
  process.stdout.write(chunk);
  tail.push(...chunk.toString().split("\n"));
  if (tail.length > 200) tail.splice(0, tail.length - 200);
});
forward(child.stdout);
forward(child.stderr);
child.on("exit", (code, signal) => {
  if (code) console.error(`[e2e] backend exited with ${code}. Last log lines:\n${tail.slice(-40).join("\n")}`);
  process.exit(code ?? (signal ? 0 : 1));
});
for (const signal of ["SIGTERM", "SIGINT"]) process.on(signal, () => child.kill("SIGTERM"));
