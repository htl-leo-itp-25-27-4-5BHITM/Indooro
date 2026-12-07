import { canWrite } from "../routes";
import type { EditorState } from "./model";

/** Shown in the banner and as description of the canvas (EP-85). One place for the wording. */
export const READ_ONLY_REASON = "Nur Lesen: Ihre Rolle darf das Layout ansehen, aber nicht ändern.";

/** Deny by default: everything that `canWrite` does not allow (viewer, unknown, missing role) opens the editor read-only. */
export function isEditorReadOnly(role: string | null | undefined): boolean {
  return !canWrite(role);
}

/**
 * Safety net for the editor state setter: in read-only mode a state with a different `document` is dropped.
 * Selection-only changes keep the same document reference and pass.
 */
export function guardReadOnly(readOnly: boolean, current: EditorState, next: EditorState): EditorState {
  return readOnly && next.document !== current.document ? current : next;
}
