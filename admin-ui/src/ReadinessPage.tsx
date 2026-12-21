import { ErrorState, LoadingState, formatDate, formatNumber } from "./PageState";
import { findingLabel } from "./findingCodes";
import { PageHeader } from "./PageHeader";
import { useEffect, useState, type FormEvent } from "react";
import type { ApiClient } from "./api/client";
import { fetchStoreReadiness, type ReadinessFinding, type ReadinessReport } from "./api/readiness";
import type { CurrentUser } from "./routes";
import {
  BEACON_CONSISTENCY_CODES,
  beaconConsistencyText,
  coverageSummary,
  describeReadinessError,
  findingMessage,
  formatRadius,
  groupFindings,
  isReachabilityFinding,
  locationText,
  reachabilitySummaryText,
  INITIAL_RADIUS_FIELD,
  parseRadiusInput,
  radiusFieldAfterReport,
  radiusFieldApplied,
  radiusFieldTyped,
  profileLabel,
  readinessToMarkdown,
  ruleText,
  statusLabel
} from "./readiness";

interface StoreHeader { storeCode: string; name: string }
type LoadError = ReturnType<typeof describeReadinessError>;

async function copyToClipboard(text: string): Promise<boolean> {
  try {
    if (!navigator.clipboard?.writeText) return false;
    await navigator.clipboard.writeText(text);
    return true;
  } catch {
    return false;
  }
}

function FindingItem({ finding, storeId }: { finding: ReadinessFinding; storeId: string }) {
  const details = [
    finding.beaconCode ? `Beacon ${finding.beaconCode}` : null,
    finding.layoutCode ? `Layout-Code ${finding.layoutCode}` : null,
    finding.productId != null ? `Produkt ${finding.productId}` : null,
    finding.elementId ? `Element ${finding.elementId}` : null,
    locationText(finding)
  ].filter(Boolean);
  // The editor reads elementId from the URL and selects that element.
  const editorHref = finding.elementId
    ? `/admin/next/editor/?storeId=${encodeURIComponent(storeId)}&elementId=${encodeURIComponent(finding.elementId)}`
    : null;
  // The product page takes the store and searches by ID, which narrows the list to the affected product.
  const productHref = `/admin/next/products/?storeId=${encodeURIComponent(storeId)}${finding.productId != null ? `&q=${encodeURIComponent(String(finding.productId))}` : ""}`;
  // Registry problems are fixed on the beacon page (identity) or in the editor (layout element).
  const beaconHref = BEACON_CONSISTENCY_CODES.includes(finding.code) && finding.beaconCode ? "/admin/next/beacons/" : null;
  // A registered beacon that is missing in the layout is placed in the editor.
  const placeHref = finding.code === "BEACON_ASSIGNED_NOT_PLACED" ? `/admin/next/editor/?storeId=${encodeURIComponent(storeId)}` : null;
  const label = findingLabel(finding.code);
  const message = findingMessage(finding);
  return <li>
    <span>
      <strong>{label}</strong>
      {message.replace(/\.$/, "") !== label && <span className="finding-message">{message}</span>}
      <small>{details.map((detail) => <span key={detail}>{detail} · </span>)}<code>{finding.code}</code></small>
    </span>
    <span className="readiness-links">
      {(editorHref ?? placeHref) && <a href={editorHref ?? placeHref!}>Im Editor öffnen</a>}
      {beaconHref && <a href={beaconHref}>Beacons verwalten</a>}
      {finding.productId != null && <a href={productHref}>Produkt suchen</a>}
    </span>
  </li>;
}

export function ReadinessPage({ api }: { api: ApiClient; user: CurrentUser }) {
  const storeId = new URLSearchParams(window.location.search).get("storeId");
  // radius null: the server answers with the default radius of the store's profile, which the field then shows.
  const [radiusField, setRadiusField] = useState(INITIAL_RADIUS_FIELD);
  const [radiusError, setRadiusError] = useState<string | null>(null);
  const radius = radiusField.radius;
  const [report, setReport] = useState<ReadinessReport | null>(null);
  const [loadError, setLoadError] = useState<LoadError | null>(null);
  const [revision, setRevision] = useState(0);
  const [store, setStore] = useState<StoreHeader | null>(null);
  const [copyNotice, setCopyNotice] = useState<string | null>(null);
  const [fallbackText, setFallbackText] = useState<string | null>(null);

  useEffect(() => {
    if (!storeId) return;
    const controller = new AbortController();
    api.get<StoreHeader>(`/api/stores/${encodeURIComponent(storeId)}`, { signal: controller.signal })
      .then((result) => { if (!controller.signal.aborted && typeof result?.name === "string") setStore(result); })
      .catch(() => {
        // The store name only labels the page and the export; the check itself stays usable without it.
      });
    return () => controller.abort();
  }, [api, storeId]);

  useEffect(() => {
    if (!storeId) return;
    const controller = new AbortController();
    setLoadError(null);
    setReport(null);
    fetchStoreReadiness(api, storeId, radius, { signal: controller.signal })
      .then((result) => {
        if (controller.signal.aborted) return;
        setReport(result);
        setRadiusField((field) => radiusFieldAfterReport(field, result));
      })
      .catch((cause: unknown) => { if (!controller.signal.aborted) setLoadError(describeReadinessError(cause)); });
    return () => controller.abort();
  }, [api, storeId, radius, revision]);

  if (!storeId) return <section className="notice" role="alert"><h1>Store auswählen</h1><p>Die Pilot-Bereitschaft gehört zu einem Store. Wählen Sie ihn in der Store-Liste.</p><a className="button primary" href="/admin/next/stores/">Zur Store-Liste</a></section>;

  // Narrowed copy for the nested functions below, which TypeScript does not narrow from the early return.
  const activeStoreId: string = storeId;

  function applyRadius(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const parsed = parseRadiusInput(radiusField.input);
    if ("error" in parsed) {
      setRadiusError(parsed.error);
      return;
    }
    setRadiusError(null);
    setRadiusField((field) => radiusFieldApplied(field, parsed.radius));
    setRevision((value) => value + 1);
  }

  async function copyMarkdown() {
    if (!report) return;
    const markdown = readinessToMarkdown(report, { storeName: store?.name ?? activeStoreId, checkedOn: formatDate(new Date()) });
    if (await copyToClipboard(markdown)) {
      setFallbackText(null);
      setCopyNotice("Markdown in die Zwischenablage kopiert.");
      return;
    }
    setFallbackText(markdown);
    setCopyNotice("Die Zwischenablage ist nicht verfügbar. Den Text unten markieren und mit Strg+C kopieren.");
  }

  const backHref = `/admin/next/stores/detail/?storeId=${encodeURIComponent(storeId)}`;
  const { blocking, warnings } = report ? groupFindings(report.findings) : { blocking: [], warnings: [] };
  const reachabilityFindings = report ? report.findings.filter(isReachabilityFinding) : [];
  const otherBlocking = blocking.filter((finding) => !isReachabilityFinding(finding));
  const otherWarnings = warnings.filter((finding) => !isReachabilityFinding(finding));

  const findingSection = (id: string, title: string, list: ReadinessFinding[], empty: string, prefix: string) => <section className="page-section" aria-labelledby={id}>
    <div className="page-section-heading"><h2 id={id}>{title} ({list.length})</h2></div>
    {list.length ? <ul className="readiness-findings">{list.map((finding, index) => <FindingItem key={`${prefix}-${index}`} finding={finding} storeId={activeStoreId} />)}</ul> : <p>{empty}</p>}
  </section>;

  return <div className="page readiness-page">
    <PageHeader title="Pilot-Bereitschaft" meta={store ? `${store.storeCode} · ${store.name}` : "Store"}
      actions={<>{report && <button className="button" type="button" onClick={() => void copyMarkdown()}>Als Markdown kopieren</button>}<a className="button" href={backHref}>Zurück zum Store</a></>} />
    {copyNotice && <p role="status" className="notice">{copyNotice}</p>}
    {fallbackText !== null && <label className="readiness-fallback">Markdown zum Kopieren<textarea readOnly rows={12} value={fallbackText} autoFocus onFocus={(event) => event.currentTarget.select()} /></label>}

    <div className="page-split">
      <div className="page-split-main">
        {loadError && <ErrorState action={loadError.kind === "unauthorized" ? <a className="button" href="/admin/">Erneut anmelden</a> : undefined} title={loadError.title} message={loadError.message} onRetry={() => setRevision((value) => value + 1)} />}
        {!loadError && !report && <LoadingState>Pilot-Bereitschaft wird geprüft …</LoadingState>}
        {report && <>
          {findingSection("readiness-blocking-title", "Blockierend", otherBlocking, "Keine blockierenden Punkte.", "blocking")}
          {findingSection("readiness-warning-title", "Warnungen", otherWarnings, "Keine Warnungen.", "warning")}
          {findingSection("readiness-reachability-title", "Erreichbarkeit", reachabilityFindings, reachabilitySummaryText(report), "reach")}
        </>}
      </div>
      <div className="page-split-side">
        {report && <section className={`page-section readiness-summary readiness-${report.status.toLowerCase()}`} aria-labelledby="readiness-status-title">
          <p className="readiness-light"><span className="readiness-dot" aria-hidden="true" /><strong id="readiness-status-title">{statusLabel(report.status)}</strong></p>
          <p className="readiness-meta">Blockierend: {blocking.length} · Warnungen: {warnings.length} · Radius {formatRadius(report.radius)} m · Layout {report.layoutVersionNo != null ? `Version ${report.layoutVersionNo}` : "kein aktives Layout"}</p>
          <dl className="readiness-counts">
            <div><dt>Abdeckungsprofil</dt><dd>{profileLabel(report.profile)}</dd></div>
            <div><dt>Regale</dt><dd>{formatNumber(report.counts.shelves)}</dd></div>
            <div><dt>Eingänge</dt><dd>{formatNumber(report.counts.entrances)}</dd></div>
            <div><dt>Produkte</dt><dd>{formatNumber(report.counts.products)}</dd></div>
            {report.counts.skippedGlobalProducts > 0 && <div className="wide"><dt>Globale Produkte</dt><dd>{formatNumber(report.counts.skippedGlobalProducts)} nicht geprüft (Produkte ohne Store-Zuordnung zählen nicht)</dd></div>}
            <div><dt>Beacons platziert</dt><dd>{formatNumber(report.counts.placedBeacons)}</dd></div>
            <div><dt>Beacons zugewiesen</dt><dd>{formatNumber(report.counts.assignedBeacons)}</dd></div>
            {ruleText(report) && <div className="wide"><dt>Abdeckungsregel</dt><dd>{ruleText(report)}</dd></div>}
            <div className="wide"><dt>Beacon-Registrierung</dt><dd>{beaconConsistencyText(report)}</dd></div>
            <div className="wide"><dt>Abdeckung</dt><dd>{coverageSummary(report)}</dd></div>
            <div className="wide"><dt>Erreichbarkeit</dt><dd>{reachabilitySummaryText(report)}</dd></div>
          </dl>
        </section>}
        {/* noValidate: the range is checked by parseRadiusInput so the message stays German and consistent. */}
        <form className="page-section readiness-controls" noValidate onSubmit={applyRadius}>
          <label>Beacon-Radius in Metern<input name="radius" type="number" min={0.5} max={30} step="any" inputMode="decimal" value={radiusField.input} aria-invalid={!!radiusError} aria-describedby={radiusError ? "readiness-radius-error" : undefined} onChange={(event) => { const input = event.currentTarget.value; setRadiusField((field) => radiusFieldTyped(field, input)); }} /></label>
          <button className="button" type="submit">Prüfen</button>
          {radiusError && <small id="readiness-radius-error" role="alert">{radiusError}</small>}
        </form>
      </div>
    </div>
  </div>;
}
