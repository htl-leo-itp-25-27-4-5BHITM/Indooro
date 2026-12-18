import { useState, type FormEvent } from "react";
import { DataTable } from "./DataTable";
import type { ApiClient } from "./api/client";
import { describeError } from "./PageState";

export type CatalogImportKind = "product" | "category";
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
    catch (error) { throw new Error(`JSON-Array ist ungültig: ${error instanceof Error ? error.message : "unbekannter Fehler"}`); }
    if (!Array.isArray(value)) throw new Error("JSON muss ein Array enthalten.");
    return value.map((item, index) => ({ row: index + 1, item, errors: [] }));
  }
  return trimmed.split(/\r?\n/).flatMap<CatalogImportRow>((line, index) => {
    if (!line.trim()) return [];
    try { return [{ row: index + 1, item: JSON.parse(line), errors: [] }]; }
    catch (error) {
      return [{ row: index + 1, item: line, errors: [`Zeile ${index + 1} ist kein gültiges JSON: ${error instanceof Error ? error.message : "unbekannter Fehler"}`] }];
    }
  });
}

/** `existingKeys` are keys that must not be written again (create-only import); they become row errors. */
export function reviewCatalogImport(kind: CatalogImportKind, rows: CatalogImportRow[], existingKeys?: ReadonlySet<string>): CatalogImportReview {
  const keyField = kind === "category" ? "categoryCode" : "id";
  const seen = new Set<string>();
  const reviewed = rows.map((row) => {
    const errors = [...row.errors];
    const item = row.item;
    if (!item || typeof item !== "object" || Array.isArray(item)) {
      if (!errors.length) errors.push("Datensatz muss ein JSON-Objekt sein.");
      return { ...row, errors };
    }
    const value = item as Record<string, unknown>;
    if (kind === "category") {
      const code = value.categoryCode;
      if (!Number.isInteger(code) || Number(code) < 1 || Number(code) > 999) errors.push("categoryCode muss eine Ganzzahl zwischen 1 und 999 sein.");
      if (typeof value.categoryName !== "string" || !value.categoryName.trim()) errors.push("categoryName ist erforderlich.");
      if (typeof value.categoryName === "string" && value.categoryName.trim().length > 180) errors.push("categoryName darf höchstens 180 Zeichen enthalten.");
    } else {
      if (!Number.isInteger(value.id) || Number(value.id) < 1) errors.push("Produkt-ID muss eine positive ganze Zahl sein.");
      if (typeof value.name !== "string" || !value.name.trim()) errors.push("Produktname ist erforderlich.");
      if (typeof value.name === "string" && value.name.trim().length > 180) errors.push("Produktname darf höchstens 180 Zeichen enthalten.");
      if (value.price == null || value.price === "" || !Number.isFinite(Number(value.price)) || Number(value.price) < 0) errors.push("Preis muss eine endliche Zahl ab 0 sein.");
      if (typeof value.layoutCode !== "string" || !/^\d{3}\/[1-5]\/([1-7])\/([1-3])$/.test(value.layoutCode.trim())) errors.push("Layout-Code muss dem unterstützten Format 310/1/1/1 entsprechen.");
    }
    const key = value[keyField];
    if (key != null && String(key).trim()) {
      const normalizedKey = String(key).trim();
      if (seen.has(normalizedKey)) errors.push(`Doppelte ${keyField}: ${normalizedKey}.`);
      seen.add(normalizedKey);
      if (existingKeys?.has(normalizedKey) && kind === "category") errors.push(`Kategorie-Code ${normalizedKey} existiert bereits und wird nicht überschrieben.`);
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
      if (!rows.length) throw new Error("Keine Datensätze gefunden.");
      if (rows.length > CATEGORY_IMPORT_LIMIT) throw new Error(`Höchstens ${CATEGORY_IMPORT_LIMIT} Kategorien pro Import.`);
    } catch (error) {
      setParseError(error instanceof Error ? error.message : "Import konnte nicht geparst werden.");
      return;
    }
    setChecking(true);
    try {
      // The bulk endpoint overwrites existing codes, so existing codes are checked against the fresh list and refused here.
      const existing = await api.get<{ categoryCode: number }[]>(`/api/categories?size=${CATEGORY_IMPORT_LIMIT}`);
      if (!Array.isArray(existing)) throw new Error("Antwort ist unvollständig.");
      setReview(reviewCatalogImport(kind, rows, new Set(existing.map((item) => String(item.categoryCode)))));
    } catch (error) {
      setParseError(`Vorhandene Kategorien konnten nicht geprüft werden. ${describeError(error, "Bitte erneut versuchen.")}`);
    } finally {
      setChecking(false);
    }
  };
  const commitImport = async () => {
    if (!review || commit.phase === "committing" || commit.phase === "done") return;
    const { sent, body } = categoryBulkPayload(review);
    if (!body.length) return;
    const skipped = review.invalid ? ` ${review.invalid} ungültige Zeilen werden übersprungen.` : "";
    if (!window.confirm(`${body.length} Kategorien anlegen?${skipped} Diese Aktion kann nicht rückgängig gemacht werden.`)) return;
    setCommit({ phase: "committing" });
    try {
      const result = await api.post<CategoryBulkResult>(CATEGORY_BULK_PATH, body);
      const outcome = categoryImportOutcome(sent, result);
      setCommit({ phase: "done", ...outcome });
    } catch (error) {
      setCommit({ phase: "error", message: `${describeError(error, "Import fehlgeschlagen.")} Der Ausgang ist unbekannt: Kategorienliste prüfen, bevor der Import wiederholt wird.` });
    }
    onImported();
  };
  const busy = checking || commit.phase === "committing";
  return <section className="catalog-import panel" aria-labelledby={`${kind}-import-title`}>
    <div className="panel-header"><h3 id={`${kind}-import-title`}>Kategorieimport</h3></div>
    <p>JSON-Array oder NDJSON einfügen. Zuerst wird nur geprüft und nichts gesendet; angelegt wird erst nach Bestätigung. Vorhandene Codes werden nicht überschrieben.</p>
    <form onSubmit={(event) => void parse(event)}>
      <label htmlFor={`${kind}-import-source`}>JSON-Array oder NDJSON</label>
      <textarea id={`${kind}-import-source`} rows={6} value={source} onChange={(event) => setSource(event.currentTarget.value)} placeholder={categoryExample} />
      <button type="submit" className="primary" disabled={busy}>{checking ? "Prüft …" : "Parsen und prüfen"}</button>
    </form>
    {parseError && <p role="alert" className="notice error">Import konnte nicht geprüft werden: {parseError}</p>}
    {review && <div className="catalog-review" aria-live="polite">
      <h4>Prüfergebnis</h4>
      <p role="status">{review.total} Zeilen · {review.valid} gültig · {review.invalid} ungültig</p>
      <DataTable label="Importprüfungs-Tabelle"><thead><tr><th>Zeile</th><th>Status</th><th>Datensatz</th><th>Prüfung</th></tr></thead><tbody>
        {review.rows.map(({ row, item, errors }) => <tr key={row}>
          <td>{row}</td><td><span className={`status-pill ${errors.length ? "missing" : "ready"}`}>{errors.length ? "Ungültig" : "Gültig"}</span></td>
          <td><code className="cell-wrap">{JSON.stringify(item)}</code></td><td>{errors.length ? <ul>{errors.map((reason, index) => <li key={`${row}-${index}`}>{reason}</li>)}</ul> : "—"}</td>
        </tr>)}
      </tbody></DataTable>
      {commit.phase !== "done" && <button type="button" className="button primary" disabled={busy || review.valid === 0} onClick={() => void commitImport()}>{commit.phase === "committing" ? "Importiert …" : review.valid ? `${review.valid} Kategorien importieren` : "Keine gültigen Zeilen zum Importieren"}</button>}
      {commit.phase === "done" && <div role="status" className="notice success-state"><p>{commit.summary}</p>{commit.problems.length > 0 && <ul>{commit.problems.map((problem) => <li key={problem}>{problem}</li>)}</ul>}</div>}
      {commit.phase === "error" && <p role="alert" className="notice error">{commit.message}</p>}
    </div>}
  </section>;
}
