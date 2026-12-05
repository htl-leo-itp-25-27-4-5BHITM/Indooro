import type { Point } from "./floorplanSvg";

/** An element-shaped rectangle: `(x, y)` is the top-left of the unrotated rectangle, rotation in degrees clockwise (y down) about its centre. */
export interface Rectangle { x: number; y: number; width: number; height: number; rotation: number }
export type RectResult = { ok: true; rect: Rectangle } | { ok: false; reason: "NOT_RECTANGLE" };

const ANGLE_TOLERANCE_DEG = 1;
const AXIS_ALIGNED_DEG = 0.5;
const toDeg = (radians: number) => radians * 180 / Math.PI;

/**
 * Polygon of an element (convention of `geometry.ts` elementBounds and EP-02: rotation clockwise on screen
 * about the centre, y pointing down). Used for round-trip tests and for the preview.
 */
export function elementToPolygon(element: { x: number; y: number; width: number; height: number; rotation?: number }): Point[] {
  const radians = (element.rotation || 0) * Math.PI / 180;
  const cos = Math.cos(radians);
  const sin = Math.sin(radians);
  const cx = element.x + element.width / 2;
  const cy = element.y + element.height / 2;
  return ([[-1, -1], [1, -1], [1, 1], [-1, 1]] as const).map(([sx, sy]) => {
    const dx = sx * element.width / 2;
    const dy = sy * element.height / 2;
    return { x: cx + dx * cos - dy * sin, y: cy + dx * sin + dy * cos };
  });
}

/** Design decision 4: four vertices, orthogonal within 1 degree, opposite edges equal within max(1 %, 0.02 m). Points in metres. */
export function shapeToRect(points: Point[]): RectResult {
  const notRect: RectResult = { ok: false, reason: "NOT_RECTANGLE" };
  if (points.length !== 4) return notRect;
  const edges = points.map((p, i) => {
    const q = points[(i + 1) % 4];
    return { x: q.x - p.x, y: q.y - p.y };
  });
  const lengths = edges.map((e) => Math.hypot(e.x, e.y));
  if (lengths.some((length) => !(length > 1e-9))) return notRect;
  for (let i = 0; i < 4; i += 1) {
    const a = edges[i];
    const b = edges[(i + 1) % 4];
    const cos = (a.x * b.x + a.y * b.y) / (lengths[i] * lengths[(i + 1) % 4]);
    if (Math.abs(toDeg(Math.acos(Math.max(-1, Math.min(1, cos)))) - 90) > ANGLE_TOLERANCE_DEG) return notRect;
  }
  for (const [i, j] of [[0, 2], [1, 3]] as const) {
    if (Math.abs(lengths[i] - lengths[j]) > Math.max(0.01 * Math.max(lengths[i], lengths[j]), 0.02)) return notRect;
  }
  const cx = points.reduce((sum, p) => sum + p.x, 0) / 4;
  const cy = points.reduce((sum, p) => sum + p.y, 0) / 4;
  const a = edges[0];
  const lengthA = (lengths[0] + lengths[2]) / 2;
  const lengthB = (lengths[1] + lengths[3]) / 2;
  // Reduce the direction of the first edge to (-45, 45]; an odd number of quarter turns swaps the sides.
  const direction = toDeg(Math.atan2(a.y, a.x));
  const quarterTurns = Math.ceil(direction / 90 - 0.5);
  const rotation = direction - 90 * quarterTurns;
  const swapped = Math.abs(quarterTurns) % 2 === 1;
  const width = swapped ? lengthB : lengthA;
  const height = swapped ? lengthA : lengthB;
  return { ok: true, rect: { x: cx - width / 2, y: cy - height / 2, width, height, rotation: Math.abs(rotation) < AXIS_ALIGNED_DEG ? 0 : rotation } };
}
