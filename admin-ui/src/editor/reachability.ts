import { formatNumber } from "../format";
/**
 * Reachability analysis for the layout editor and the readiness preview: TypeScript port of the Java
 * `LayoutReachabilityAnalyzer` and `SpatialModel` (backend/indooro_server, package at.htl.admin.readiness).
 * Both implementations are checked against `spatial/vectors/reachability.json`.
 *
 * Frame: 1 unit = 1 m, origin top left, y down; cell (i, j) covers [i, i+1) x [j, j+1). The 1 m grid derives
 * walkable cells and components; a 0.25 m sub-raster measures corridor width. Pure module, no DOM access, so it
 * also runs in a Web Worker. Rule values are provisional (see reachability-rule.json).
 */
import ruleJson from "../../../backend/indooro_server/src/main/resources/readiness/reachability-rule.json" with { type: "json" };
import type { LayoutDocument } from "./model";

export interface ReachabilityRule {
  minIsolatedRegionCells: number;
  minAisleWidthM: number;
  aisleCorridorMinLengthM: number;
  aisleMinGroupSubCells: number;
  subCellSizeM: number;
  maxCells: number;
  maxAisleGridAreaM2: number;
}

export const reachabilityRule: ReachabilityRule = {
  minIsolatedRegionCells: ruleJson.minIsolatedRegionCells,
  minAisleWidthM: ruleJson.minAisleWidthM,
  aisleCorridorMinLengthM: ruleJson.aisleCorridorMinLengthM,
  aisleMinGroupSubCells: ruleJson.aisleMinGroupSubCells,
  subCellSizeM: ruleJson.subCellSizeM,
  maxCells: ruleJson.maxCells,
  maxAisleGridAreaM2: ruleJson.maxAisleGridAreaM2,
};

export type ReachabilityCode =
  | "SHELF_UNREACHABLE"
  | "SHELF_ACCESS_BLOCKED"
  | "WALKABLE_DISCONNECTED"
  | "ENTRANCE_NOT_CONNECTED"
  | "CHECKOUT_NOT_CONNECTED"
  | "AISLE_TOO_NARROW"
  | "REACHABILITY_NOT_COMPUTED";

export interface Bounds { minX: number; minY: number; maxX: number; maxY: number }

export interface FindingLocation {
  x: number;
  y: number;
  bounds: Bounds;
  elementIds: string[];
  componentId: string | null;
}

export interface ReachabilityFinding {
  severity: "BLOCKING" | "WARNING";
  code: ReachabilityCode;
  message: string;
  elementId: string | null;
  layoutCode: string | null;
  location: FindingLocation | null;
}

export interface IsolatedRegion { id: string; cells: number; bounds: Bounds; containsShelves: boolean }

export interface ReachabilitySummary {
  computed: boolean;
  aisleWidthComputed: boolean;
  cellSizeMeters: number;
  componentCount: number;
  referenceComponentIds: string[];
  isolatedRegions: IsolatedRegion[];
}

export interface ReachabilityResult {
  computed: boolean;
  aisleWidthComputed: boolean;
  findings: ReachabilityFinding[];
  summary: ReachabilitySummary;
}

type Input = Pick<LayoutDocument, "gridSize" | "elements"> & { boundary?: unknown };

const NON_BLOCKING_TYPES = new Set(["beacon", "entrance", "anchor", "poi"]);
const OVERLAP_EPSILON = 1e-6;
const CLAMP = 1e9;
const MAX_ELEMENT_IDS = 10;
const TOUCH_EPSILON = 0.25;
const CODE_ORDER: ReachabilityCode[] = ["SHELF_UNREACHABLE", "SHELF_ACCESS_BLOCKED", "WALKABLE_DISCONNECTED",
  "ENTRANCE_NOT_CONNECTED", "CHECKOUT_NOT_CONNECTED", "AISLE_TOO_NARROW", "REACHABILITY_NOT_COMPUTED"];
const SIDE_STEP: ReadonlyArray<readonly [number, number]> = [[0, 1], [-1, 0], [0, -1], [1, 0]];

interface El {
  index: number;
  id: string | null;
  type: string;
  category: string;
  x: number;
  y: number;
  w: number;
  h: number;
  rotation: number;
  accessAngle: number | null;
  valid: boolean;
}

const blocks = (e: El): boolean => e.valid && !NON_BLOCKING_TYPES.has(e.type);
const centreX = (e: El): number => e.x + e.w / 2;
const centreY = (e: El): number => e.y + e.h / 2;
const finite = (value: unknown): number | null => (typeof value === "number" && Number.isFinite(value) ? value : null);
const clamp = (value: number): number => Math.max(-CLAMP, Math.min(CLAMP, value));
const round = (value: number): number => Math.floor(value * 10 + 0.5) / 10;
const fmt = (value: number): string => formatNumber(value, 1);

function gridDimension(value: unknown): number {
  const number = finite(value);
  return number === null || number < 1 ? 0 : Math.floor(number);
}

function parseElement(index: number, node: unknown): El {
  const o = node !== null && typeof node === "object" && !Array.isArray(node) ? (node as Record<string, unknown>) : null;
  let id: string | null = null;
  const rawId = o?.id;
  if (typeof rawId === "string" || typeof rawId === "number" || typeof rawId === "boolean") {
    const text = String(rawId).trim();
    id = text === "" ? null : text;
  }
  const x = finite(o?.x);
  const y = finite(o?.y);
  let valid = x !== null && y !== null;
  const size: [number, number] = [1, 1];
  (["width", "height"] as const).forEach((key, k) => {
    const raw = o?.[key];
    if (raw === undefined || raw === null) return;
    const value = finite(raw);
    if (value === null || value <= 0) valid = false;
    else size[k] = value;
  });
  return {
    index, id, type: typeof o?.type === "string" ? o.type : "", category: typeof o?.category === "string" ? o.category : "",
    x: x ?? Number.NaN, y: y ?? Number.NaN, w: size[0], h: size[1], rotation: finite(o?.rotation) ?? 0,
    accessAngle: finite(o?.accessAngle), valid,
  };
}

function rotatedCorners(e: El): number[][] {
  const cx = centreX(e);
  const cy = centreY(e);
  const hw = e.w / 2;
  const hh = e.h / 2;
  const radians = (e.rotation * Math.PI) / 180;
  const cos = Math.cos(radians);
  const sin = Math.sin(radians);
  return [[-hw, -hh], [hw, -hh], [hw, hh], [-hw, hh]].map(([px, py]) => [cx + px * cos - py * sin, cy + px * sin + py * cos]);
}

function overlaps(i: number, j: number, size: number, corners: number[][], axes: number[][]): boolean {
  const x0 = i * size;
  const y0 = j * size;
  const x1 = (i + 1) * size;
  const y1 = (j + 1) * size;
  const cell = [[x0, y0], [x1, y0], [x1, y1], [x0, y1]];
  for (const axis of axes) {
    let cLo = Infinity, cHi = -Infinity, rLo = Infinity, rHi = -Infinity;
    for (const p of cell) { const v = p[0] * axis[0] + p[1] * axis[1]; cLo = Math.min(cLo, v); cHi = Math.max(cHi, v); }
    for (const p of corners) { const v = p[0] * axis[0] + p[1] * axis[1]; rLo = Math.min(rLo, v); rHi = Math.max(rHi, v); }
    if (Math.min(cHi, rHi) - Math.max(cLo, rLo) <= OVERLAP_EPSILON) return false;
  }
  return true;
}

/** Footprint cells of an element on a raster of `scale` cells per metre (cols and rows count raster cells). */
function forEachFootprintCell(e: El, cols: number, rows: number, scale: number, consumer: (cell: number) => void): void {
  if (cols < 1 || rows < 1) return;
  if (e.rotation % 360 === 0) {
    const x0 = Math.floor(clamp(e.x) * scale);
    const y0 = Math.floor(clamp(e.y) * scale);
    const x1 = x0 + Math.max(1, Math.ceil(clamp(e.w) * scale));
    const y1 = y0 + Math.max(1, Math.ceil(clamp(e.h) * scale));
    for (let j = Math.max(0, y0); j < Math.min(rows, y1); j++) {
      for (let i = Math.max(0, x0); i < Math.min(cols, x1); i++) consumer(j * cols + i);
    }
    return;
  }
  const corners = rotatedCorners(e);
  const ax = corners[1][0] - corners[0][0];
  const ay = corners[1][1] - corners[0][1];
  const bx = corners[3][0] - corners[0][0];
  const by = corners[3][1] - corners[0][1];
  const la = Math.hypot(ax, ay);
  const lb = Math.hypot(bx, by);
  if (!(la > 0 && lb > 0)) return;
  const axes = [[1, 0], [0, 1], [ax / la, ay / la], [bx / lb, by / lb]];
  const xs = corners.map((c) => c[0]);
  const ys = corners.map((c) => c[1]);
  const x0 = Math.max(0, Math.floor(Math.min(...xs) * scale));
  const x1 = Math.min(cols, Math.ceil(Math.max(...xs) * scale));
  const y0 = Math.max(0, Math.floor(Math.min(...ys) * scale));
  const y1 = Math.min(rows, Math.ceil(Math.max(...ys) * scale));
  for (let j = y0; j < y1; j++) {
    for (let i = x0; i < x1; i++) if (overlaps(i, j, 1 / scale, corners, axes)) consumer(j * cols + i);
  }
}

function boundary(layout: Input): number[][] | null {
  const raw = layout.boundary;
  if (!Array.isArray(raw) || raw.length < 3) return null;
  const points: number[][] = [];
  for (const vertex of raw) {
    if (!Array.isArray(vertex) || vertex.length !== 2) return null;
    const px = finite(vertex[0]);
    const py = finite(vertex[1]);
    if (px === null || py === null) return null;
    points.push([px, py]);
  }
  return points;
}

function inPolygon(px: number, py: number, poly: number[][]): boolean {
  let inside = false;
  const n = poly.length;
  for (let k = 0; k < n; k++) {
    const [ax, ay] = poly[k];
    const [bx, by] = poly[(k + 1) % n];
    const cross = (bx - ax) * (py - ay) - (by - ay) * (px - ax);
    if (Math.abs(cross) <= 1e-9 && Math.min(ax, bx) - 1e-9 <= px && px <= Math.max(ax, bx) + 1e-9
      && Math.min(ay, by) - 1e-9 <= py && py <= Math.max(ay, by) + 1e-9) return true;
    if ((ay > py) !== (by > py) && px < ((bx - ax) * (py - ay)) / (by - ay) + ax) inside = !inside;
  }
  return inside;
}

interface Model {
  cols: number;
  rows: number;
  elements: El[];
  walkable: Uint8Array;
  componentOf: Int32Array;
  componentSizes: number[];
  polygon: number[][] | null;
}

function derive(layout: Input): Model {
  let cols = gridDimension(layout.gridSize?.width);
  let rows = gridDimension(layout.gridSize?.height);
  if (cols < 1 || rows < 1) { cols = 0; rows = 0; }
  const rawElements: unknown[] = Array.isArray(layout.elements) ? layout.elements : [];
  const elements = rawElements.map((node, index) => parseElement(index, node));
  const cells = cols * rows;
  const blocked = new Uint8Array(cells);
  for (const e of elements) if (blocks(e)) forEachFootprintCell(e, cols, rows, 1, (cell) => { blocked[cell] = 1; });
  const polygon = boundary(layout);
  const walkable = new Uint8Array(cells);
  for (let j = 0; j < rows; j++) {
    for (let i = 0; i < cols; i++) {
      const cell = j * cols + i;
      walkable[cell] = !blocked[cell] && (polygon === null || inPolygon(i + 0.5, j + 0.5, polygon)) ? 1 : 0;
    }
  }
  const componentOf = new Int32Array(cells).fill(-1);
  const componentSizes: number[] = [];
  const queue = new Int32Array(cells);
  for (let start = 0; start < cells; start++) {
    if (!walkable[start] || componentOf[start] >= 0) continue;
    const number = componentSizes.length;
    componentOf[start] = number;
    let head = 0;
    let tail = 0;
    queue[tail++] = start;
    while (head < tail) {
      const cell = queue[head++];
      const cx = cell % cols;
      const cy = (cell - cx) / cols;
      // right, down, left, up
      if (cx + 1 < cols && walkable[cell + 1] && componentOf[cell + 1] < 0) { componentOf[cell + 1] = number; queue[tail++] = cell + 1; }
      if (cy + 1 < rows && walkable[cell + cols] && componentOf[cell + cols] < 0) { componentOf[cell + cols] = number; queue[tail++] = cell + cols; }
      if (cx > 0 && walkable[cell - 1] && componentOf[cell - 1] < 0) { componentOf[cell - 1] = number; queue[tail++] = cell - 1; }
      if (cy > 0 && walkable[cell - cols] && componentOf[cell - cols] < 0) { componentOf[cell - cols] = number; queue[tail++] = cell - cols; }
    }
    componentSizes.push(tail);
  }
  return { cols, rows, elements, walkable, componentOf, componentSizes, polygon };
}

function footprint(model: Model, e: El): number[] {
  const cells: number[] = [];
  forEachFootprintCell(e, model.cols, model.rows, 1, (cell) => cells.push(cell));
  return [...new Set(cells)].sort((a, b) => a - b);
}

function designatedSide(e: El): number {
  if (e.accessAngle === null) return -1;
  const angle = ((e.accessAngle % 360) + 360) % 360;
  return (((Math.floor(angle / 90 + 0.5)) % 4) + 4) % 4;
}

function sideCells(model: Model, side: number, footprintSet: Set<number>, pool: Iterable<number>): number[] {
  const [dx, dy] = SIDE_STEP[side];
  const result: number[] = [];
  for (const cell of pool) {
    const nx = (cell % model.cols) + dx;
    const ny = Math.floor(cell / model.cols) + dy;
    if (nx >= 0 && ny >= 0 && nx < model.cols && ny < model.rows && footprintSet.has(ny * model.cols + nx)) result.push(cell);
  }
  return result.sort((a, b) => a - b);
}

interface Access { reachable: boolean; accessCell: number; ring: number[]; footprint: number[]; candidateCount: number }

/** Ring, reachability and access cell of an element, as the vectors of the spatial model define them. */
function access(model: Model, e: El, fp: number[], preferredComponents: Set<number>): Access {
  const { cols, rows } = model;
  const fpSet = new Set(fp);
  const ringSet = new Set<number>();
  for (const cell of fp) {
    const cx = cell % cols;
    const cy = Math.floor(cell / cols);
    for (const [dx, dy] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
      const nx = cx + dx;
      const ny = cy + dy;
      if (nx < 0 || ny < 0 || nx >= cols || ny >= rows) continue;
      const next = ny * cols + nx;
      if (model.walkable[next] && !fpSet.has(next)) ringSet.add(next);
    }
  }
  const ring = [...ringSet].sort((a, b) => a - b);
  const inPreferred = ring.filter((cell) => preferredComponents.has(model.componentOf[cell]));
  const reachable = inPreferred.length > 0;
  const pool = reachable ? inPreferred : ring;
  let preferred: number[] = [];
  if (pool.length > 0) {
    if (e.accessAngle !== null) preferred = sideCells(model, designatedSide(e), fpSet, pool);
    if (preferred.length === 0) {
      let minX = Infinity, maxX = -Infinity, minY = Infinity, maxY = -Infinity;
      for (const cell of fp) {
        const cx = cell % cols; const cy = Math.floor(cell / cols);
        minX = Math.min(minX, cx); maxX = Math.max(maxX, cx); minY = Math.min(minY, cy); maxY = Math.max(maxY, cy);
      }
      const fw = maxX - minX + 1;
      const fh = maxY - minY + 1;
      const sides = fw === fh ? [0, 1, 2, 3] : fw > fh ? [0, 2] : [1, 3];
      const union = new Set<number>();
      for (const side of sides) for (const cell of sideCells(model, side, fpSet, pool)) union.add(cell);
      preferred = [...union].sort((a, b) => a - b);
    }
    if (preferred.length === 0) preferred = pool;
  }
  let accessCell = -1;
  let best = Infinity;
  for (const cell of preferred) {
    const d = Math.hypot((cell % cols) + 0.5 - centreX(e), Math.floor(cell / cols) + 0.5 - centreY(e));
    if (d < best) { best = d; accessCell = cell; }
  }
  return { reachable, accessCell, ring, footprint: fp, candidateCount: preferred.length };
}

/** First non-empty segment of the category, or null (same rule as the Java ShelfMatching.categoryBase). */
const categoryBase = (category: string): string | null => category.split("/").find((segment) => segment !== "") ?? null;

/** Numeric ids ascending first, then text ids; no id sorts last. */
export function compareElementIds(a: string | null, b: string | null): number {
  if (a === null || b === null) return a === null ? (b === null ? 0 : 1) : -1;
  const na = /^[0-9]{1,18}$/.test(a);
  const nb = /^[0-9]{1,18}$/.test(b);
  if (na && nb) { const c = BigInt(a) < BigInt(b) ? -1 : BigInt(a) > BigInt(b) ? 1 : 0; return c !== 0 ? c : cmp(a, b); }
  if (na !== nb) return na ? -1 : 1;
  return cmp(a, b);
}
const cmp = (a: string, b: string): number => (a < b ? -1 : a > b ? 1 : 0);
const componentId = (component: number): string => `C${component + 1}`;

function elementBounds(e: El): [number, number, number, number] {
  if (e.rotation % 360 === 0) return [e.x, e.x + e.w, e.y, e.y + e.h];
  const corners = rotatedCorners(e);
  const xs = corners.map((c) => c[0]);
  const ys = corners.map((c) => c[1]);
  return [Math.min(...xs), Math.max(...xs), Math.min(...ys), Math.max(...ys)];
}

function boundsFinding(severity: "BLOCKING" | "WARNING", code: ReachabilityCode, e: El, message: string, layoutCode: string | null): ReachabilityFinding {
  const b = elementBounds(e);
  return {
    severity, code, message, elementId: e.id, layoutCode,
    location: {
      x: round((b[0] + b[1]) / 2), y: round((b[2] + b[3]) / 2),
      bounds: { minX: round(b[0]), minY: round(b[2]), maxX: round(b[1]), maxY: round(b[3]) },
      elementIds: e.id === null ? [] : [e.id], componentId: null,
    },
  };
}

const shelfLabel = (e: El): string => (e.category === "" ? (e.id ?? "ohne Id") : e.category);

/**
 * Analyses a layout document. `targetShelfIds` are the ids of the shelves a product points to (empty without a
 * product list). The result does not depend on the order of the elements.
 */
export function analyzeReachability(layout: Input, targetShelfIds: ReadonlySet<string> = new Set(), rule: ReachabilityRule = reachabilityRule): ReachabilityResult {
  const cols0 = gridDimension(layout?.gridSize?.width);
  const rows0 = gridDimension(layout?.gridSize?.height);
  if (cols0 < 1 || rows0 < 1 || cols0 * rows0 > rule.maxCells) {
    return {
      computed: false, aisleWidthComputed: false,
      findings: [{
        severity: "WARNING", code: "REACHABILITY_NOT_COMPUTED", elementId: null, layoutCode: null, location: null,
        message: `Die Erreichbarkeit wurde nicht berechnet: Das Gitter fehlt, ist kleiner als 1 m oder hat mehr als ${rule.maxCells} Zellen.`,
      }],
      summary: { computed: false, aisleWidthComputed: false, cellSizeMeters: 1, componentCount: 0, referenceComponentIds: [], isolatedRegions: [] },
    };
  }
  const model = derive(layout);
  const { cols, rows } = model;
  const componentCount = model.componentSizes.length;
  const findings: ReachabilityFinding[] = [];

  // Reference set: components next to an entrance, or the largest component without entrance.
  const reference = new Set<number>();
  const entrances = model.elements.filter((e) => e.type === "entrance" && e.valid);
  const entranceComponents = new Map<number, Set<number>>();
  for (const entrance of entrances) {
    const own = new Set<number>();
    const fp = footprint(model, entrance);
    if (fp.length > 0) {
      let minX = Infinity, maxX = -Infinity, minY = Infinity, maxY = -Infinity;
      for (const cell of fp) {
        const cx = cell % cols; const cy = Math.floor(cell / cols);
        minX = Math.min(minX, cx); maxX = Math.max(maxX, cx); minY = Math.min(minY, cy); maxY = Math.max(maxY, cy);
      }
      for (let y = Math.max(0, minY - 1); y <= Math.min(rows - 1, maxY + 1); y++) {
        for (let x = Math.max(0, minX - 1); x <= Math.min(cols - 1, maxX + 1); x++) {
          const cell = y * cols + x;
          if (model.walkable[cell]) own.add(model.componentOf[cell]);
        }
      }
    }
    entranceComponents.set(entrance.index, own);
    own.forEach((c) => reference.add(c));
  }
  if (entrances.length === 0 && componentCount > 0) {
    let largest = 0;
    model.componentSizes.forEach((size, component) => { if (size > model.componentSizes[largest]) largest = component; });
    reference.add(largest);
  }

  const shelves: El[] = [];
  const checkouts: El[] = [];
  for (const e of model.elements) {
    if (!blocks(e)) continue;
    if (e.type === "checkout") checkouts.push(e);
    else if (categoryBase(e.category) !== null) shelves.push(e);
  }

  const shelfRingComponents = new Set<number>();
  const targetAccessComponents = new Set<number>();
  const shelfIdsByComponent = new Map<number, Set<string>>();
  for (const shelf of shelves) {
    const fp = footprint(model, shelf);
    const acc = access(model, shelf, fp, reference);
    const ringComponents = new Set(acc.ring.map((cell) => model.componentOf[cell]));
    ringComponents.forEach((c) => {
      shelfRingComponents.add(c);
      if (shelf.id !== null && !reference.has(c)) {
        if (!shelfIdsByComponent.has(c)) shelfIdsByComponent.set(c, new Set());
        shelfIdsByComponent.get(c)!.add(shelf.id);
      }
    });
    if (!acc.reachable) {
      if (acc.accessCell >= 0 && shelf.id !== null && targetShelfIds.has(shelf.id)) targetAccessComponents.add(model.componentOf[acc.accessCell]);
      findings.push(boundsFinding("BLOCKING", "SHELF_UNREACHABLE", shelf, `Regal ${shelfLabel(shelf)} ist vom Eingang nicht erreichbar.`, shelf.category === "" ? null : shelf.category));
    } else if (shelf.accessAngle !== null) {
      const pool = acc.ring.filter((cell) => reference.has(model.componentOf[cell]));
      if (sideCells(model, designatedSide(shelf), new Set(fp), pool).length === 0) {
        findings.push(boundsFinding("WARNING", "SHELF_ACCESS_BLOCKED", shelf,
          `Regal ${shelfLabel(shelf)}: Die vorgesehene Zugangsseite ist blockiert; die App wuerde zu einer anderen Seite routen.`, shelf.category === "" ? null : shelf.category));
      }
    }
  }

  for (const checkout of checkouts) {
    const acc = access(model, checkout, footprint(model, checkout), reference);
    if (!acc.reachable) {
      findings.push(boundsFinding("WARNING", "CHECKOUT_NOT_CONNECTED", checkout,
        `Die Kasse${checkout.id === null ? "" : ` ${checkout.id}`} ist vom Eingang nicht erreichbar.`, checkout.category === "" ? null : checkout.category));
    }
  }

  for (const entrance of entrances) {
    const own = entranceComponents.get(entrance.index) ?? new Set<number>();
    const noFloor = own.size === 0;
    const cutOff = !noFloor && shelfRingComponents.size > 0 && ![...own].some((c) => shelfRingComponents.has(c));
    if (noFloor || cutOff) {
      findings.push(boundsFinding("BLOCKING", "ENTRANCE_NOT_CONNECTED", entrance,
        noFloor ? "Der Eingang ist von Regalen oder Waenden zugestellt: Neben ihm gibt es keine begehbare Zelle."
          : "Der Eingang liegt in einem Bereich ohne Regalzugang; die Regale sind von dort nicht erreichbar.", null));
    }
  }

  // Isolated regions.
  const size = new Array<number>(componentCount).fill(0);
  const minX = new Array<number>(componentCount).fill(Infinity);
  const minY = new Array<number>(componentCount).fill(Infinity);
  const maxX = new Array<number>(componentCount).fill(-1);
  const maxY = new Array<number>(componentCount).fill(-1);
  const sumX = new Array<number>(componentCount).fill(0);
  const sumY = new Array<number>(componentCount).fill(0);
  for (let cell = 0; cell < cols * rows; cell++) {
    const c = model.componentOf[cell];
    if (c < 0 || reference.has(c)) continue;
    const x = cell % cols;
    const y = Math.floor(cell / cols);
    size[c]++; sumX[c] += x; sumY[c] += y;
    minX[c] = Math.min(minX[c], x); maxX[c] = Math.max(maxX[c], x);
    minY[c] = Math.min(minY[c], y); maxY[c] = Math.max(maxY[c], y);
  }
  const regions: IsolatedRegion[] = [];
  for (let c = 0; c < componentCount; c++) {
    if (reference.has(c) || size[c] < rule.minIsolatedRegionCells) continue;
    const id = componentId(c);
    const bounds: Bounds = { minX: round(minX[c]), minY: round(minY[c]), maxX: round(maxX[c] + 1), maxY: round(maxY[c] + 1) };
    const blocking = targetAccessComponents.has(c);
    regions.push({ id, cells: size[c], bounds, containsShelves: shelfRingComponents.has(c) });
    const ids = [...(shelfIdsByComponent.get(c) ?? [])].sort(compareElementIds).slice(0, MAX_ELEMENT_IDS);
    findings.push({
      severity: blocking ? "BLOCKING" : "WARNING", code: "WALKABLE_DISCONNECTED", elementId: null, layoutCode: null,
      message: `Begehbarer Bereich ${id} (${size[c]} Zellen, x ${fmt(bounds.minX)} bis ${fmt(bounds.maxX)} m, y ${fmt(bounds.minY)} bis ${fmt(bounds.maxY)} m) ist vom Eingang nicht erreichbar${blocking ? " und enthaelt ein Regal, zu dem Produkte fuehren." : "."}`,
      location: { x: round(sumX[c] / size[c] + 0.5), y: round(sumY[c] / size[c] + 0.5), bounds, elementIds: ids, componentId: id },
    });
  }

  const aisleWidthComputed = cols * rows <= rule.maxAisleGridAreaM2;
  if (aisleWidthComputed) findings.push(...narrowAisles(model, reference, rule));

  findings.sort((a, b) => CODE_ORDER.indexOf(a.code) - CODE_ORDER.indexOf(b.code)
    || compareElementIds(a.elementId, b.elementId)
    || componentNumber(a) - componentNumber(b)
    || (a.location?.x ?? 0) - (b.location?.x ?? 0)
    || (a.location?.y ?? 0) - (b.location?.y ?? 0));
  return {
    computed: true, aisleWidthComputed, findings,
    summary: {
      computed: true, aisleWidthComputed, cellSizeMeters: 1, componentCount,
      referenceComponentIds: [...reference].sort((a, b) => a - b).map(componentId), isolatedRegions: regions,
    },
  };
}

const componentNumber = (f: ReachabilityFinding): number => (f.location?.componentId ? Number(f.location.componentId.slice(1)) : 0);

function narrowAisles(model: Model, reference: Set<number>, rule: ReachabilityRule): ReachabilityFinding[] {
  const scale = Math.round(1 / rule.subCellSizeM);
  const sub = rule.subCellSizeM;
  const sw = model.cols * scale;
  const sh = model.rows * scale;
  const solid = new Uint8Array(sw * sh);
  for (const e of model.elements) if (blocks(e)) forEachFootprintCell(e, sw, sh, scale, (cell) => { solid[cell] = 1; });
  if (model.polygon !== null) {
    for (let y = 0; y < sh; y++) {
      for (let x = 0; x < sw; x++) {
        if (!solid[y * sw + x] && !inPolygon((x + 0.5) * sub, (y + 0.5) * sub, model.polygon)) solid[y * sw + x] = 1;
      }
    }
  }
  const runX = new Int32Array(sw * sh);
  for (let y = 0; y < sh; y++) {
    let x = 0;
    while (x < sw) {
      if (solid[y * sw + x]) { x++; continue; }
      let end = x;
      while (end < sw && !solid[y * sw + end]) end++;
      for (let k = x; k < end; k++) runX[y * sw + k] = end - x;
      x = end;
    }
  }
  const narrow = new Uint8Array(sw * sh);
  for (let x = 0; x < sw; x++) {
    let y = 0;
    while (y < sh) {
      if (solid[y * sw + x]) { y++; continue; }
      let end = y;
      while (end < sh && !solid[end * sw + x]) end++;
      const runY = end - y;
      for (let k = y; k < end; k++) {
        const rx = runX[k * sw + x];
        narrow[k * sw + x] = Math.min(rx, runY) * sub < rule.minAisleWidthM && Math.max(rx, runY) * sub >= rule.aisleCorridorMinLengthM ? 1 : 0;
      }
      y = end;
    }
  }
  const blockers = model.elements.filter((e) => blocks(e) && e.id !== null).map((e) => ({ e, b: elementBounds(e) }));
  const inRef = (x: number, y: number): boolean => {
    if (x < 0 || y < 0 || x >= model.cols || y >= model.rows) return false;
    const c = model.componentOf[y * model.cols + x];
    return c >= 0 && reference.has(c);
  };
  const result: ReachabilityFinding[] = [];
  const seen = new Uint8Array(sw * sh);
  const queue = new Int32Array(sw * sh);
  for (let start = 0; start < narrow.length; start++) {
    if (!narrow[start] || seen[start]) continue;
    let head = 0, tail = 0;
    queue[tail++] = start;
    seen[start] = 1;
    let gMinX = Infinity, gMinY = Infinity, gMaxX = -1, gMaxY = -1, gSumX = 0, gSumY = 0, reachable = false;
    while (head < tail) {
      const cell = queue[head++];
      const x = cell % sw;
      const y = Math.floor(cell / sw);
      gMinX = Math.min(gMinX, x); gMaxX = Math.max(gMaxX, x); gMinY = Math.min(gMinY, y); gMaxY = Math.max(gMaxY, y);
      gSumX += x; gSumY += y;
      if (!reachable) {
        const px = Math.floor(x / scale);
        const py = Math.floor(y / scale);
        reachable = inRef(px, py) || inRef(px + 1, py) || inRef(px - 1, py) || inRef(px, py + 1) || inRef(px, py - 1);
      }
      for (const [dx, dy] of [[1, 0], [0, 1], [-1, 0], [0, -1]]) {
        const nx = x + dx;
        const ny = y + dy;
        if (nx < 0 || ny < 0 || nx >= sw || ny >= sh) continue;
        const next = ny * sw + nx;
        if (narrow[next] && !seen[next]) { seen[next] = 1; queue[tail++] = next; }
      }
    }
    if (tail < rule.aisleMinGroupSubCells || !reachable) continue;
    const bounds: Bounds = { minX: round(gMinX * sub), minY: round(gMinY * sub), maxX: round((gMaxX + 1) * sub), maxY: round((gMaxY + 1) * sub) };
    const cx = round((gSumX / tail + 0.5) * sub);
    const cy = round((gSumY / tail + 0.5) * sub);
    const lowX = gMinX * sub - TOUCH_EPSILON, lowY = gMinY * sub - TOUCH_EPSILON;
    const highX = (gMaxX + 1) * sub + TOUCH_EPSILON, highY = (gMaxY + 1) * sub + TOUCH_EPSILON;
    const touching = new Set<string>();
    for (const { e, b } of blockers) if (b[0] <= highX && b[1] >= lowX && b[2] <= highY && b[3] >= lowY) touching.add(e.id as string);
    result.push({
      severity: "WARNING", code: "AISLE_TOO_NARROW", elementId: null, layoutCode: null,
      message: `Gang bei x ${fmt(cx)} m, y ${fmt(cy)} m ist schmaler als ${fmt(rule.minAisleWidthM)} m (${tail} Teilzellen zu 0,25 m).`,
      location: { x: cx, y: cy, bounds, elementIds: [...touching].sort(compareElementIds).slice(0, MAX_ELEMENT_IDS), componentId: null },
    });
  }
  return result;
}

const ENTRANCE_SNAP_MAX_METERS = 2.0;

/** Derived model in the shape of the EP-02 vectors (`expected`), used by the conformance test. */
export interface SpatialVectorModel {
  grid: { cols: number; rows: number; cellSize: number };
  blockedRows: string[];
  components: Array<{ id: string; size: number; firstCell: [number, number] }>;
  entrances: Array<{ index: number; cell: [number, number] | null; componentId: string | null }>;
  targets: Array<{ index: number; reachable: boolean; accessCell: [number, number] | null; accessComponentId: string | null; candidateCount: number }>;
}

/** Spatial derivation of the capability `spatial-store-model` (grid, components, entrance cells, target access cells). */
export function deriveSpatialModel(layout: Input): SpatialVectorModel {
  const model = derive(layout);
  const { cols, rows } = model;
  const xy = (cell: number): [number, number] => [cell % cols, Math.floor(cell / cols)];
  const blockedRows: string[] = [];
  for (let j = 0; j < rows; j++) {
    let row = "";
    for (let i = 0; i < cols; i++) row += model.walkable[j * cols + i] ? "." : "#";
    blockedRows.push(row);
  }
  const first = new Array<number>(model.componentSizes.length).fill(-1);
  for (let cell = 0; cell < cols * rows; cell++) { const c = model.componentOf[cell]; if (c >= 0 && first[c] < 0) first[c] = cell; }
  const entranceComponents = new Set<number>();
  const entrances: SpatialVectorModel["entrances"] = [];
  for (const e of model.elements) {
    if (e.type !== "entrance") continue;
    let best = -1;
    let bestDistance = Infinity;
    if (e.valid) {
      for (let cell = 0; cell < cols * rows; cell++) {
        if (!model.walkable[cell]) continue;
        const d = Math.hypot((cell % cols) + 0.5 - centreX(e), Math.floor(cell / cols) + 0.5 - centreY(e));
        if (d < bestDistance) { bestDistance = d; best = cell; }
      }
    }
    if (best < 0 || bestDistance > ENTRANCE_SNAP_MAX_METERS + 1e-9) { entrances.push({ index: e.index, cell: null, componentId: null }); continue; }
    entranceComponents.add(model.componentOf[best]);
    entrances.push({ index: e.index, cell: xy(best), componentId: `k${model.componentOf[best]}` });
  }
  const targets: SpatialVectorModel["targets"] = [];
  for (const e of model.elements) {
    const isTarget = blocks(e) && (e.type === "shelf" || (e.type !== "wall" && e.category.split("/", 1)[0].trim() !== ""));
    if (!isTarget) continue;
    const acc = access(model, e, footprint(model, e), entranceComponents);
    targets.push({
      index: e.index, reachable: acc.reachable, accessCell: acc.accessCell >= 0 ? xy(acc.accessCell) : null,
      accessComponentId: acc.accessCell >= 0 ? `k${model.componentOf[acc.accessCell]}` : null, candidateCount: acc.candidateCount,
    });
  }
  return {
    grid: { cols, rows, cellSize: 1 }, blockedRows,
    components: model.componentSizes.map((size, k) => ({ id: `k${k}`, size, firstCell: xy(first[k]) })),
    entrances, targets,
  };
}
