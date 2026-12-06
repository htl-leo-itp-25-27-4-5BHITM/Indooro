import type { Point } from "./floorplanSvg";

/** Units whose size is absolute; px, pt, pc and unitless values say nothing about a real store (design decision 3). */
const TRUSTED_UNITS: Record<string, number> = { mm: 0.001, cm: 0.01, m: 1, in: 0.0254 };
export const CALIBRATION_MIN_M = 0.5;
export const CALIBRATION_MAX_M = 500;
export const EXTENT_MIN_M = 5;
export const EXTENT_WARN_M = 200;
export const EXTENT_MAX_M = 1000;
const MIN_POINT_DISTANCE = 1e-6;

export type ScaleResult =
  | { ok: true; metersPerUnit: number; unit: string; widthM: number; heightM: number }
  | { ok: false; reason: "UNTRUSTED_UNIT" | "NO_VIEWBOX" | "MISSING_SIZE" | "ASPECT_MISMATCH" | "INVALID"; message: string };

function dimension(value: string | null): { value: number; unit: string } | null {
  if (value === null) return null;
  const match = /^\s*([+-]?(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?)\s*([A-Za-z%]*)\s*$/.exec(value);
  if (!match) return null;
  const parsed = Number(match[1]);
  return Number.isFinite(parsed) ? { value: parsed, unit: match[2] } : null;
}

/** Scale from root width/height in mm, cm, m or in together with a viewBox. */
export function declaredScale(root: { width: string | null; height: string | null; viewBox: [number, number, number, number] | null }): ScaleResult {
  const width = dimension(root.width);
  const height = dimension(root.height);
  if (!width || !height) return { ok: false, reason: root.width === null || root.height === null ? "MISSING_SIZE" : "INVALID", message: "Die Datei nennt keine gültige Breite und Höhe." };
  if (!(width.unit in TRUSTED_UNITS) || !(height.unit in TRUSTED_UNITS) || !Object.hasOwn(TRUSTED_UNITS, width.unit) || !Object.hasOwn(TRUSTED_UNITS, height.unit)) {
    return { ok: false, reason: "UNTRUSTED_UNIT", message: "Die Einheit der Datei (px, pt, relativ oder ohne Einheit) sagt nichts über die reale Größe. Bitte zwei Punkte mit bekanntem Abstand wählen." };
  }
  if (!root.viewBox) return { ok: false, reason: "NO_VIEWBOX", message: "Die Datei hat keine viewBox. Bitte zwei Punkte mit bekanntem Abstand wählen." };
  if (!(width.value > 0) || !(height.value > 0)) return { ok: false, reason: "INVALID", message: "Breite und Höhe müssen größer als 0 sein." };
  const widthM = width.value * TRUSTED_UNITS[width.unit];
  const heightM = height.value * TRUSTED_UNITS[height.unit];
  const sx = widthM / root.viewBox[2];
  const sy = heightM / root.viewBox[3];
  if (Math.abs(sx - sy) > 0.01 * Math.max(sx, sy)) {
    return { ok: false, reason: "ASPECT_MISMATCH", message: "Breite und Höhe passen nicht zur viewBox (ungleichmäßige Skalierung). Bitte zwei Punkte mit bekanntem Abstand wählen." };
  }
  return { ok: true, metersPerUnit: sx, unit: width.unit, widthM, heightM };
}

export type CalibrationResult = { ok: true; metersPerUnit: number } | { ok: false; message: string };

export function calibrate(a: Point, b: Point, distanceM: number): CalibrationResult {
  const drawn = Math.hypot(b.x - a.x, b.y - a.y);
  if (!Number.isFinite(drawn) || drawn < MIN_POINT_DISTANCE) return { ok: false, message: "Die beiden Punkte sind identisch. Bitte zwei verschiedene Punkte wählen." };
  if (!Number.isFinite(distanceM) || distanceM < CALIBRATION_MIN_M || distanceM > CALIBRATION_MAX_M) {
    return { ok: false, message: `Der Abstand muss zwischen ${CALIBRATION_MIN_M} und ${CALIBRATION_MAX_M} m liegen.` };
  }
  return { ok: true, metersPerUnit: distanceM / drawn };
}

/** Relative deviation between the measured distance (with the current scale) and a second entered distance. */
export function calibrationResidual(metersPerUnit: number, a: Point, b: Point, enteredM: number): number {
  const measured = Math.hypot(b.x - a.x, b.y - a.y) * metersPerUnit;
  return Math.abs(measured - enteredM) / enteredM;
}

/** Rotation in degrees (clockwise on screen) that makes the segment a to b horizontal. */
export const alignAngle = (a: Point, b: Point): number => -Math.atan2(b.y - a.y, b.x - a.x) * 180 / Math.PI;

export interface Extent { minX: number; minY: number; widthM: number; heightM: number }

/** Scales (and optionally rotates about `pivot`, in drawing units first) point lists to metres. y stays down. */
export function scalePoints(lists: Point[][], metersPerUnit: number, align?: { angleDeg: number; pivot: Point }): Point[][] {
  const radians = (align?.angleDeg ?? 0) * Math.PI / 180;
  const cos = Math.cos(radians);
  const sin = Math.sin(radians);
  return lists.map((points) => points.map((p) => {
    let { x, y } = p;
    if (align) {
      const dx = x - align.pivot.x;
      const dy = y - align.pivot.y;
      x = align.pivot.x + dx * cos - dy * sin;
      y = align.pivot.y + dx * sin + dy * cos;
    }
    return { x: x * metersPerUnit, y: y * metersPerUnit };
  }));
}

export function extentOf(lists: Point[][]): Extent | null {
  let minX = Infinity; let minY = Infinity; let maxX = -Infinity; let maxY = -Infinity;
  for (const points of lists) for (const p of points) {
    if (p.x < minX) minX = p.x;
    if (p.y < minY) minY = p.y;
    if (p.x > maxX) maxX = p.x;
    if (p.y > maxY) maxY = p.y;
  }
  return Number.isFinite(minX) ? { minX, minY, widthM: maxX - minX, heightM: maxY - minY } : null;
}

/** `block` below 5 m or above 1000 m in any edge, `warn` above 200 m (the readiness check flags it too). */
export function extentStatus(extent: Extent): "ok" | "warn" | "block" {
  const edges = [extent.widthM, extent.heightM];
  if (edges.some((edge) => !(edge >= EXTENT_MIN_M) || edge > EXTENT_MAX_M)) return "block";
  return edges.some((edge) => edge > EXTENT_WARN_M) ? "warn" : "ok";
}

export function translatePoints(lists: Point[][], extent: Pick<Extent, "minX" | "minY">): Point[][] {
  return lists.map((points) => points.map((p) => ({ x: p.x - extent.minX, y: p.y - extent.minY })));
}

/** Bounding box rounded up to whole metres (a tiny float excess does not add a metre). */
export const gridSizeFor = (extent: Extent): { width: number; height: number } => ({
  width: Math.max(1, Math.ceil(extent.widthM - 1e-6)),
  height: Math.max(1, Math.ceil(extent.heightM - 1e-6)),
});
