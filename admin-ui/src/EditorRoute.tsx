import { ErrorState, describeError, LoadingState } from "./PageState";
import { useEffect, useRef, useState } from "react";
import { ApiClientError, type ApiClient } from "./api/client";
import { LayoutEditor } from "./editor/LayoutEditor";
import type { LayoutDocument } from "./editor/model";
import type { ImportSource } from "./editor/floorplanApply";
import type { AssignedBeacon } from "./editor/validation";
import { MobileCurrentPreview } from "./editor/MobileCurrentPreview";
import { isEditorReadOnly } from "./editor/readOnly";
import { describePublication, type Publication } from "./editor/publications";
import { firstIds, summarizeLayoutDiff } from "./editor/versionDiff";
import { confirmDialog } from "./ConfirmDialog";

interface LayoutVersion {
  layoutId: string;
  versionNo: number;
  layoutName?: string | null;
  status: "DEFAULT" | "DRAFT" | "ACTIVE" | "ARCHIVED";
  createdAt?: string | null;
  changeNote?: string | null;
  createdByLabel?: string | null;
  elementCount?: number | null;
  layout?: LayoutDocument;
}
const STATUS_LABELS: Record<LayoutVersion["status"], string> = { DEFAULT: "Vorlage", DRAFT: "Entwurf", ACTIVE: "Aktiv", ARCHIVED: "Archiviert" };

interface EditorContext {
  store: { id: string; storeCode: string; name: string };
  currentLayout: LayoutVersion & { layout: LayoutDocument };
  assignedBeacons: AssignedBeacon[];
}

function validDocument(value: unknown): value is LayoutDocument {
  if (!value || typeof value !== "object") return false;
  const document = value as Partial<LayoutDocument>;
  return typeof document.shopName === "string" && !!document.gridSize
    && Number.isFinite(document.gridSize.width) && Number.isFinite(document.gridSize.height)
    && Array.isArray(document.elements);
}

export function EditorRoute({ api, role }: { api: ApiClient; role: string }) {
  // Presentation only (EP-85): the backend decides every write. Unknown roles are read-only.
  const readOnly = isEditorReadOnly(role);
  const [storeId] = useState(() => new URLSearchParams(window.location.search).get("storeId"));
  const [selectedVersionId] = useState(() => new URLSearchParams(window.location.search).get("layoutId"));
  const [context, setContext] = useState<EditorContext | null>(null);
  const [version, setVersion] = useState<LayoutVersion | null>(null);
  const [versions, setVersions] = useState<LayoutVersion[]>([]);
  const [savedDraftId, setSavedDraftId] = useState<string | null>(null);
  const [error, setError] = useState<{ message: string; forbidden: boolean } | null>(null);
  const [versionError, setVersionError] = useState<string | null>(null);
  const [revision, setRevision] = useState(0);
  const [versionRevision, setVersionRevision] = useState(0);
  const [historyBusy, setHistoryBusy] = useState(false);
  const [historyMessage, setHistoryMessage] = useState<{ error: boolean; text: string } | null>(null);
  const [note, setNote] = useState("");
  const [publications, setPublications] = useState<Publication[] | null>(null);
  const [pubError, setPubError] = useState(false);
  const secondaryRef = useRef<HTMLDivElement>(null);

  useEffect(() => {
    if (!storeId) return;
    const controller = new AbortController();
    setError(null);
    const base = `/api/stores/${encodeURIComponent(storeId)}/layout`;
    api.get<EditorContext>(`${base}/editor-context`, { signal: controller.signal })
      .then(async (loadedContext) => {
        const loadedVersion = selectedVersionId
          ? await api.get<LayoutVersion>(`${base}/versions/${encodeURIComponent(selectedVersionId)}`, { signal: controller.signal })
          : loadedContext.currentLayout;
        if (!validDocument(loadedVersion?.layout)) throw new ApiClientError("invalid-response", 200, "Layout-Daten sind unvollständig.");
        if (controller.signal.aborted) return;
        setContext(loadedContext);
        setVersion(loadedVersion);
        setSavedDraftId(loadedVersion.status === "DRAFT" ? loadedVersion.layoutId : null);
        setError(null);
      })
      .catch((cause: unknown) => { if (!controller.signal.aborted) setError({
        message: describeError(cause, "Editor konnte nicht geladen werden."),
        forbidden: cause instanceof ApiClientError && cause.kind === "forbidden"
      }); });
    return () => controller.abort();
  }, [api, storeId, selectedVersionId, revision]);

  useEffect(() => {
    if (!storeId) return;
    const controller = new AbortController();
    api.get<LayoutVersion[]>(`/api/stores/${encodeURIComponent(storeId)}/layout/versions`, { signal: controller.signal })
      .then((result) => { if (!controller.signal.aborted) { setVersions(Array.isArray(result) ? result : []); setVersionError(null); } })
      .catch((cause: unknown) => { if (!controller.signal.aborted) setVersionError(describeError(cause, "Versionsliste konnte nicht geladen werden.")); });
    api.get<Publication[]>(`/api/stores/${encodeURIComponent(storeId)}/layout/publications`, { signal: controller.signal })
      .then((result) => { if (!controller.signal.aborted) { setPublications(result); setPubError(false); } })
      .catch(() => { if (!controller.signal.aborted) setPubError(true); });
    return () => controller.abort();
  }, [api, storeId, revision, versionRevision]);

  if (!storeId) return <section className="notice" role="alert"><h2>Store auswählen</h2><p>Der neue Layout-Editor benötigt eine Filiale. Das globale Kundenlayout bleibt im bisherigen Editor verfügbar.</p><a href="/admin/next/stores/">Zur Store-Liste</a><span> · </span><a href="/admin/editor/">Globales Layout öffnen</a></section>;
  if (error) return <ErrorState title={error.forbidden ? "Zugriff verweigert" : "Editor konnte nicht geladen werden"} message={error.message} onRetry={() => setRevision((value) => value + 1)} />;
  if (!context || !version?.layout) return <LoadingState>Layout-Editor wird geladen …</LoadingState>;

  const base = `/api/stores/${encodeURIComponent(storeId)}/layout`;
  const saveDraft = async (document: LayoutDocument, options?: { importSource?: ImportSource }) => {
    const response = await api.post<LayoutVersion>(`${base}/versions`, {
      layoutName: document.shopName || context.store.name,
      changeNote: options?.importSource ? "Aus Grundrissdatei importiert und als Entwurf gespeichert" : "Im neuen Layout-Editor als Entwurf gespeichert",
      activate: false,
      layout: document,
      ...(options?.importSource ? { importSource: options.importSource } : {})
    });
    if (!response.layoutId || response.status !== "DRAFT") throw new Error("Server hat keinen gültigen Entwurf bestätigt.");
    setSavedDraftId(response.layoutId);
    setVersion(response);
    window.history.replaceState(null, "", `/admin/next/editor/?storeId=${encodeURIComponent(storeId)}&layoutId=${encodeURIComponent(response.layoutId)}`);
    setVersions((current) => [{ ...response, layoutName: document.shopName }, ...current]);
  };
  const activationId = version.status === "ARCHIVED" ? version.layoutId : savedDraftId;
  const publish = activationId ? async () => {
    const expectedActiveLayoutId = versions.find((item) => item.status === "ACTIVE")?.layoutId;
    const response = await api.post<LayoutVersion>(`${base}/versions/${encodeURIComponent(activationId)}/activate`, { note, expectedActiveLayoutId }).catch((cause: unknown) => {
      throw (cause as ApiClientError).status === 409 ? new Error("Inzwischen wurde eine andere Version veröffentlicht. Bitte neu laden.") : cause;
    });
    if (response.status !== "ACTIVE") throw new Error("Server hat die Veröffentlichung nicht bestätigt.");
    setVersion(response);
    setSavedDraftId(null);
    setNote("");
    setVersionRevision((value) => value + 1);
    setVersions((current) => current.map((item) => ({ ...item, status: item.layoutId === response.layoutId ? "ACTIVE" : item.status === "ACTIVE" ? "ARCHIVED" : item.status })));
  } : undefined;

  const restore = async (item: LayoutVersion) => {
    if (historyBusy) return;
    if (!await confirmDialog({ title: `Version ${item.versionNo} als neuen Entwurf wiederherstellen?`, body: "Nicht gespeicherte Änderungen im Editor gehen verloren. Die aktive Version bleibt unverändert.", confirmLabel: "Wiederherstellen", danger: true })) return;
    setHistoryBusy(true);
    try {
      const created = await api.post<LayoutVersion>(`${base}/versions/${encodeURIComponent(item.layoutId)}/restore`, {});
      window.location.href = `/admin/next/editor/?storeId=${encodeURIComponent(storeId)}&layoutId=${encodeURIComponent(created.layoutId)}`;
    } catch (cause) {
      setHistoryMessage({ error: true, text: describeError(cause, "Wiederherstellen fehlgeschlagen.") });
      setHistoryBusy(false);
    }
  };
  const compare = async (item: LayoutVersion) => {
    const baseItem = versions.find((entry) => entry.status === "ACTIVE") ?? versions.find((entry) => entry.status === "DRAFT" && entry.layoutId !== item.layoutId);
    if (!baseItem || baseItem.layoutId === item.layoutId) { setHistoryMessage({ error: false, text: "Keine andere Version zum Vergleichen vorhanden." }); return; }
    setHistoryBusy(true);
    try {
      const [chosen, other] = await Promise.all([item, baseItem].map((entry) => api.get<LayoutVersion>(`${base}/versions/${encodeURIComponent(entry.layoutId)}`)));
      if (!validDocument(chosen.layout) || !validDocument(other.layout)) throw new Error("Layout-Daten sind unvollständig.");
      const diff = summarizeLayoutDiff(other.layout, chosen.layout);
      const list = (label: string, ids: string[]) => ids.length ? ` ${label}: ${firstIds(ids).join(", ")}${ids.length > firstIds(ids).length ? " …" : ""}.` : "";
      setHistoryMessage({ error: false, text: `v${item.versionNo} gegenüber v${baseItem.versionNo} (${STATUS_LABELS[baseItem.status]}): +${diff.added.length} hinzugefügt, −${diff.removed.length} entfernt, ${diff.changed.length} geändert${diff.gridChanged ? ", Rastergröße geändert" : ""}.${list("Neu", diff.added)}${list("Entfernt", diff.removed)}${list("Geändert", diff.changed)}` });
    } catch (cause) {
      setHistoryMessage({ error: true, text: describeError(cause, "Vergleich fehlgeschlagen.") });
    }
    setHistoryBusy(false);
  };

  return <div className="editor-route editor-viewport">
    <div className="editor-fit">
    <LayoutEditor key={storeId} api={api} initialDocument={version.layout} mode="store" storeId={storeId} draftScope={readOnly ? undefined : `store:${storeId}`} readOnly={readOnly} storeName={context.store.name} assignedBeacons={context.assignedBeacons ?? []} onSaveDraft={readOnly ? undefined : saveDraft} onPublish={readOnly ? undefined : publish} publishLabel={version.status === "ARCHIVED" ? "Version wieder aktivieren" : "Veröffentlichen"} publishPrompt={version.status === "ARCHIVED" ? "Diese ältere Version wieder aktivieren? Die mobile Ansicht verwendet danach genau diese gespeicherte Version." : undefined} chrome={{
      meta: <>Version {version.versionNo ?? "–"} · {STATUS_LABELS[version.status] ?? version.status} · {context.store.storeCode}</>,
      links: <><button type="button" className="le-button le-quiet le-file-link" onClick={() => secondaryRef.current?.scrollIntoView()}>Vorschau & Versionen</button><a className="le-button le-quiet le-file-link" href={`/admin/next/stores/detail/?storeId=${encodeURIComponent(storeId)}`}>Store-Detail öffnen</a></>,
      note: <input className="editor-release-note" aria-label="Notiz zur Veröffentlichung" placeholder="Notiz zur Veröffentlichung" value={note} maxLength={500} onChange={(event) => setNote(event.target.value)} />
    }} onBack={() => { window.location.href = `/admin/next/stores/detail/?storeId=${encodeURIComponent(storeId)}`; }} />
    </div>
    <div ref={secondaryRef}><MobileCurrentPreview api={api} storeId={storeId} refreshKey={`${version.layoutId}:${version.status}`} draft={version.status === "DRAFT" ? { layoutId: version.layoutId, layout: version.layout } : null} assignedBeacons={context.assignedBeacons ?? []} /></div>
    <section className="notice version-history"><div className="section-heading"><h3>Versionen</h3><span>Öffnen lädt die gewählte Version im Editor. Vergleichen: mit der aktiven Version.</span></div>
      {(versionError || pubError) && <div role="alert"><p>{versionError ? `Versionsliste nicht verfügbar: ${versionError}` : "Veröffentlichungen nicht geladen."}</p><button type="button" className="button" onClick={() => setVersionRevision((value) => value + 1)}>Versionen erneut laden</button></div>}
      {historyMessage && <p role={historyMessage.error ? "alert" : "status"}>{historyMessage.text}</p>}
      {!versionError && (versions.length ? <ul>{versions.map((item) => <li key={item.layoutId}><span>v{item.versionNo} · {item.layoutName || "Layout"} · {STATUS_LABELS[item.status] ?? item.status} · {item.createdByLabel || "–"} · {item.createdAt ? new Date(item.createdAt).toLocaleString("de-AT") : "–"} · {item.elementCount ?? "–"} Elemente<br />{item.changeNote || "–"}</span><span className="version-actions"><a href={`/admin/next/editor/?storeId=${encodeURIComponent(storeId)}&layoutId=${encodeURIComponent(item.layoutId)}`}>Öffnen</a>{!readOnly && <button type="button" className="button" aria-disabled={historyBusy} onClick={() => void restore(item)}>Als Entwurf wiederherstellen</button>}<button type="button" className="button" aria-disabled={historyBusy} onClick={() => void compare(item)}>Vergleichen</button></span></li>)}</ul> : <p>Noch keine gespeicherten Versionen.</p>)}
      <h3>Veröffentlichungen</h3>
      {publications?.length ? <ul>{publications.map((item) => <li key={item.publicationId}><span>{describePublication(item)}<br />{item.note}</span></li>)}</ul> : <p>Noch keine Einträge.</p>}
    </section>
  </div>;
}
