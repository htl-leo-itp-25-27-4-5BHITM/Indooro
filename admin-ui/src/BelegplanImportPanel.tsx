import { useEffect, useRef, useState, type ChangeEvent } from "react";
import type { ApiClient } from "./api/client";
import { LoadingState } from "./PageState";
import { DataTable } from "./DataTable";
import type { AdminStore } from "./productStore";
import type { ImportSession } from "./catalogImportSession";
import { CatalogImportSessionPanel } from "./CatalogImportSessionPanel";
import {
  belegplanErrorText, checkFiles, isRemovalBlocked, rejectionReport, REMOVAL_BLOCKED_TEXT, reportCounters, reportWarnings,
  sha256Hex, uploadBelegplan, type ParseReport
} from "./belegplanImport";

/**
 * Belegplan-PDF-Import: Upload, Bericht (was gelesen, was ignoriert wurde), dann dieselbe Vorschau wie beim CSV-Import.
 * Der Upload legt nur eine Vorschau-Sitzung an; geschrieben wird erst im Abgleich-Panel nach der Bestätigung.
 */
export function BelegplanImportPanel({ api, store, onImported, onBusyChange }: {
  api: ApiClient;
  store: AdminStore | null;
  onImported?: () => void;
  onBusyChange?: (busy: boolean) => void;
}) {
  const [pdf, setPdf] = useState<File | null>(null);
  const [prices, setPrices] = useState<File | null>(null);
  const [fileHash, setFileHash] = useState<string | null>(null);
  const [uploading, setUploading] = useState(false);
  const [error, setError] = useState("");
  const [report, setReport] = useState<ParseReport | null>(null);
  const [session, setSession] = useState<ImportSession | null>(null);
  const [preview, setPreview] = useState(false);
  const abort = useRef<AbortController | null>(null);

  useEffect(() => () => abort.current?.abort(), []);

  function reset() {
    setReport(null);
    setSession(null);
    setPreview(false);
    setError("");
  }

  async function choosePdf(event: ChangeEvent<HTMLInputElement>) {
    const input = event.currentTarget;
    const file = input.files?.[0] ?? null;
    input.value = "";
    reset();
    setPdf(file);
    setFileHash(null);
    if (file) setFileHash(await sha256Hex(file).catch(() => null));
  }

  function choosePrices(event: ChangeEvent<HTMLInputElement>) {
    const input = event.currentTarget;
    const file = input.files?.[0] ?? null;
    input.value = "";
    reset();
    setPrices(file);
  }

  async function upload() {
    if (!store || uploading) return;
    const problem = checkFiles(pdf, prices);
    if (problem) { setError(problem); return; }
    reset();
    const controller = new AbortController();
    abort.current = controller;
    setUploading(true);
    onBusyChange?.(true);
    try {
      const result = await uploadBelegplan(api, store.id, pdf!, prices, controller.signal);
      setSession(result.session);
      setReport(result.report);
      } catch (failure) {
      if (controller.signal.aborted) {
        setError("Der Upload wurde abgebrochen. Es wurde nichts angelegt.");
      } else {
        setError(belegplanErrorText(failure));
        setReport(rejectionReport(failure));
      }
    } finally {
      abort.current = null;
      setUploading(false);
      onBusyChange?.(false);
    }
  }

  const blocked = isRemovalBlocked(session, report);
  const warnings = report ? reportWarnings(report) : [];

  return <section className="catalog-import panel belegplan-import" aria-labelledby="belegplan-import-title">
    <div className="panel-header"><h3 id="belegplan-import-title">Belegplan (PDF) importieren</h3></div>
    <p>Belegplan-PDF mit Textebene wählen (kein Scan, keine OCR). Das PDF enthält keine Preise: neue Produkte brauchen eine Preisliste mit Zeilen <code>id;preis</code>, bekannte Produkte behalten ihren Preis. Zuerst entsteht nur eine Vorschau; geschrieben wird erst nach deiner Bestätigung.</p>
    <div className="inline-action">
      <label htmlFor="belegplan-pdf-file">Belegplan-PDF wählen</label>
      <input id="belegplan-pdf-file" type="file" accept=".pdf,application/pdf" disabled={!store || uploading} onChange={(event) => void choosePdf(event)} />
    </div>
    <div className="inline-action">
      <label htmlFor="belegplan-prices-file">Preisliste (CSV, optional)</label>
      <input id="belegplan-prices-file" type="file" accept=".csv,text/csv,text/plain" disabled={!store || uploading} onChange={choosePrices} />
    </div>
    {!store && <p role="status" className="notice">Bitte zuerst einen Markt wählen.</p>}
    {pdf && <p>Datei: <code>{pdf.name}</code>{fileHash && <> · SHA-256 <code className="cell-wrap">{fileHash}</code></>}{prices && <> · Preisliste: <code>{prices.name}</code></>}</p>}
    <div className="toolbar">
      <button type="button" className="primary" disabled={!store || !pdf || uploading || !!session} onClick={() => void upload()}>{uploading ? "PDF wird geprüft …" : "PDF prüfen"}</button>
      {uploading && <button type="button" onClick={() => abort.current?.abort()}>Abbrechen</button>}
    </div>
    {uploading && <LoadingState>PDF wird hochgeladen und gelesen …</LoadingState>}
    {error && <p role="alert" className="notice error">{error}</p>}

    {report && <div className="catalog-review belegplan-report" aria-live="polite">
      <h4>Bericht zum PDF</h4>
      <ul className="import-counters" aria-label="Berichtszähler">
        {(() => {
          const counters = reportCounters(report);
          return <>
            <li>Seiten: {report.pages}</li>
            <li>Erkannt: {counters.recognised}</li>
            <li>Ignoriert: {counters.ignored}</li>
            <li>Uneinheitlich: {counters.inconsistent}</li>
            <li>Ohne Kopfzeile: {counters.withoutHeader}</li>
          </>;
        })()}
      </ul>
      {report.headers.length > 0 && <DataTable label="Kopfzeilen des PDFs"><thead><tr><th>Kategorie</th><th>Meter</th><th>Seite</th><th>Artikel</th></tr></thead><tbody>
        {report.headers.map((header, index) => <tr key={`${header.category}-${header.meter}-${index}`}><td>{header.category}</td><td>{header.meter}</td><td>{header.page}</td><td>{header.itemCount}</td></tr>)}
      </tbody></DataTable>}
      {warnings.length > 0 && <ul className="notice" aria-label="Warnungen">{warnings.map((warning) => <li key={warning}>{warning}</li>)}</ul>}
      {report.ignored.length > 0 && <details>
        <summary>Ignorierte Zeilen ({report.unparsedItemLines}{report.unparsedItemLines > report.ignored.length ? `, die ersten ${report.ignored.length} gelistet` : ""})</summary>
        <DataTable label="Ignorierte Zeilen"><thead><tr><th>Seite</th><th>Zeile</th><th>Text</th></tr></thead><tbody>
          {report.ignored.map((line, index) => <tr key={`${line.page}-${line.line}-${index}`}><td>{line.page}</td><td>{line.line}</td><td><code className="cell-wrap">{line.text}</code></td></tr>)}
        </tbody></DataTable>
      </details>}
      {report.priceListIssues.length > 0 && <details>
        <summary>Preisliste: ignorierte Zeilen ({report.priceListIssues.length})</summary>
        <ul>{report.priceListIssues.map((issue, index) => <li key={`${issue.line}-${index}`}>Zeile {issue.line}: <code>{issue.text}</code></li>)}</ul>
      </details>}
      {session && blocked && <p role="status" className="notice limit-notice"><strong>Entfernen gesperrt.</strong> {REMOVAL_BLOCKED_TEXT}</p>}
      {session && !preview && <div className="toolbar">
        <button type="button" className="primary" onClick={() => setPreview(true)}>Weiter zur Vorschau</button>
      </div>}
    </div>}

    {store && session && preview && <CatalogImportSessionPanel api={api} storeId={store.id} initial={session}
      onBusyChange={onBusyChange} onChanged={onImported}
      onRestart={() => { reset(); }} />}
  </section>;
}
