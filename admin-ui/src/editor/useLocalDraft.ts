import { useCallback, useEffect, useRef, useState } from "react";
import { clearDraft, DRAFT_FORMAT, decideDraftOffer, localDraftStorage, pruneDrafts, readDraft, writeDraft, type LocalDraftRecord } from "./localDraft";
import { isDirty, type EditorState, type LayoutDocument } from "./model";

export const DRAFT_DEBOUNCE_MS = 1500;

export type DraftStatus = { kind: "idle" } | { kind: "saved"; at: Date } | { kind: "unavailable" } | { kind: "too-large" };
export interface PendingDraft { record: LocalDraftRecord; baseChanged: boolean }
export interface LocalDraft {
  /** The restore offer, or null when there is nothing to decide. While set, nothing is written or removed. */
  pending: PendingDraft | null;
  status: DraftStatus;
  /** Ends the offer and returns the stored document; the caller applies it as one undoable step. */
  restore: () => LayoutDocument | null;
  discard: () => void;
  /** Removes the record and stops writing (leaving the editor on purpose). */
  clearNow: () => void;
}

/** Autosaves the dirty editor document into localStorage. `scope` undefined disables everything. */
export function useLocalDraft(scope: string | undefined, editor: EditorState): LocalDraft {
  const [pending, setPending] = useState<PendingDraft | null>(() => {
    if (!scope) return null;
    const result = readDraft(localDraftStorage(), scope, new Date());
    if (!result.record) return null;
    const offer = decideDraftOffer(result.record, editor.savedSignature);
    return offer.kind === "offer" ? { record: result.record, baseChanged: offer.baseChanged } : null;
  });
  const [status, setStatus] = useState<DraftStatus>({ kind: "idle" });
  const stopped = useRef(false);
  const latest = useRef({ editor, pending });
  latest.current = { editor, pending };
  const dirty = isDirty(editor);

  const flush = useCallback((): void => {
    const { editor: current, pending: offer } = latest.current;
    if (!scope || stopped.current || offer || !isDirty(current)) return;
    const record: LocalDraftRecord = { format: DRAFT_FORMAT, savedAt: new Date().toISOString(), baseSignature: current.savedSignature, document: current.document };
    const outcome = writeDraft(localDraftStorage(), scope, record);
    setStatus(outcome === "ok" ? { kind: "saved", at: new Date(record.savedAt) } : { kind: outcome });
  }, [scope]);

  // Housekeeping: an identical record holds no change; expired or broken records of any scope are pruned.
  useEffect(() => {
    if (!scope) return;
    const storage = localDraftStorage();
    pruneDrafts(storage, new Date());
    if (!latest.current.pending && !isDirty(latest.current.editor)) clearDraft(storage, scope);
  }, [scope]);

  // Debounced write while dirty; removal as soon as the document equals the saved one.
  useEffect(() => {
    if (!scope || pending || stopped.current) return;
    if (!dirty) { clearDraft(localDraftStorage(), scope); setStatus((current) => current.kind === "idle" ? current : { kind: "idle" }); return; }
    const timer = window.setTimeout(flush, DRAFT_DEBOUNCE_MS);
    return () => window.clearTimeout(timer);
  }, [scope, pending, dirty, editor.document, flush]);

  useEffect(() => {
    if (!scope) return;
    const onHidden = () => { if (document.visibilityState === "hidden") flush(); };
    window.addEventListener("pagehide", flush);
    document.addEventListener("visibilitychange", onHidden);
    return () => { window.removeEventListener("pagehide", flush); document.removeEventListener("visibilitychange", onHidden); };
  }, [scope, flush]);

  const restore = useCallback((): LayoutDocument | null => {
    const offer = latest.current.pending;
    setPending(null);
    return offer ? offer.record.document : null;
  }, []);
  const discard = useCallback(() => {
    if (scope) clearDraft(localDraftStorage(), scope);
    setPending(null);
  }, [scope]);
  const clearNow = useCallback(() => {
    stopped.current = true;
    if (scope) clearDraft(localDraftStorage(), scope);
  }, [scope]);

  return { pending, status, restore, discard, clearNow };
}
