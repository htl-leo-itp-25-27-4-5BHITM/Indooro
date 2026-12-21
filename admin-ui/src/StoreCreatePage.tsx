import { EmptyState } from "./EmptyState";
import { PageHeader } from "./PageHeader";
import { describeError, ErrorState, LoadingState } from "./PageState";
import { useEffect, useRef, useState, type FormEvent } from "react";
import { ApiClientError, type ApiClient } from "./api/client";
import { errorId, fieldProps, focusFirstInvalid } from "./formErrors";
import { isStoreScoped, type CurrentUser } from "./routes";

interface Region { id: string; code: string; name: string; status: string }
interface CreatedStore { id: string; name: string }

export function StoreCreatePage({ api, user }: { api: ApiClient; user: CurrentUser }) {
  const [regions, setRegions] = useState<Region[]>([]);
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [fieldErrors, setFieldErrors] = useState<Record<string, string[]>>({});
  const [saving, setSaving] = useState(false);
  const [revision, setRevision] = useState(0);
  const form = useRef<HTMLFormElement>(null);
  const hasErrors = Object.keys(fieldErrors).length > 0;
  // Only the step from no errors to errors moves focus, so later re-renders leave the user's focus alone.
  useEffect(() => { if (hasErrors) focusFirstInvalid(form.current); }, [hasErrors]);
  useEffect(() => {
    if (isStoreScoped(user.role)) return;
    const controller = new AbortController();
    setLoading(true);
    api.get<Region[]>("/api/regions?status=ACTIVE", { signal: controller.signal })
      .then((result) => { if (!controller.signal.aborted) { if (!Array.isArray(result)) throw new Error("Die Regionsdaten sind unvollständig."); setRegions(result); setLoadError(null); } })
      .catch((cause: unknown) => { if (!controller.signal.aborted) setLoadError(describeError(cause, "Regionen konnten nicht geladen werden.")); })
      .finally(() => { if (!controller.signal.aborted) setLoading(false); });
    return () => controller.abort();
  }, [api, user.role, revision]);

  if (isStoreScoped(user.role)) return <section role="alert" className="notice"><h1>Zugriff verweigert</h1><p>Einen neuen Store legen nur Administratoren und Regionsmanager an.</p></section>;
  const submit = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    if (saving) return;
    const form = new FormData(event.currentTarget);
    const latitude = String(form.get("latitude") ?? "").trim();
    const longitude = String(form.get("longitude") ?? "").trim();
    setSaving(true); setError(null); setFieldErrors({});
    try {
      const response = await api.post<CreatedStore>("/api/stores", {
        regionId: String(form.get("regionId")), storeCode: String(form.get("storeCode")).trim(), name: String(form.get("name")).trim(),
        street: String(form.get("street")).trim(), zipCode: String(form.get("zipCode")).trim(), city: String(form.get("city")).trim(), country: String(form.get("country")).trim(),
        latitude: latitude ? Number(latitude) : null, longitude: longitude ? Number(longitude) : null,
        notes: String(form.get("notes") ?? "").trim() || null
      });
      if (!response?.id) throw new Error("Der Server hat den neuen Store nicht bestätigt.");
      // Straight to the new store; saving stays true so the form cannot be sent twice while the page changes.
      window.location.assign(`/admin/next/stores/detail/?storeId=${encodeURIComponent(response.id)}&created=1`);
    } catch (cause) {
      setError(describeError(cause, "Store konnte nicht angelegt werden."));
      if (cause instanceof ApiClientError) setFieldErrors(cause.fieldErrors);
      setSaving(false);
    }
  };
  return <div className="page store-create-page">
    <PageHeader title="Store anlegen" actions={<a className="button" href="/admin/next/stores/">Zurück zur Liste</a>} />
    <p className="help-text">Erfassen Sie die Stammdaten. Danach ordnen Sie Beacons zu und erstellen das Layout.</p>
    {loadError && <ErrorState message={loadError} onRetry={() => setRevision((value) => value + 1)} />}
    {loading && <LoadingState>Regionen werden geladen …</LoadingState>}
    {!loading && !loadError && regions.length === 0 && <EmptyState announce action={user.role === "admin" ? <a className="button primary" href="/admin/next/regions/">Region anlegen</a> : <a className="button primary" href="/admin/next/regions/">Regionen prüfen</a>}>{user.role === "region-manager" ? "In Ihrer Zuständigkeit gibt es keine aktive Region." : "Es gibt keine aktive Region. Legen Sie zuerst eine Region an."}</EmptyState>}
    {!loading && !loadError && regions.length > 0 && <form ref={form} className="detail-form" onSubmit={submit}>
      {error && <p className="full notice error-state" role="alert">{error}</p>}
      <label className="field-half">Region<select name="regionId" {...fieldProps("store-create", "regionId", fieldErrors)} required defaultValue={user.role === "region-manager" ? user.scope?.regionId ?? regions[0].id : regions[0].id} disabled={user.role === "region-manager"}>{regions.map((region) => <option key={region.id} value={region.id}>{region.code} · {region.name}</option>)}</select>{user.role === "region-manager" && <input type="hidden" name="regionId" value={user.scope?.regionId ?? regions[0].id} />}{fieldErrors.regionId && <small id={errorId("store-create", "regionId")}>{fieldErrors.regionId.join(" ")}</small>}</label>
      {([ ["storeCode", "Store-Code", 50], ["name", "Name", 150], ["street", "Straße", 150], ["zipCode", "PLZ", 20], ["city", "Ort", 100], ["country", "Land", 100] ] as const).map(([name, label, max]) => <label key={name} className={`field-${name}`}>{label}<input name={name} {...fieldProps("store-create", name, fieldErrors)} maxLength={max} required />{fieldErrors[name] && <small id={errorId("store-create", name)}>{fieldErrors[name].join(" ")}</small>}</label>)}
      <label className="field-half">Breitengrad<input name="latitude" type="number" step="any" min="-90" max="90" /></label><label className="field-half">Längengrad<input name="longitude" type="number" step="any" min="-180" max="180" /></label>
      <label className="full">Notizen<textarea name="notes" rows={3} maxLength={2000} /></label>
      <div className="form-actions"><button className="primary" type="submit" disabled={saving}>{saving ? "Legt an …" : "Store anlegen"}</button><a className="button" href="/admin/next/stores/">Abbrechen</a></div>
    </form>}
  </div>;
}
