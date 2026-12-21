import { ErrorState, describeError, formatDateTime, formatNumber, LoadingState } from "./PageState";
import { useCallback, useEffect, useState } from "react";
import { ApiClientError, type ApiClient } from "./api/client";
import { isStoreScoped, type CurrentUser } from "./routes";
import { EmptyState } from "./EmptyState";
import { PageHeader } from "./PageHeader";

interface StorePage { totalElements: number }
interface Region { id: string }
interface Beacon { id: string }
interface AuditEntry { id: string; action: string; summary: string | null; createdAt: string }
interface AuditResponse { entries: AuditEntry[] }

export interface DashboardSummary {
  regions: number;
  stores: number;
  storesWithoutLayout: number;
  freeBeacons: number;
  activity: AuditEntry[];
}

export async function loadDashboardSummary(api: ApiClient, user: CurrentUser, signal?: AbortSignal): Promise<DashboardSummary> {
  const options = { signal };
  const [regions, stores, withoutLayout, freeBeacons, activity] = await Promise.all([
    api.get<Region[]>("/api/regions", options),
    api.get<StorePage>("/api/stores?size=1", options),
    api.get<StorePage>("/api/stores?size=1&hasActiveLayout=false", options),
    api.get<Beacon[]>("/api/beacons/free", options),
    user.role === "admin" ? api.get<AuditResponse>("/api/admin/logs?limit=8", options) : Promise.resolve({ entries: [] })
  ]);
  if (!Array.isArray(regions) || !Array.isArray(freeBeacons) || !Number.isFinite(stores?.totalElements) || !Number.isFinite(withoutLayout?.totalElements) || !Array.isArray(activity?.entries)) {
    throw new ApiClientError("invalid-response", 200, "Dashboard-Daten sind unvollständig.");
  }
  return {
    regions: regions.length,
    stores: stores.totalElements,
    storesWithoutLayout: withoutLayout.totalElements,
    freeBeacons: freeBeacons.length,
    activity: activity.entries.slice(0, 8)
  };
}

function Metric({ label, value }: { label: string; value: number }) {
  return <div className="metric"><dt>{label}</dt><dd>{formatNumber(value)}</dd></div>;
}

export function Dashboard({ api, user }: { api: ApiClient; user: CurrentUser }) {
  const [data, setData] = useState<DashboardSummary | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [revision, setRevision] = useState(0);
  const retry = useCallback(() => setRevision((value) => value + 1), []);

  useEffect(() => {
    const controller = new AbortController();
    setData(null);
    setError(null);
    loadDashboardSummary(api, user, controller.signal)
      .then((summary) => { if (!controller.signal.aborted) setData(summary); })
      .catch((cause: unknown) => {
        if (controller.signal.aborted) return;
        setError(describeError(cause, "Dashboard konnte nicht geladen werden."));
      });
    return () => controller.abort();
  }, [api, user, revision]);

  const attention = data ? data.storesWithoutLayout + data.freeBeacons : 0;
  return <div className="page dashboard-page">
    <PageHeader title="Dashboard" actions={!isStoreScoped(user.role) ? <a className="button primary" href="/admin/next/stores/new/">Store anlegen</a> : undefined} />
    {error && <ErrorState message={error} onRetry={retry} />}
    {!data && !error && <LoadingState>Dashboard wird geladen …</LoadingState>}
    {data && !error && <div className="page-split">
      <div className="page-split-main">
        <section className="page-section" aria-labelledby="attention-title"><div className="page-section-heading"><h2 id="attention-title">Einrichtung</h2></div>
          {data.stores === 0 ? <EmptyState action={!isStoreScoped(user.role) ? <a className="button primary" href="/admin/next/stores/new/">Ersten Store anlegen</a> : undefined}>Noch keine Stores vorhanden.</EmptyState> : attention === 0 ? <p>Keine offenen Einrichtungshinweise.</p> : <ul className="warning-list">
            {data.storesWithoutLayout > 0 && <li><span><strong>{data.storesWithoutLayout} {data.storesWithoutLayout === 1 ? "Store" : "Stores"} ohne aktives Layout</strong><small>Entwurf prüfen und veröffentlichen.</small></span><a href="/admin/next/stores/?layout=missing">Layouts prüfen</a></li>}
            {data.freeBeacons > 0 && <li><span><strong>{data.freeBeacons} {data.freeBeacons === 1 ? "freier Beacon" : "freie Beacons"}</strong><small>Position im Store zuweisen.</small></span><a href="/admin/next/beacons/">Beacons zuweisen</a></li>}
          </ul>}
        </section>
        {user.role === "admin" && <section className="page-section activity" aria-labelledby="activity-title"><div className="page-section-heading"><h2 id="activity-title">Letzte Aktivitäten</h2><a href="/admin/next/server-logs/">Diagnose öffnen</a></div>
          {data.activity.length === 0 ? <EmptyState action={<a className="button" href="/admin/next/stores/">Stores öffnen</a>}>Keine Aktivitäten vorhanden.</EmptyState> : <ul>{data.activity.map((entry) => <li key={entry.id}><span>{entry.summary || entry.action}</span><time dateTime={entry.createdAt}>{formatDateTime(entry.createdAt)}</time></li>)}</ul>}
        </section>}
      </div>
      <div className="page-split-side">
        <section className="page-section" aria-label="Kennzahlen"><div className="page-section-heading"><h2>In Ihrem Zugriff</h2></div>
          <dl className="metrics">
            <Metric label="Regionen" value={data.regions} />
            <Metric label="Stores" value={data.stores} />
            <Metric label="Freie Beacons" value={data.freeBeacons} />
            <Metric label="Layouts offen" value={data.storesWithoutLayout} />
          </dl>
        </section>
      </div>
    </div>}
  </div>;
}
