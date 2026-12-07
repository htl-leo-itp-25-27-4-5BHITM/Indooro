import { useCallback, useEffect, useRef, useState, type FormEvent } from "react";
import type { ApiClient } from "./api/client";
import { DataTable } from "./DataTable";
import { EmptyState } from "./EmptyState";
import { describeError, ErrorState, LoadingState } from "./PageState";
import type { CurrentUser } from "./routes";
import { accessibleStores, loadActiveStores, type AdminStore } from "./productStore";
import type { components } from "./api/generated/schema";
import {
  ACTIONS, actionLabel, buildListPath, detailPath, emptyFilters, ENTITY_TYPES, entityTypeLabel, filtersFromSearch,
  snapshotText, toInstant, truncationNotice, validateRange, type AuditFilters
} from "./auditLog";

type AuditEvent = components["schemas"]["AuditEvent"];
type AuditEventPage = components["schemas"]["AuditEventPage"];
type AuditEventDetail = components["schemas"]["AuditEventDetail"];

function formattedTime(value: string): string {
  const date = new Date(value);
  return Number.isNaN(date.getTime()) ? value : date.toLocaleString("de-AT");
}

/** Change history in the scope of the caller (admin: all, region manager: region, store manager: own store). */
export function AuditLogPage({ api, user }: { api: ApiClient; user: CurrentUser }) {
  const [stores, setStores] = useState<AdminStore[]>([]);
  const [draft, setDraft] = useState<AuditFilters>(() => filtersFromSearch(window.location.search));
  const [applied, setApplied] = useState<AuditFilters>(draft);
  const [entries, setEntries] = useState<AuditEvent[] | null>(null);
  const [nextCursor, setNextCursor] = useState<string | null>(null);
  const [failure, setFailure] = useState<string | null>(null);
  const [moreFailure, setMoreFailure] = useState<string | null>(null);
  const [loadingMore, setLoadingMore] = useState(false);
  const [rangeError, setRangeError] = useState<string | null>(null);
  const [revision, setRevision] = useState(0);
  const [selected, setSelected] = useState<string | null>(null);
  const [detail, setDetail] = useState<AuditEventDetail | null>(null);
  const [detailFailure, setDetailFailure] = useState<string | null>(null);
  const detailPanel = useRef<HTMLElement>(null);

  useEffect(() => {
    const controller = new AbortController();
    loadActiveStores(api, controller.signal)
      .then((all) => { if (!controller.signal.aborted) setStores(accessibleStores(user, all)); })
      .catch(() => { /* the store filter stays empty; the list itself is scoped by the backend */ });
    return () => controller.abort();
  }, [api, user]);

  useEffect(() => {
    const controller = new AbortController();
    setEntries(null); setFailure(null); setMoreFailure(null); setSelected(null);
    api.get<AuditEventPage>(buildListPath(applied), { signal: controller.signal })
      .then((page) => {
        if (controller.signal.aborted) return;
        if (!Array.isArray(page?.entries)) throw new Error("Protokolldaten sind unvollständig.");
        setEntries(page.entries); setNextCursor(page.nextCursor ?? null);
      })
      .catch((cause: unknown) => { if (!controller.signal.aborted) setFailure(describeError(cause, "Das Änderungsprotokoll konnte nicht geladen werden.")); });
    return () => controller.abort();
  }, [api, applied, revision]);

  useEffect(() => {
    if (!selected) { setDetail(null); setDetailFailure(null); return; }
    const controller = new AbortController();
    setDetail(null); setDetailFailure(null);
    api.get<AuditEventDetail>(detailPath(selected), { signal: controller.signal })
      .then((result) => { if (!controller.signal.aborted) setDetail(result); })
      .catch((cause: unknown) => { if (!controller.signal.aborted) setDetailFailure(describeError(cause, "Der Eintrag konnte nicht geladen werden.")); });
    return () => controller.abort();
  }, [api, selected]);

  useEffect(() => { if (selected) detailPanel.current?.focus(); }, [selected]);

  const loadMore = useCallback(async () => {
    if (!nextCursor || loadingMore) return;
    setLoadingMore(true); setMoreFailure(null);
    try {
      const page = await api.get<AuditEventPage>(buildListPath(applied, nextCursor));
      if (!Array.isArray(page?.entries)) throw new Error("Protokolldaten sind unvollständig.");
      setEntries((current) => [...(current ?? []), ...page.entries]);
      setNextCursor(page.nextCursor ?? null);
    } catch (cause) {
      setMoreFailure(describeError(cause, "Weitere Einträge konnten nicht geladen werden."));
    } finally {
      setLoadingMore(false);
    }
  }, [api, applied, nextCursor, loadingMore]);

  function submit(event: FormEvent) {
    event.preventDefault();
    const message = validateRange(draft.from, draft.to);
    setRangeError(message);
    if (message) return;
    setApplied({ ...draft });
    setRevision((value) => value + 1);
  }

  function reset() {
    setDraft(emptyFilters); setApplied(emptyFilters); setRangeError(null); setRevision((value) => value + 1);
  }

  const storeName = (id: string | null | undefined) => stores.find((store) => store.id === id)?.name ?? (id ? "Filiale" : "–");
  const before = detail ? snapshotText(detail.before) : null;
  const after = detail ? snapshotText(detail.after) : null;

  return <div className="audit-page">
    <div className="page-intro"><div><p className="eyebrow">Betrieb</p><h1>Änderungsprotokoll</h1><p>Wer hat wann was geändert. Du siehst die Einträge deines Zuständigkeitsbereichs.</p></div>
      <button className="button" type="button" onClick={() => setRevision((value) => value + 1)}>Aktualisieren</button></div>
    <form className="notice store-filters" role="search" aria-label="Filter" onSubmit={submit}>
      <label>Filiale<select value={draft.storeId} onChange={(event) => setDraft({ ...draft, storeId: event.currentTarget.value })}>
        <option value="">{user.role === "store-manager" ? "Meine Filiale" : "Alle Filialen"}</option>
        {stores.map((store) => <option key={store.id} value={store.id}>{store.name}</option>)}
      </select></label>
      <label>Objekt<select value={draft.entityType} onChange={(event) => setDraft({ ...draft, entityType: event.currentTarget.value })}>
        <option value="">Alle</option>{ENTITY_TYPES.map((type) => <option key={type} value={type}>{entityTypeLabel(type)}</option>)}
      </select></label>
      <label>Aktion<select value={draft.action} onChange={(event) => setDraft({ ...draft, action: event.currentTarget.value })}>
        <option value="">Alle</option>{ACTIONS.map((action) => <option key={action} value={action}>{actionLabel(action)}</option>)}
      </select></label>
      <label>Akteur<input type="search" maxLength={120} value={draft.actor} placeholder="Name beginnt mit" onChange={(event) => setDraft({ ...draft, actor: event.currentTarget.value })} /></label>
      <label>Von<input type="datetime-local" onChange={(event) => setDraft({ ...draft, from: toInstant(event.currentTarget.value) })} /></label>
      <label>Bis<input type="datetime-local" onChange={(event) => setDraft({ ...draft, to: toInstant(event.currentTarget.value) })} /></label>
      <div className="toolbar"><button className="button primary" type="submit">Filtern</button><button className="button" type="button" onClick={reset}>Zurücksetzen</button></div>
      {rangeError && <p className="field-error" role="alert">{rangeError}</p>}
    </form>
    {failure && <ErrorState message={failure} title="Änderungsprotokoll nicht verfügbar" onRetry={() => setRevision((value) => value + 1)} />}
    {!failure && !entries && <LoadingState>Änderungsprotokoll wird geladen …</LoadingState>}
    {!failure && entries && (entries.length === 0
      ? <EmptyState announce action={<button type="button" className="button primary" onClick={reset}>Filter zurücksetzen</button>}>Keine Einträge für diese Auswahl.</EmptyState>
      : <section className="notice" aria-label="Einträge"><div className="section-heading"><h3>Einträge</h3><span>{entries.length} geladen</span></div>
        <DataTable label="Änderungsprotokoll-Tabelle"><thead><tr><th>Zeit</th><th>Objekt</th><th>Aktion</th><th>Zusammenfassung</th><th className="col-low">Akteur</th><th className="col-mid">Filiale</th><th>Aktion öffnen</th></tr></thead>
          <tbody>{entries.map((entry) => <tr key={entry.id} aria-selected={selected === entry.id}>
            <td><time dateTime={entry.createdAt}>{formattedTime(entry.createdAt)}</time></td>
            <td>{entityTypeLabel(entry.entityType)}</td><td>{actionLabel(entry.action)}</td><td className="cell-wrap">{entry.summary || "–"}</td>
            <td className="col-low">{entry.actorLabel || entry.actorRole || "System"}</td><td className="col-mid">{storeName(entry.storeId)}</td>
            <td><button type="button" className="button" aria-label={`Details zu ${entry.summary || entry.action} öffnen`} onClick={() => setSelected(entry.id)}>Details</button></td>
          </tr>)}</tbody></DataTable>
        {moreFailure && <p className="field-error" role="alert">{moreFailure}</p>}
        {nextCursor && <div className="pager"><button type="button" className="button" disabled={loadingMore} onClick={() => void loadMore()}>{loadingMore ? "Lädt …" : "Mehr laden"}</button></div>}
      </section>)}
    {selected && <aside className="notice audit-detail" aria-label="Eintrag im Detail" tabIndex={-1} ref={detailPanel}>
      <div className="section-heading"><h3>Eintrag im Detail</h3><button type="button" className="button" onClick={() => setSelected(null)}>Schließen</button></div>
      {detailFailure && <ErrorState message={detailFailure} title="Eintrag nicht verfügbar" onRetry={() => { const id = selected; setSelected(null); setTimeout(() => setSelected(id), 0); }} />}
      {!detailFailure && !detail && <LoadingState>Eintrag wird geladen …</LoadingState>}
      {detail && <>
        <dl className="detail-facts"><div><dt>Zeit</dt><dd>{formattedTime(detail.createdAt)}</dd></div><div><dt>Objekt</dt><dd>{entityTypeLabel(detail.entityType)}</dd></div><div><dt>Aktion</dt><dd>{actionLabel(detail.action)}</dd></div><div><dt>Akteur</dt><dd>{detail.actorLabel || detail.actorRole || "System"}</dd></div></dl>
        <p>{detail.summary || "–"}</p>
        <h4>Vorher</h4>{detail.beforeTruncated ? <p className="notice">{truncationNotice("Vorher")}</p> : before ? <pre className="audit-snapshot">{before}</pre> : <p>Kein Stand gespeichert.</p>}
        <h4>Nachher</h4>{detail.afterTruncated ? <p className="notice">{truncationNotice("Nachher")}</p> : after ? <pre className="audit-snapshot">{after}</pre> : <p>Kein Stand gespeichert.</p>}
      </>}
    </aside>}
  </div>;
}
