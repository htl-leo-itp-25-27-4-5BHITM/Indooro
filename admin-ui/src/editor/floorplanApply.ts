import { elementBounds } from "./geometry";
import { proposalToElement, type Proposal } from "./floorplanImport";
import { newElementId, type LayoutDocument, type LayoutElement } from "./model";
import { validateLayout } from "./validation";

export const MAX_ELEMENTS = 5000;
/** The server accepts 1 MiB per version; the estimate keeps a margin (design decision 7). */
export const MAX_DOCUMENT_BYTES = 900 * 1024;

export type ApplyPlan =
  | { ok: true; elements: LayoutElement[]; /** New grid when it must grow, else null. */ gridSize: { width: number; height: number } | null; shift: { dx: number; dy: number } | null }
  | { ok: false; reasons: string[] };

const sizeOf = (value: unknown) => new TextEncoder().encode(JSON.stringify(value)).length;
const messages = (document: LayoutDocument) => validateLayout(document).filter((issue) => issue.severity === "error").map((issue) => issue.message);

/**
 * Pre-apply check and element construction (design decision 7). Existing elements stay untouched. Rotated
 * elements keep their unrotated rectangle inside the grid (the server checks x, y >= 0 and x + width <= grid on
 * the unrotated rectangle), so the imported set is shifted when necessary. Errors that the merged document has
 * and the current one does not stop the apply.
 */
export function prepareApply(document: LayoutDocument, accepted: Proposal[]): ApplyPlan {
  if (!accepted.length) return { ok: false, reasons: ["Es ist kein Vorschlag zum Übernehmen ausgewählt."] };
  if (document.elements.length + accepted.length > MAX_ELEMENTS) {
    return { ok: false, reasons: [`Das Layout hätte ${document.elements.length + accepted.length} Elemente; erlaubt sind höchstens ${MAX_ELEMENTS}.`] };
  }
  const used = new Set(document.elements.map((element) => String(element.id)));
  const elements: LayoutElement[] = accepted.map((proposal) => {
    let id: number;
    do { id = newElementId({ ...document, elements: [...document.elements] }); } while (used.has(String(id)));
    used.add(String(id));
    return proposalToElement(proposal, id);
  });
  let shift: { dx: number; dy: number } | null = null;
  const minX = Math.min(...elements.map((element) => element.x));
  const minY = Math.min(...elements.map((element) => element.y));
  if (minX < 0 || minY < 0) {
    shift = { dx: Math.max(0, -minX), dy: Math.max(0, -minY) };
    for (const element of elements) { element.x += shift.dx; element.y += shift.dy; }
  }
  let right = document.gridSize.width;
  let bottom = document.gridSize.height;
  for (const element of elements) {
    const bounds = elementBounds(element);
    right = Math.max(right, Math.ceil(Math.max(bounds.right, element.x + (element.width ?? 0)) - 1e-6));
    bottom = Math.max(bottom, Math.ceil(Math.max(bounds.bottom, element.y + (element.height ?? 0)) - 1e-6));
  }
  const grows = right > document.gridSize.width || bottom > document.gridSize.height;
  const gridSize = grows ? { width: right, height: bottom } : null;
  const merged: LayoutDocument = { ...document, gridSize: gridSize ?? document.gridSize, elements: [...document.elements, ...elements] };
  const reasons: string[] = [];
  if (merged.gridSize.width > 1000 || merged.gridSize.height > 1000) reasons.push("Das Raster darf höchstens 1000 × 1000 betragen.");
  const bytes = sizeOf(merged);
  if (bytes > MAX_DOCUMENT_BYTES) reasons.push(`Die geschätzte Größe des Layouts (${Math.round(bytes / 1024)} KB) überschreitet die Grenze von ${MAX_DOCUMENT_BYTES / 1024} KB.`);
  const before = messages(document);
  for (const message of messages(merged)) {
    const at = before.indexOf(message);
    if (at >= 0) before.splice(at, 1);
    else if (!reasons.includes(message)) reasons.push(message);
  }
  return reasons.length ? { ok: false, reasons } : { ok: true, elements, gridSize, shift };
}
