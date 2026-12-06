import type { Browser, BrowserContext } from "@playwright/test";
import { env } from "./env";

export type DemoUser = "admin" | "region" | "store";

/** Asks the mock provider for a short-lived access token of a seeded demo identity. */
export async function tokenFor(user: DemoUser): Promise<string> {
  const response = await fetch(`${env.idpUrl}/e2e/token?user=${user}`, { method: "POST" });
  if (!response.ok) throw new Error(`mock idp refused user ${user}: ${response.status}`);
  return ((await response.json()) as { accessToken: string }).accessToken;
}

/**
 * Browser context whose requests all carry the bearer token. The hybrid OIDC mechanism of the backend treats a
 * bearer request as service flow, so the HTML navigation is not redirected to the login page (task 0.4 spike).
 */
export async function authedContext(browser: Browser, user: DemoUser): Promise<BrowserContext> {
  return browser.newContext({
    baseURL: env.backendUrl,
    locale: "de-AT",
    extraHTTPHeaders: { Authorization: `Bearer ${await tokenFor(user)}` }
  });
}
