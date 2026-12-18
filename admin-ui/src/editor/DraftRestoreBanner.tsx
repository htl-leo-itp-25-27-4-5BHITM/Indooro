import { formatDateTime } from "../format";
import type { PendingDraft } from "./useLocalDraft";

interface DraftRestoreBannerProps {
  draft: PendingDraft;
  onRestore: () => void;
  onDiscard: () => void;
}

/** Non-modal offer to restore the locally kept unsaved layout. Nothing happens before the operator chooses. */
export function DraftRestoreBanner({ draft, onRestore, onDiscard }: DraftRestoreBannerProps) {
  const savedAt = formatDateTime(draft.record.savedAt, "unbekannter Zeit");
  return <div className="le-draft-banner" role="status">
    <p>Nicht gespeicherte Änderungen vom {savedAt} gefunden (lokale Sicherung in diesem Browser).{draft.baseChanged ? " Die gespeicherte Version hat sich seitdem geändert. Beim Speichern wird der Stand der Sicherung gespeichert." : ""}</p>
    <div className="le-draft-actions">
      <button type="button" className="le-button le-primary" onClick={onRestore}>Wiederherstellen</button>
      <button type="button" className="le-button" onClick={onDiscard}>Verwerfen</button>
    </div>
  </div>;
}
