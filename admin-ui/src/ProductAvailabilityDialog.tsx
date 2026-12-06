import { useState, type FormEvent } from "react";
import type { ApiClient } from "./api/client";
import { availabilityPath, availabilityRowError, buildAvailabilityRequest, draftOf, validateAvailabilityDraft, type AvailabilityDraft, type AvailabilityFields, type AvailabilityStatus } from "./productAvailability";
import { productErrorMessage, type AdminStore } from "./productStore";

export function ProductAvailabilityDialog({ api, store, product, onClose, onSaved }: { api: ApiClient; store: Pick<AdminStore, "id" | "storeCode">; product: AvailabilityFields & { id: number; name: string }; onClose: () => void; onSaved: () => void }) {
  const [draft, setDraft] = useState<AvailabilityDraft>(() => draftOf(product));
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);
  const errors = error ? validateAvailabilityDraft(draft) : {};
  async function save(event: FormEvent) {
    event.preventDefault();
    const invalid = Object.values(validateAvailabilityDraft(draft))[0];
    if (invalid) return setError(invalid);
    setBusy(true);
    try {
      const failure = availabilityRowError(await api.post(availabilityPath(store), buildAvailabilityRequest(product.id, draft)));
      if (failure) setError(failure); else onSaved();
    } catch (e) { setError(productErrorMessage(e)); }
    setBusy(false);
  }
  return <section className="panel" aria-labelledby="availability-title"><h3 id="availability-title">Verfügbarkeit: {product.name}</h3>
    {error && <p role="alert" className="notice error">{error}</p>}
    <form className="form-grid" onSubmit={save} noValidate>
      <label>Status<select value={draft.status} onChange={(e) => setDraft({ ...draft, status: e.currentTarget.value as AvailabilityStatus })}><option value="AVAILABLE">Verfügbar</option><option value="UNAVAILABLE">Nicht verfügbar</option><option value="RELOCATED">Verlegt</option></select></label>
      {draft.status === "UNAVAILABLE" && <label>Grund<select value={draft.reason} aria-invalid={!!errors.reason} onChange={(e) => setDraft({ ...draft, reason: e.currentTarget.value as AvailabilityDraft["reason"] })}><option value="OUT_OF_STOCK">Ausverkauft</option><option value="DISCONTINUED">Ausgelistet</option></select></label>}
      {draft.status === "RELOCATED" && <label>Zielregal<input value={draft.target} placeholder="310/2/1/1" aria-invalid={!!errors.target} onChange={(e) => setDraft({ ...draft, target: e.currentTarget.value })} /></label>}
      <div className="toolbar span-2"><button type="submit" className="primary" disabled={busy}>Speichern</button><button type="button" onClick={onClose} disabled={busy}>Abbrechen</button></div>
    </form></section>;
}
