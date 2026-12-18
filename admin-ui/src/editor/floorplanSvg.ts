import { formatNumber } from "../format";
import { decodePlanBytes, parseXml, XML_LIMITS, type XmlNode } from "./floorplanXml";

/** Geometry of a plan in root user units (the SVG coordinate system after all transforms). */
export interface Point { x: number; y: number }
export interface SvgShape {
  tag: "rect" | "polygon" | "polyline" | "path";
  /** Closed ring without the repeated first point; at least 3 vertices. */
  points: Point[];
  layer: string;
}
export interface SvgDiagnostic { code: string; detail: string; count: number }
export interface SvgPlan {
  root: { width: string | null; height: string | null; viewBox: [number, number, number, number] | null };
  shapes: SvgShape[];
  diagnostics: SvgDiagnostic[];
}
export interface SvgError { code: "NOT_SVG" | "TOO_MANY_PATH_COMMANDS" | "TOO_MANY_SHAPES"; message: string }

/** Affine matrix `[a, b, c, d, e, f]` as in the SVG `matrix()` function. */
export type Matrix = [number, number, number, number, number, number];
const IDENTITY: Matrix = [1, 0, 0, 1, 0, 0];

/** `parent * child`: the child's matrix is applied first. */
export function composeTransforms(parent: Matrix, child: Matrix): Matrix {
  return [
    parent[0] * child[0] + parent[2] * child[1],
    parent[1] * child[0] + parent[3] * child[1],
    parent[0] * child[2] + parent[2] * child[3],
    parent[1] * child[2] + parent[3] * child[3],
    parent[0] * child[4] + parent[2] * child[5] + parent[4],
    parent[1] * child[4] + parent[3] * child[5] + parent[5],
  ];
}

const NUMBER = /^[+-]?(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?$/;
const parseNumber = (value: string | undefined): number | null => {
  if (value === undefined) return null;
  const trimmed = value.trim();
  if (!NUMBER.test(trimmed)) return null;
  const parsed = Number(trimmed);
  return Number.isFinite(parsed) ? parsed : null;
};
const numberList = (value: string): number[] | null => {
  const parts = value.split(/[\s,]+/).filter(Boolean);
  const out: number[] = [];
  for (const part of parts) {
    const parsed = parseNumber(part);
    if (parsed === null) return null;
    out.push(parsed);
  }
  return out;
};

/** Returns null for an empty list, "unsupported" for skew, unknown functions or invalid numbers. */
export function parseTransformList(value: string): Matrix | "unsupported" | null {
  const text = value.trim();
  if (!text) return null;
  const pattern = /([A-Za-z]+)\s*\(([^)]*)\)\s*,?\s*/y;
  let matrix: Matrix = IDENTITY;
  let pos = 0;
  while (pos < text.length) {
    pattern.lastIndex = pos;
    const match = pattern.exec(text);
    if (!match) return "unsupported";
    pos = pattern.lastIndex;
    const args = numberList(match[2]);
    if (!args) return "unsupported";
    let next: Matrix;
    switch (match[1]) {
      case "translate":
        if (args.length < 1 || args.length > 2) return "unsupported";
        next = [1, 0, 0, 1, args[0], args[1] ?? 0];
        break;
      case "scale":
        if (args.length < 1 || args.length > 2) return "unsupported";
        next = [args[0], 0, 0, args[1] ?? args[0], 0, 0];
        break;
      case "rotate": {
        if (args.length !== 1 && args.length !== 3) return "unsupported";
        const radians = args[0] * Math.PI / 180;
        const cos = Math.cos(radians);
        const sin = Math.sin(radians);
        const cx = args[1] ?? 0;
        const cy = args[2] ?? 0;
        next = [cos, sin, -sin, cos, cx - cos * cx + sin * cy, cy - sin * cx - cos * cy];
        break;
      }
      case "matrix":
        if (args.length !== 6) return "unsupported";
        next = args as Matrix;
        break;
      default:
        return "unsupported";
    }
    matrix = composeTransforms(matrix, next);
  }
  return matrix;
}

const apply = (m: Matrix, p: Point): Point => ({ x: m[0] * p.x + m[2] * p.y + m[4], y: m[1] * p.x + m[3] * p.y + m[5] });

export interface PathSubpath { points: Point[]; closed: boolean }
export interface PathParse { subpaths: PathSubpath[]; unsupported: string[]; invalid: boolean; commands: number }

const ARGUMENTS: Record<string, number> = { M: 2, L: 2, H: 1, V: 1, Z: 0 };

/** Reads `M m L l H h V v Z z`; other command letters are reported in `unsupported` (once per occurrence). */
export function parsePathData(data: string, commandBudget = Infinity): PathParse {
  const result: PathParse = { subpaths: [], unsupported: [], invalid: false, commands: 0 };
  const token = /([A-Za-z])|([+-]?(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?)|[\s,]+|(.)/gy;
  let command: string | null = null;
  let args: number[] = [];
  let current: Point = { x: 0, y: 0 };
  let start: Point = { x: 0, y: 0 };
  let sub = null as PathSubpath | null;
  let skipping = false;
  const finish = () => {
    if (sub && sub.points.length) result.subpaths.push(sub);
    sub = null;
  };
  const run = (): void => {
    const upper = command!.toUpperCase();
    const relative = command !== upper;
    const need = ARGUMENTS[upper];
    if (upper === "Z") return;
    if (args.length < need) return;
    const [a, b] = args;
    args = [];
    result.commands += 1;
    if (upper === "M") {
      finish();
      current = { x: relative ? current.x + a : a, y: relative ? current.y + b : b };
      start = current;
      sub = { points: [current], closed: false };
      // Further coordinate pairs after a moveto are implicit lineto commands.
      command = relative ? "l" : "L";
      return;
    }
    if (!sub) { result.invalid = true; return; }
    if (upper === "L") current = { x: relative ? current.x + a : a, y: relative ? current.y + b : b };
    else if (upper === "H") current = { x: relative ? current.x + a : a, y: current.y };
    else current = { x: current.x, y: relative ? current.y + a : a };
    sub.points.push(current);
  };
  let match: RegExpExecArray | null;
  while ((match = token.exec(data)) !== null) {
    if (match[3] !== undefined) { result.invalid = true; return result; }
    if (match[1] !== undefined) {
      if (command && !skipping && command.toUpperCase() !== "Z" && args.length) { result.invalid = true; return result; }
      const letter = match[1];
      if (!(letter.toUpperCase() in ARGUMENTS)) {
        if (!"CSQTA".includes(letter.toUpperCase())) { result.invalid = true; return result; }
        result.unsupported.push(letter);
        result.commands += 1;
        skipping = true;
        command = null;
        args = [];
      } else {
        skipping = false;
        command = letter;
        args = [];
        if (letter === "Z" || letter === "z") {
          result.commands += 1;
          if (!sub) result.invalid = true;
          else { sub.closed = true; current = start; finish(); }
        }
      }
      if (result.commands > commandBudget) return result;
    } else if (match[2] !== undefined) {
      if (skipping) continue;
      if (!command || command === "Z" || command === "z") { result.invalid = true; return result; }
      const value = Number(match[2]);
      if (!Number.isFinite(value)) { result.invalid = true; return result; }
      args.push(value);
      if (args.length === ARGUMENTS[command.toUpperCase()]) run();
      if (result.commands > commandBudget) return result;
    }
    if (token.lastIndex >= data.length) break;
  }
  if (!skipping && args.length) result.invalid = true;
  finish();
  return result;
}

const SKIP_SILENTLY = new Set(["title", "desc", "metadata", "namedview"]);
const HIDDEN_STYLE = /(?:^|;)\s*display\s*:\s*none\s*(?:;|$)/i;
const hidden = (node: XmlNode) =>
  node.attrs.display?.trim() === "none" || node.attrs.visibility?.trim() === "hidden" || HIDDEN_STYLE.test(node.attrs.style ?? "");

function viewBoxOf(value: string | undefined): [number, number, number, number] | null {
  if (value === undefined) return null;
  const list = numberList(value);
  return list && list.length === 4 && list[2] > 0 && list[3] > 0 ? [list[0], list[1], list[2], list[3]] : null;
}

/** Drops a repeated closing vertex and consecutive duplicates; null when fewer than 3 distinct vertices remain. */
function ring(points: Point[]): Point[] | null {
  const out: Point[] = [];
  for (const p of points) {
    const last = out[out.length - 1];
    if (!last || last.x !== p.x || last.y !== p.y) out.push(p);
  }
  while (out.length > 1 && out[0].x === out[out.length - 1].x && out[0].y === out[out.length - 1].y) out.pop();
  return out.length >= 3 ? out : null;
}

export function parseSvgPlan(root: XmlNode): { ok: true; plan: SvgPlan } | { ok: false; error: SvgError } {
  if (root.name !== "svg") return { ok: false, error: { code: "NOT_SVG", message: "Die Datei hat kein SVG-Wurzelelement." } };
  const shapes: SvgShape[] = [];
  const counts = new Map<string, SvgDiagnostic>();
  const note = (code: string, detail = "") => {
    const key = `${code}\u0000${detail}`;
    const entry = counts.get(key);
    if (entry) entry.count += 1;
    else counts.set(key, { code, detail, count: 1 });
  };
  let pathCommands = 0;
  let error: SvgError | null = null;

  const add = (tag: SvgShape["tag"], points: Point[], layer: string): boolean => {
    if (shapes.length >= XML_LIMITS.maxShapes) {
      error = { code: "TOO_MANY_SHAPES", message: `Die Datei enthält mehr als ${XML_LIMITS.maxShapes} Formen.` };
      return false;
    }
    shapes.push({ tag, points, layer });
    return true;
  };

  const visit = (node: XmlNode, parent: Matrix, parentBad: boolean, layer: string): void => {
    if (error) return;
    if (hidden(node)) { note("HIDDEN_ELEMENT", node.name); return; }
    const own = node.attrs.transform === undefined ? null : parseTransformList(node.attrs.transform);
    const bad = parentBad || own === "unsupported";
    const matrix = own && own !== "unsupported" ? composeTransforms(parent, own) : parent;
    const emit = (tag: SvgShape["tag"], local: Point[]) => {
      if (bad) { note("UNSUPPORTED_TRANSFORM"); return; }
      add(tag, local.map((p) => apply(matrix, p)), layer);
    };
    switch (node.name) {
      case "g": {
        const name = (node.attrs["inkscape:label"] || node.attrs["data-layer"] || node.attrs.id || "").trim();
        for (const child of node.children) visit(child, matrix, bad, name || layer);
        return;
      }
      case "rect": {
        const x = node.attrs.x === undefined ? 0 : parseNumber(node.attrs.x);
        const y = node.attrs.y === undefined ? 0 : parseNumber(node.attrs.y);
        const w = parseNumber(node.attrs.width);
        const h = parseNumber(node.attrs.height);
        if (x === null || y === null || w === null || h === null || w <= 0 || h <= 0) { note("INVALID_NUMBER", "rect"); return; }
        emit("rect", [{ x, y }, { x: x + w, y }, { x: x + w, y: y + h }, { x, y: y + h }]);
        return;
      }
      case "polygon":
      case "polyline": {
        const list = numberList(node.attrs.points ?? "");
        if (!list || list.length % 2 !== 0 || list.length < 6) { note("INVALID_NUMBER", node.name); return; }
        const pts: Point[] = [];
        for (let i = 0; i < list.length; i += 2) pts.push({ x: list[i], y: list[i + 1] });
        const first = pts[0];
        const last = pts[pts.length - 1];
        if (node.name === "polyline" && (first.x !== last.x || first.y !== last.y)) { note("OPEN_SHAPE", "polyline"); return; }
        const closed = ring(pts);
        if (!closed) { note("INVALID_NUMBER", node.name); return; }
        emit(node.name, closed);
        return;
      }
      case "path": {
        const parsed = parsePathData(node.attrs.d ?? "", XML_LIMITS.maxPathCommands - pathCommands);
        pathCommands += parsed.commands;
        if (pathCommands > XML_LIMITS.maxPathCommands) {
          error = { code: "TOO_MANY_PATH_COMMANDS", message: `Die Datei enthält mehr als ${formatNumber(XML_LIMITS.maxPathCommands)} Pfadbefehle.` };
          return;
        }
        for (const letter of parsed.unsupported) note("UNSUPPORTED_PATH_COMMAND", letter);
        if (parsed.unsupported.length) return;
        if (parsed.invalid) { note("INVALID_NUMBER", "path"); return; }
        for (const sub of parsed.subpaths) {
          const first = sub.points[0];
          const last = sub.points[sub.points.length - 1];
          if (!sub.closed && (first.x !== last.x || first.y !== last.y)) { note("OPEN_SHAPE", "path"); continue; }
          const closed = ring(sub.points);
          if (!closed) { note("OPEN_SHAPE", "path"); continue; }
          emit("path", closed);
          if (error) return;
        }
        return;
      }
      case "line":
        note("LINE_NOT_IMPORTED");
        return;
      default:
        if (!SKIP_SILENTLY.has(node.name)) note("UNSUPPORTED_ELEMENT", node.name);
    }
  };

  for (const child of root.children) visit(child, IDENTITY, false, "");
  if (error) return { ok: false, error };
  return {
    ok: true,
    plan: {
      root: { width: root.attrs.width ?? null, height: root.attrs.height ?? null, viewBox: viewBoxOf(root.attrs.viewBox) },
      shapes,
      diagnostics: [...counts.values()],
    },
  };
}

export type SvgReadResult = { ok: true; plan: SvgPlan } | { ok: false; error: { code: string; message: string } };

/** Bytes to plan: decode, tokenize, extract geometry. Pure function, safe to run in a worker. */
export function readSvgPlan(bytes: Uint8Array): SvgReadResult {
  const decoded = decodePlanBytes(bytes);
  if (!decoded.ok) return decoded;
  const xml = parseXml(decoded.text);
  if (!xml.ok) return xml;
  return parseSvgPlan(xml.root);
}
