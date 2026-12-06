import { useEffect } from "react";
import { createPortal } from "react-dom";
import type { MutableRefObject } from "react";
import { DraftRestoreBanner } from "./DraftRestoreBanner";
import { isDirty, type EditorState, type LayoutDocument } from "./model";
import { useLocalDraft, type DraftStatus } from "./useLocalDraft";

interface LocalDraftControllerProps {
  scope: string;
  editor: EditorState;
  /** The header element that receives the polite status text. */
  statusSlot: HTMLElement | null;
  /** Filled with `clearNow` so the editor can drop the record when the operator leaves on purpose. */
  clearRef: MutableRefObject<(() => void) | null>;
  onRestore: (document: LayoutDocument) => void;
}

const statusText = (status: DraftStatus) => status.kind === "saved" ? `Lokal gesichert ${status.at.toLocaleTimeString("de-AT", { hour: "2-digit", minute: "2-digit" })}`
  : status.kind === "unavailable" ? "Lokale Sicherung nicht verfügbar" : status.kind === "too-large" ? "Lokale Sicherung zu groß" : "";

/** Lazy part of the local draft autosave: keeps the editor core chunk small. */
export default function LocalDraftController({ scope, editor, statusSlot, clearRef, onRestore }: LocalDraftControllerProps) {
  const draft = useLocalDraft(scope, editor);
  const { clearNow } = draft;
  useEffect(() => { clearRef.current = clearNow; return () => { clearRef.current = null; }; }, [clearRef, clearNow]);
  return <>
    {statusSlot && createPortal(isDirty(editor) ? statusText(draft.status) : "", statusSlot)}
    {draft.pending && <DraftRestoreBanner draft={draft.pending} onDiscard={draft.discard} onRestore={() => { const restored = draft.restore(); if (restored) onRestore(restored); }} />}
  </>;
}
