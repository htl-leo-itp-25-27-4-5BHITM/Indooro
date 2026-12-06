import type { LayoutDocument } from "./model";

export interface LayoutDiffSummary { added: string[]; removed: string[]; changed: string[]; gridChanged: boolean }

/** JSON with keys sorted recursively, so key order never counts as a change. */
export function canonicalJson(value: unknown): string {
  if (Array.isArray(value)) return `[${value.map(canonicalJson).join(",")}]`;
  if (value && typeof value === "object") {
    const record = value as Record<string, unknown>;
    return `{${Object.keys(record).sort().map((key) => `${JSON.stringify(key)}:${canonicalJson(record[key])}`).join(",")}}`;
  }
  return JSON.stringify(value) ?? "null";
}

/** Elements are matched by String(id); elements without id are compared as a multiset (added/removed only). */
export function summarizeLayoutDiff(a: LayoutDocument, b: LayoutDocument): LayoutDiffSummary {
  const byId = (doc: LayoutDocument) => {
    const withId = new Map<string, string>();
    const withoutId = new Map<string, number>();
    for (const element of (doc.elements ?? []) as unknown as Array<Record<string, unknown>>) {
      const json = canonicalJson(element);
      if (element.id === undefined || element.id === null) withoutId.set(json, (withoutId.get(json) ?? 0) + 1);
      else withId.set(String(element.id), json);
    }
    return { withId, withoutId };
  };
  const left = byId(a);
  const right = byId(b);
  const added: string[] = [];
  const removed: string[] = [];
  const changed: string[] = [];
  for (const [id, json] of right.withId) {
    const old = left.withId.get(id);
    if (old === undefined) added.push(id);
    else if (old !== json) changed.push(id);
  }
  for (const id of left.withId.keys()) if (!right.withId.has(id)) removed.push(id);
  for (const [json, count] of right.withoutId) for (let i = left.withoutId.get(json) ?? 0; i < count; i++) added.push(`(ohne ID) ${json}`);
  for (const [json, count] of left.withoutId) for (let i = right.withoutId.get(json) ?? 0; i < count; i++) removed.push(`(ohne ID) ${json}`);
  return { added, removed, changed, gridChanged: canonicalJson(a.gridSize) !== canonicalJson(b.gridSize) };
}

export const DIFF_LIST_LIMIT = 20;
export const firstIds = (ids: string[]) => ids.slice(0, DIFF_LIST_LIMIT);
