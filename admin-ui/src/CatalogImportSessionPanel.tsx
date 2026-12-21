import { useCallback, useEffect, useRef, useState } from "react";
import type { ApiClient } from "./api/client";
import { DataTable } from "./DataTable";
import { formatEuro, formatNumber, LoadingState } from "./PageState";
import { displayProductKey } from "./productKeys";
import { isRemovalBlocked, REMOVAL_BLOCKED_TEXT, scopeLabels } from "./belegplanImport";
import {
  applySession, buildApplyRequest, canApply, discardSession, fetchRows, getSession, isMassRemoval, isTerminal,
  pollSession, progressPercent, rollbackSession, sessionErrorText, tabCounts, TABS, ROW_PAGE_SIZE,
  changeLabels, type ApplyChoice, type ImportAction, type ImportRowPage, type ImportSession, type ImportSessionRow
} from "./catalogImportSession";

const STATUS_TEXT: Record<ImportSession["status"], string> = {
  OPEN: "Vorschau bereit",
  APPLYING: "Import läuft",
  APPLIED: "Import abgeschlossen",
  APPLY_PARTIAL: "Import unvollständig",
  STALE: "Vorschau veraltet",
  ROLLED_BACK: "Import rückgängig gemacht",
  DISCARDED: "Vorschau verworfen",
  EXPIRED: "Vorschau abgelaufen"
};

function productText(row: { name?: string; price?: number | null; layoutCode?: string | null; productKey?: string | null } | null | undefined) {
  if (!row) return "—";
  const key = row.productKey ? ` · Schlüssel ${displayProductKey(row.productKey)}` : "";
  return `${row.name ?? "—"} · ${formatEuro(row.price, "—")} · ${row.layoutCode ?? "—"}${key}`;
}

/** Vorschau, Anwenden, Fortschritt und Rückgängig-Machen einer Import-Sitzung. */
export function CatalogImportSessionPanel({ api, storeId, initial, onChanged, onBusyChange, onRestart }: {
  api: ApiClient;
  storeId: string;
  initial: ImportSession;
  /** Nach geschriebenen Änderungen (Anwenden oder Rückgängig), damit die Produktliste neu lädt. */
  onChanged?: () => void;
  onBusyChange?: (busy: boolean) => void;
  onRestart?: () => void;
}) {
  const [session, setSession] = useState<ImportSession>(initial);
  const [tab, setTab] = useState<ImportAction>(() => firstTab(initial));
  const [page, setPage] = useState(0);
  const [rows, setRows] = useState<ImportRowPage | null>(null);
  const [rowsError, setRowsError] = useState("");
  const [choice, setChoice] = useState<ApplyChoice>({ removeMissing: false, skipRejected: false, removalConfirmation: "", massRemovalConfirmed: false });
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [notice, setNotice] = useState("");
  const abort = useRef<AbortController | null>(null);

  const counts = tabCounts(session.summary);
  const baseCount = counts.CHANGED + counts.UNCHANGED + counts.MISSING;
  const mass = isMassRemoval(session.summary, baseCount);
  const removalBlocked = isRemovalBlocked(session);
  const scope = scopeLabels(session);

  const setWorking = useCallback((value: boolean) => { setBusy(value); onBusyChange?.(value); }, [onBusyChange]);

  const startPolling = useCallback(async () => {
    abort.current?.abort();
    const controller = new AbortController();
    abort.current = controller;
    setWorking(true);
    try {
      const last = await pollSession((signal) => getSession(api, storeId, session.id, signal), {
        signal: controller.signal,
        onUpdate: setSession
      });
      if (last) {
        if (last.status === "APPLIED") onChanged?.();
        if (last.status === "APPLY_PARTIAL") setError("Der Import ist unvollständig. Erneut anwenden setzt ihn fort.");
      }
    } catch (failure) {
      setError(sessionErrorText(failure));
    } finally {
      if (abort.current === controller) setWorking(false);
    }
  }, [api, storeId, session.id, onChanged, setWorking]);

  // Läuft ein Import bereits (z. B. nach Neuladen der Seite), weiter beobachten. Beim Entfernen abbrechen.
  useEffect(() => {
    if (initial.status === "APPLYING") void startPolling();
    return () => { abort.current?.abort(); };
  }, []);

  useEffect(() => {
    if (session.status === "APPLYING") return;
    const controller = new AbortController();
    setRowsError("");
    fetchRows(api, storeId, session.id, tab, page)
      .then((result) => { if (!controller.signal.aborted) setRows(result); })
      .catch((failure) => { if (!controller.signal.aborted) setRowsError(sessionErrorText(failure)); });
    return () => controller.abort();
  }, [api, storeId, session.id, session.status, tab, page]);

  async function apply() {
    if (busy || !canApply(session, choice, baseCount)) return;
    setError("");
    setNotice("");
    setWorking(true);
    try {
      const started = await applySession(api, storeId, session.id, buildApplyRequest(session.summary, choice));
      setSession(started);
      setWorking(false);
      if (!isTerminal(started.status)) await startPolling();
      else if (started.status === "APPLIED") onChanged?.();
    } catch (failure) {
      setError(sessionErrorText(failure));
      setWorking(false);
      try { setSession(await getSession(api, storeId, session.id)); } catch { /* Status bleibt wie angezeigt */ }
    }
  }

  async function discard() {
    if (busy) return;
    setWorking(true);
    setError("");
    try {
      await discardSession(api, storeId, session.id);
      setSession({ ...session, status: "DISCARDED" });
      setNotice("Die Vorschau wurde verworfen. Es wurde nichts geschrieben.");
    } catch (failure) {
      setError(sessionErrorText(failure));
    } finally {
      setWorking(false);
    }
  }

  async function rollback() {
    if (busy) return;
    setWorking(true);
    setError("");
    try {
      const result = await rollbackSession(api, storeId, session.id);
      setSession(result);
      onChanged?.();
    } catch (failure) {
      setError(sessionErrorText(failure));
    } finally {
      setWorking(false);
    }
  }

  const totalPages = rows ? Math.max(1, Math.ceil(rows.total / (rows.size || ROW_PAGE_SIZE))) : 1;
  const applied = session.applyResult;
  const open = session.status === "OPEN";

  return <div className="catalog-review import-session" aria-label="Abgleich mit dem Store">
    <h4>Abgleich mit dem Store</h4>
    <p role="status" aria-live="polite" className="import-session-status">{STATUS_TEXT[session.status]}</p>
    <ul className="import-counters" aria-label="Zusammenfassung">
      {TABS.map(({ action, label }) => <li key={action}>{label}: {formatNumber(counts[action])}</li>)}
    </ul>

    {session.status !== "APPLYING" && <>
      <div role="tablist" aria-label="Zeilen nach Ergebnis" className="toolbar import-tabs">
        {TABS.map(({ action, label }) => <button key={action} type="button" role="tab" id={`import-tab-${action}`}
          aria-selected={tab === action} aria-controls="import-rows-panel" className={tab === action ? "primary" : ""}
          onClick={() => { setTab(action); setPage(0); }}>{label} ({formatNumber(counts[action])})</button>)}
      </div>
      <div role="tabpanel" id="import-rows-panel" aria-labelledby={`import-tab-${tab}`}>
        {rowsError && <p role="alert" className="notice error">{rowsError}</p>}
        {!rows && !rowsError && <LoadingState>Zeilen werden geladen …</LoadingState>}
        {rows && rows.items.length === 0 && <p>In dieser Kategorie gibt es keine Zeilen.</p>}
        {rows && rows.items.length > 0 && <RowsTable action={tab} rows={rows.items} />}
        {rows && totalPages > 1 && <div className="toolbar" role="navigation" aria-label="Seiten der Zeilen">
          <button type="button" disabled={page === 0} onClick={() => setPage(page - 1)}>Zurück</button>
          <span>Seite {page + 1} von {totalPages}</span>
          <button type="button" disabled={page + 1 >= totalPages} onClick={() => setPage(page + 1)}>Weiter</button>
        </div>}
      </div>
    </>}

    {open && <fieldset className="limit-notice import-options">
      <legend>Anwenden</legend>
      {counts.REJECTED > 0 && <label className="confirm-overwrite"><input type="checkbox" checked={choice.skipRejected}
        onChange={(event) => setChoice({ ...choice, skipRejected: event.currentTarget.checked })} /> Abgelehnte überspringen ({formatNumber(counts.REJECTED)})</label>}
      {scope.length > 0 && <p>Fehlende Produkte werden nur in den Regalen des PDFs bestimmt: {scope.join("; ")}.</p>}
      {removalBlocked && counts.MISSING > 0 && <p role="status" className="notice">{REMOVAL_BLOCKED_TEXT}</p>}
      {counts.MISSING > 0 && <label className="confirm-overwrite"><input type="checkbox" checked={choice.removeMissing} disabled={removalBlocked}
        onChange={(event) => setChoice({ ...choice, removeMissing: event.currentTarget.checked, removalConfirmation: "", massRemovalConfirmed: false })} /> Fehlende Produkte entfernen ({formatNumber(counts.MISSING)})</label>}
      {choice.removeMissing && counts.MISSING > 0 && <div>
        <label htmlFor="import-removal-confirmation">Zur Bestätigung die Anzahl der zu entfernenden Produkte eingeben ({counts.MISSING})</label>
        <input id="import-removal-confirmation" inputMode="numeric" autoComplete="off" value={choice.removalConfirmation}
          onChange={(event) => setChoice({ ...choice, removalConfirmation: event.currentTarget.value })} />
        {mass && <label className="confirm-overwrite"><input type="checkbox" checked={choice.massRemovalConfirmed}
          onChange={(event) => setChoice({ ...choice, massRemovalConfirmed: event.currentTarget.checked })} /> Mehr als die Hälfte des Sortiments wird entfernt. Ich bestätige das.</label>}
      </div>}
      {counts.CHANGED > 0 && <p>{formatNumber(counts.CHANGED)} {counts.CHANGED === 1 ? "vorhandenes Produkt wird" : "vorhandene Produkte werden"} geändert (siehe Tab „Geändert“).</p>}
      {(session.summary?.adopted ?? 0) > 0 && <p>Schlüssel übernommen: {formatNumber(session.summary?.adopted ?? 0)} {session.summary?.adopted === 1 ? "Produkt erhält" : "Produkte erhalten"} einen Produktschlüssel.</p>}
      {(session.summary?.moved ?? 0) > 0 && <p>Regal geändert: {formatNumber(session.summary?.moved ?? 0)} {session.summary?.moved === 1 ? "Produkt wechselt das Regal und behält seine" : "Produkte wechseln das Regal und behalten ihre"} Artikelnummer.</p>}
      <div className="toolbar">
        <button type="button" className="primary" disabled={busy || !canApply(session, choice, baseCount)} onClick={() => void apply()}>Änderungen anwenden</button>
        <button type="button" disabled={busy} onClick={() => void discard()}>Verwerfen</button>
      </div>
      {counts.REJECTED > 0 && !choice.skipRejected && <small>Beheben oder überspringen Sie die abgelehnten Zeilen, um die Änderungen anzuwenden.</small>}
      {counts.NEW + counts.CHANGED === 0 && !(choice.removeMissing && counts.MISSING > 0) && <small>Es gibt nichts zu schreiben: Der Store enthält schon alle Produkte der Datei.</small>}
    </fieldset>}

    {session.status === "APPLYING" && <div>
      <p>{session.progress ? `${(session.progress.saved ?? 0) + (session.progress.failed ?? 0) + (session.progress.unknown ?? 0)} von ${session.progress.total ?? 0} Produkten verarbeitet.` : "Import wird gestartet …"}</p>
      <div className="import-progress" role="progressbar" aria-label="Importfortschritt" aria-valuemin={0} aria-valuemax={100}
        aria-valuenow={progressPercent(session.progress)} aria-valuetext={`${progressPercent(session.progress)} Prozent`}>
        <span style={{ width: `${progressPercent(session.progress)}%` }} />
      </div>
    </div>}

    {session.status === "APPLIED" && applied && <p role="status" className="notice success">
      Import abgeschlossen: {formatNumber(applied.created ?? 0)} neu, {formatNumber(applied.updated ?? 0)} geändert, {formatNumber(applied.removed ?? 0)} entfernt, {formatNumber(applied.unchanged ?? 0)} unverändert.
    </p>}
    {session.status === "APPLY_PARTIAL" && <div role="alert" className="notice">
      <p>Der Import ist unvollständig{applied ? `: ${applied.failed ?? 0} fehlgeschlagen, ${applied.unknown ?? 0} unklar, ${applied.pending ?? 0} offen` : ""}. Erneut anwenden setzt ihn fort.</p>
      <button type="button" disabled={busy} onClick={() => void apply()}>Fortsetzen</button>
    </div>}
    {(session.status === "STALE" || session.status === "EXPIRED") && <div role="alert" className="notice">
      <p>{session.status === "STALE" ? "Der Store wurde seit der Vorschau geändert. Es wurde nichts geschrieben. Gleichen Sie die Datei erneut ab." : "Die Vorschau ist abgelaufen. Es wurde nichts geschrieben. Gleichen Sie die Datei erneut ab."}</p>
      {onRestart && <button type="button" onClick={onRestart}>Neu abgleichen</button>}
    </div>}
    {session.status === "ROLLED_BACK" && session.rollbackResult && <div role="status" className="notice success">
      <p>Rückgängig gemacht: {session.rollbackResult.restored ?? 0} wiederhergestellt, {session.rollbackResult.deleted ?? 0} entfernt.</p>
      {(session.rollbackResult.skipped?.length ?? 0) > 0 && <>
        <p>{session.rollbackResult.skipped!.length} Produkte wurden seit dem Import geändert und bleiben unverändert:</p>
        <ul>{session.rollbackResult.skipped!.map((item) => <li key={item.id}>{item.id}: {item.reason}</li>)}</ul>
      </>}
    </div>}
    {session.status === "APPLIED" && <div className="toolbar">
      <button type="button" disabled={busy} onClick={() => void rollback()}>Rückgängig machen</button>
    </div>}
    {notice && <p role="status" className="notice">{notice}</p>}
    {error && <p role="alert" className="notice error">{error}</p>}
  </div>;
}

function firstTab(session: ImportSession): ImportAction {
  const counts = tabCounts(session.summary);
  return counts.REJECTED > 0 ? "REJECTED" : counts.CHANGED > 0 ? "CHANGED" : counts.NEW > 0 ? "NEW" : "UNCHANGED";
}

function RowsTable({ action, rows }: { action: ImportAction; rows: ImportSessionRow[] }) {
  if (action === "CHANGED") {
    return <DataTable label="Geänderte Produkte"><thead><tr><th>Zeile</th><th>ID</th><th>Vorher</th><th>Nachher</th><th>Änderung</th></tr></thead><tbody>
      {rows.map((row) => <tr key={row.rowNo}><td>{row.sourceLine}</td><td>{row.productId ?? "—"}</td><td>{productText(row.before)}</td><td>{productText(row.payload)}</td><td>{changeLabels(row).join(", ") || "—"}</td></tr>)}
    </tbody></DataTable>;
  }
  if (action === "MISSING") {
    return <DataTable label="Fehlende Produkte"><thead><tr><th>ID</th><th>Produkt</th></tr></thead><tbody>
      {rows.map((row) => <tr key={row.rowNo}><td>{row.productId ?? "—"}</td><td>{productText(row.before)}</td></tr>)}
    </tbody></DataTable>;
  }
  if (action === "REJECTED") {
    return <DataTable label="Abgelehnte Zeilen"><thead><tr><th>Zeile</th><th>Grund</th></tr></thead><tbody>
      {rows.map((row) => <tr key={row.rowNo}><td>{row.sourceLine}</td><td>{row.reasonText ?? "—"}{row.reasonCode && <small className="code-secondary"><code>{row.reasonCode}</code></small>}</td></tr>)}
    </tbody></DataTable>;
  }
  return <DataTable label={action === "NEW" ? "Neue Produkte" : "Unveränderte Produkte"}><thead><tr><th>Zeile</th><th>ID</th><th>Produkt</th></tr></thead><tbody>
    {rows.map((row) => <tr key={row.rowNo}><td>{row.sourceLine}</td><td>{row.productId ?? "—"}</td><td>{productText(row.payload)}</td></tr>)}
  </tbody></DataTable>;
}
