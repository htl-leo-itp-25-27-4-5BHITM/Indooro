/**
 * Route preview of the layout editor (pure module, no React, no DOM).
 *
 * The route rule is the one of the mobile app, `IndoorGraph.shortestRoute` in
 * `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/IndoorGraph.swift`: A* over
 * (node, direction) states on the 4-neighbour 1 m grid, a turn penalty for every change of direction, Euclidean
 * heuristic, open list ordered by f, g, node id, direction. What is walkable comes from the spatial model
 * (`deriveSpatialModel` in `reachability.ts`); this module defines no blocking rule of its own.
 */
import type { ElementId, LayoutDocument, LayoutElement } from "./model";
import { deriveSpatialModel, reachabilityRule } from "./reachability";

/** Same value as `RouteStabilityConfig.defaultTurnPenaltyMeters` (StabilizedNavigationConfig.swift). */
export const ROUTE_TURN_PENALTY_M = 1.5;
/** Editor decision (the app has no limit): a picked point is accepted within this distance of a cell centre. */
export const POINT_SNAP_MAX_M = 2.0;

export type RouteCell = [number, number];

export interface RouteBounds { minX: number; minY: number; maxX: number; maxY: number }

export interface RouteGrid {
  cols: number;
  rows: number;
  walkable(x: number, y: number): boolean;
  entranceCells: Array<{ elementId: ElementId | null; label: string; cell: RouteCell | null }>;
  targets: Array<{ elementId: ElementId | null; label: string; layoutCode: string; accessCell: RouteCell | null; bounds: RouteBounds }>;
}

export type RouteEndpoint =
  | { kind: "entrance"; elementId: ElementId }
  | { kind: "target"; elementId: ElementId }
  | { kind: "point"; x: number; y: number };

export interface RouteEndpoints { start: RouteEndpoint | null; end: RouteEndpoint | null }

export type EndpointFailure = "missing" | "entrance-off-grid" | "no-access" | "no-walkable-near";
export type EndpointResolution = { ok: true; cell: RouteCell } | { ok: false; reason: EndpointFailure };

export type RouteResult =
  | { status: "route"; cells: RouteCell[]; lengthM: number; turns: number; cost: number }
  | { status: "same-cell" }
  | { status: "no-route" };

export interface UnreachableTarget { elementId: ElementId | null; label: string; layoutCode: string; bounds: RouteBounds }

export interface RouteOptions {
  entrances: Array<{ elementId: ElementId; label: string }>;
  targets: Array<{ elementId: ElementId; label: string; layoutCode: string }>;
}

export interface RoutePreviewResult {
  /** False when the grid is missing or above the cell limit: the analysis did not run (never "no route"). */
  computed: boolean;
  start: EndpointResolution | null;
  end: EndpointResolution | null;
  /** True when the start was not chosen but is the only entrance. */
  startIsDefault: boolean;
  route: RouteResult | null;
  unreachable: UnreachableTarget[];
  options: RouteOptions;
}

type Input = Pick<LayoutDocument, "gridSize" | "elements"> & { boundary?: unknown };

const same = (a: ElementId | null | undefined, b: ElementId): boolean => a !== null && a !== undefined && String(a) === String(b);

function elementBounds(e: LayoutElement): RouteBounds {
  const w = typeof e.width === "number" && e.width > 0 ? e.width : 1;
  const h = typeof e.height === "number" && e.height > 0 ? e.height : 1;
  const cx = e.x + w / 2;
  const cy = e.y + h / 2;
  const turn = ((typeof e.rotation === "number" ? e.rotation : 0) * Math.PI) / 180;
  if (!turn) return { minX: e.x, minY: e.y, maxX: e.x + w, maxY: e.y + h };
  const cos = Math.abs(Math.cos(turn));
  const sin = Math.abs(Math.sin(turn));
  const hw = (w * cos + h * sin) / 2;
  const hh = (w * sin + h * cos) / 2;
  return { minX: cx - hw, minY: cy - hh, maxX: cx + hw, maxY: cy + hh };
}

const labelOf = (e: LayoutElement, fallback: string): string => {
  const text = [e.label, e.layoutCode, e.category].find((value) => typeof value === "string" && value.trim() !== "");
  return typeof text === "string" ? text.trim() : fallback;
};

/** Builds the walkable grid, entrance cells and target access cells of a draft; null above the cell limit or without a grid. */
export function gridFromDocument(layout: Input): RouteGrid | null {
  const cols = Math.floor(Number(layout?.gridSize?.width));
  const rows = Math.floor(Number(layout?.gridSize?.height));
  if (!(cols >= 1) || !(rows >= 1) || cols * rows > reachabilityRule.maxCells) return null;
  const model = deriveSpatialModel(layout);
  const open = new Uint8Array(cols * rows);
  model.blockedRows.forEach((row, y) => { for (let x = 0; x < cols; x++) open[y * cols + x] = row.charAt(x) === "." ? 1 : 0; });
  const elements = Array.isArray(layout.elements) ? layout.elements : [];
  const idOf = (index: number): ElementId | null => elements[index]?.id ?? null;
  return {
    cols,
    rows,
    walkable: (x, y) => x >= 0 && y >= 0 && x < cols && y < rows && open[y * cols + x] === 1,
    entranceCells: model.entrances.map((e) => ({ elementId: idOf(e.index), label: labelOf(elements[e.index], "Eingang"), cell: e.cell })),
    targets: model.targets.map((t) => {
      const element = elements[t.index];
      return {
        elementId: idOf(t.index), label: labelOf(element, "Regal"),
        layoutCode: typeof element.layoutCode === "string" ? element.layoutCode : "",
        accessCell: t.accessCell, bounds: elementBounds(element),
      };
    }),
  };
}

/** Nearest walkable cell centre to a point; ties within 1e-6 go to the smaller node id. Null beyond `maxM`. */
function snapPoint(grid: RouteGrid, x: number, y: number, maxM: number): RouteCell | null {
  if (!Number.isFinite(x) || !Number.isFinite(y)) return null;
  const reach = Math.ceil(maxM) + 1;
  const cx = Math.floor(x);
  const cy = Math.floor(y);
  let best: RouteCell | null = null;
  let bestD = Infinity;
  let bestId = Infinity;
  for (let j = Math.max(0, cy - reach); j <= Math.min(grid.rows - 1, cy + reach); j++) {
    for (let i = Math.max(0, cx - reach); i <= Math.min(grid.cols - 1, cx + reach); i++) {
      if (!grid.walkable(i, j)) continue;
      const d = Math.hypot(i + 0.5 - x, j + 0.5 - y);
      const id = j * grid.cols + i;
      if (d < bestD - 1e-6 || (Math.abs(d - bestD) <= 1e-6 && id < bestId)) { best = [i, j]; bestD = d; bestId = id; }
    }
  }
  return best !== null && bestD <= maxM + 1e-9 ? best : null;
}

export function resolveEndpoint(grid: RouteGrid, endpoint: RouteEndpoint): EndpointResolution {
  if (endpoint.kind === "point") {
    const cell = snapPoint(grid, endpoint.x, endpoint.y, POINT_SNAP_MAX_M);
    return cell ? { ok: true, cell } : { ok: false, reason: "no-walkable-near" };
  }
  if (endpoint.kind === "entrance") {
    const entrance = grid.entranceCells.find((e) => same(e.elementId, endpoint.elementId));
    if (!entrance) return { ok: false, reason: "missing" };
    return entrance.cell ? { ok: true, cell: entrance.cell } : { ok: false, reason: "entrance-off-grid" };
  }
  const target = grid.targets.find((t) => same(t.elementId, endpoint.elementId));
  if (!target) return { ok: false, reason: "missing" };
  return target.accessCell ? { ok: true, cell: target.accessCell } : { ok: false, reason: "no-access" };
}

// Directions as in IndoorGraph.directionSector for the 4-neighbour grid: right 1, down 3, left 5, up 7; 0 = start.
// Neighbour order is the edge order of IndoorGraphBuilder.fromLayout: up, left, right, down.
const MOVES: ReadonlyArray<readonly [number, number, number]> = [[0, -1, 7], [-1, 0, 5], [1, 0, 1], [0, 1, 3]];
const slotOf = (direction: number): number => (direction === 0 ? 0 : (direction + 1) / 2);

/** Min-heap of search entries ordered by f, g, node id, direction. */
class OpenList {
  private f: number[] = [];
  private g: number[] = [];
  private node: number[] = [];
  private dir: number[] = [];
  get size(): number { return this.f.length; }
  private less(a: number, b: number): boolean {
    if (this.f[a] !== this.f[b]) return this.f[a] < this.f[b];
    if (this.g[a] !== this.g[b]) return this.g[a] < this.g[b];
    if (this.node[a] !== this.node[b]) return this.node[a] < this.node[b];
    return this.dir[a] < this.dir[b];
  }
  private swap(a: number, b: number): void {
    for (const column of [this.f, this.g, this.node, this.dir]) { const t = column[a]; column[a] = column[b]; column[b] = t; }
  }
  push(f: number, g: number, node: number, dir: number): void {
    this.f.push(f); this.g.push(g); this.node.push(node); this.dir.push(dir);
    let i = this.f.length - 1;
    while (i > 0) {
      const parent = (i - 1) >> 1;
      if (!this.less(i, parent)) break;
      this.swap(i, parent);
      i = parent;
    }
  }
  pop(): { g: number; node: number; dir: number } {
    const top = { g: this.g[0], node: this.node[0], dir: this.dir[0] };
    const last = this.f.length - 1;
    this.swap(0, last);
    this.f.pop(); this.g.pop(); this.node.pop(); this.dir.pop();
    let i = 0;
    for (;;) {
      const l = 2 * i + 1;
      const r = l + 1;
      let m = i;
      if (l < last && this.less(l, m)) m = l;
      if (r < last && this.less(r, m)) m = r;
      if (m === i) break;
      this.swap(i, m);
      i = m;
    }
    return top;
  }
}

/**
 * Route between two cells by the app's rule. Costs are 32-bit floats in the app; `Math.fround` mirrors that
 * (all values here are multiples of 0.5 and exact, the heuristic is a float square root).
 */
export function findRoute(grid: RouteGrid, start: RouteCell, end: RouteCell, turnPenalty: number = ROUTE_TURN_PENALTY_M): RouteResult {
  const { cols, rows } = grid;
  const inside = (c: RouteCell) => Number.isInteger(c[0]) && Number.isInteger(c[1]) && grid.walkable(c[0], c[1]);
  if (!inside(start) || !inside(end)) return { status: "no-route" };
  if (start[0] === end[0] && start[1] === end[1]) return { status: "same-cell" };
  const goal = end[1] * cols + end[0];
  const startNode = start[1] * cols + start[0];
  const heuristic = (node: number): number => Math.fround(Math.sqrt(((node % cols) - end[0]) ** 2 + (Math.floor(node / cols) - end[1]) ** 2));
  const states = cols * rows * 5;
  const best = new Float32Array(states).fill(Infinity);
  const closed = new Uint8Array(states);
  const parent = new Int32Array(states).fill(-1);
  const open = new OpenList();
  best[startNode * 5] = 0;
  open.push(heuristic(startNode), 0, startNode, 0);
  while (open.size > 0) {
    const { g, node, dir } = open.pop();
    const state = node * 5 + slotOf(dir);
    if (closed[state]) continue;
    closed[state] = 1;
    if (node === goal) {
      const nodes: number[] = [];
      for (let s = state; s >= 0; s = parent[s]) nodes.push(Math.floor(s / 5));
      nodes.reverse();
      const cells = nodes.map((n): RouteCell => [n % cols, Math.floor(n / cols)]);
      let turns = 0;
      for (let i = 2; i < cells.length; i++) {
        if (cells[i][0] - cells[i - 1][0] !== cells[i - 1][0] - cells[i - 2][0] || cells[i][1] - cells[i - 1][1] !== cells[i - 1][1] - cells[i - 2][1]) turns++;
      }
      const lengthM = cells.length - 1;
      return { status: "route", cells, lengthM, turns, cost: Math.fround(lengthM + turnPenalty * turns) };
    }
    const x = node % cols;
    const y = Math.floor(node / cols);
    for (const [dx, dy, nextDir] of MOVES) {
      const nx = x + dx;
      const ny = y + dy;
      if (!grid.walkable(nx, ny)) continue;
      const next = ny * cols + nx;
      const nextState = next * 5 + slotOf(nextDir);
      if (closed[nextState]) continue;
      const cost = Math.fround(g + 1 + (dir !== 0 && dir !== nextDir ? turnPenalty : 0));
      if (cost < best[nextState]) {
        best[nextState] = cost;
        parent[nextState] = state;
        open.push(Math.fround(cost + heuristic(next)), cost, next, nextDir);
      }
    }
  }
  return { status: "no-route" };
}

/** Targets whose access cell is missing or not connected to the start cell (4-neighbour flood fill). */
export function unreachableTargets(grid: RouteGrid, start: RouteCell): UnreachableTarget[] {
  const { cols, rows } = grid;
  const seen = new Uint8Array(cols * rows);
  if (grid.walkable(start[0], start[1])) {
    const queue = [start[1] * cols + start[0]];
    seen[queue[0]] = 1;
    for (let head = 0; head < queue.length; head++) {
      const x = queue[head] % cols;
      const y = Math.floor(queue[head] / cols);
      for (const [dx, dy] of MOVES) {
        const nx = x + dx;
        const ny = y + dy;
        if (grid.walkable(nx, ny) && !seen[ny * cols + nx]) { seen[ny * cols + nx] = 1; queue.push(ny * cols + nx); }
      }
    }
  }
  return grid.targets
    .filter((t) => t.accessCell === null || !seen[t.accessCell[1] * cols + t.accessCell[0]])
    .map(({ elementId, label, layoutCode, bounds }) => ({ elementId, label, layoutCode, bounds }));
}

const NO_OPTIONS: RouteOptions = { entrances: [], targets: [] };

/** Everything the panel and the layer show for one draft and one pair of endpoints. */
export function computeRoutePreview(layout: Input, endpoints: RouteEndpoints): RoutePreviewResult {
  const grid = gridFromDocument(layout);
  if (!grid) return { computed: false, start: null, end: null, startIsDefault: false, route: null, unreachable: [], options: NO_OPTIONS };
  const withId = <T extends { elementId: ElementId | null }>(items: T[]) => items.filter((item): item is T & { elementId: ElementId } => item.elementId !== null);
  const options: RouteOptions = {
    entrances: withId(grid.entranceCells).map(({ elementId, label }) => ({ elementId, label })),
    targets: withId(grid.targets).map(({ elementId, label, layoutCode }) => ({ elementId, label, layoutCode })),
  };
  let startEndpoint = endpoints.start;
  let startIsDefault = false;
  if (!startEndpoint && options.entrances.length === 1) {
    startEndpoint = { kind: "entrance", elementId: options.entrances[0].elementId };
    startIsDefault = true;
  }
  const start = startEndpoint ? resolveEndpoint(grid, startEndpoint) : null;
  const end = endpoints.end ? resolveEndpoint(grid, endpoints.end) : null;
  const route = start?.ok && end?.ok ? findRoute(grid, start.cell, end.cell) : null;
  return { computed: true, start, end, startIsDefault, route, unreachable: start?.ok ? unreachableTargets(grid, start.cell) : [], options };
}

/** Endpoints that point at an element no longer in the draft are cleared; `cleared` names which ones. */
export function clearMissingEndpoints(endpoints: RouteEndpoints, elements: LayoutElement[]): { endpoints: RouteEndpoints; cleared: Array<"start" | "end"> } {
  const gone = (endpoint: RouteEndpoint | null): boolean => endpoint !== null && endpoint.kind !== "point" && !elements.some((e) => same(e.id, endpoint.elementId));
  const cleared: Array<"start" | "end"> = [];
  if (gone(endpoints.start)) cleared.push("start");
  if (gone(endpoints.end)) cleared.push("end");
  if (cleared.length === 0) return { endpoints, cleared };
  return { endpoints: { start: cleared.includes("start") ? null : endpoints.start, end: cleared.includes("end") ? null : endpoints.end }, cleared };
}
