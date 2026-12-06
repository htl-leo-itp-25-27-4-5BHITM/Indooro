import { defineConfig } from "@playwright/test";
import { assertDbHostAllowed } from "./tests/e2e/support/guard";

// End-to-end suite against the real backend (see README, "End-to-end tests"). Separate from playwright.config.ts
// so the mocked projects stay untouched. Refuses foreign databases before anything is started (`--list` needs none).
if (!process.argv.includes("--list")) assertDbHostAllowed(process.env);

// Workers inherit the environment, so every worker sees the same run id.
process.env.E2E_RUN_ID ??= Date.now().toString(36);
const backendPort = process.env.E2E_BACKEND_PORT ?? "8089";
const idpPort = process.env.E2E_IDP_PORT ?? "4191";

export default defineConfig({
  testDir: "tests/e2e",
  testMatch: "**/*.spec.ts",
  timeout: 60_000,
  expect: { timeout: 10_000 },
  fullyParallel: false,
  workers: process.env.CI ? 2 : 1,
  reporter: process.env.CI ? [["list"], ["html", { open: "never" }]] : "list",
  globalSetup: "./tests/e2e/support/global-setup.ts",
  projects: [
    { name: "e2e", testIgnore: "**/catalog-import.spec.ts" },
    { name: "e2e-catalog", testMatch: "**/catalog-import.spec.ts" }
  ],
  use: {
    baseURL: `http://127.0.0.1:${backendPort}`,
    browserName: "chromium",
    locale: "de-AT",
    trace: "retain-on-failure",
    // Optional: use a preinstalled Chromium when the pinned Playwright browser is not downloaded.
    ...(process.env.E2E_CHROMIUM_PATH ? { launchOptions: { executablePath: process.env.E2E_CHROMIUM_PATH } } : {})
  },
  webServer: [
    {
      command: "node tests/e2e/support/mock-idp.mjs",
      url: `http://127.0.0.1:${idpPort}/realms/indooro/.well-known/openid-configuration`,
      env: { E2E_IDP_PORT: idpPort },
      timeout: 30_000,
      reuseExistingServer: false
    },
    {
      command: "node --import tsx tests/e2e/support/start-backend.mjs",
      url: `http://127.0.0.1:${backendPort}/q/health/live`,
      timeout: 180_000,
      reuseExistingServer: false,
      stdout: "pipe",
      stderr: "pipe"
    }
  ]
});
