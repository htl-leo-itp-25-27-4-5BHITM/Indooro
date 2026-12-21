import { EmptyState } from "./EmptyState";
import { describeError, ErrorState, formatDateTime, formatNumber, LoadingState } from "./PageState";
import { PageHeader } from "./PageHeader";
import { actionLabel, entityTypeLabel } from "./auditLabels";
import { useEffect, useState } from "react";
import type { ApiClient } from "./api/client";
import type { CurrentUser } from "./routes";
import { DataTable } from "./DataTable";

interface AuditLog { id: string; entityType: string; entityId: string | null; action: string; summary: string | null; actorRole: string | null; actorLabel: string | null; createdAt: string }
interface ErrorLog { id: string; statusCode: number; method: string; path: string; message: string; errorType: string | null; stackTrace: string | null; createdAt: string }
interface LogResponse<T> { entries: T[]; limit: number }

export function DiagnosticsPage({ api, user }: { api: ApiClient; user: CurrentUser }) {
  const [audit, setAudit] = useState<AuditLog[] | null>(null);
  const [errors, setErrors] = useState<ErrorLog[] | null>(null);
  const [failure, setFailure] = useState<string | null>(null);
  const [revision, setRevision] = useState(0);
  useEffect(() => {
    if (user.role !== "admin") return;
    const controller = new AbortController();
    setFailure(null);
    Promise.all([
      api.get<LogResponse<AuditLog>>("/api/admin/logs?limit=50", { signal: controller.signal }),
      api.get<LogResponse<ErrorLog>>("/api/admin/error-logs?limit=50", { signal: controller.signal })
    ]).then(([auditResult, errorResult]) => {
      if (controller.signal.aborted) return;
      if (!Array.isArray(auditResult?.entries) || !Array.isArray(errorResult?.entries)) throw new Error("Die Diagnosedaten sind unvollständig.");
      setAudit(auditResult.entries); setErrors(errorResult.entries);
    }).catch((cause: unknown) => { if (!controller.signal.aborted) setFailure(describeError(cause, "Diagnosedaten konnten nicht geladen werden.")); });
    return () => controller.abort();
  }, [api, user.role, revision]);
  if (user.role !== "admin") return <section className="notice" role="alert"><h1>Zugriff verweigert</h1><p>Die Diagnose sehen nur Administratoren.</p></section>;
  return <div className="page diagnostics-page">
    <PageHeader title="Diagnose" actions={<button type="button" onClick={() => { setAudit(null); setErrors(null); setRevision((value) => value + 1); }}>Aktualisieren</button>} />
    {failure && <ErrorState message={failure} title="Diagnose nicht verfügbar" onRetry={() => setRevision((value) => value + 1)} />}
    {!failure && (!audit || !errors) && <LoadingState>Diagnose wird geladen …</LoadingState>}
    {!failure && audit && errors && <>
      <section className="page-section" aria-labelledby="diagnostics-audit-title"><div className="page-section-heading"><h2 id="diagnostics-audit-title">Änderungsverlauf</h2><span className="section-count">{formatNumber(audit.length)} {audit.length === 1 ? "Eintrag" : "Einträge"}</span></div>{audit.length === 0 ? <EmptyState action={<a className="button primary" href="/admin/next/stores/">Zu den Stores</a>}>Es wurden noch keine Änderungen protokolliert.</EmptyState> : <DataTable label="Änderungs-Tabelle"><thead><tr><th>Zeit</th><th>Aktion</th><th>Zusammenfassung</th><th className="col-low">Akteur</th></tr></thead><tbody>{audit.map((entry) => <tr key={entry.id}><td className="cell-time"><time dateTime={entry.createdAt}>{formatDateTime(entry.createdAt, entry.createdAt)}</time></td><td>{entityTypeLabel(entry.entityType)} · {actionLabel(entry.action)}</td><td>{entry.summary || "–"}</td><td className="col-low cell-wrap">{entry.actorLabel || entry.actorRole || "System"}</td></tr>)}</tbody></DataTable>}</section>
      <section className="page-section" aria-labelledby="diagnostics-errors-title"><div className="page-section-heading"><h2 id="diagnostics-errors-title">Serverfehler</h2><span className="section-count">{formatNumber(errors.length)} {errors.length === 1 ? "Eintrag" : "Einträge"}</span></div>{errors.length === 0 ? <EmptyState action={<button type="button" className="primary" onClick={() => { setAudit(null); setErrors(null); setRevision((value) => value + 1); }}>Erneut prüfen</button>}>Es wurden keine Serverfehler protokolliert.</EmptyState> : <DataTable label="Serverfehler-Tabelle"><thead><tr><th>Zeit</th><th>Status</th><th>Anfrage</th><th>Fehler</th></tr></thead><tbody>{errors.map((entry) => <tr key={entry.id}><td className="cell-time"><time dateTime={entry.createdAt}>{formatDateTime(entry.createdAt, entry.createdAt)}</time></td><td>{entry.statusCode}</td><td className="cell-wrap">{entry.method} {entry.path}</td><td className="cell-wrap">{entry.message}<details><summary>{entry.stackTrace ? "Stacktrace" : "Details"}</summary><pre tabIndex={0}>{entry.stackTrace || JSON.stringify(entry, null, 2)}</pre></details></td></tr>)}</tbody></DataTable>}</section>
    </>}
  </div>;
}
