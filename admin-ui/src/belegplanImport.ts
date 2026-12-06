/**
 * Client und reine Hilfsfunktionen des Belegplan-PDF-Imports
 * (POST /api/stores/{storeId}/catalog/import-sessions/belegplan, GET .../belegplan-report).
 * Das PDF erzeugt eine normale Import-Sitzung; hier liegen nur Upload, Bericht und Hinweise.
 */
import { ApiClientError, type ApiClient } from "./api/client";
import type { ApiSchemas } from "./api/types";
import { sessionErrorText, sessionsPath, type ImportSession } from "./catalogImportSession";

export type ParseReport = ApiSchemas["ParseReport"];
export type BelegplanParseResponse = ApiSchemas["BelegplanParseResponse"];

export const MAX_PDF_BYTES = 10 * 1024 * 1024;
export const MAX_PRICES_BYTES = 256 * 1024;
/** Muss dem Server entsprechen (BelegplanImportService.BLOCKED_REASON). */
export const BLOCKED_REASON = "BELEGPLAN_UNPARSED_LINES";

export const belegplanPath = (storeId: string): string => `${sessionsPath(storeId)}/belegplan`;
export const reportPath = (storeId: string, sessionId: string): string => `${sessionsPath(storeId)}/${encodeURIComponent(sessionId)}/belegplan-report`;

/** Lädt das PDF (und die optionale Preisliste) hoch. Der Server legt eine OPEN-Sitzung an, es wird nichts geschrieben. */
export function uploadBelegplan(api: ApiClient, storeId: string, pdf: File, prices: File | null, signal?: AbortSignal): Promise<BelegplanParseResponse> {
  const form = new FormData();
  form.append("file", pdf, pdf.name);
  if (prices) form.append("prices", prices, prices.name);
  return api.request<BelegplanParseResponse>(belegplanPath(storeId), { method: "POST", body: form, signal });
}

export const getBelegplanReport = (api: ApiClient, storeId: string, sessionId: string): Promise<ParseReport> =>
  api.get<ParseReport>(reportPath(storeId, sessionId));

/** Vorab-Prüfung im Browser; der Server prüft erneut. Leerer String = in Ordnung. */
export function checkFiles(pdf: { name: string; size: number } | null, prices: { name: string; size: number } | null): string {
  if (!pdf) return "Bitte eine PDF-Datei wählen.";
  if (pdf.size === 0) return "Die PDF-Datei ist leer.";
  if (pdf.size > MAX_PDF_BYTES) return "Das PDF ist größer als 10 MB.";
  if (prices && prices.size > MAX_PRICES_BYTES) return "Die Preisliste ist größer als 256 KiB.";
  return "";
}

export interface ReportCounters {
  recognised: number;
  ignored: number;
  inconsistent: number;
  withoutHeader: number;
  duplicates: number;
  priceIssues: number;
}

export function reportCounters(report: ParseReport): ReportCounters {
  return {
    recognised: report.itemLines,
    ignored: report.unparsedItemLines,
    inconsistent: report.inconsistentItems,
    withoutHeader: report.itemsOutsideHeader,
    duplicates: report.duplicateLayoutCodes.reduce((sum, entry) => sum + entry.count, 0),
    priceIssues: report.priceListIssues.length
  };
}

/** Warnungen zum Bericht in Reihenfolge der Schwere; leer, wenn alles gelesen wurde. */
export function reportWarnings(report: ParseReport): string[] {
  const warnings: string[] = [];
  if (report.unparsedItemLines > 0) warnings.push(`${report.unparsedItemLines} Artikelzeilen konnten nicht gelesen werden und fehlen im Abgleich.`);
  if (report.itemsOutsideHeader > 0) warnings.push(`${report.itemsOutsideHeader} Artikel stehen vor der ersten Kopfzeile und werden abgelehnt.`);
  if (report.inconsistentItems > 0) warnings.push(`${report.inconsistentItems} Artikel passen nicht zu Kopfzeile oder Positionsmarke und werden abgelehnt.`);
  if (report.duplicateLayoutCodes.length > 0) warnings.push(`${report.duplicateLayoutCodes.length} Layout-Codes kommen mehrfach vor: ${report.duplicateLayoutCodes.map((entry) => `${entry.layoutCode} (${entry.count}×)`).join(", ")}.`);
  if (report.priceListIssues.length > 0) warnings.push(`${report.priceListIssues.length} Zeilen der Preisliste wurden ignoriert.`);
  return warnings;
}

/** Ob das Entfernen fehlender Produkte gesperrt ist (Server und Bericht stimmen überein). */
export function isRemovalBlocked(session: Pick<ImportSession, "options"> | null | undefined, report?: ParseReport | null): boolean {
  if (session?.options?.removeMissingBlockedReason) return true;
  return !!report && (report.unparsedItemLines > 0 || report.itemsOutsideHeader > 0);
}

export const REMOVAL_BLOCKED_TEXT = "Entfernen fehlender Produkte ist gesperrt, weil Zeilen des PDFs nicht gelesen werden konnten oder ohne Kopfzeile standen. Ohne Entfernen anwenden oder die Datei korrigieren.";

/** Regale, in denen fehlende Produkte bestimmt wurden, z. B. "Kategorie 310, Meter 2". */
export function scopeLabels(session: Pick<ImportSession, "options"> | null | undefined): string[] {
  return (session?.options?.missingScope ?? []).map((entry) => {
    const [category, meter] = entry.split("/");
    return `Kategorie ${category}, Meter ${meter}`;
  });
}

const BELEGPLAN_TEXT: Record<string, string> = {
  PDF_UNREADABLE: "Die Datei ist kein lesbares, unverschlüsseltes PDF.",
  PDF_NO_TEXT_LAYER: "Das PDF enthält keinen Text (vermutlich ein Scan). OCR wird nicht unterstützt.",
  BELEGPLAN_NO_ITEMS: "Im PDF wurde keine Artikelzeile gefunden. Ist es ein Belegplan im erwarteten Format?",
  TOO_MANY_ROWS: "Zu viele Artikel: höchstens 10.000 pro Import.",
  PRICES_TOO_LARGE: "Die Preisliste ist größer als 256 KiB.",
  PRICES_TOO_MANY_LINES: "Die Preisliste hat mehr als 10.000 Zeilen.",
  BELEGPLAN_UNPARSED_LINES: REMOVAL_BLOCKED_TEXT
};

/** Deutscher Hinweis zu einem Fehler des Belegplan-Uploads. */
export function belegplanErrorText(error: unknown): string {
  if (error instanceof ApiClientError && (error.kind === "validation" || error.kind === "conflict")) {
    const match = /^([A-Z][A-Z_]+): ?/.exec(error.message);
    if (match && BELEGPLAN_TEXT[match[1]]) return BELEGPLAN_TEXT[match[1]];
    if (/zu gross|zu viele Seiten/.test(error.message)) return error.message;
  }
  return sessionErrorText(error);
}

/** Der Bericht, den der Server einer abgelehnten Datei (BELEGPLAN_NO_ITEMS, PDF_NO_TEXT_LAYER) mitgibt. */
export function rejectionReport(error: unknown): ParseReport | null {
  if (!(error instanceof ApiClientError) || !error.payload || typeof error.payload !== "object") return null;
  const report = (error.payload as { report?: unknown }).report;
  if (!report || typeof report !== "object") return null;
  const candidate = report as Partial<ParseReport>;
  return typeof candidate.pages === "number" && Array.isArray(candidate.ignored) && Array.isArray(candidate.headers) ? candidate as ParseReport : null;
}

/** SHA-256 der Datei als Hex, dieselbe Zahl, die der Server in der Sitzung festhält. null, wenn der Browser es nicht kann. */
export async function sha256Hex(file: { arrayBuffer(): Promise<ArrayBuffer> }): Promise<string | null> {
  const subtle = globalThis.crypto?.subtle;
  if (!subtle) return null;
  const digest = await subtle.digest("SHA-256", await file.arrayBuffer());
  return Array.from(new Uint8Array(digest), (byte) => byte.toString(16).padStart(2, "0")).join("");
}
