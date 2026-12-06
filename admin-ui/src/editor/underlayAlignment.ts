/**
 * Two-reference-point alignment of a raster underlay (similarity transform: uniform scale, rotation, translation).
 * Pure, no DOM. Model matches the editor SVG: `<image x=offsetXM y=offsetYM ... transform="rotate(theta cx cy)">`
 * with the centre pivot (see LayoutEditor.tsx), y down, theta clockwise on screen.
 */
import type { ImagePoint } from "./underlay";

export interface ReferencePair { pixel: ImagePoint; grid: ImagePoint }
export interface ImageSize { widthPx: number; heightPx: number }
export interface AlignmentParams { scaleMPerPx: number; rotationDeg: number; offsetXM: number; offsetYM: number }
export interface AlignmentResult extends AlignmentParams {
  /** Distance in metres between the predicted and entered grid position of the optional third point. */
  residualM: number | null;
}

export const GRID_MAX_M = 1000;
export const RESIDUAL_WARN_M = 0.5;
export const MIN_GRID_DISTANCE_M = 1;
export const MIN_PIXEL_DISTANCE = 1;

const rad = (deg: number) => deg * Math.PI / 180;
const round = (value: number, decimals: number) => {
  const factor = 10 ** decimals;
  const result = Math.round(value * factor) / factor;
  return Object.is(result, -0) ? 0 : result;
};

/** Grid position (m) of an image pixel under the editor transform. */
export function gridOfPixel(params: AlignmentParams, size: ImageSize, point: ImagePoint): ImagePoint {
  const s = params.scaleMPerPx;
  const cx = s * size.widthPx / 2;
  const cy = s * size.heightPx / 2;
  const cos = Math.cos(rad(params.rotationDeg));
  const sin = Math.sin(rad(params.rotationDeg));
  const dx = s * point.x - cx;
  const dy = s * point.y - cy;
  return { x: params.offsetXM + cx + cos * dx - sin * dy, y: params.offsetYM + cy + sin * dx + cos * dy };
}

/** Inverse of {@link gridOfPixel}: image pixel at a grid position. */
export function pixelOfGrid(params: AlignmentParams, size: ImageSize, point: ImagePoint): ImagePoint {
  const s = params.scaleMPerPx;
  const cx = s * size.widthPx / 2;
  const cy = s * size.heightPx / 2;
  const cos = Math.cos(rad(params.rotationDeg));
  const sin = Math.sin(rad(params.rotationDeg));
  const gx = point.x - params.offsetXM - cx;
  const gy = point.y - params.offsetYM - cy;
  return { x: (cos * gx + sin * gy + cx) / s, y: (-sin * gx + cos * gy + cy) / s };
}

const finite = (p: ImagePoint) => Number.isFinite(p.x) && Number.isFinite(p.y);

function check(pair: ReferencePair, size: ImageSize, label: string) {
  if (!finite(pair.pixel) || !finite(pair.grid)) throw new Error(`${label}: Bild- und Rasterkoordinaten müssen Zahlen sein.`);
  if (pair.pixel.x < 0 || pair.pixel.y < 0 || pair.pixel.x > size.widthPx || pair.pixel.y > size.heightPx) {
    throw new Error(`${label}: Der Bildpunkt liegt außerhalb des Bildes.`);
  }
  if (pair.grid.x < 0 || pair.grid.y < 0 || pair.grid.x > GRID_MAX_M || pair.grid.y > GRID_MAX_M) {
    throw new Error(`${label}: Die Rasterposition muss zwischen 0 und ${GRID_MAX_M} m liegen.`);
  }
}

/** Fit scale, rotation and offset from two reference pairs; an optional third pair yields the residual. */
export function alignFromReferences(pairs: ReferencePair[], size: ImageSize): AlignmentResult {
  if (pairs.length < 2 || pairs.length > 3) throw new Error("Zwei Referenzpunkte und optional einen Kontrollpunkt angeben.");
  const [a, b, check3] = pairs;
  check(a, size, "Referenzpunkt 1");
  check(b, size, "Referenzpunkt 2");
  if (check3) check(check3, size, "Kontrollpunkt");
  const pdx = b.pixel.x - a.pixel.x;
  const pdy = b.pixel.y - a.pixel.y;
  const gdx = b.grid.x - a.grid.x;
  const gdy = b.grid.y - a.grid.y;
  const pixels = Math.hypot(pdx, pdy);
  const meters = Math.hypot(gdx, gdy);
  if (pixels < MIN_PIXEL_DISTANCE) throw new Error("Referenzpunkte müssen im Bild mindestens 1 Pixel auseinander liegen.");
  if (meters < MIN_GRID_DISTANCE_M) throw new Error("Referenzpunkte müssen mindestens 1 m auseinander liegen");

  const scale = meters / pixels;
  let theta = (Math.atan2(gdy, gdx) - Math.atan2(pdy, pdx)) * 180 / Math.PI;
  while (theta <= -180) theta += 360;
  while (theta > 180) theta -= 360;

  const scaleMPerPx = round(scale, 10);
  if (!(scaleMPerPx > 0)) throw new Error("Der berechnete Maßstab ist zu klein.");
  let rotationDeg = round(theta, 4);
  if (rotationDeg <= -180) rotationDeg += 360;
  // Offset from point 1 with the unrounded values, then round for storage.
  const cx = scale * size.widthPx / 2;
  const cy = scale * size.heightPx / 2;
  const cos = Math.cos(rad(theta));
  const sin = Math.sin(rad(theta));
  const dx = scale * a.pixel.x - cx;
  const dy = scale * a.pixel.y - cy;
  const offsetXM = round(a.grid.x - cx - (cos * dx - sin * dy), 6);
  const offsetYM = round(a.grid.y - cy - (sin * dx + cos * dy), 6);
  const params = { scaleMPerPx, rotationDeg, offsetXM, offsetYM };

  let residualM: number | null = null;
  if (check3) {
    const predicted = gridOfPixel(params, size, check3.pixel);
    residualM = Math.hypot(predicted.x - check3.grid.x, predicted.y - check3.grid.y);
  }
  return { ...params, residualM };
}
