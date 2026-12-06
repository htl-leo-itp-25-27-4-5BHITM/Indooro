import type { AdminStore } from "./productStore";
import { storeScopeParams } from "./productStore";

export type AvailabilityStatus = "AVAILABLE" | "UNAVAILABLE" | "RELOCATED";
export type AvailabilityReason = "OUT_OF_STOCK" | "DISCONTINUED";

export interface AvailabilityFields {
  availability?: AvailabilityStatus | null;
  availabilityReason?: AvailabilityReason | null;
  relocatedLayoutCode?: string | null;
}

export interface AvailabilityDraft {
  status: AvailabilityStatus;
  reason: "" | AvailabilityReason;
  target: string;
}

const TARGET = /^\d{1,4}\/\d{1,3}\/\d{1,2}\/\d{1,2}$/;

export function availabilityLabel(product: AvailabilityFields): string {
  if (product.availability === "UNAVAILABLE") return product.availabilityReason === "DISCONTINUED" ? "Nicht verfügbar – ausgelistet" : "Nicht verfügbar – ausverkauft";
  if (product.availability === "RELOCATED") return `Verlegt nach ${product.relocatedLayoutCode ?? "?"}`;
  return "";
}

export function draftOf(product: AvailabilityFields): AvailabilityDraft {
  return { status: product.availability ?? "AVAILABLE", reason: product.availabilityReason ?? "OUT_OF_STOCK", target: product.relocatedLayoutCode ?? "" };
}

export function validateAvailabilityDraft(draft: AvailabilityDraft): Record<string, string> {
  const errors: Record<string, string> = {};
  if (draft.status === "UNAVAILABLE" && !draft.reason) errors.reason = "Grund ist erforderlich.";
  if (draft.status === "RELOCATED" && !TARGET.test(draft.target.trim())) errors.target = "Zielregal im Format 310/2/1/1 angeben.";
  return errors;
}

/** One-item request body of POST /api/admin/products/availability; only the fields of the chosen status are sent. */
export function buildAvailabilityRequest(id: number, draft: AvailabilityDraft): Array<Record<string, unknown>> {
  const item: Record<string, unknown> = { id, availability: draft.status };
  if (draft.status === "UNAVAILABLE") item.reason = draft.reason;
  if (draft.status === "RELOCATED") item.relocatedLayoutCode = draft.target.trim();
  return [item];
}

export function availabilityPath(store: Pick<AdminStore, "id" | "storeCode">): string {
  return `/api/admin/products/availability?${storeScopeParams(store).toString()}`;
}

/** German text of the first failed row ("CODE: text" becomes "text"), or "" when the row was saved. */
export function availabilityRowError(result: { rows?: Array<{ status: string; reason?: string | null }> }): string {
  const row = result.rows?.[0];
  if (row?.status === "saved") return "";
  return (row?.reason ?? "Speichern fehlgeschlagen.").replace(/^[A-Z_]+: /, "");
}
