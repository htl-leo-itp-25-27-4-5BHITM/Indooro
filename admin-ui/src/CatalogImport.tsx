import { useState, type FormEvent } from "react";
import { DataTable } from "./DataTable";
import type { ApiClient } from "./api/client";
import { countNoun, describeError, formatNumber } from "./PageState";
import { confirmDialog } from "./ConfirmDialog";

/** Only the category import is parsed here; the product import is the CSV flow in `ProductCsvImport.tsx`. */
export type CatalogImportKind = "category";
export interface CatalogImportRow {
  row: number;
  item: unknown;
  errors: string[];
}
export interface CatalogImportReview {
  rows: CatalogImportRow[];
  total: number;
  valid: number;
  invalid: number;
}

export function parseCatalogImportText(text: string): CatalogImportRow[] {
  const trimmed = text.trim();
  if (!trimmed) return [];
  if (trimmed.startsWith("[")) {
    let value: unknown;
    try { value = JSON.parse(trimmed); }
    catch { throw new Error("JSON-Array ist ungültig. Prüfen Sie Klammern, Kommas und Anführungszeichen."); }
    if (!Array.isArray(value)) throw new Error("JSON muss ein Array enthalten.");
    return value.map((item, index) => ({ row: index + 1, item, errors: [] }));
  }
  return trimmed.split(/\r?\n/).flatMap<CatalogImportRow>((line, index) => {
    if (!line.trim()) return [];
    try { return [{ row: index + 1, item: JSON.parse(line), errors: [] }]; }
    catch {
      return [{ row: index + 1, item: line, errors: [`Zeile ${index + 1} ist kein gültiges JSON.`] }];
    }
  });
}

/** `existingKeys` are keys that must not be written again (create-only import); they become row errors. */
export function reviewCatalogImport(_kind: CatalogImportKind, rows: CatalogImportRow[], existingKeys?: ReadonlySet<string>): CatalogImportReview {
  const keyField = "categoryCode";
  const seen = new Set<string>();
  const reviewed = rows.map((row) => {
    const errors = [...row.errors];
    const item = row.item;
    if (!item || typeof item !== "object" || Array.isArray(item)) {
      if (!errors.length) errors.push("Jeder Datensatz muss ein JSON-Objekt sein.");
      return { ...row, errors };
    }
    const value = item as Record<string, unknown>;
    const code = value.categoryCode;
    if (!Number.isInteger(code) || Number(code) < 1 || Number(code) > 999) errors.push("Der Kategorie-Code (categoryCode) muss eine Ganzzahl zwischen 1 und 999 sein.");
    if (typeof value.categoryName !== "string" || !value.categoryName.trim()) errors.push("Der Kategoriename (categoryName) fehlt.");
    if (typeof value.categoryName === "string" && value.categoryName.trim().length > 180) errors.push("Der Kategoriename (categoryName) darf höchstens 180 Zeichen lang sein.");
    const key = value[keyField];
    if (key != null && String(key).trim()) {
      const normalizedKey = String(key).trim();
      if (seen.has(normalizedKey)) errors.push(`Der Kategorie-Code ${normalizedKey} kommt mehrfach in der Eingabe vor.`);
      seen.add(normalizedKey);
      if (existingKeys?.has(normalizedKey)) errors.push(`Der Kategorie-Code ${normalizedKey} ist schon vergeben und wird nicht überschrieben.`);
    }
    return { ...row, errors };
  });
  return {
    rows: reviewed,
    total: reviewed.length,
    valid: reviewed.filter((row) => row.errors.length === 0).length,
    invalid: reviewed.filter((row) => row.errors.length > 0).length
  };
}

export const CATEGORY_IMPORT_LIMIT = 500;
const CATEGORY_BULK_PATH = "/api/categories/bulk";

export interface CategoryBulkRow { row: number; id: string; status: "saved" | "failed" | "unknown"; reason?: string | null }
export interface CategoryBulkResult { count: number; saved: number; failed: number; unknown: number; rows: CategoryBulkRow[] }

/** Items sent to the bulk endpoint: only valid rows, names trimmed. `sent[i]` is the source row of bulk row i + 1. */
export function categoryBulkPayload(review: CatalogImportReview): { sent: CatalogImportRow[]; body: { categoryCode: number; categoryName: string }[] } {
  const sent = review.rows.filter((row) => row.errors.length === 0);
  const body = sent.map(({ item }) => {
    const value = item as { categoryCode: number; categoryName: string };
    return { categoryCode: value.categoryCode, categoryName: value.categoryName.trim() };
  });
  return { sent, body };
}

/** German outcome text, one line per failed or unknown row, with the row number of the pasted input. */
export function categoryImportOutcome(sent: CatalogImportRow[], result: CategoryBulkResult): { summary: string; problems: string[] } {
  const problems = (result.rows ?? []).filter((entry) => entry.status !== "saved").map((entry) => {
    const source = sent[entry.row - 1]?.row ?? entry.row;
    const what = entry.status === "failed" ? "nicht gespeichert" : "Ausgang unbekannt";
    return `Zeile ${source} (Kategorie ${entry.id}): ${what}${entry.reason ? ` – ${entry.reason}` : ""}`;
  });
  const parts = [`${result.saved} von ${result.count} Kategorien importiert`];
  if (result.failed) parts.push(`${result.failed} fehlgeschlagen`);
  if (result.unknown) parts.push(`${result.unknown} mit unbekanntem Ausgang (Liste prüfen, nicht blind wiederholen)`);
  return { summary: `${parts.join(", ")}.`, problems };
}

type CommitState =
  | { phase: "idle" }
  | { phase: "committing" }
  | { phase: "done"; summary: string; problems: string[] }
  | { phase: "error"; message: string };

/** Kategorieimport: parsen, Vorschau mit Zeilenfehlern, ausdrückliche Bestätigung, Commit über POST /api/categories/bulk. Produktimport läuft über ProductCsvImport. */
export function CatalogImportPanel({ kind, api, onImported }: { kind: "category"; api: ApiClient; onImported: () => void }) {
  const [source, setSource] = useState("");
  const [review, setReview] = useState<CatalogImportReview | null>(null);
  const [parseError, setParseError] = useState("");
  const [checking, setChecking] = useState(false);
  const [commit, setCommit] = useState<CommitState>({ phase: "idle" });
  const categoryExample = '[{"categoryCode":310,"categoryName":"Obst & Gemüse"}]';
  const parse = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    if (checking || commit.phase === "committing") return;
    setParseError("");
    setCommit({ phase: "idle" });
    setReview(null);
    let rows: CatalogImportRow[];
    try {
      rows = parseCatalogImportText(source);
      if (!rows.length) throw new Error("In der Eingabe wurden keine Datensätze gefunden.");
      if (rows.length > CATEGORY_IMPORT_LIMIT) throw new Error(`Pro Import sind höchstens ${formatNumber(CATEGORY_IMPORT_LIMIT)} Kategorien erlaubt.`);
    } catch (error) {
      setParseError(error instanceof Error ? error.message : "Die Eingabe konnte nicht gelesen werden.");
      return;
    }
    setChecking(true);
    try {
      // The bulk endpoint overwrites existing codes, so existing codes are checked against the fresh list and refused here.
      const existing = await api.get<{ categoryCode: number }[]>(`/api/categories?size=${CATEGORY_IMPORT_LIMIT}`);
      if (!Array.isArray(existing)) throw new Error("Die Antwort des Servers ist unvollständig.");
      setReview(reviewCatalogImport(kind, rows, new Set(existing.map((item) => String(item.categoryCode)))));
    } catch (error) {
      setParseError(`Vorhandene Kategorien konnten nicht geprüft werden. ${describeError(error, "Bitte versuchen Sie es erneut.")}`);
    } finally {
      setChecking(false);
    }
  };
  const commitImport = async () => {
    if (!review || commit.phase === "committing" || commit.phase === "done") return;
    const { sent, body } = categoryBulkPayload(review);
    if (!body.length) return;
    const skipped = !review.invalid ? "" : review.invalid === 1 ? "1 ungültige Zeile wird übersprungen." : `${formatNumber(review.invalid)} ungültige Zeilen werden übersprungen.`;
    if (!await confirmDialog({ title: `${countNoun(body.length, "Kategorie", "Kategorien")} anlegen?`, body: `${skipped} Diese Aktion kann nicht rückgängig gemacht werden.`.trim(), confirmLabel: "Anlegen", danger: true })) return;
    setCommit({ phase: "committing" });
    try {
      const result = await api.post<CategoryBulkResult>(CATEGORY_BULK_PATH, body);
      const outcome = categoryImportOutcome(sent, result);
      setCommit({ phase: "done", ...outcome });
    } catch (error) {
      setCommit({ phase: "error", message: `${describeError(error, "Import fehlgeschlagen.")} Ob die Kategorien angelegt wurden, ist unklar. Prüfen Sie die Kategorienliste, bevor Sie den Import wiederholen.` });
    }
    onImported();
  };
  const busy = checking || commit.phase === "committing";
  return <section className="catalog-import page-section" aria-labelledby={`${kind}-import-title`}>
    <div className="page-section-heading"><h2 id={`${kind}-import-title`}>Kategorien importieren</h2></div>
    <p className="help-text">Fügen Sie ein JSON-Array oder NDJSON ein. Zuerst wird nur geprüft; angelegt wird erst nach Ihrer Bestätigung. Vorhandene Codes werden nicht überschrieben.</p>
    <form onSubmit={(event) => void parse(event)}>
      <label htmlFor={`${kind}-import-source`}>JSON-Array oder NDJSON</label>
      <textarea id={`${kind}-import-source`} rows={6} value={source} onChange={(event) => setSource(event.currentTarget.value)} placeholder={categoryExample} />
      <button type="submit" className="primary" disabled={busy}>{checking ? "Prüft …" : "Eingabe prüfen"}</button>
    </form>
    {parseError && <p role="alert" className="notice error">Import konnte nicht geprüft werden: {parseError}</p>}
    {review && <div className="catalog-review" aria-live="polite">
      <h3>Prüfergebnis</h3>
      <p role="status">{countNoun(review.total, "Zeile", "Zeilen")} · {formatNumber(review.valid)} gültig · {formatNumber(review.invalid)} ungültig</p>
      <DataTable label="Importprüfungs-Tabelle"><thead><tr><th>Zeile</th><th>Status</th><th>Datensatz</th><th>Prüfung</th></tr></thead><tbody>
        {review.rows.map(({ row, item, errors }) => <tr key={row}>
          <td>{row}</td><td><span className={`status-pill ${errors.length ? "missing" : "ready"}`}>{errors.length ? "Ungültig" : "Gültig"}</span></td>
          <td><code className="cell-wrap">{JSON.stringify(item)}</code></td><td>{errors.length ? <ul>{errors.map((reason, index) => <li key={`${row}-${index}`}>{reason}</li>)}</ul> : "—"}</td>
        </tr>)}
      </tbody></DataTable>
      {commit.phase !== "done" && <button type="button" className="primary" disabled={busy || review.valid === 0} onClick={() => void commitImport()}>{commit.phase === "committing" ? "Importiert …" : review.valid ? `${countNoun(review.valid, "Kategorie", "Kategorien")} importieren` : "Keine gültigen Zeilen vorhanden"}</button>}
      {commit.phase === "done" && <div role="status" className="notice success-state"><p>{commit.summary}</p>{commit.problems.length > 0 && <ul>{commit.problems.map((problem) => <li key={problem}>{problem}</li>)}</ul>}</div>}
      {commit.phase === "error" && <p role="alert" className="notice error">{commit.message}</p>}
    </div>}
  </section>;
}
