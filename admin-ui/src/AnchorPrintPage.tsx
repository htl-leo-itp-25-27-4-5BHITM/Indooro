import { EmptyState } from "./EmptyState";
import { ErrorState, describeError, formatNumber, LoadingState } from "./PageState";
import { PageHeader } from "./PageHeader";
import { useEffect, useMemo, useState } from "react";
import { ApiClientError, type ApiClient } from "./api/client";
import { ANCHORS_PER_PAGE, chunk, printableAnchors, type PrintableAnchor } from "./anchors";
import type { LayoutDocument } from "./editor/model";
import { qrSvgPath } from "./qr";
import "./AnchorPrintPage.css";

interface StoreSummary { id: string; storeCode: string; name: string }
interface CurrentLayout { layoutId: string | null; versionNo: number | null; status: string; layout: LayoutDocument }
interface LoadError { message: string; forbidden: boolean }

function AnchorCard({ anchor, storeName }: { anchor: PrintableAnchor; storeName: string }) {
  const { size, path } = useMemo(() => qrSvgPath(anchor.url), [anchor.url]);
  return <article className="anchor-card">
    <svg className="anchor-qr" viewBox={`0 0 ${size} ${size}`} role="img" aria-label={`QR-Code ${anchor.anchorId}: ${anchor.label}`} shapeRendering="crispEdges">
      <rect width={size} height={size} fill="#ffffff" />
      <path d={path} fill="#000000" />
    </svg>
    <p className="anchor-label">{anchor.label}</p>
    <p className="anchor-id">{anchor.anchorId}</p>
    <p className="anchor-store">{storeName}</p>
    <p className="anchor-hint">Scannen Sie, um Ihren Standort zu setzen</p>
  </article>;
}

export function AnchorPrintPage({ api }: { api: ApiClient }) {
  const storeId = new URLSearchParams(window.location.search).get("storeId");
  const [store, setStore] = useState<StoreSummary | null>(null);
  const [layout, setLayout] = useState<LayoutDocument | null>(null);
  const [error, setError] = useState<LoadError | null>(null);
  const [revision, setRevision] = useState(0);

  useEffect(() => {
    if (!storeId) return;
    const controller = new AbortController();
    const path = `/api/stores/${encodeURIComponent(storeId)}`;
    setStore(null); setLayout(null); setError(null);
    Promise.all([
      api.get<StoreSummary>(path, { signal: controller.signal }),
      api.get<CurrentLayout>(`${path}/layout/current`, { signal: controller.signal }),
    ]).then(([loadedStore, loadedLayout]) => {
      if (controller.signal.aborted) return;
      if (!loadedStore?.id || !loadedLayout?.layout || !Array.isArray(loadedLayout.layout.elements)) throw new Error("Store- oder Layout-Daten sind unvollständig.");
      setStore(loadedStore);
      setLayout(loadedLayout.layout);
      setError(null);
    }).catch((cause: unknown) => {
      if (controller.signal.aborted) return;
      setError({
        message: describeError(cause, "QR-Codes konnten nicht geladen werden."),
        forbidden: cause instanceof ApiClientError && cause.kind === "forbidden",
      });
    });
    return () => controller.abort();
  }, [api, storeId, revision]);

  if (!storeId) return <section className="notice" role="alert"><h1>Store auswählen</h1><a href="/admin/next/stores/">Zur Store-Liste</a></section>;
  const backLink = <a className="button" href={`/admin/next/stores/detail/?storeId=${encodeURIComponent(storeId)}`}>Zurück zum Store</a>;
  if (error || !store || !layout) return <div className="page">
    <PageHeader title="QR-Codes drucken" actions={backLink} />
    {error ? <ErrorState title={error.forbidden ? "Zugriff verweigert" : "QR-Codes konnten nicht geladen werden"} message={error.message} onRetry={() => setRevision((value) => value + 1)} />
      : <LoadingState>QR-Anker werden geladen …</LoadingState>}
  </div>;

  const anchors = printableAnchors(layout, window.location.host, store.storeCode);
  const sheets = chunk(anchors, ANCHORS_PER_PAGE);
  return <div className="anchor-print-page">
    <div className="anchor-print-toolbar"><PageHeader title="QR-Codes drucken" meta={`${store.storeCode} · ${store.name}`} actions={<>
        {backLink}
        {anchors.length > 0 && <button className="primary" type="button" onClick={() => window.print()}>Drucken</button>}
      </>} /></div>
    {anchors.length === 0 ? <EmptyState announce action={<a className="button primary" href={`/admin/next/editor/?storeId=${encodeURIComponent(store.id)}`}>Im Editor anlegen</a>}>Das aktive Layout hat noch keine QR-Anker. Legen Sie im Editor mit dem Werkzeug „QR-Anker“ welche an.</EmptyState> : <>
      <p className="anchor-print-notice">{formatNumber(anchors.length)} QR-Code{anchors.length === 1 ? "" : "s"} auf {formatNumber(sheets.length)} A4-{sheets.length === 1 ? "Seite" : "Seiten"}. Drucken Sie nach jeder Layoutänderung neu.</p>
      {sheets.map((sheet, index) => <section key={index} className="anchor-sheet" aria-label={`Seite ${index + 1} von ${sheets.length}`}>
        {sheet.map((anchor) => <AnchorCard key={anchor.anchorId} anchor={anchor} storeName={store.name} />)}
      </section>)}
    </>}
  </div>;
}
