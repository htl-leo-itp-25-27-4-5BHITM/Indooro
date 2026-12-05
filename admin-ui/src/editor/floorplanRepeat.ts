import type { ProposalKind } from "./floorplanClassify";
import { elementToPolygon, snapRectangle, sortProposals, type Proposal, type ProposalSet, type Rectangle, type SnapStep } from "./floorplanImport";
import type { Point } from "./floorplanSvg";

export const REPEAT_MAX_MODULES = 200;
export interface RepeatOptions { length: number; depth: number; gap: number }
export interface RepeatModule { kind: ProposalKind; rect: Rectangle }
export type RepeatResult = { ok: true; modules: RepeatModule[] } | { ok: false; message: string };

/**
 * Design decision 9. Modules of `length` x `depth` follow the line A to B, centred on it, separated by `gap` (all
 * metres). Rotation is normalised like decision 4: the direction is reduced to (-45, 45] and an odd number of
 * quarter turns swaps width and height. The result feeds the same snapping and review steps as SVG proposals.
 */
export function repeatAlongLine(a: Point, b: Point, options: RepeatOptions): RepeatResult {
  const { length, depth, gap } = options;
  const refuse = (message: string): RepeatResult => ({ ok: false, message });
  if (![a.x, a.y, b.x, b.y, length, depth, gap].every(Number.isFinite)) return refuse("Alle Werte müssen Zahlen sein.");
  if (length < 0.3 || length > 10) return refuse("Die Modullänge muss zwischen 0,3 und 10 m liegen.");
  if (depth < 0.3 || depth > 3) return refuse("Die Tiefe muss zwischen 0,3 und 3 m liegen.");
  if (gap < 0 || gap > 2) return refuse("Der Abstand muss zwischen 0 und 2 m liegen.");
  const total = Math.hypot(b.x - a.x, b.y - a.y);
  if (total < 1e-6) return refuse("Die beiden Punkte sind identisch.");
  const count = Math.floor((total + gap) / (length + gap) + 1e-9);
  if (count < 1) return refuse("Die Linie ist kürzer als ein Modul.");
  if (count > REPEAT_MAX_MODULES) return refuse(`Die Linie ergäbe ${count} Module; erlaubt sind höchstens ${REPEAT_MAX_MODULES}.`);
  const ux = (b.x - a.x) / total;
  const uy = (b.y - a.y) / total;
  const direction = Math.atan2(uy, ux) * 180 / Math.PI;
  const quarterTurns = Math.ceil(direction / 90 - 0.5);
  const rotation = direction - 90 * quarterTurns;
  const swapped = Math.abs(quarterTurns) % 2 === 1;
  const modules: RepeatModule[] = [];
  for (let i = 0; i < count; i += 1) {
    const along = (length + gap) * i + length / 2;
    const cx = a.x + ux * along;
    const cy = a.y + uy * along;
    const width = swapped ? depth : length;
    const height = swapped ? length : depth;
    const snappedRotation = Math.abs(rotation) < 0.5 ? 0 : rotation;
    modules.push({ kind: "shelf", rect: { x: cx - width / 2, y: cy - height / 2, width, height, rotation: snappedRotation } });
  }
  return { ok: true, modules };
}

/** Modules as review proposals (same snapping as plan proposals). Coordinates are editor coordinates in metres. */
export function repeatProposals(modules: RepeatModule[], step: SnapStep): ProposalSet {
  const proposals: Proposal[] = modules.map((module, index) => {
    const outcome = snapRectangle(module.rect, step);
    return {
      id: index, layer: "Regalreihe", kind: module.kind, rule: "repeat:shelf", raw: module.rect, rect: outcome.rect,
      polygon: elementToPolygon(module.rect), displacement: outcome.displacement,
      flags: step > 0 && outcome.displacement > step / 2 + 1e-6 ? ["SNAP_LARGE"] : [], accepted: true,
    };
  });
  return { proposals: sortProposals(proposals), extent: null, extentStatus: "ok", gridSize: null };
}
