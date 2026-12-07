import { elementBounds, round6, unionBounds, type Bounds } from "./geometry";

/** The persisted layout format is shared with mobile and the legacy customer app. */
export interface LayoutElement {
  id?: string | number;
  type: string;
  x: number;
  y: number;
  width?: number;
  height?: number;
  rotation?: number;
  label?: string;
  category?: string | null;
  meter?: number | null;
  layoutCode?: string;
  productPositions?: Array<string | number>;
  accessAngle?: number;
  beaconId?: string;
  beaconCode?: string;
  /** QR anchor id printed on the sticker; unique per layout, `[A-Z0-9-]{1,12}`. */
  anchorId?: string;
  identityKey?: string;
  locked?: boolean;
  [field: string]: unknown;
}

export interface LayoutDocument {
  shopName: string;
  gridSize: { width: number; height: number };
  elements: LayoutElement[];
  exportDate?: string;
  [field: string]: unknown;
}

export type ElementId = string | number;
export type AlignMode = "left" | "centerX" | "right" | "top" | "centerY" | "bottom";
export type EditorCommand =
  | { type: "create"; element: LayoutElement }
  /** Several new elements as one undoable step. Rejected as a whole when an ID repeats or the 5000 limit is exceeded. `select` selects the added elements. */
  | { type: "createMany"; elements: LayoutElement[]; select?: boolean }
  /** Group move (EP-23): shared delta, clamped so the whole group stays inside the grid; locked elements stay. */
  | { type: "moveMany"; ids: ElementId[]; dx: number; dy: number }
  | { type: "deleteMany"; ids: ElementId[] }
  /** Aligns the unlocked selected elements to an edge or centre of the union of all selected bounds. */
  | { type: "align"; ids: ElementId[]; mode: AlignMode }
  /** Floor-plan import (EP-13): new elements with exact coordinates and an optional grown grid as one undoable step. */
  | { type: "importElements"; elements: LayoutElement[]; gridSize?: { width: number; height: number } }
  | { type: "move"; id: ElementId; x: number; y: number }
  | { type: "resize"; id: ElementId; width: number; height: number }
  | { type: "rotate"; id: ElementId; rotation: number }
  | { type: "rotate90"; id: ElementId }
  | { type: "delete"; id: ElementId }
  | { type: "duplicate"; id: ElementId; duplicateId: ElementId; anchorId?: string }
  | { type: "reorder"; id: ElementId; direction: "forward" | "backward" }
  | { type: "patch"; id: ElementId; changes: Partial<LayoutElement> }
  | { type: "document"; changes: Partial<Pick<LayoutDocument, "shopName" | "gridSize">> };

export interface EditorState {
  document: LayoutDocument;
  past: LayoutDocument[];
  future: LayoutDocument[];
  savedSignature: string;
  /** True while ids assigned at load are not yet persisted (cleared by `markSaved`). Not part of the document signature. */
  idsPending: boolean;
  /** Selection in selection order. Memory only: never part of the persisted layout. */
  selectedIds: ElementId[];
  /** Always the last entry of `selectedIds`, or null. */
  selectedId: ElementId | null;
}

const MAX_HISTORY = 80;
const clone = <T,>(value: T): T => structuredClone(value);
const idKey = (id: unknown): string => `${typeof id}:${String(id)}`;

/** Swift's existing LayoutElement decoder requires an Int64 JSON number. */
export const isMobileElementId = (id: unknown): id is number => typeof id === "number" && Number.isSafeInteger(id) && id > 0;
const withSelection = (state: EditorState, ids: ElementId[]): EditorState => ({ ...state, selectedIds: ids, selectedId: ids.length ? ids[ids.length - 1] : null });
const existingIds = (document: LayoutDocument, ids: ElementId[]): ElementId[] => {
  const known = new Set(document.elements.map((element) => idKey(element.id)));
  const seen = new Set<string>();
  return ids.filter((id) => { const key = idKey(id); if (!known.has(key) || seen.has(key)) return false; seen.add(key); return true; });
};
const freshNumericId = (used: Set<string>): number => {
  let id: number;
  do {
    const random = crypto.getRandomValues(new Uint32Array(2));
    id = (random[0] & 0x1fffff) * 0x100000000 + random[1];
  } while (!isMobileElementId(id) || used.has(String(id)));
  used.add(String(id));
  return id;
};

export function documentSignature(document: LayoutDocument): string {
  // Export timestamps are metadata, not unsaved edits.
  const { exportDate: _exportDate, ...content } = document;
  void _exportDate;
  return JSON.stringify(content);
}

/**
 * Gives every element without an id (missing or null) a positive integer id, in array order, starting after the
 * largest positive integer id and skipping ids in use. Deterministic: the same document always yields the same ids.
 */
export function assignMissingIds(document: LayoutDocument): { document: LayoutDocument; assigned: number } {
  const used = new Set(document.elements.filter((element) => element.id !== undefined && element.id !== null).map((element) => String(element.id)));
  let next = document.elements.reduce((max, element) => (isMobileElementId(element.id) && element.id > max ? element.id : max), 0) + 1;
  let assigned = 0;
  const elements = document.elements.map((element) => {
    if (element.id !== undefined && element.id !== null) return element;
    while (used.has(String(next)) && next <= Number.MAX_SAFE_INTEGER) next += 1;
    let id: number;
    if (next <= Number.MAX_SAFE_INTEGER) { id = next; used.add(String(id)); next += 1; } else id = freshNumericId(used);
    assigned += 1;
    return { ...element, id };
  });
  return { document: { ...document, elements }, assigned };
}

export function createEditorState(document: LayoutDocument): EditorState {
  const { document: copy, assigned } = assignMissingIds(clone(document));
  return { document: copy, past: [], future: [], selectedIds: [], selectedId: null, savedSignature: documentSignature(copy), idsPending: assigned > 0 };
}

/** Import is one undoable edit and never changes the last server-saved signature. */
export function replaceDocument(state: EditorState, document: LayoutDocument): EditorState {
  const imported = createEditorState(document).document;
  if (documentSignature(imported) === documentSignature(state.document)) return state;
  return { ...state, document: imported, past: [...state.past, clone(state.document)].slice(-MAX_HISTORY), future: [], selectedIds: [], selectedId: null };
}

export function parseImportedDocument(value: unknown): LayoutDocument {
  if (!value || typeof value !== "object" || Array.isArray(value)) throw new Error("Die Datei enthält keinen Grundriss.");
  const document = value as Partial<LayoutDocument>;
  const grid = document.gridSize;
  if (typeof document.shopName !== "string" || !grid || !Number.isFinite(grid.width) || !Number.isFinite(grid.height)
    || grid.width <= 0 || grid.height <= 0 || grid.width > 1000 || grid.height > 1000) {
    throw new Error("Filialname oder Rastergröße sind ungültig.");
  }
  if (!Array.isArray(document.elements) || document.elements.length > 5000) throw new Error("Die Elementliste ist ungültig oder zu groß.");
  const ids = new Set<string>();
  for (const item of document.elements) {
    if (!item || typeof item !== "object" || Array.isArray(item) || typeof item.type !== "string" || !item.type.trim()
      || !Number.isFinite(item.x) || !Number.isFinite(item.y)
      || (item.width !== undefined && (!Number.isFinite(item.width) || item.width < 0))
      || (item.height !== undefined && (!Number.isFinite(item.height) || item.height < 0))
      || (item.rotation !== undefined && !Number.isFinite(item.rotation))
      || (item.label !== undefined && typeof item.label !== "string")
      || (item.id !== undefined && typeof item.id !== "number" && typeof item.id !== "string")) {
      throw new Error("Mindestens ein Element enthält ungültige Daten.");
    }
    if (item.id !== undefined) {
      const id = String(item.id);
      if (ids.has(id)) throw new Error("Element-IDs müssen eindeutig sein.");
      ids.add(id);
    }
  }
  return document as LayoutDocument;
}

export function isDirty(state: EditorState): boolean {
  return documentSignature(state.document) !== state.savedSignature;
}

export function markSaved(state: EditorState, savedDocument: LayoutDocument = state.document): EditorState {
  return { ...state, savedSignature: documentSignature(savedDocument), idsPending: false };
}

export function selectElement(state: EditorState, id: ElementId | null): EditorState {
  if (id !== null && !state.document.elements.some((element) => element.id === id)) return state;
  return withSelection(state, id === null ? [] : [id]);
}

/** Replaces the selection; ids that are not in the document are dropped. */
export function selectMany(state: EditorState, ids: ElementId[]): EditorState {
  return withSelection(state, existingIds(state.document, ids));
}

/** Adds the element to the selection or removes it when it is already selected. */
export function toggleSelection(state: EditorState, id: ElementId): EditorState {
  if (!state.document.elements.some((element) => element.id === id)) return state;
  const has = state.selectedIds.some((other) => idKey(other) === idKey(id));
  return withSelection(state, has ? state.selectedIds.filter((other) => idKey(other) !== idKey(id)) : [...state.selectedIds, id]);
}

export function selectAll(state: EditorState): EditorState {
  return withSelection(state, state.document.elements.flatMap((element) => element.id === undefined || element.id === null ? [] : [element.id]));
}

/** Delta range that keeps `bounds` inside the grid; an already out-of-bounds group may still move inward. */
export function clampGroupDelta(bounds: Bounds, gridSize: { width: number; height: number }, dx: number, dy: number): { dx: number; dy: number } {
  const clampAxis = (delta: number, low: number, high: number) => Math.min(Math.max(delta, Math.min(0, -low)), Math.max(0, high));
  return { dx: clampAxis(dx, bounds.left, gridSize.width - bounds.right), dy: clampAxis(dy, bounds.top, gridSize.height - bounds.bottom) };
}

/** `elementId` query parameter of the editor URL (link from the readiness page); null when absent or unknown. */
export function elementIdFromSearch(search: string, document: LayoutDocument): ElementId | null {
  const wanted = new URLSearchParams(search).get("elementId");
  if (wanted === null || wanted === "") return null;
  return document.elements.find((element) => element.id !== undefined && String(element.id) === wanted)?.id ?? null;
}

export function snap(value: number, step = 1, enabled = true): number {
  if (!Number.isFinite(value)) return 0;
  return enabled ? Math.round(value / Math.max(step, 0.001)) * Math.max(step, 0.001) : value;
}

const clamp = (value: number, low: number, high: number) => Math.min(Math.max(value, low), high);
const isPoint = (element: LayoutElement) => element.type === "beacon";

export function constrainElement(element: LayoutElement, document: LayoutDocument, snapStep = 1, snapping = true): LayoutElement {
  const point = isPoint(element);
  const width = point ? 0 : Math.max(0.1, Math.min(Number(element.width) || 1, document.gridSize.width));
  const height = point ? 0 : Math.max(0.1, Math.min(Number(element.height) || 1, document.gridSize.height));
  const snappedX = snap(Number(element.x), snapStep, snapping);
  const snappedY = snap(Number(element.y), snapStep, snapping);
  const rotation = point ? 0 : Number(element.rotation) || 0;
  if (point || rotation % 360 === 0) {
    const x = clamp(snappedX, 0, Math.max(0, document.gridSize.width - width));
    const y = clamp(snappedY, 0, Math.max(0, document.gridSize.height - height));
    return point ? { ...element, x, y } : { ...element, x, y, width, height };
  }
  // Rotated shapes keep their rotated bounding box inside the grid, using the same geometry as elementBounds (geometry.ts).
  const radians = rotation * Math.PI / 180;
  const halfX = (width * Math.abs(Math.cos(radians)) + height * Math.abs(Math.sin(radians))) / 2;
  const halfY = (width * Math.abs(Math.sin(radians)) + height * Math.abs(Math.cos(radians))) / 2;
  // Centre limits [half, W - half] expressed as top-left limits, so in-range coordinates are returned untouched.
  const minX = Math.min(halfX, document.gridSize.width / 2) - width / 2;
  const maxX = Math.max(document.gridSize.width - halfX, document.gridSize.width / 2) - width / 2;
  const minY = Math.min(halfY, document.gridSize.height / 2) - height / 2;
  const maxY = Math.max(document.gridSize.height - halfY, document.gridSize.height / 2) - height / 2;
  return { ...element, x: clamp(snappedX, minX, maxX), y: clamp(snappedY, minY, maxY), width, height };
}

export function applyCommand(state: EditorState, command: EditorCommand, snapStep = 1, snapping = true): EditorState {
  const before = state.document;
  let next: LayoutDocument = before;
  let selectedIds = state.selectedIds;
  const index = "id" in command ? before.elements.findIndex((element) => element.id === command.id) : -1;
  const replace = (replacement: LayoutElement) => ({ ...before, elements: before.elements.map((element, at) => at === index ? replacement : element) });

  switch (command.type) {
    case "create": {
      if (before.elements.length >= 5000 || command.element.id == null || before.elements.some((element) => element.id === command.element.id)) return state;
      const element = constrainElement(command.element, before, snapStep, snapping);
      next = { ...before, elements: [...before.elements, element] };
      selectedIds = element.id === undefined || element.id === null ? [] : [element.id];
      break;
    }
    case "createMany": {
      if (!command.elements.length || before.elements.length + command.elements.length > 5000) return state;
      const keys = new Set(before.elements.map((element) => idKey(element.id)));
      const added: LayoutElement[] = [];
      for (const element of command.elements) {
        if (element.id === undefined || element.id === null || keys.has(idKey(element.id))) return state;
        keys.add(idKey(element.id));
        // Imported plan coordinates keep their exact values: no snapping, only the grid bounds apply.
        added.push(constrainElement(element, before, 1, false));
      }
      next = { ...before, elements: [...before.elements, ...added] };
      if (command.select) selectedIds = added.map((element) => element.id!);
      break;
    }
    case "moveMany": {
      const wanted = new Set(command.ids.map(idKey));
      const movable = before.elements.filter((element) => wanted.has(idKey(element.id)) && !element.locked);
      if (!movable.length || !Number.isFinite(command.dx) || !Number.isFinite(command.dy)) return state;
      const union = unionBounds(movable);
      const { dx, dy } = clampGroupDelta(union, before.gridSize, snap(command.dx, snapStep, snapping), snap(command.dy, snapStep, snapping));
      if (!dx && !dy) return state;
      const moved = new Set(movable);
      next = { ...before, elements: before.elements.map((element) => moved.has(element) ? { ...element, x: round6(element.x + dx), y: round6(element.y + dy) } : element) };
      break;
    }
    case "deleteMany": {
      const wanted = new Set(command.ids.map(idKey));
      const doomed = new Set(before.elements.filter((element) => wanted.has(idKey(element.id)) && !element.locked));
      if (!doomed.size) return state;
      next = { ...before, elements: before.elements.filter((element) => !doomed.has(element)) };
      const removed = new Set([...doomed].map((element) => idKey(element.id)));
      selectedIds = selectedIds.filter((id) => !removed.has(idKey(id)));
      break;
    }
    case "align": {
      const wanted = new Set(command.ids.map(idKey));
      const group = before.elements.filter((element) => wanted.has(idKey(element.id)));
      if (group.length < 2 || !group.some((element) => !element.locked)) return state;
      const union = unionBounds(group);
      const shifts = new Map<LayoutElement, { x: number; y: number }>();
      for (const element of group) {
        if (element.locked) continue;
        const box = elementBounds(element);
        let x = 0;
        let y = 0;
        if (command.mode === "left") x = union.left - box.left;
        else if (command.mode === "right") x = union.right - box.right;
        else if (command.mode === "centerX") x = (union.left + union.right) / 2 - (box.left + box.right) / 2;
        else if (command.mode === "top") y = union.top - box.top;
        else if (command.mode === "bottom") y = union.bottom - box.bottom;
        else y = (union.top + union.bottom) / 2 - (box.top + box.bottom) / 2;
        if (x || y) shifts.set(element, { x, y });
      }
      if (!shifts.size) return state;
      next = { ...before, elements: before.elements.map((element) => { const shift = shifts.get(element); return shift ? { ...element, x: round6(element.x + shift.x), y: round6(element.y + shift.y) } : element; }) };
      break;
    }
    case "importElements": {
      if (!command.elements.length || before.elements.length + command.elements.length > 5000) return state;
      const keys = new Set(before.elements.map((element) => idKey(element.id)));
      for (const element of command.elements) {
        if (element.id === undefined || element.id === null || keys.has(idKey(element.id))) return state;
        keys.add(idKey(element.id));
      }
      next = { ...before, gridSize: command.gridSize ? { ...command.gridSize } : before.gridSize, elements: [...before.elements, ...command.elements.map((element) => ({ ...element }))] };
      break;
    }
    case "move":
      if (index < 0 || before.elements[index].locked) return state;
      next = replace(constrainElement({ ...before.elements[index], x: command.x, y: command.y }, before, snapStep, snapping));
      break;
    case "resize":
      if (index < 0 || before.elements[index].locked || isPoint(before.elements[index])) return state;
      next = replace(constrainElement({ ...before.elements[index], width: snap(command.width, snapStep, snapping), height: snap(command.height, snapStep, snapping) }, before, snapStep, snapping));
      break;
    case "rotate":
      if (index < 0 || before.elements[index].locked || !Number.isFinite(command.rotation)) return state;
      // Snapping stays off here: rotation must not move a fractional position, only keep the rotated shape inside the grid.
      next = replace(constrainElement({ ...before.elements[index], rotation: ((Math.round(command.rotation * 10) / 10 % 360) + 360) % 360 }, before, 1, false));
      break;
    case "rotate90": {
      // Swaps the footprint only; the stored rotation angle is kept as-is.
      if (index < 0 || before.elements[index].locked || isPoint(before.elements[index])) return state;
      const source = before.elements[index];
      const width = snap(Number(source.height) || 1, snapStep, snapping);
      const height = snap(Number(source.width) || 1, snapStep, snapping);
      next = replace(constrainElement({ ...source, width, height }, before, snapStep, snapping));
      break;
    }
    case "delete":
      if (index < 0 || before.elements[index].locked) return state;
      next = { ...before, elements: before.elements.filter((_, at) => at !== index) };
      selectedIds = selectedIds.filter((id) => id !== command.id);
      break;
    case "duplicate": {
      if (index < 0 || before.elements[index].locked || before.elements.length >= 5000 || before.elements.some((element) => element.id === command.duplicateId)) return state;
      const source = before.elements[index];
      const copy = constrainElement({ ...clone(source), id: command.duplicateId, x: source.x + 1, y: source.y + 1, locked: false,
        // Beacon hardware identity is unique to one placement.
        ...(source.type === "beacon" ? { beaconId: undefined, beaconCode: undefined, beaconDbId: undefined, beaconIdentity: undefined, identityKey: undefined, uuid: undefined, beaconUUID: undefined, major: undefined, minor: undefined, beaconMajor: undefined, beaconMinor: undefined } : {})
      }, before, snapStep, snapping);
      if (source.type === "anchor") {
        // Printed QR anchor IDs are unique per layout: a copy only gets an ID that the caller allocated for it.
        if (command.anchorId) copy.anchorId = command.anchorId;
        else delete copy.anchorId;
      }
      next = { ...before, elements: [...before.elements.slice(0, index + 1), copy, ...before.elements.slice(index + 1)] };
      selectedIds = [command.duplicateId];
      break;
    }
    case "reorder": {
      const destination = index + (command.direction === "forward" ? 1 : -1);
      if (index < 0 || before.elements[index].locked || destination < 0 || destination >= before.elements.length) return state;
      const elements = [...before.elements];
      [elements[index], elements[destination]] = [elements[destination], elements[index]];
      next = { ...before, elements };
      break;
    }
    case "patch": {
      if (index < 0 || (before.elements[index].locked && command.changes.locked !== false)) return state;
      // Geometry has dedicated commands so inspector changes cannot bypass constraints.
      const { id: _id, x: _x, y: _y, width: _width, height: _height, rotation: _rotation, ...safeChanges } = command.changes;
      void _id; void _x; void _y; void _width; void _height; void _rotation;
      next = replace({ ...before.elements[index], ...safeChanges });
      break;
    }
    case "document": {
      const changes = command.changes;
      if (changes.gridSize) {
        const width = Number(changes.gridSize.width);
        const height = Number(changes.gridSize.height);
        if (!Number.isFinite(width) || !Number.isFinite(height) || width <= 0 || height <= 0 || width > 1000 || height > 1000) return state;
      }
      next = { ...before, ...changes };
      break;
    }
  }
  if (documentSignature(next) === documentSignature(before)) return state;
  return withSelection({ ...state, document: clone(next), past: [...state.past, clone(before)].slice(-MAX_HISTORY), future: [] }, selectedIds);
}

export function undo(state: EditorState): EditorState {
  if (!state.past.length) return state;
  const document = state.past[state.past.length - 1];
  return withSelection({ ...state, document, past: state.past.slice(0, -1), future: [state.document, ...state.future] }, existingIds(document, state.selectedIds));
}

export function redo(state: EditorState): EditorState {
  if (!state.future.length) return state;
  const document = state.future[0];
  return withSelection({ ...state, document, past: [...state.past, state.document].slice(-MAX_HISTORY), future: state.future.slice(1) }, existingIds(document, state.selectedIds));
}

export function newElementId(document: LayoutDocument): number {
  const ids = new Set(document.elements.map((element) => String(element.id)));
  return freshNumericId(ids);
}

/** `count` new positive 53-bit ids, unique within the document and the batch. */
export function newElementIds(document: LayoutDocument, count: number): number[] {
  const used = new Set(document.elements.map((element) => String(element.id)));
  return Array.from({ length: Math.max(0, count) }, () => freshNumericId(used));
}

/** One undoable migration for candidate versions created before numeric IDs were enforced. */
export function repairMobileElementIds(document: LayoutDocument): LayoutDocument {
  const ids = new Set(document.elements.filter((element) => isMobileElementId(element.id)).map((element) => String(element.id)));
  return { ...document, elements: document.elements.map((element) => isMobileElementId(element.id) ? element : { ...element, id: freshNumericId(ids) }) };
}
