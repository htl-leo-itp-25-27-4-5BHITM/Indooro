import { ErrorState, formatNumber, LoadingState } from "./PageState";
import { PageHeader } from "./PageHeader";
import { RowActions } from "./RowActions";
import { useCallback, useEffect, useRef, useState } from "react";
import type { ApiClient } from "./api/client";
import { activateIndex, fetchIndexOverview, reindexProducts, type IndexOverview } from "./api/searchIndex";
import type { CurrentUser } from "./routes";
import {
  activateConfirmText,
  aliasSummary,
  aliasWarning,
  canActivate,
  compareWithSource,
  comparisonText,
  describeIndexError,
  formatCount,
  reindexSummary,
  type IndexErrorView
} from "./searchIndex";
import { DataTable } from "./DataTable";
import { confirmDialog, splitConfirmText } from "./ConfirmDialog";

type Busy = null | "load" | "reindex" | { activate: string };

export function SearchIndexPage({ api, user }: { api: ApiClient; user: CurrentUser }) {
  const isAdmin = user.role === "admin";
  const [overview, setOverview] = useState<IndexOverview | null>(null);
  const [error, setError] = useState<IndexErrorView | null>(null);
  const [notice, setNotice] = useState<string | null>(null);
  const [busy, setBusy] = useState<Busy>(isAdmin ? "load" : null);
  const running = useRef(false);

  /** Reads the overview. Returns the load error instead of showing it, so a write error is not overwritten. */
  const load = useCallback(async (signal?: AbortSignal): Promise<IndexErrorView | null> => {
    try {
      const result = await fetchIndexOverview(api, { signal });
      if (!signal?.aborted) setOverview(result);
      return null;
    } catch (cause) {
      return signal?.aborted ? null : describeIndexError(cause, "load");
    }
  }, [api]);

  useEffect(() => {
    if (!isAdmin) return;
    const controller = new AbortController();
    setBusy("load");
    void load(controller.signal).then((loadError) => {
      if (controller.signal.aborted) return;
      setError(loadError);
      setBusy(null);
    });
    return () => controller.abort();
  }, [isAdmin, load]);

  if (!isAdmin) return <section className="notice" role="alert"><h1>Zugriff verweigert</h1><p>Den Suchindex verwalten nur Administratoren.</p></section>;

  // One write at a time: a second click while a request runs must not start another reindex or switch.
  async function runWrite(kind: Exclude<Busy, null | "load">, action: () => Promise<string>, failure: "reindex" | "activate") {
    if (running.current) return;
    running.current = true;
    setBusy(kind);
    setNotice(null);
    setError(null);
    try {
      setNotice(await action());
    } catch (cause) {
      setError(describeIndexError(cause, failure));
    }
    // The overview is read again after success and failure: a failed reindex can leave a target behind.
    const loadError = await load();
    if (loadError) setError((current) => current ?? loadError);
    running.current = false;
    setBusy(null);
  }

  function startReindex() {
    void runWrite("reindex", async () => {
      const result = await reindexProducts(api);
      return `Neue Version aufgebaut. ${reindexSummary(result)} Der Alias ist unverändert; ${result.target} ist noch nicht aktiv.`;
    }, "reindex");
  }

  async function startActivate(name: string) {
    const version = overview?.versions.find((entry) => entry.name === name);
    if (!overview || !version || !canActivate(version) || running.current) return;
    if (!await confirmDialog({ ...splitConfirmText(activateConfirmText(version, overview)), confirmLabel: "Version aktivieren", danger: true })) return;
    void runWrite({ activate: name }, async () => {
      const result = await activateIndex(api, name);
      return `Der Alias ${result.alias} zeigt jetzt auf ${result.index}. Vorher: ${result.previous.length ? result.previous.join(", ") : "kein Versionsindex"}.`;
    }, "activate");
  }

  function refresh() {
    setNotice(null);
    setError(null);
    setBusy("load");
    void load().then((loadError) => { setError(loadError); setBusy(null); });
  }

  const disabled = busy !== null;
  const warning = overview ? aliasWarning(overview) : null;

  return <div className="page search-index-page">
    <PageHeader title="Suchindex" meta={overview ? `${formatNumber(overview.versions.length)} ${overview.versions.length === 1 ? "Version" : "Versionen"}` : undefined}
      actions={<button type="button" disabled={disabled} onClick={refresh}>Aktualisieren</button>} />

    {error && <ErrorState action={error.kind === "unauthorized" ? <a className="button" href="/admin/">Erneut anmelden</a> : undefined} title={error.kind === "conflict" ? "Umschaltung abgelehnt" : overview ? "Aktion nicht möglich" : "Suchindex nicht geladen"} message={error.message} onRetry={refresh} />}
    {notice && <p className="notice" role="status">{notice}</p>}
    {busy === "load" && !overview && <LoadingState>Suchindex wird geladen …</LoadingState>}
    {busy === "reindex" && <p className="notice" role="status">Die neue Version wird aufgebaut. Bitte warten und die Seite offen lassen …</p>}
    {busy !== null && typeof busy === "object" && <p className="notice" role="status">Der Alias wird auf {busy.activate} umgeschaltet …</p>}

    {overview && <>
      <section className="page-section" aria-labelledby="index-alias-title">
        <div className="page-section-heading"><h2 id="index-alias-title">Alias</h2></div>
        <p>{aliasSummary(overview)}</p>
        {warning && <p className="limit-notice" role="note">{warning}</p>}
        <p>Quellindex <code>{overview.sourceIndex}</code>: {formatCount(overview.sourceCount)} Dokumente.</p>
      </section>

      <section className="page-section" aria-labelledby="index-versions-title">
        <div className="page-section-heading"><h2 id="index-versions-title">Versionen</h2></div>
        {overview.versions.length === 0 ? <p>Es gibt noch keine Version. Mit „Neue Version aufbauen“ legen Sie die erste an.</p> : <DataTable label="Index-Tabelle">
          <thead><tr><th>Index</th><th className="cell-num">Dokumente</th><th className="col-mid">Quelle</th><th>Status</th><th>Aktionen</th></tr></thead>
          <tbody>{overview.versions.map((version) => <tr key={version.name}>
            <td><code>{version.name}</code></td>
            <td className="cell-num">{formatCount(version.docCount)}</td>
            <td className="col-mid">{comparisonText(compareWithSource(version, overview.sourceCount), overview.sourceCount)}</td>
            <td>{version.active ? <span className="status-pill ready">Aktiv</span> : <span className="status-pill neutral">Nicht aktiv</span>}</td>
            <td>{canActivate(version) && <RowActions primary={<button type="button" disabled={disabled} aria-label={`${version.name} aktivieren`} onClick={() => startActivate(version.name)}>Aktivieren</button>} />}</td>
          </tr>)}</tbody>
        </DataTable>}
      </section>

      <section className="page-section" aria-labelledby="index-reindex-title">
        <div className="page-section-heading"><h2 id="index-reindex-title">Neue Version aufbauen</h2></div>
        <p className="help-text">Kopiert alle Produkte aus <code>{overview.sourceIndex}</code> in die nächste Version. Quelle, vorhandene Versionen und Alias bleiben unverändert. Prüfen Sie danach die Dokumentzahlen und aktivieren Sie die Version erst dann. Es wird kein Index gelöscht.</p>
        <div className="toolbar"><button className="primary" type="button" disabled={disabled} onClick={startReindex}>Neue Version aufbauen</button></div>
      </section>
    </>}
  </div>;
}
