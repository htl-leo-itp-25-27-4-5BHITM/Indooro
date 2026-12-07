/**
 * TypeScript port of the aisle segmentation of the spatial store model (OpenSpec capability `spatial-store-model`).
 *
 * Source of truth: `spatial/reference/spatial_model.py` and the conformance vectors `spatial/vectors/*.json`. This module
 * defines NO rules of its own: it is a conforming adopter, tested against the shared vectors (`spatialModel.test.ts`).
 * It ports what the benchmark metrics need: element footprints, the outline, walkable cells, connected components,
 * aisle segments and `aisleAt`. Entrance cells and target access cells are not ported (not needed here).
 *
 * Frame: 1 unit = 1 m, origin top left, x right, y down, cell (i, j) covers [i, i+1) x [j, j+1).
 */
export interface AisleParams {
  aisleReach: number;
}
export const DEFAULT_AISLE_PARAMS: AisleParams = { aisleReach: 3 };

const NON_BLOCKING_TYPES = new Set(["beacon", "entrance", "anchor", "poi"]);
const OVERLAP_EPSILON = 1e-6;

type Cell = [number, number];

export interface AisleSegment {
  id: string;
  orientation: "vertical" | "horizontal";
  cellCount: number;
  minWidth: number;
  maxWidth: number;
  componentId: string;
  /** [y, x0, x1] runs in row-major order */
  runs: [number, number, number][];
}

export interface SpatialAisleModel {
  grid: { cols: number; rows: number; cellSize: 1 };
  blockedRows: string[];
  components: { id: string; size: number; firstCell: [number, number] }[];
  aisles: AisleSegment[];
  /** 0 = no aisle, k = index + 1 into `aisles`; row-major, `cols * rows` */
  aisleIndex: Int32Array;
}

function num(v: unknown): number | null {
  return typeof v === "number" && Number.isFinite(v) ? v : null;
}

interface El {
  index: number;
  type: string;
  x: number;
  y: number;
  w: number;
  h: number;
  rotation: number;
  valid: boolean;
}

function readElement(index: number, raw: unknown): El {
  const node = (typeof raw === "object" && raw !== null && !Array.isArray(raw) ? raw : {}) as Record<string, unknown>;
  const x = num(node.x);
  const y = num(node.y);
  let valid = x !== null && y !== null;
  const size: number[] = [];
  for (const key of ["width", "height"]) {
    const v = node[key];
    if (v === undefined || v === null) {
      size.push(1);
      continue;
    }
    const n = num(v);
    if (n === null || n <= 0) {
      valid = false;
      size.push(1);
    } else size.push(n);
  }
  const rotation = num(node.rotation);
  return { index, type: typeof node.type === "string" ? node.type : "", x: x ?? NaN, y: y ?? NaN, w: size[0], h: size[1], rotation: rotation ?? 0, valid };
}

const blocks = (e: El): boolean => e.valid && !NON_BLOCKING_TYPES.has(e.type);

/** Python `math.fmod` equals JS `%` for finite operands. */
function footprint(e: El, cols: number, rows: number): Cell[] {
  const cells: Cell[] = [];
  if (cols < 1 || rows < 1) return cells;
  if (e.rotation % 360 === 0) {
    const x0 = Math.floor(e.x);
    const y0 = Math.floor(e.y);
    const x1 = x0 + Math.max(1, Math.ceil(e.w));
    const y1 = y0 + Math.max(1, Math.ceil(e.h));
    for (let j = Math.max(0, y0); j < Math.min(rows, y1); j++) for (let i = Math.max(0, x0); i < Math.min(cols, x1); i++) cells.push([i, j]);
    return cells;
  }
  const cx = e.x + e.w / 2;
  const cy = e.y + e.h / 2;
  const hw = e.w / 2;
  const hh = e.h / 2;
  const rad = (e.rotation * Math.PI) / 180;
  const cos = Math.cos(rad);
  const sin = Math.sin(rad);
  const local: Cell[] = [[-hw, -hh], [hw, -hh], [hw, hh], [-hw, hh]];
  const corners = local.map(([px, py]): Cell => [cx + px * cos - py * sin, cy + px * sin + py * cos]);
  const ea: Cell = [corners[1][0] - corners[0][0], corners[1][1] - corners[0][1]];
  const eb: Cell = [corners[3][0] - corners[0][0], corners[3][1] - corners[0][1]];
  const la = Math.hypot(ea[0], ea[1]);
  const lb = Math.hypot(eb[0], eb[1]);
  if (!(la > 0 && lb > 0)) return cells;
  const axes: Cell[] = [[1, 0], [0, 1], [ea[0] / la, ea[1] / la], [eb[0] / lb, eb[1] / lb]];
  const xs = corners.map((c) => c[0]);
  const ys = corners.map((c) => c[1]);
  const x0 = Math.max(0, Math.floor(Math.min(...xs)));
  const x1 = Math.min(cols, Math.ceil(Math.max(...xs)));
  const y0 = Math.max(0, Math.floor(Math.min(...ys)));
  const y1 = Math.min(rows, Math.ceil(Math.max(...ys)));
  const project = (pts: Cell[], axis: Cell): [number, number] => {
    const v = pts.map((p) => p[0] * axis[0] + p[1] * axis[1]);
    return [Math.min(...v), Math.max(...v)];
  };
  for (let j = y0; j < y1; j++) {
    for (let i = x0; i < x1; i++) {
      const cell: Cell[] = [[i, j], [i + 1, j], [i + 1, j + 1], [i, j + 1]];
      let overlap = true;
      for (const axis of axes) {
        const [cLo, cHi] = project(cell, axis);
        const [rLo, rHi] = project(corners, axis);
        if (Math.min(cHi, rHi) - Math.max(cLo, rLo) <= OVERLAP_EPSILON) {
          overlap = false;
          break;
        }
      }
      if (overlap) cells.push([i, j]);
    }
  }
  return cells;
}

function readBoundary(layout: Record<string, unknown>): Cell[] | null {
  const raw = layout.boundary;
  if (!Array.isArray(raw) || raw.length < 3) return null;
  const pts: Cell[] = [];
  for (const v of raw) {
    if (!Array.isArray(v) || v.length !== 2) return null;
    const x = num(v[0]);
    const y = num(v[1]);
    if (x === null || y === null) return null;
    pts.push([x, y]);
  }
  return pts;
}

function inPolygon(px: number, py: number, poly: Cell[]): boolean {
  let inside = false;
  const n = poly.length;
  for (let k = 0; k < n; k++) {
    const [ax, ay] = poly[k];
    const [bx, by] = poly[(k + 1) % n];
    const cross = (bx - ax) * (py - ay) - (by - ay) * (px - ax);
    if (Math.abs(cross) <= 1e-9 && Math.min(ax, bx) - 1e-9 <= px && px <= Math.max(ax, bx) + 1e-9 && Math.min(ay, by) - 1e-9 <= py && py <= Math.max(ay, by) + 1e-9) return true;
    if (ay > py !== by > py && px < ((bx - ax) * (py - ay)) / (by - ay) + ax) inside = !inside;
  }
  return inside;
}

function gridDimension(v: unknown): number {
  const n = num(v);
  return n !== null && n >= 1 ? Math.floor(n) : 0;
}

/** Derives walkable cells, components and aisle segments of a layout document (`gridSize`, `elements`, optional `boundary`). */
export function deriveAisleModel(layout: unknown, params: Partial<AisleParams> = {}): SpatialAisleModel {
  const reach = Math.trunc(params.aisleReach ?? DEFAULT_AISLE_PARAMS.aisleReach);
  const doc = (typeof layout === "object" && layout !== null && !Array.isArray(layout) ? layout : {}) as Record<string, unknown>;
  const gridRaw = (typeof doc.gridSize === "object" && doc.gridSize !== null && !Array.isArray(doc.gridSize) ? doc.gridSize : {}) as Record<string, unknown>;
  let cols = gridDimension(gridRaw.width);
  let rows = gridDimension(gridRaw.height);
  if (cols < 1 || rows < 1) cols = rows = 0;
  const elements = (Array.isArray(doc.elements) ? doc.elements : []).map((n, i) => readElement(i, n));

  const blockedByElement = new Uint8Array(cols * rows);
  for (const e of elements) if (blocks(e)) for (const [i, j] of footprint(e, cols, rows)) blockedByElement[j * cols + i] = 1;
  const polygon = readBoundary(doc);
  const walkable = new Uint8Array(cols * rows);
  for (let j = 0; j < rows; j++) {
    for (let i = 0; i < cols; i++) {
      if (blockedByElement[j * cols + i]) continue;
      if (polygon && !inPolygon(i + 0.5, j + 0.5, polygon)) continue;
      walkable[j * cols + i] = 1;
    }
  }
  const blockedRows: string[] = [];
  for (let j = 0; j < rows; j++) {
    let row = "";
    for (let i = 0; i < cols; i++) row += walkable[j * cols + i] ? "." : "#";
    blockedRows.push(row);
  }

  // connected components, 4-neighbourhood, ids by first cell in row-major order
  const componentOf = new Int32Array(cols * rows).fill(-1);
  const components: SpatialAisleModel["components"] = [];
  for (let j = 0; j < rows; j++) {
    for (let i = 0; i < cols; i++) {
      const id = j * cols + i;
      if (!walkable[id] || componentOf[id] >= 0) continue;
      const number = components.length;
      componentOf[id] = number;
      const queue = [id];
      let size = 0;
      for (let h = 0; h < queue.length; h++) {
        const c = queue[h];
        size++;
        const cx = c % cols;
        const cy = (c - cx) / cols;
        for (const [nx, ny] of [[cx + 1, cy], [cx - 1, cy], [cx, cy + 1], [cx, cy - 1]]) {
          if (nx < 0 || ny < 0 || nx >= cols || ny >= rows) continue;
          const n = ny * cols + nx;
          if (walkable[n] && componentOf[n] < 0) {
            componentOf[n] = number;
            queue.push(n);
          }
        }
      }
      components.push({ id: `k${number}`, size, firstCell: [i, j] });
    }
  }

  // aisle segments
  const solid = (x: number, y: number): boolean => x < 0 || y < 0 || x >= cols || y >= rows || !walkable[y * cols + x];
  const blockedAt = (x: number, y: number): boolean => x >= 0 && y >= 0 && x < cols && y < rows && blockedByElement[y * cols + x] === 1;
  const ray = (x: number, y: number, dx: number, dy: number): number | null => {
    for (let k = 1; k <= reach; k++) if (solid(x + dx * k, y + dy * k)) return k;
    return null;
  };
  const kind = new Array<string | null>(cols * rows).fill(null);
  const width = new Int32Array(cols * rows);
  for (let j = 0; j < rows; j++) {
    for (let i = 0; i < cols; i++) {
      if (!walkable[j * cols + i]) continue;
      const l = ray(i, j, -1, 0);
      const r = ray(i, j, 1, 0);
      const u = ray(i, j, 0, -1);
      const d = ray(i, j, 0, 1);
      const lr = l !== null && r !== null && (blockedAt(i - l, j) || blockedAt(i + r, j));
      const ud = u !== null && d !== null && (blockedAt(i, j - u) || blockedAt(i, j + d));
      let k: "V" | "H";
      if (lr && !ud) k = "V";
      else if (ud && !lr) k = "H";
      else if (lr && ud) k = l! + r! <= u! + d! ? "V" : "H";
      else continue;
      kind[j * cols + i] = k;
      width[j * cols + i] = k === "V" ? l! + r! - 1 : u! + d! - 1;
    }
  }
  const seen = new Uint8Array(cols * rows);
  const aisles: AisleSegment[] = [];
  const aisleIndex = new Int32Array(cols * rows);
  for (let j = 0; j < rows; j++) {
    for (let i = 0; i < cols; i++) {
      const start = j * cols + i;
      const k = kind[start];
      if (k === null || seen[start]) continue;
      const members: number[] = [start];
      seen[start] = 1;
      for (let h = 0; h < members.length; h++) {
        const c = members[h];
        const cx = c % cols;
        const cy = (c - cx) / cols;
        for (const [nx, ny] of [[cx + 1, cy], [cx - 1, cy], [cx, cy + 1], [cx, cy - 1]]) {
          if (nx < 0 || ny < 0 || nx >= cols || ny >= rows) continue;
          const n = ny * cols + nx;
          if (kind[n] === k && !seen[n]) {
            seen[n] = 1;
            members.push(n);
          }
        }
      }
      const sorted = [...members].sort((a, b) => a - b); // id = y * cols + x: row-major order
      const runs: [number, number, number][] = [];
      for (const c of sorted) {
        const x = c % cols;
        const y = (c - x) / cols;
        const last = runs[runs.length - 1];
        if (last && last[0] === y && last[2] === x - 1) last[2] = x;
        else runs.push([y, x, x]);
      }
      const widths = members.map((c) => width[c]);
      aisles.push({
        id: `${k}${i}_${j}`,
        orientation: k === "V" ? "vertical" : "horizontal",
        cellCount: members.length,
        minWidth: Math.min(...widths),
        maxWidth: Math.max(...widths),
        componentId: `k${componentOf[start]}`,
        runs,
      });
      for (const c of members) aisleIndex[c] = aisles.length;
    }
  }
  return { grid: { cols, rows, cellSize: 1 }, blockedRows, components, aisles, aisleIndex };
}

/** Id of the aisle that contains the cell of the point (x, y) in metres, else null. */
export function aisleAt(model: SpatialAisleModel, x: number, y: number): string | null {
  const label = aisleLabelAt(model, x, y);
  return label ? model.aisles[label - 1].id : null;
}

/** Aisle label of the cell of a point: 0 = none (open area, cross aisle, outside the grid, non-finite coordinate), k = index + 1 into `aisles`. */
export function aisleLabelAt(model: SpatialAisleModel, x: number, y: number): number {
  if (!Number.isFinite(x) || !Number.isFinite(y)) return 0;
  const cx = Math.floor(x);
  const cy = Math.floor(y);
  const { cols, rows } = model.grid;
  if (cx < 0 || cy < 0 || cx >= cols || cy >= rows) return 0;
  return model.aisleIndex[cy * cols + cx];
}
