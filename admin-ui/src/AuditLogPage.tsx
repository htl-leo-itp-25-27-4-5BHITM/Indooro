import { useCallback, useEffect, useRef, useState, type FormEvent } from "react";
import type { ApiClient } from "./api/client";
import { DataTable } from "./DataTable";
import { EmptyState } from "./EmptyState";
import { describeError, ErrorState, formatDateTime, formatNumber, LoadingState } from "./PageState";
import { PageHeader } from "./PageHeader";
import { FilterBar, FilterField } from "./FilterBar";
import { RowActions } from "./RowActions";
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
        if (!Array.isArray(page?.entries)) throw new Error("Die Protokolldaten sind unvollständig.");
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
      if (!Array.isArray(page?.entries)) throw new Error("Die Protokolldaten sind unvollständig.");
      setEntries((current) => [...(current ?? []), ...page.entries]);
      setNextCursor(page.nextCursor ?? null);
    } catch (cause) {
      setMoreFailure(describeError(cause, "Weitere Einträge konnten nicht geladen werden. Bitte versuchen Sie es erneut."));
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

  const storeName = (id: string | null | undefined) => stores.find((store) => store.id === id)?.name ?? (id ? "Store" : "–");
  const before = detail ? snapshotText(detail.before) : null;
  const after = detail ? snapshotText(detail.after) : null;

  return <div className="page audit-page">
    <PageHeader title="Änderungsprotokoll" meta={entries ? `${formatNumber(entries.length)} geladen` : undefined}
      actions={<button type="button" onClick={() => setRevision((value) => value + 1)}>Aktualisieren</button>} />
    <FilterBar label="Filter" onSubmit={submit} actions={<><button className="primary" type="submit">Filtern</button><button type="button" onClick={reset}>Zurücksetzen</button></>}>
      <FilterField label="Store"><select value={draft.storeId} onChange={(event) => setDraft({ ...draft, storeId: event.currentTarget.value })}>
        <option value="">{user.role === "store-manager" ? "Mein Store" : "Alle Stores"}</option>
        {stores.map((store) => <option key={store.id} value={store.id}>{store.name}</option>)}
      </select></FilterField>
      <FilterField label="Objekt"><select value={draft.entityType} onChange={(event) => setDraft({ ...draft, entityType: event.currentTarget.value })}>
        <option value="">Alle</option>{ENTITY_TYPES.map((type) => <option key={type} value={type}>{entityTypeLabel(type)}</option>)}
      </select></FilterField>
      <FilterField label="Aktion"><select value={draft.action} onChange={(event) => setDraft({ ...draft, action: event.currentTarget.value })}>
        <option value="">Alle</option>{ACTIONS.map((action) => <option key={action} value={action}>{actionLabel(action)}</option>)}
      </select></FilterField>
      <FilterField label="Akteur"><input type="search" maxLength={120} value={draft.actor} placeholder="Name beginnt mit" onChange={(event) => setDraft({ ...draft, actor: event.currentTarget.value })} /></FilterField>
      <FilterField label="Von"><input type="datetime-local" onChange={(event) => setDraft({ ...draft, from: toInstant(event.currentTarget.value) })} /></FilterField>
      <FilterField label="Bis"><input type="datetime-local" onChange={(event) => setDraft({ ...draft, to: toInstant(event.currentTarget.value) })} /></FilterField>
    </FilterBar>
    {rangeError && <p className="field-error" role="alert">{rangeError}</p>}
    {failure && <ErrorState message={failure} title="Änderungsprotokoll nicht verfügbar" onRetry={() => setRevision((value) => value + 1)} />}
    {!failure && !entries && <LoadingState>Änderungsprotokoll wird geladen …</LoadingState>}
    {!failure && entries && (entries.length === 0
      ? <EmptyState announce action={<button type="button" className="button primary" onClick={reset}>Filter zurücksetzen</button>}>Für diese Auswahl gibt es keine Einträge. Ändern Sie die Filter oder setzen Sie sie zurück.</EmptyState>
      : <section className="page-section" aria-labelledby="audit-entries-title"><div className="page-section-heading"><h2 id="audit-entries-title">Einträge</h2></div>
        <DataTable label="Änderungsprotokoll-Tabelle"><thead><tr><th>Zeit</th><th>Objekt</th><th>Aktion</th><th>Zusammenfassung</th><th className="col-low">Akteur</th><th className="col-mid">Store</th><th>Aktionen</th></tr></thead>
          <tbody>{entries.map((entry) => <tr key={entry.id} aria-selected={selected === entry.id}>
            <td className="cell-time"><time dateTime={entry.createdAt}>{formatDateTime(entry.createdAt, entry.createdAt)}</time></td>
            <td>{entityTypeLabel(entry.entityType)}</td><td>{actionLabel(entry.action)}</td><td className="cell-wrap">{entry.summary || "–"}</td>
            <td className="col-low cell-wrap">{entry.actorLabel || entry.actorRole || "System"}</td><td className="col-mid"><span className="audit-store" title={storeName(entry.storeId)}>{storeName(entry.storeId)}</span></td>
            <td><RowActions primary={<button type="button" aria-label={`Details zu ${entry.summary || entry.action} öffnen`} onClick={() => setSelected(entry.id)}>Details</button>} /></td>
          </tr>)}</tbody></DataTable>
        {moreFailure && <p className="field-error" role="alert">{moreFailure}</p>}
        {nextCursor && <div className="pager"><button type="button" disabled={loadingMore} onClick={() => void loadMore()}>{loadingMore ? "Lädt …" : "Mehr laden"}</button></div>}
      </section>)}
    {selected && <aside className="panel audit-detail" aria-label="Eintrag im Detail" tabIndex={-1} ref={detailPanel}>
      <div className="page-section-heading"><h2>Eintrag im Detail</h2><button type="button" onClick={() => setSelected(null)}>Schließen</button></div>
      {detailFailure && <ErrorState message={detailFailure} title="Eintrag nicht verfügbar" onRetry={() => { const id = selected; setSelected(null); setTimeout(() => setSelected(id), 0); }} />}
      {!detailFailure && !detail && <LoadingState>Eintrag wird geladen …</LoadingState>}
      {detail && <>
        <dl className="detail-facts"><div><dt>Zeit</dt><dd>{formatDateTime(detail.createdAt, detail.createdAt)}</dd></div><div><dt>Objekt</dt><dd>{entityTypeLabel(detail.entityType)}</dd></div><div><dt>Aktion</dt><dd>{actionLabel(detail.action)}</dd></div><div><dt>Akteur</dt><dd>{detail.actorLabel || detail.actorRole || "System"}</dd></div></dl>
        <p>{detail.summary || "–"}</p>
        <h3>Vorher</h3>{detail.beforeTruncated ? <p className="help-text">{truncationNotice("Vorher")}</p> : before ? <pre className="audit-snapshot">{before}</pre> : <p>Kein Stand gespeichert.</p>}
        <h3>Nachher</h3>{detail.afterTruncated ? <p className="help-text">{truncationNotice("Nachher")}</p> : after ? <pre className="audit-snapshot">{after}</pre> : <p>Kein Stand gespeichert.</p>}
      </>}
    </aside>}
  </div>;
}
