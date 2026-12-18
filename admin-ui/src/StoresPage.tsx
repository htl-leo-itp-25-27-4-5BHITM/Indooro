import { describeError, ErrorState, formatNumber, LoadingState } from "./PageState";
import { useEffect, useState } from "react";
import { DataTable } from "./DataTable";
import type { ApiClient } from "./api/client";
import { isStoreScoped, type CurrentUser } from "./routes";
import { EmptyState } from "./EmptyState";
import { PageHeader } from "./PageHeader";
import { FilterBar, FilterField } from "./FilterBar";
import { RowActions } from "./RowActions";

interface Region { id: string; code: string; name: string }
interface StoreSummary {
  id: string; storeCode: string; name: string; city: string | null; status: string;
  region: Region | null; activeBeaconCount: number; hasActiveLayout: boolean;
}
interface StorePageResponse { content: StoreSummary[]; page: number; size: number; totalElements: number }

export interface StoreQuery { query: string; regionId: string; status: string; layout: string; sort: "name" | "storeCode" | "city"; page: number }

export function readStoreQuery(search: string): StoreQuery {
  const params = new URLSearchParams(search);
  const page = Number(params.get("page"));
  const status = params.get("status") ?? "ACTIVE";
  const layout = params.get("layout") ?? "";
  const sort = params.get("sort") ?? "name";
  return {
    query: (params.get("query") ?? "").slice(0, 120),
    regionId: params.get("regionId") ?? "",
    status: status === "ARCHIVED" ? status : "ACTIVE",
    layout: layout === "ready" || layout === "missing" ? layout : "",
    sort: sort === "storeCode" || sort === "city" ? sort : "name",
    page: Number.isInteger(page) && page > 0 ? page : 0
  };
}

export function storeQueryString(query: StoreQuery): string {
  const params = new URLSearchParams();
  if (query.query) params.set("query", query.query);
  if (query.regionId) params.set("regionId", query.regionId);
  if (query.status !== "ACTIVE") params.set("status", query.status);
  if (query.layout) params.set("layout", query.layout);
  if (query.sort !== "name") params.set("sort", query.sort);
  if (query.page) params.set("page", String(query.page));
  return params.toString();
}

export function storeApiPath(query: StoreQuery): string {
  const params = new URLSearchParams({ page: String(query.page), size: "20", status: query.status });
  if (query.query) params.set("query", query.query);
  if (query.regionId) params.set("regionId", query.regionId);
  if (query.layout) params.set("hasActiveLayout", String(query.layout === "ready"));
  if (query.sort !== "name") params.set("sort", query.sort);
  return `/api/stores?${params.toString()}`;
}

export function StoresPage({ api, user }: { api: ApiClient; user: CurrentUser }) {
  const query = readStoreQuery(window.location.search);
  const [page, setPage] = useState<StorePageResponse | null>(null);
  const [regions, setRegions] = useState<Region[]>([]);
  const [error, setError] = useState<string | null>(null);
  const [revision, setRevision] = useState(0);

  useEffect(() => {
    const controller = new AbortController();
    setPage(null); setError(null);
    Promise.all([
      api.get<StorePageResponse>(storeApiPath(query), { signal: controller.signal }),
      api.get<Region[]>("/api/regions", { signal: controller.signal })
    ]).then(([result, regionList]) => {
      if (controller.signal.aborted) return;
      if (!Array.isArray(result?.content) || !Number.isFinite(result.totalElements) || !Array.isArray(regionList)) throw new Error("Store-Daten sind unvollständig.");
      setPage(result);
      setRegions(regionList);
      setError(null);
    }).catch((cause: unknown) => {
      if (!controller.signal.aborted) setError(describeError(cause, "Stores konnten nicht geladen werden."));
    });
    return () => controller.abort();
  }, [api, revision]);

  const totalPages = page ? Math.ceil(page.totalElements / Math.max(1, page.size)) : 0;
  const pageLink = (next: number) => `/admin/next/stores/${storeQueryString({ ...query, page: next }) ? `?${storeQueryString({ ...query, page: next })}` : ""}`;
  return <div className="page stores-page">
    <PageHeader title="Stores" meta={page && !error ? `${formatNumber(page.totalElements)} ${page.totalElements === 1 ? "Store" : "Stores"}` : undefined}
      actions={!isStoreScoped(user.role) ? <a className="button primary" href="/admin/next/stores/new/">Store anlegen</a> : undefined} />
    <FilterBar label="Store-Filter" action="/admin/next/stores/" method="get" actions={<button className="button primary" type="submit">Anwenden</button>}>
      <FilterField label="Suche" size="wide"><input type="search" name="query" defaultValue={query.query} placeholder="Name, Code oder Ort" /></FilterField>
      <FilterField label="Region"><select key={regions.length} name="regionId" defaultValue={query.regionId}><option value="">Alle Regionen</option>{regions.map((region) => <option key={region.id} value={region.id}>{region.code} · {region.name}</option>)}</select></FilterField>
      <FilterField label="Status"><select name="status" defaultValue={query.status}><option value="ACTIVE">Aktiv</option><option value="ARCHIVED">Archiviert</option></select></FilterField>
      <FilterField label="Layout"><select name="layout" defaultValue={query.layout}><option value="">Alle</option><option value="ready">Aktiv</option><option value="missing">Fehlt</option></select></FilterField>
      <FilterField label="Sortierung"><select name="sort" defaultValue={query.sort}><option value="name">Name</option><option value="storeCode">Code</option><option value="city">Stadt</option></select></FilterField>
    </FilterBar>
    {error && <ErrorState message={error} title="Stores konnten nicht geladen werden" onRetry={() => setRevision((value) => value + 1)} />}
    {!page && !error && <LoadingState>Stores werden geladen …</LoadingState>}
    {page && !error && <section className="store-results" aria-label="Store-Ergebnisse">
      {page.content.length === 0 ? (query.query || query.regionId || query.layout || query.status !== "ACTIVE"
        ? <EmptyState action={<a className="button" href="/admin/next/stores/">Filter zurücksetzen</a>}>Keine Stores passen zu den Filtern.</EmptyState>
        : <EmptyState action={!isStoreScoped(user.role) ? <a className="button primary" href="/admin/next/stores/new/">Ersten Store anlegen</a> : undefined}>Noch keine Stores vorhanden.</EmptyState>) : <DataTable label="Store-Tabelle"><thead><tr><th>Store</th><th className="col-low">Region</th><th className="col-mid">Ort</th><th className="col-mid cell-num">Beacons</th><th>Layout</th><th>Aktionen</th></tr></thead><tbody>{page.content.map((store) => <tr key={store.id}>
        <td><strong>{store.name}</strong><small className="cell-code">{store.storeCode}</small></td><td className="col-low">{store.region?.name ?? "–"}</td><td className="col-mid">{store.city || "–"}</td><td className="col-mid cell-num">{formatNumber(store.activeBeaconCount)}</td><td><span className={`status-pill ${store.hasActiveLayout ? "ready" : "missing"}`}>{store.hasActiveLayout ? "Aktiv" : "Fehlt"}</span></td><td><RowActions primary={<a href={`/admin/next/stores/detail/?storeId=${encodeURIComponent(store.id)}`}>Details</a>} menuLabel={`Weitere Aktionen für ${store.name}`} menu={() => <>
          {store.status === "ACTIVE" && <a href={`/admin/next/stores/detail/?storeId=${encodeURIComponent(store.id)}&edit=1`}>Bearbeiten</a>}
          <a href={`/admin/next/editor/?storeId=${encodeURIComponent(store.id)}`}>Editor</a>
        </>} /></td>
      </tr>)}</tbody></DataTable>}
      <div className="pager"><span>{page.totalElements ? `${page.page * page.size + 1}–${Math.min((page.page + 1) * page.size, page.totalElements)} von ${page.totalElements}` : "0 Ergebnisse"}{totalPages > 1 && ` · Seite ${page.page + 1} von ${totalPages}`}</span><div>{page.page > 0 && <a className="button" href={pageLink(page.page - 1)}>Zurück</a>}{page.page + 1 < totalPages && <a className="button" href={pageLink(page.page + 1)}>Weiter</a>}</div></div>
    </section>}
  </div>;
}
