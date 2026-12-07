import { useLayoutEffect, useRef } from "react";
import { createPortal } from "react-dom";
import type { ApplyPlan, ImportSource } from "./floorplanApply";
import { FloorplanImportPanel } from "./FloorplanImportPanel";
import type { LayoutDocument } from "./model";
import { RepeatLinePanel } from "./RepeatLinePanel";
import { useFloorplanImport } from "./useFloorplanImport";

interface Props {
  open: boolean;
  document: LayoutDocument;
  disabled: boolean;
  /** Bumped by the editor whenever the import session must start empty (toolbar button, after apply). */
  resetToken: number;
  /** Sidebar element that receives the repeat line panel, so that its DOM position stays where it was. */
  repeatSlot: HTMLElement | null;
  onClose: () => void;
  onOpen: () => void;
  onApply: (plan: Extract<ApplyPlan, { ok: true }>, source: ImportSource) => void;
}

/**
 * Owns the floorplan import session (EP-112, design D3): the hook pulls in the whole importer, so it lives behind the lazy
 * boundary and the global editor never loads it. Renders the dialog and, through a portal, the repeat line panel.
 */
export default function StoreImportHost({ open, document, disabled, resetToken, repeatSlot, onClose, onOpen, onApply }: Props) {
  const session = useFloorplanImport();
  const seenToken = useRef(resetToken);
  useLayoutEffect(() => {
    // A fresh host has an empty session already, so the token it mounts with needs no reset.
    if (seenToken.current === resetToken) return;
    seenToken.current = resetToken;
    session.reset();
  }, [resetToken, session.reset]);
  return <>
    <FloorplanImportPanel open={open} session={session} document={document} disabled={disabled} onClose={onClose} onApply={onApply} />
    {repeatSlot && createPortal(<RepeatLinePanel disabled={disabled} onStart={(a, b, options) => { const failure = session.startRepeat(a, b, options); if (!failure) onOpen(); return failure; }} />, repeatSlot)}
  </>;
}
