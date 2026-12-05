import type { Page } from "@playwright/test";

export interface SessionCall { method: string; path: string; key: string; body: unknown }

export interface MockedSessions {
  calls: SessionCall[];
  /** Zustand der Sitzung; Tests dürfen ihn zwischen Schritten ändern. */
  state: { session: Record<string, unknown>; applyPolls: number };
}

const CREATED_AT = "2026-12-05T10:00:00Z";

export const SUMMARY_ALL = { rows: 12, new: 2, changed: 1, unchanged: 3, missing: 4, rejected: 2, reasons: { SHELF_NOT_FOUND: 2 }, fachReiheChecked: "format" };

export const ROWS: Record<string, unknown[]> = {
  NEW: [
    { rowNo: 1, sourceLine: 2, productId: 301, action: "NEW", payload: { id: 301, name: "Birne", price: 1.49, layoutCode: "420/1/1/2" }, applyStatus: "PENDING" },
    { rowNo: 2, sourceLine: 3, productId: 302, action: "NEW", payload: { id: 302, name: "Pflaume", price: 2.1, layoutCode: "310/1/2/1" }, applyStatus: "PENDING" }
  ],
  CHANGED: [
    { rowNo: 3, sourceLine: 4, productId: 101, action: "CHANGED", payload: { id: 101, name: "Apfel", price: 2.19, layoutCode: "310/1/1/1" },
      before: { id: 101, name: "Apfel", price: 1.99, layoutCode: "310/1/1/1" }, applyStatus: "PENDING" }
  ],
  UNCHANGED: [{ rowNo: 4, sourceLine: 5, productId: 102, action: "UNCHANGED", payload: { id: 102, name: "Banane", price: 1.1, layoutCode: "310/1/3/1" }, applyStatus: "PENDING" }],
  MISSING: [{ rowNo: 7, sourceLine: 0, productId: 201, action: "MISSING", before: { id: 201, name: "Alt", price: 0.99, layoutCode: "420/1/1/1" }, applyStatus: "PENDING" }],
  REJECTED: [
    { rowNo: 9, sourceLine: 10, action: "REJECTED", reasonCode: "SHELF_NOT_FOUND", reasonText: "Kein Regal 999/1 im aktiven Layout.", applyStatus: "PENDING" }
  ]
};

export function sessionJson(over: Record<string, unknown> = {}): Record<string, unknown> {
  return {
    id: "sess-1", storeId: "store-1", storeCode: "LINZ-01", status: "OPEN", fileName: "produkte.csv", summary: SUMMARY_ALL,
    options: { removeMissing: false, skipRejected: false }, createdAt: CREATED_AT, updatedAt: CREATED_AT, expiresAt: "2026-12-06T10:00:00Z", ...over
  };
}

/**
 * Zustandsbehafteter Mock der Import-Sitzungs-Endpunkte von store-1. Nach `apply` meldet GET zuerst APPLYING mit
 * halbem Fortschritt, dann APPLIED. `options.createReply` ersetzt die Antwort auf das Anlegen, `applyReply` die auf Apply.
 */
export async function mockImportSessions(page: Page, options: {
  summary?: Record<string, unknown>;
  createReply?: { status: number; json: unknown };
  applyReply?: { status: number; json: unknown };
  rollbackReply?: { status: number; json: unknown };
} = {}): Promise<MockedSessions> {
  const calls: SessionCall[] = [];
  const state: MockedSessions["state"] = { session: sessionJson(options.summary ? { summary: options.summary } : {}), applyPolls: 0 };
  await page.route(/\/api\/stores\/store-1\/catalog\/import-sessions/, async (route) => {
    const request = route.request();
    const url = new URL(request.url());
    const path = url.pathname + url.search;
    const method = request.method();
    const body = method === "POST" ? request.postDataJSON() : null;
    calls.push({ method, path, key: (await request.headerValue("idempotency-key")) ?? "", body });
    if (method === "POST" && url.pathname.endsWith("/import-sessions")) {
      const reply = options.createReply ?? { status: 201, json: state.session };
      return route.fulfill({ status: reply.status, json: reply.json });
    }
    if (method === "GET" && url.pathname.endsWith("/rows")) {
      const action = url.searchParams.get("action") ?? "NEW";
      const items = ROWS[action] ?? [];
      return route.fulfill({ json: { items, page: 0, size: 50, total: items.length } });
    }
    if (method === "POST" && url.pathname.endsWith("/apply")) {
      const reply = options.applyReply ?? { status: 202, json: { ...state.session, status: "APPLYING", progress: { total: 3, saved: 0, failed: 0, unknown: 0, pending: 3 } } };
      if (reply.status === 202) { state.session = reply.json as Record<string, unknown>; state.applyPolls = 0; }
      return route.fulfill({ status: reply.status, json: reply.json });
    }
    if (method === "POST" && url.pathname.endsWith("/rollback")) {
      const reply = options.rollbackReply ?? { status: 200, json: { ...state.session, status: "ROLLED_BACK", rollbackResult: { restored: 1, deleted: 2, skipped: [{ id: 101, reason: "Produkt wurde seit dem Import geändert." }] } } };
      return route.fulfill({ status: reply.status, json: reply.json });
    }
    if (method === "DELETE") return route.fulfill({ status: 204 });
    if (method === "GET") {
      if (state.session.status === "APPLYING") {
        state.applyPolls += 1;
        if (state.applyPolls >= 2) {
          state.session = { ...state.session, status: "APPLIED", appliedAt: CREATED_AT,
            progress: { total: 3, saved: 3, failed: 0, unknown: 0, pending: 0 },
            applyResult: { created: 2, updated: 1, removed: 0, unchanged: 3, rejectedSkipped: 2, failed: 0, unknown: 0, pending: 0, complete: true } };
        } else {
          state.session = { ...state.session, progress: { total: 3, saved: 1, failed: 0, unknown: 0, pending: 2 } };
        }
      }
      return route.fulfill({ json: state.session });
    }
    return route.fulfill({ status: 404, json: { error: "nicht gemockt" } });
  });
  return { calls, state };
}
