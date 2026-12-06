import { documentSignature, parseImportedDocument, type LayoutDocument } from "./model";

/** Local-only autosave of the unsaved editor document. Nothing here talks to the server. */
export const DRAFT_FORMAT = "indooro-editor-draft/1";
export const DRAFT_KEY_PREFIX = "indooro.admin.editor.draft.v1:";
export const MAX_DRAFT_CHARS = 2_000_000;
export const DRAFT_MAX_AGE_MS = 30 * 24 * 60 * 60 * 1000;

export interface LocalDraftRecord {
  format: typeof DRAFT_FORMAT;
  savedAt: string;
  /** documentSignature of the document the editor was loaded with. */
  baseSignature: string;
  document: LayoutDocument;
}
export type DraftStorage = Pick<Storage, "getItem" | "setItem" | "removeItem" | "key" | "length">;
export type ReadDraftResult = { record: LocalDraftRecord } | { record: null; reason: "none" | "expired" | "invalid" | "unavailable" };
export type DraftOffer = { kind: "none" } | { kind: "identical" } | { kind: "offer"; baseChanged: boolean };

export const draftKey = (scope: string): string => `${DRAFT_KEY_PREFIX}${scope}`;

/** The accessor itself can throw (blocked site data), so it is read inside try/catch. */
export function localDraftStorage(): DraftStorage | null {
  try {
    return globalThis.localStorage ?? null;
  } catch {
    return null;
  }
}

/** Returns the parsed record, or null when the text is not a valid, current-format record. */
function parseRecord(text: string): LocalDraftRecord | null {
  try {
    const value = JSON.parse(text) as Partial<LocalDraftRecord> | null;
    if (!value || typeof value !== "object" || value.format !== DRAFT_FORMAT
      || typeof value.savedAt !== "string" || Number.isNaN(Date.parse(value.savedAt))
      || typeof value.baseSignature !== "string") return null;
    const document = parseImportedDocument(value.document);
    return { format: DRAFT_FORMAT, savedAt: value.savedAt, baseSignature: value.baseSignature, document };
  } catch {
    return null;
  }
}
const expired = (record: { savedAt: string }, now: Date) => now.getTime() - Date.parse(record.savedAt) > DRAFT_MAX_AGE_MS;

export function clearDraft(storage: DraftStorage | null, scope: string): void {
  try { storage?.removeItem(draftKey(scope)); } catch { /* storage unavailable: nothing to remove */ }
}

export function readDraft(storage: DraftStorage | null, scope: string, now: Date): ReadDraftResult {
  if (!storage) return { record: null, reason: "unavailable" };
  let text: string | null;
  try { text = storage.getItem(draftKey(scope)); } catch { return { record: null, reason: "unavailable" }; }
  if (text === null) return { record: null, reason: "none" };
  const record = parseRecord(text);
  if (!record) { clearDraft(storage, scope); return { record: null, reason: "invalid" }; }
  if (expired(record, now)) { clearDraft(storage, scope); return { record: null, reason: "expired" }; }
  return { record };
}

export function writeDraft(storage: DraftStorage | null, scope: string, record: LocalDraftRecord): "ok" | "too-large" | "unavailable" {
  if (!storage) return "unavailable";
  try {
    const text = JSON.stringify(record);
    if (text.length > MAX_DRAFT_CHARS) return "too-large";
    storage.setItem(draftKey(scope), text);
    return "ok";
  } catch {
    return "unavailable";
  }
}

/** Removes expired or unparsable records under the draft prefix; foreign keys stay. Returns the removed count. */
export function pruneDrafts(storage: DraftStorage | null, now: Date): number {
  if (!storage) return 0;
  try {
    const keys: string[] = [];
    for (let index = 0; index < storage.length; index += 1) {
      const key = storage.key(index);
      if (key?.startsWith(DRAFT_KEY_PREFIX)) keys.push(key);
    }
    let removed = 0;
    for (const key of keys) {
      const text = storage.getItem(key);
      const record = text === null ? null : parseRecord(text);
      if (!record || expired(record, now)) { storage.removeItem(key); removed += 1; }
    }
    return removed;
  } catch {
    return 0;
  }
}

/** `loadedSignature` is the documentSignature of the document the editor was loaded with. */
export function decideDraftOffer(record: LocalDraftRecord | null, loaded: LayoutDocument | string): DraftOffer {
  if (!record) return { kind: "none" };
  const loadedSignature = typeof loaded === "string" ? loaded : documentSignature(loaded);
  if (documentSignature(record.document) === loadedSignature) return { kind: "identical" };
  return { kind: "offer", baseChanged: record.baseSignature !== loadedSignature };
}
