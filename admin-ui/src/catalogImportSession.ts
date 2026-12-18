/**
 * Client und reine Hilfsfunktionen der serverseitigen Katalog-Import-Sitzungen
 * (POST/GET /api/stores/{storeId}/catalog/import-sessions, Apply, Rollback).
 * Ohne React: Pfade, Tab-Zählung, Bestätigungs-Check, Fehlertexte und der Polling-Helfer sind einzeln testbar.
 */
import { ApiClientError, type ApiClient } from "./api/client";
import type { ApiSchemas } from "./api/types";

export type ImportSession = ApiSchemas["CatalogImportSessionResponse"];
export type ImportSessionRow = ApiSchemas["CatalogImportRowResponse"];
export type ImportRowPage = ApiSchemas["CatalogImportRowPage"];
export type ImportSummary = ApiSchemas["ImportSummary"];
export type ImportAction = ImportSessionRow["action"];
export type ImportSessionStatus = ImportSession["status"];
export type ImportApplyRequest = ApiSchemas["ApplyRequest"];

/** Eine normalisierte Zeile für den Server. `id` nur, wenn die Datei eine Id enthält. */
export interface SessionInputRow {
  line: number;
  id?: string;
  name: string;
  price?: number;
  layoutCode: string;
  regalLabel?: string;
  productKey?: string;
}

/** German label of what a CHANGED row changes (key adopted, shelf moved, other fields). */
export function changeLabels(row: Pick<ImportSessionRow, "changedFields" | "before">): string[] {
  const fields = row.changedFields ?? [];
  const labels: string[] = [];
  if (fields.includes("productKey")) labels.push(row.before?.productKey ? "Schlüssel geändert" : "Schlüssel übernommen");
  if (fields.includes("layoutCode")) labels.push("Regal geändert");
  if (fields.includes("name")) labels.push("Name");
  if (fields.includes("price")) labels.push("Preis");
  return labels;
}

export const TABS: ReadonlyArray<{ action: ImportAction; label: string }> = [
  { action: "NEW", label: "Neu" },
  { action: "CHANGED", label: "Geändert" },
  { action: "UNCHANGED", label: "Unverändert" },
  { action: "MISSING", label: "Fehlt im Import" },
  { action: "REJECTED", label: "Abgelehnt" }
];

export const POLL_INTERVAL_MS = 1000;
export const ROW_PAGE_SIZE = 50;
const TERMINAL: ReadonlySet<ImportSessionStatus> = new Set<ImportSessionStatus>([
  "APPLIED", "APPLY_PARTIAL", "STALE", "ROLLED_BACK", "DISCARDED", "EXPIRED"
]);

export const sessionsPath = (storeId: string): string => `/api/stores/${encodeURIComponent(storeId)}/catalog/import-sessions`;
export const sessionPath = (storeId: string, sessionId: string): string => `${sessionsPath(storeId)}/${encodeURIComponent(sessionId)}`;

export function rowsPath(storeId: string, sessionId: string, action: ImportAction, page: number, size = ROW_PAGE_SIZE): string {
  const params = new URLSearchParams({ action, page: String(page), size: String(size) });
  return `${sessionPath(storeId, sessionId)}/rows?${params.toString()}`;
}

export function createSession(api: ApiClient, storeId: string, input: { fileName: string; rows: SessionInputRow[]; removeMissing?: boolean; skipRejected?: boolean }, key: string): Promise<ImportSession> {
  return api.post<ImportSession>(sessionsPath(storeId), {
    fileName: input.fileName,
    rows: input.rows,
    options: { removeMissing: input.removeMissing ?? false, skipRejected: input.skipRejected ?? false }
  }, { headers: { "Idempotency-Key": key } });
}

export const getSession = (api: ApiClient, storeId: string, sessionId: string, signal?: AbortSignal): Promise<ImportSession> =>
  api.get<ImportSession>(sessionPath(storeId, sessionId), { signal });

export const listSessions = (api: ApiClient, storeId: string): Promise<ImportSession[]> =>
  api.get<ImportSession[]>(sessionsPath(storeId));

export const fetchRows = (api: ApiClient, storeId: string, sessionId: string, action: ImportAction, page: number): Promise<ImportRowPage> =>
  api.get<ImportRowPage>(rowsPath(storeId, sessionId, action, page));

export const applySession = (api: ApiClient, storeId: string, sessionId: string, request: ImportApplyRequest): Promise<ImportSession> =>
  api.post<ImportSession>(`${sessionPath(storeId, sessionId)}/apply`, request);

export const rollbackSession = (api: ApiClient, storeId: string, sessionId: string): Promise<ImportSession> =>
  api.post<ImportSession>(`${sessionPath(storeId, sessionId)}/rollback`, {});

export const discardSession = (api: ApiClient, storeId: string, sessionId: string): Promise<void> =>
  api.delete<void>(sessionPath(storeId, sessionId));

export function isTerminal(status: ImportSessionStatus): boolean {
  return TERMINAL.has(status);
}

/** Anzahl je Tab aus der Zusammenfassung; fehlende Zusammenfassung ergibt 0. */
export function tabCounts(summary: ImportSummary | undefined): Record<ImportAction, number> {
  return {
    NEW: summary?.new ?? 0,
    CHANGED: summary?.changed ?? 0,
    UNCHANGED: summary?.unchanged ?? 0,
    MISSING: summary?.missing ?? 0,
    REJECTED: summary?.rejected ?? 0
  };
}

export interface ApplyChoice {
  removeMissing: boolean;
  skipRejected: boolean;
  /** Eingetippte Bestätigung der Zahl zu entfernender Produkte (Text, wie eingegeben). */
  removalConfirmation: string;
  massRemovalConfirmed: boolean;
}

/** Mehr als die Hälfte des Sortiments (Server: 50 %). */
export function isMassRemoval(summary: ImportSummary | undefined, baseCount: number): boolean {
  const missing = summary?.missing ?? 0;
  return baseCount > 0 && missing > baseCount * 0.5;
}

/** Bestätigungen für den Apply-Aufruf: confirmChanged/confirmRemoved stammen immer aus der angezeigten Vorschau. */
export function buildApplyRequest(summary: ImportSummary | undefined, choice: ApplyChoice): ImportApplyRequest {
  const counts = tabCounts(summary);
  const request: ImportApplyRequest = {
    removeMissing: choice.removeMissing,
    skipRejected: choice.skipRejected,
    confirmChanged: counts.CHANGED
  };
  if (choice.removeMissing) {
    request.confirmRemoved = counts.MISSING;
    request.confirmMassRemoval = choice.massRemovalConfirmed;
  }
  return request;
}

/** Ob der Button "Anwenden" freigegeben ist: Abgelehnte brauchen "überspringen", Entfernen die getippte Zahl. */
export function canApply(session: ImportSession | null, choice: ApplyChoice, baseCount: number): boolean {
  if (!session || session.status !== "OPEN") return false;
  const counts = tabCounts(session.summary);
  if (counts.REJECTED > 0 && !choice.skipRejected) return false;
  if (counts.NEW + counts.CHANGED === 0 && !(choice.removeMissing && counts.MISSING > 0)) return false;
  if (choice.removeMissing && counts.MISSING > 0) {
    if (choice.removalConfirmation.trim() !== String(counts.MISSING)) return false;
    if (isMassRemoval(session.summary, baseCount) && !choice.massRemovalConfirmed) return false;
  }
  return true;
}

const CODE_TEXT: Record<string, string> = {
  SESSION_STALE: "Der Store wurde seit der Vorschau geändert. Gleichen Sie die Datei bitte erneut ab.",
  SESSION_EXPIRED: "Die Vorschau ist abgelaufen. Bitte die Datei erneut abgleichen.",
  NO_ACTIVE_LAYOUT: "Der Store hat kein aktives Layout. Veröffentlichen Sie zuerst ein Layout.",
  CATALOG_TOO_LARGE: "Der Store hat mehr als 10.000 Produkte. Der Abgleich ist nicht möglich.",
  STORE_LOCKED: "Das Sortiment wird gerade geändert. Bitte versuchen Sie es in einem Moment erneut.",
  APPLY_IN_PROGRESS: "Für diesen Store läuft bereits ein Import.",
  CONFIRMATION_MISMATCH: "Die Bestätigung passt nicht zur Vorschau. Bitte die Seite neu laden.",
  REJECTED_ROWS_PRESENT: "Es gibt abgelehnte Zeilen. Bitte beheben oder „Abgelehnte überspringen“ wählen.",
  MASS_REMOVAL_UNCONFIRMED: "Mehr als die Hälfte des Sortiments würde entfernt. Bitte ausdrücklich bestätigen.",
  NOT_NEWEST_SESSION: "Nur der zuletzt angewendete Import kann rückgängig gemacht werden.",
  SESSION_NOT_ROLLBACKABLE: "Dieser Import kann nicht rückgängig gemacht werden.",
  TOO_MANY_ROWS: "Zu viele Zeilen: höchstens 10.000 pro Import.",
  PAYLOAD_TOO_LARGE: "Die Datei ist zu groß (höchstens 8 MiB)."
};

/** "CODE: Text" des Servers in einen deutschen Hinweis übersetzen; unbekannte Codes behalten den Servertext. */
export function sessionErrorText(error: unknown): string {
  if (error instanceof ApiClientError) {
    if (error.kind === "unauthorized" || error.kind === "forbidden" || error.kind === "network") return error.message;
    const match = /^([A-Z][A-Z_]+): ?(.*)$/s.exec(error.message);
    if (match) return CODE_TEXT[match[1]] ?? (match[2] || error.message);
    return error.message;
  }
  return error instanceof Error ? error.message : "Unbekannter Fehler.";
}

export interface PollOptions {
  signal: AbortSignal;
  intervalMs?: number;
  onUpdate: (session: ImportSession) => void;
  /** Nur für Tests: Zeitgeber. */
  sleep?: (ms: number, signal: AbortSignal) => Promise<void>;
}

function defaultSleep(ms: number, signal: AbortSignal): Promise<void> {
  return new Promise((resolve) => {
    if (signal.aborted) return resolve();
    const timer = setTimeout(() => { signal.removeEventListener("abort", onAbort); resolve(); }, ms);
    const onAbort = () => { clearTimeout(timer); resolve(); };
    signal.addEventListener("abort", onAbort, { once: true });
  });
}

/**
 * Fragt die Sitzung im Sekundentakt ab, bis ein Endstatus erreicht ist oder `signal` abbricht (Unmount).
 * Liefert die letzte Sitzung bzw. null bei Abbruch. Fehler der Abfrage beenden das Polling und werden geworfen.
 */
export async function pollSession(
  load: (signal: AbortSignal) => Promise<ImportSession>,
  options: PollOptions
): Promise<ImportSession | null> {
  const sleep = options.sleep ?? defaultSleep;
  const interval = options.intervalMs ?? POLL_INTERVAL_MS;
  while (!options.signal.aborted) {
    const session = await load(options.signal);
    if (options.signal.aborted) return null;
    options.onUpdate(session);
    if (isTerminal(session.status)) return session;
    await sleep(interval, options.signal);
  }
  return null;
}

/** Fortschritt 0..100 aus dem Server-Zähler (saved+failed+unknown von total). */
export function progressPercent(progress: ImportSession["progress"]): number {
  const total = progress?.total ?? 0;
  if (!total) return 0;
  const done = (progress?.saved ?? 0) + (progress?.failed ?? 0) + (progress?.unknown ?? 0);
  return Math.min(100, Math.round((done / total) * 100));
}

/** Nur die zuletzt angewendete Sitzung kann zurückgenommen werden. */
export function newestApplied(sessions: ImportSession[]): ImportSession | null {
  const applied = sessions.filter((session) => session.appliedAt && (session.status === "APPLIED" || session.status === "APPLY_PARTIAL"));
  if (applied.length === 0) return null;
  return applied.reduce((best, current) => (current.appliedAt! > best.appliedAt! ? current : best));
}
