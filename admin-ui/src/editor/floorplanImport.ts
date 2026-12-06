import { classifyShape, type Classification, type CompiledRule, type ProposalKind } from "./floorplanClassify";
import { alignAngle, extentOf, extentStatus, gridSizeFor, scalePoints, translatePoints, type Extent } from "./floorplanScale";
import type { Point, SvgShape } from "./floorplanSvg";
import type { LayoutElement } from "./model";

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

// ---------------------------------------------------------------------------------------------------------------
// Snapping (design decision 6)

export type SnapStep = 1 | 0.5 | 0.25 | 0;
export const SNAP_STEPS: readonly SnapStep[] = [1, 0.5, 0.25, 0];
/** Rotations within this many degrees of a multiple of 90 are normalised. */
const ROTATION_NORMALISE_DEG = 2;
const EPS = 1e-9;

const roundHalfUp = (value: number, step: number) => Math.floor(value / step + 0.5 + EPS) * step;
/** Removes float noise such as 2.0000000000000004 without changing meaningful digits. */
const clean = (value: number) => Math.round(value * 1e9) / 1e9;

export interface SnapOutcome { rect: Rectangle; displacement: number }

/**
 * Snaps one rectangle. Axis aligned rectangles get every edge rounded half up (a side below one step becomes one
 * step). Rotated ones keep exact size and rotation; their centre moves only with `snapRotatedCentre` and step >= 0.5.
 */
export function snapRectangle(rect: Rectangle, step: SnapStep, snapRotatedCentre = false): SnapOutcome {
  const rotation = Math.abs(rect.rotation) <= ROTATION_NORMALISE_DEG ? 0 : rect.rotation;
  if (rotation === 0) {
    const base: Rectangle = { ...rect, rotation: 0 };
    if (step === 0) return { rect: { x: clean(base.x), y: clean(base.y), width: clean(base.width), height: clean(base.height), rotation: 0 }, displacement: 0 };
    const left = roundHalfUp(base.x, step);
    const top = roundHalfUp(base.y, step);
    const right = Math.max(roundHalfUp(base.x + base.width, step), left + step);
    const bottom = Math.max(roundHalfUp(base.y + base.height, step), top + step);
    const displacement = Math.max(Math.abs(left - base.x), Math.abs(right - (base.x + base.width)), Math.abs(top - base.y), Math.abs(bottom - (base.y + base.height)));
    return { rect: { x: clean(left), y: clean(top), width: clean(right - left), height: clean(bottom - top), rotation: 0 }, displacement };
  }
  if (!snapRotatedCentre || step === 0 || step < 0.5) return { rect: { ...rect, rotation }, displacement: 0 };
  const cx = roundHalfUp(rect.x + rect.width / 2, step);
  const cy = roundHalfUp(rect.y + rect.height / 2, step);
  const displacement = Math.hypot(cx - (rect.x + rect.width / 2), cy - (rect.y + rect.height / 2));
  return { rect: { ...rect, x: clean(cx - rect.width / 2), y: clean(cy - rect.height / 2), rotation }, displacement };
}

export interface SnapStats { max: number; mean: number; flagged: number }
export function snapStats(proposals: Array<Pick<Proposal, "kind" | "displacement" | "flags">>): SnapStats {
  const used = proposals.filter((proposal) => proposal.kind !== "ignore");
  if (!used.length) return { max: 0, mean: 0, flagged: 0 };
  const total = used.reduce((sum, proposal) => sum + proposal.displacement, 0);
  return { max: Math.max(...used.map((proposal) => proposal.displacement)), mean: total / used.length, flagged: used.filter((proposal) => proposal.flags.includes("SNAP_LARGE")).length };
}

// ---------------------------------------------------------------------------------------------------------------
// Proposals

export interface Proposal {
  /** Index of the shape in the parsed plan; stable while only rules, step or scale change. */
  id: number;
  layer: string;
  kind: ProposalKind;
  rule: string;
  reason?: Classification["reason"];
  /** Rectangle before snapping (metres, origin at the plan's minimum corner); null when the shape is no rectangle. */
  raw: Rectangle | null;
  /** Snapped rectangle that becomes the element; null when the shape is no rectangle. */
  rect: Rectangle | null;
  /** Outline for the preview, drawn from the parsed geometry (metres, translated). */
  polygon: Point[];
  displacement: number;
  flags: Array<"SNAP_LARGE">;
  accepted: boolean;
}

export interface ImportSettings {
  metersPerUnit: number;
  step: SnapStep;
  rules: CompiledRule[];
  /** Rotate the plan so this drawing-unit segment is horizontal (optional "an Strecke ausrichten"). */
  align?: { a: Point; b: Point } | null;
  snapRotatedCentre?: boolean;
}

export interface ProposalSet {
  proposals: Proposal[];
  /** Bounding box of the non-ignored shapes in metres, before translation; null when nothing is importable. */
  extent: Extent | null;
  extentStatus: "ok" | "warn" | "block" | "empty";
  gridSize: { width: number; height: number } | null;
}

const flagFor = (displacement: number, step: SnapStep): Proposal["flags"] => step > 0 && displacement > step / 2 + 1e-6 ? ["SNAP_LARGE"] : [];

export function boundingRectangle(points: Point[]): Rectangle {
  const xs = points.map((p) => p.x);
  const ys = points.map((p) => p.y);
  const x = Math.min(...xs);
  const y = Math.min(...ys);
  return { x, y, width: Math.max(...xs) - x, height: Math.max(...ys) - y, rotation: 0 };
}

function finishProposal(base: Omit<Proposal, "rect" | "displacement" | "flags" | "accepted">, step: SnapStep, snapRotatedCentre: boolean): Proposal {
  if (!base.raw) return { ...base, rect: null, displacement: 0, flags: [], accepted: false };
  const outcome = snapRectangle(base.raw, step, snapRotatedCentre);
  return { ...base, rect: outcome.rect, displacement: outcome.displacement, flags: flagFor(outcome.displacement, step), accepted: base.kind !== "ignore" };
}

/** Same input and settings always give the same proposals, sorted by position (y, x, layer, size). */
export function buildProposals(shapes: SvgShape[], settings: ImportSettings): ProposalSet {
  const align = settings.align ? { angleDeg: alignAngle(settings.align.a, settings.align.b), pivot: settings.align.a } : undefined;
  const metric = scalePoints(shapes.map((shape) => shape.points), settings.metersPerUnit, align);
  const rects = metric.map((points) => { const result = shapeToRect(points); return result.ok ? result.rect : null; });
  const classes = shapes.map((shape, index) => classifyShape(rects[index], shape.layer, settings.rules));
  const used = metric.filter((_, index) => classes[index].kind !== "ignore");
  const extent = extentOf(used);
  if (!extent) {
    const origin = extentOf(metric) ?? { minX: 0, minY: 0, widthM: 0, heightM: 0 };
    const moved = translatePoints(metric, origin);
    const proposals = shapes.map((shape, index) => finishProposal({
      id: index, layer: shape.layer, kind: classes[index].kind, rule: classes[index].rule, reason: classes[index].reason,
      raw: rects[index] ? { ...rects[index]!, x: rects[index]!.x - origin.minX, y: rects[index]!.y - origin.minY } : null, polygon: moved[index],
    }, settings.step, settings.snapRotatedCentre ?? false));
    return { proposals: sortProposals(proposals), extent: null, extentStatus: "empty", gridSize: null };
  }
  const moved = translatePoints(metric, extent);
  const proposals = shapes.map((shape, index) => finishProposal({
    id: index, layer: shape.layer, kind: classes[index].kind, rule: classes[index].rule, reason: classes[index].reason,
    raw: rects[index] ? { ...rects[index]!, x: rects[index]!.x - extent.minX, y: rects[index]!.y - extent.minY } : null, polygon: moved[index],
  }, settings.step, settings.snapRotatedCentre ?? false));
  return { proposals: sortProposals(proposals), extent, extentStatus: extentStatus(extent), gridSize: gridSizeFor(extent) };
}

export function sortProposals(proposals: Proposal[]): Proposal[] {
  const key = (p: Proposal) => p.raw ? [p.raw.y, p.raw.x, p.raw.width, p.raw.height, p.raw.rotation] : [p.polygon[0]?.y ?? 0, p.polygon[0]?.x ?? 0, 0, 0, 0];
  return [...proposals].sort((a, b) => {
    const ka = key(a);
    const kb = key(b);
    for (let i = 0; i < ka.length; i += 1) if (ka[i] !== kb[i]) return ka[i] - kb[i];
    return a.layer.localeCompare(b.layer) || a.kind.localeCompare(b.kind) || a.id - b.id;
  });
}

/**
 * Operator action: a different kind. A shape that is no rectangle only gets one through its bounding rectangle,
 * which is therefore an explicit choice (design decision 4).
 */
export function withKind(proposal: Proposal, kind: ProposalKind, settings: Pick<ImportSettings, "step" | "snapRotatedCentre">): Proposal {
  const raw = proposal.raw ?? (kind === "ignore" ? null : boundingRectangle(proposal.polygon));
  const base = { id: proposal.id, layer: proposal.layer, kind, rule: "manual", reason: kind === "ignore" ? proposal.reason : undefined, raw, polygon: proposal.polygon };
  return { ...finishProposal(base, settings.step, settings.snapRotatedCentre ?? false), accepted: kind !== "ignore" };
}

/** Layout element for an accepted proposal. Category, meter, label, beacons and products stay unset. */
export function proposalToElement(proposal: Proposal, id: number): LayoutElement {
  if (!proposal.rect || proposal.kind === "ignore") throw new Error("proposal has no element");
  const { x, y, width, height, rotation } = proposal.rect;
  return { id, type: proposal.kind, x, y, width, height, ...(rotation ? { rotation: clean(rotation) } : {}), accessAngle: 90 };
}
