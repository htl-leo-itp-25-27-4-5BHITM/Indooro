import { EmptyState } from "./EmptyState";
import { ErrorState, describeError, LoadingState } from "./PageState";
import { useEffect, useRef, useState, type FormEvent } from "react";
import { ApiClientError, type ApiClient } from "./api/client";
import { canManageOffers, canManageStore, canWrite, isStoreScoped, type CurrentUser } from "./routes";
import { READINESS_PROFILE_OPTIONS, profileLabel } from "./readiness";
import { errorId, fieldProps, focusFirstInvalid } from "./formErrors";
import { StoreSetupSection } from "./StoreSetupSection";

interface Region { id: string; code: string; name: string }
interface StoreDetail {
  id: string; storeCode: string; name: string; street: string; zipCode: string; city: string; country: string;
  latitude: number | null; longitude: number | null; notes: string | null; status: string;
  region: Region; activeLayout: { id: string; versionNo: number } | null; readinessProfile?: string; released?: boolean;
}
interface BeaconAssignment { beaconId: string; beaconCode: string; identityKey: string; assignedAt: string; isActive?: boolean }
interface FreeBeacon { id: string; beaconCode: string; identityKey: string }
interface LayoutVersion { layoutId: string; versionNo: number; status: string; layoutName: string | null; createdAt: string; activatedAt?: string | null }
interface AuditEntry { id: string; entityType?: string; action: string; summary: string; actorLabel: string; actorRole?: string; createdAt: string }
interface StoreData { store: StoreDetail; regions: Region[]; beacons: BeaconAssignment[]; versions: LayoutVersion[]; audit: AuditEntry[]; free: FreeBeacon[] }

const LAYOUT_STATUS_TEXT: Record<string, string> = { DRAFT: "Entwurf", ACTIVE: "Aktiv", ARCHIVED: "Archiviert" };

function formattedDate(value?: string | null): string {
  if (!value) return "–";
  const date = new Date(value);
  return Number.isNaN(date.getTime()) ? "–" : date.toLocaleString("de-AT");
}

export function StoreDetailPage({ api, user }: { api: ApiClient; user: CurrentUser }) {
  const storeId = new URLSearchParams(window.location.search).get("storeId");
  const [data, setData] = useState<StoreData | null>(null);
  const [error, setError] = useState<{ message: string; forbidden: boolean } | null>(null);
  const [mutationError, setMutationError] = useState<string | null>(null);
  const [fieldErrors, setFieldErrors] = useState<Record<string, string[]>>({});
  const [notice, setNotice] = useState<string | null>(null);
  // Set by "Store anlegen", which lands here directly; the flag leaves the URL so a reload does not repeat the notice.
  const [created] = useState(() => new URLSearchParams(window.location.search).get("created") === "1");
  const [busy, setBusy] = useState(false);
  const [editing, setEditing] = useState(() => new URLSearchParams(window.location.search).get("edit") === "1");
  const [revision, setRevision] = useState(0);
  const [selectedBeacon, setSelectedBeacon] = useState("");
  const form = useRef<HTMLFormElement>(null);
  const hasErrors = Object.keys(fieldErrors).length > 0;
  // Only the step from no errors to errors moves focus, so later re-renders leave the user's focus alone.
  useEffect(() => { if (hasErrors) focusFirstInvalid(form.current); }, [hasErrors]);

  useEffect(() => {
    if (!created) return;
    const url = new URL(window.location.href);
    url.searchParams.delete("created");
    window.history.replaceState(null, "", `${url.pathname}${url.search}${url.hash}`);
  }, [created]);

  useEffect(() => {
    if (!storeId) return;
    const controller = new AbortController();
    const path = `/api/stores/${encodeURIComponent(storeId)}`;
    setData(null); setError(null);
    Promise.all([
      api.get<StoreDetail>(path, { signal: controller.signal }),
      api.get<Region[]>("/api/regions", { signal: controller.signal }),
      api.get<BeaconAssignment[]>(`${path}/beacons`, { signal: controller.signal }),
      api.get<LayoutVersion[]>(`${path}/layout/versions`, { signal: controller.signal }),
      api.get<{ entries: AuditEntry[] }>(`${path}/audit`, { signal: controller.signal }),
      isStoreScoped(user.role) ? Promise.resolve([] as FreeBeacon[]) : api.get<FreeBeacon[]>("/api/beacons/free", { signal: controller.signal })
    ]).then(([store, regions, beacons, versions, audit, free]) => {
      if (controller.signal.aborted) return;
      if (!store?.id || !Array.isArray(regions) || !Array.isArray(beacons) || !Array.isArray(versions) || !Array.isArray(audit?.entries) || !Array.isArray(free)) throw new Error("Store-Daten sind unvollständig.");
      setData({ store, regions, beacons, versions, audit: audit.entries, free });
      setError(null);
    }).catch((cause: unknown) => { if (!controller.signal.aborted) setError({
      message: describeError(cause, "Store konnte nicht geladen werden."),
      forbidden: cause instanceof ApiClientError && cause.kind === "forbidden"
    }); });
    return () => controller.abort();
  }, [api, storeId, user.role, revision]);

  if (!storeId) return <section className="notice" role="alert"><h1>Store auswählen</h1><a href="/admin/next/stores/">Zur Store-Liste</a></section>;
  if (error) return <ErrorState headingLevel={1} title={error.forbidden ? "Zugriff verweigert" : "Store konnte nicht geladen werden"} message={error.message} onRetry={() => setRevision((value) => value + 1)} />;
  if (!data) return <><h1 className="visually-hidden">Store</h1><LoadingState>Store wird geladen …</LoadingState></>;

  const { store, regions, beacons, versions, audit, free } = data;
  const path = `/api/stores/${encodeURIComponent(store.id)}`;
  const leaveEditing = () => {
    setEditing(false);
    const url = new URL(window.location.href);
    if (url.searchParams.has("edit")) {
      url.searchParams.delete("edit");
      window.history.replaceState(null, "", `${url.pathname}${url.search}${url.hash}`);
    }
  };
  const mutate = async (action: () => Promise<unknown>, success: string) => {
    if (busy) return;
    setBusy(true); setMutationError(null); setFieldErrors({}); setNotice(null);
    try {
      await action();
      setNotice(success);
      leaveEditing();
      setSelectedBeacon("");
      setRevision((value) => value + 1);
    } catch (cause) {
      setMutationError(describeError(cause, "Änderung fehlgeschlagen."));
      if (cause instanceof ApiClientError) setFieldErrors(cause.fieldErrors);
    } finally { setBusy(false); }
  };
  const submit = (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    const form = new FormData(event.currentTarget);
    const latitude = String(form.get("latitude") ?? "").trim();
    const longitude = String(form.get("longitude") ?? "").trim();
    void mutate(() => api.put(path, {
      regionId: String(form.get("regionId")), storeCode: String(form.get("storeCode")).trim(), name: String(form.get("name")).trim(),
      street: String(form.get("street")).trim(), zipCode: String(form.get("zipCode")).trim(), city: String(form.get("city")).trim(), country: String(form.get("country")).trim(),
      latitude: latitude ? Number(latitude) : null, longitude: longitude ? Number(longitude) : null, notes: String(form.get("notes") ?? "").trim() || null,
      // Only admins may change the coverage profile; for everyone else the field stays out and the server keeps the value.
      ...(user.role === "admin" && form.get("readinessProfile") ? { readinessProfile: String(form.get("readinessProfile")) } : {})
    }), "Store gespeichert.");
  };
  const canAssign = !isStoreScoped(user.role) && canWrite(user.role) && store.status === "ACTIVE";
  const canEditStore = canManageStore(user.role);
  const canChangeBeacons = canWrite(user.role);
  const canArchive = user.role === "admin" && canEditStore && store.status === "ACTIVE";
  // A server that predates the release gate omits the field; those stores are visible.
  const released = store.released ?? true;

  return <div className="store-detail-page">
    <div className="page-intro"><div><p className="eyebrow">{store.region.code} · {store.storeCode}</p><h1>{store.name}</h1><p>{store.street}, {store.zipCode} {store.city} · {store.status === "ACTIVE" ? "Aktiv" : "Archiviert"}</p></div><div className="form-actions"><a className="button" href={`/admin/next/stores/readiness/?storeId=${encodeURIComponent(store.id)}`}>Pilot-Bereitschaft</a>{canManageOffers(user.role) && <a className="button" href={`/admin/next/stores/offers/?storeId=${encodeURIComponent(store.id)}`}>Angebote</a>}<a className="button" href={`/admin/next/stores/anchors/?storeId=${encodeURIComponent(store.id)}`}>QR-Codes drucken</a><a className="button" href="/admin/next/stores/">Zur Store-Liste</a></div></div>
    {created && !notice && <p className="notice success-state" role="status">Store „{store.name}“ wurde angelegt.</p>}
    {notice && <p className="notice success-state" role="status">{notice}</p>}
    {mutationError && <div className="notice error-state" role="alert"><strong>Änderung nicht gespeichert</strong><p>{mutationError}</p></div>}
    <StoreSetupSection api={api} user={user} store={store} refreshKey={revision} />
    {store.status === "ACTIVE" && <section className="notice detail-section" aria-labelledby="release-title"><div className="section-heading"><h3 id="release-title">Kundenansicht</h3><span className={`status-pill ${released ? "ready" : "missing"}`}>{released ? "Freigegeben" : "Nicht freigegeben"}</span></div>
      <p>{released ? "Kunden sehen diesen Markt in der Marktliste der App und der Kundenseite." : "Dieser Markt ist für Kunden noch nicht sichtbar. Geben Sie ihn frei, sobald Layout, Beacons und Produkte stehen (siehe Pilot-Bereitschaft)."}</p>
      {user.role === "admin" ? (released
        ? <button className="button" disabled={busy} onClick={() => { if (window.confirm(`Freigabe für ${store.name} zurücknehmen? Der Markt verschwindet aus der Marktliste der Kunden.`)) void mutate(() => api.request(`${path}/withdraw`, { method: "PATCH" }), "Freigabe zurückgenommen."); }}>Freigabe zurücknehmen</button>
        : <button className="button primary" disabled={busy} onClick={() => { if (window.confirm(`${store.name} für Kunden freigeben? Der Markt erscheint sofort in der Marktliste.`)) void mutate(() => api.request(`${path}/release`, { method: "PATCH" }), "Store für Kunden freigegeben."); }}>Für Kunden freigeben</button>)
        : <small>Nur ein Administrator kann einen Markt freigeben oder zurücknehmen.</small>}
    </section>}
    <section className="notice detail-section" aria-labelledby="store-data-title"><div className="section-heading"><h3 id="store-data-title">Stammdaten</h3>{canEditStore && store.status === "ACTIVE" && !editing && <button className="button" onClick={() => setEditing(true)}>Bearbeiten</button>}</div>
      {editing && canEditStore && store.status === "ACTIVE" ? <form ref={form} key={store.id} className="detail-form" onSubmit={submit}>
        <label>Region<select name="regionId" {...fieldProps("store-edit", "regionId", fieldErrors)} defaultValue={store.region.id} required disabled={user.role !== "admin"}>{regions.map((region) => <option key={region.id} value={region.id}>{region.code} · {region.name}</option>)}</select>{user.role !== "admin" && <input type="hidden" name="regionId" value={store.region.id} />}{fieldErrors.regionId && <small id={errorId("store-edit", "regionId")}>{fieldErrors.regionId.join(" ")}</small>}</label>
        {([ ["storeCode", "Store-Code", store.storeCode, 50], ["name", "Name", store.name, 150], ["street", "Straße", store.street, 150], ["zipCode", "PLZ", store.zipCode, 20], ["city", "Ort", store.city, 100], ["country", "Land", store.country, 100] ] as const).map(([name, label, value, max]) => <label key={name}>{label}<input name={name} {...fieldProps("store-edit", name, fieldErrors)} defaultValue={value} maxLength={max} required />{fieldErrors[name] && <small id={errorId("store-edit", name)}>{fieldErrors[name].join(" ")}</small>}</label>)}
        <label>Breitengrad<input name="latitude" type="number" step="any" min="-90" max="90" defaultValue={store.latitude ?? ""} /></label><label>Längengrad<input name="longitude" type="number" step="any" min="-180" max="180" defaultValue={store.longitude ?? ""} /></label>
        {user.role === "admin" && <label>Abdeckungsprofil<select name="readinessProfile" defaultValue={store.readinessProfile ?? "market"}>{READINESS_PROFILE_OPTIONS.map((option) => <option key={option.value} value={option.value}>{option.label}</option>)}</select><small>Bestimmt die Abdeckungsregel der Pilot-Bereitschaft.</small></label>}
        <label className="full">Notizen<textarea name="notes" rows={3} maxLength={2000} defaultValue={store.notes ?? ""} /></label>
        <div className="form-actions"><button className="button primary" type="submit" disabled={busy}>{busy ? "Speichert …" : "Speichern"}</button><button className="button" type="button" onClick={() => { leaveEditing(); setMutationError(null); }}>Abbrechen</button></div>
      </form> : <dl className="detail-facts"><div><dt>Region</dt><dd>{store.region.name}</dd></div><div><dt>Land</dt><dd>{store.country}</dd></div><div><dt>Koordinaten</dt><dd>{store.latitude == null || store.longitude == null ? "Nicht gesetzt" : `${store.latitude}, ${store.longitude}`}</dd></div><div><dt>Abdeckungsprofil</dt><dd>{profileLabel(store.readinessProfile ?? "market")}</dd></div><div><dt>Notizen</dt><dd>{store.notes || "–"}</dd></div></dl>}
    </section>
    <section className="notice detail-section" aria-labelledby="beacons-title"><div className="section-heading"><h3 id="beacons-title">Beacons ({beacons.length})</h3></div>
      {beacons.length ? <ul className="detail-list">{beacons.map((beacon) => <li key={beacon.beaconId}><span><strong>{beacon.beaconCode}</strong><small className="long-id">{beacon.identityKey} · Zugeordnet am {formattedDate(beacon.assignedAt)}</small></span>{canChangeBeacons && <button className="button" disabled={busy} onClick={() => { if (window.confirm(`Beacon ${beacon.beaconCode} freigeben?`)) void mutate(() => api.post(`/api/beacons/${encodeURIComponent(beacon.beaconId)}/release`, {}), "Beacon freigegeben."); }}>Freigeben</button>}</li>)}</ul> : <EmptyState action={<a className="button primary" href={`/admin/next/beacons/?storeId=${encodeURIComponent(store.id)}`}>Beacons verwalten</a>}>Keine Beacons zugeordnet.</EmptyState>}
      {canAssign && <div className="inline-action"><label>Freien Beacon zuordnen<select value={selectedBeacon} onChange={(event) => setSelectedBeacon(event.target.value)}><option value="">Beacon wählen</option>{free.map((beacon) => <option key={beacon.id} value={beacon.id}>{beacon.beaconCode} · {beacon.identityKey}</option>)}</select></label><button className="button primary" disabled={busy || !selectedBeacon} onClick={() => void mutate(() => api.post(`/api/beacons/${encodeURIComponent(selectedBeacon)}/assign`, { storeId: store.id }), "Beacon zugeordnet.")}>Zuordnen</button></div>}
    </section>
    <section className="notice detail-section" aria-labelledby="layouts-title"><div className="section-heading"><h3 id="layouts-title">Layout-Versionen</h3><a className="button" href={`/admin/next/editor/?storeId=${encodeURIComponent(store.id)}`}>Layout Editor öffnen</a></div>
      <p>{store.activeLayout ? `Aktiv: Version ${store.activeLayout.versionNo}` : "Noch kein aktives Layout. Ein Entwurf kann im Editor angelegt werden."}</p>
      {versions.length > 0 && <ul className="detail-list">{versions.map((version) => <li key={version.layoutId}><span><strong>v{version.versionNo} · {version.layoutName || "Layout"} · {LAYOUT_STATUS_TEXT[version.status] ?? version.status}</strong><small>Erstellt am {formattedDate(version.createdAt)}{version.activatedAt ? ` · Aktiviert am ${formattedDate(version.activatedAt)}` : ""}</small></span><a href={`/admin/next/editor/?storeId=${encodeURIComponent(store.id)}&layoutId=${encodeURIComponent(version.layoutId)}`}>Im Editor öffnen</a></li>)}</ul>}
    </section>
    <section className="notice detail-section" aria-labelledby="audit-title"><div className="section-heading audit-heading"><h3 id="audit-title">Änderungsverlauf</h3><a className="button" href={`/admin/next/audit/?storeId=${encodeURIComponent(store.id)}`}>Alle Änderungen</a></div>{audit.length ? <ul className="detail-list">{audit.map((entry) => <li key={entry.id}><span><strong>{entry.summary || "Änderung"}</strong><small>{[entry.entityType, entry.action, entry.actorLabel || entry.actorRole || "System"].filter(Boolean).join(" · ")}</small></span><time dateTime={entry.createdAt}>{formattedDate(entry.createdAt)}</time></li>)}</ul> : <EmptyState action={<button type="button" className="button primary" onClick={() => setRevision((value) => value + 1)}>Erneut prüfen</button>}>Keine Änderungen protokolliert.</EmptyState>}</section>
    {canArchive && <section className="notice detail-section"><h3>Store archivieren</h3><p>Beim Archivieren werden alle Beacon-Zuordnungen freigegeben.</p><button className="button danger-button" disabled={busy} onClick={() => { if (window.confirm(`Store ${store.name} archivieren und Beacons freigeben?`)) void mutate(() => api.request(`${path}/archive`, { method: "PATCH" }), "Store archiviert."); }}>Archivieren</button></section>}
  </div>;
}
