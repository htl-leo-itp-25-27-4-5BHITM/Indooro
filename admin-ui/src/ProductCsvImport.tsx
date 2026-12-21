import { countNoun, formatNumber, LoadingState } from "./PageState";
import { useRef, useState, type ChangeEvent } from "react";
import type { ApiClient } from "./api/client";
import { loadStoreLayout, newImportKey, reviewCsvImport, type CsvImportReview } from "./catalogCsvImport";
import { createSession, sessionErrorText, type ImportSession } from "./catalogImportSession";
import { CatalogImportSessionPanel } from "./CatalogImportSessionPanel";
import type { AdminStore } from "./productStore";
import { DataTable } from "./DataTable";

/**
 * CSV-Produktimport in zwei Schritten: lokale Prüfung der Datei (Spalten, Regal im Layout), dann
 * "Mit Store abgleichen": der Server vergleicht gegen das aktuelle Sortiment und das aktive Layout.
 * Geschrieben wird erst nach der Bestätigung im Abgleich-Panel.
 */
export function ProductCsvImport({ api, store, onImported, onBusyChange }: {
  api: ApiClient;
  store: AdminStore | null;
  onImported?: () => void;
  onBusyChange?: (busy: boolean) => void;
}) {
  const [fileName, setFileName] = useState("");
  const [checking, setChecking] = useState(false);
  const [checkError, setCheckError] = useState("");
  const [review, setReview] = useState<CsvImportReview | null>(null);
  const [matching, setMatching] = useState(false);
  const [matchError, setMatchError] = useState("");
  const [session, setSession] = useState<ImportSession | null>(null);
  const [panelKey, setPanelKey] = useState(0);
  const checkSeq = useRef(0);
  const busy = useRef(false);

  async function chooseFile(event: ChangeEvent<HTMLInputElement>) {
    const input = event.currentTarget;
    const file = input.files?.[0];
    // Gleiche Datei nach einem Abbruch erneut wählbar machen.
    input.value = "";
    const seq = checkSeq.current + 1;
    checkSeq.current = seq;
    setFileName(file?.name ?? "");
    setReview(null);
    setSession(null);
    setMatchError("");
    setCheckError("");
    if (!file || !store) {
      setChecking(false);
      return;
    }
    setChecking(true);
    try {
      const bytes = new Uint8Array(await file.arrayBuffer());
      const layout = await loadStoreLayout(api, store);
      if (seq !== checkSeq.current) return;
      setReview(reviewCsvImport(bytes, { layout, existingIds: new Set(), assignIds: false }));
    } catch (error) {
      if (seq === checkSeq.current) {
        setCheckError(`Die Datei konnte nicht geprüft werden: ${error instanceof Error ? error.message : "unbekannter Fehler"}. Bitte wählen Sie sie erneut aus.`);
      }
    } finally {
      if (seq === checkSeq.current) setChecking(false);
    }
  }

  async function matchWithStore() {
    if (!store || !review || busy.current || review.blocking.length > 0 || review.serverRows.length === 0) return;
    busy.current = true;
    setMatching(true);
    setMatchError("");
    try {
      const created = await createSession(api, store.id, { fileName, rows: review.serverRows }, newImportKey());
      setSession(created);
      setPanelKey((value) => value + 1);
    } catch (error) {
      setMatchError(sessionErrorText(error));
    } finally {
      busy.current = false;
      setMatching(false);
    }
  }

  const canMatch = !!store && !!review && review.blocking.length === 0 && review.serverRows.length > 0 && !matching && !session;
  const hint = review && review.blocking.length > 0 ? "Beheben Sie vor dem Abgleich alle Fehler in der Datei."
    : session ? "Wählen Sie für einen weiteren Import eine neue Datei."
    : "";

  return <section className="catalog-import panel product-csv-import" aria-labelledby="product-csv-import-title">
    <div className="panel-header"><h3 id="product-csv-import-title">Produktimport aus CSV</h3></div>
    <p>CSV mit Semikolon, Komma oder Tab als Trenner; Excel-Dateien (XLSX) bitte zuerst als CSV speichern. Die Datei wird geprüft und mit dem Store abgeglichen. Erst nach Ihrer Bestätigung wird geschrieben. Ohne ID-Spalte gilt ein Produkt mit gleichem Namen und Layout-Code als dasselbe Produkt. Ändert sich einer von beiden, ist es neu und das alte fehlt im Import.</p>
    <div className="inline-action">
      <label htmlFor="product-csv-file">CSV-Datei wählen</label>
      <input id="product-csv-file" type="file" accept=".csv,text/csv" disabled={!store || matching || checking} onChange={(event) => void chooseFile(event)} />
    </div>
    {!store && <p role="status" className="notice">Wählen Sie zuerst einen Store.</p>}
    {fileName && <p>Datei: <code>{fileName}</code></p>}
    {checking && <LoadingState>Datei wird geprüft …</LoadingState>}
    {checkError && <p role="alert" className="notice error">{checkError}</p>}

    {review && <div className="catalog-review" aria-live="polite">
      <h4>Prüfung</h4>
      <p role="status">{countNoun(review.counts.rows, "Zeile", "Zeilen")} · {formatNumber(review.counts.valid)} gültig · {formatNumber(review.counts.invalid)} ungültig</p>
      {review.errors.length > 0 && <DataTable label="Fehler-Tabelle"><thead><tr><th>Zeile</th><th>Feld</th><th>Meldung</th></tr></thead><tbody>
        {review.errors.map((error, index) => <tr key={`${error.line ?? "file"}-${index}`}><td>{error.line ?? "Datei"}</td><td>{error.field ?? "—"}</td><td>{error.message}</td></tr>)}
      </tbody></DataTable>}
      {review.blocking.length === 0 && review.errors.length > 0 && <p role="status" className="notice">
        {review.errors.length === 1 ? "1 Zeile verweist auf ein Regal oder eine Bezeichnung, die im Layout nicht passt. Der Abgleich zeigt sie unter „Abgelehnt“. Sie wird nicht geschrieben." : `${formatNumber(review.errors.length)} Zeilen verweisen auf ein Regal oder eine Bezeichnung, die im Layout nicht passt. Der Abgleich zeigt sie unter „Abgelehnt“. Sie werden nicht geschrieben.`}
      </p>}
      <div className="toolbar">
        <button type="button" className="primary" disabled={!canMatch} onClick={() => void matchWithStore()}>{matching ? "Abgleich läuft …" : "Mit Store abgleichen"}</button>
        {hint && !matching && <small>{hint}</small>}
      </div>
      {matchError && <p role="alert" className="notice error">{matchError}</p>}
    </div>}

    {store && session && <CatalogImportSessionPanel key={panelKey} api={api} storeId={store.id} initial={session}
      onBusyChange={onBusyChange} onChanged={onImported}
      onRestart={() => { setSession(null); void matchWithStore(); }} />}
  </section>;
}
