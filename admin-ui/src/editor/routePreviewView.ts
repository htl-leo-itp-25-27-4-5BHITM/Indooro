/** Pure presentation helpers of the route preview: German texts and SVG data. */
import type { EndpointFailure, RouteBounds, RouteCell, RouteResult } from "./routePreview";

export type ResultLineInput = RouteResult | "not-computed" | "error" | "busy";

export function resultLine(input: ResultLineInput): string {
  if (input === "not-computed") return "Route nicht berechnet: Das Gitter ist zu groß oder fehlt.";
  if (input === "error") return "Routenvorschau nicht verfügbar.";
  if (input === "busy") return "Route wird berechnet …";
  if (input.status === "same-cell") return "Start und Ziel liegen in derselben Zelle.";
  if (input.status === "no-route") return "Kein Weg zwischen A und B. Prüfen Sie, ob Regale oder Wände den Gang schließen.";
  return `Weg: ${input.lengthM} m, ${input.turns} ${input.turns === 1 ? "Abbiegung" : "Abbiegungen"}`;
}

export function endpointMessage(reason: EndpointFailure, which: "start" | "end" = "end"): string {
  if (reason === "entrance-off-grid") return "Der Eingang liegt nicht auf begehbarer Fläche";
  if (reason === "no-access") return "Kein begehbarer Zugang zu diesem Element";
  if (reason === "no-walkable-near") return "Kein begehbarer Bereich in der Nähe";
  return `Das ${which === "start" ? "Start" : "Ziel"}-Element existiert nicht mehr.`;
}

/** SVG `points` through the cell centres. */
export const pathPoints = (cells: RouteCell[]): string => cells.map(([x, y]) => `${x + 0.5},${y + 0.5}`).join(" ");

export const endpointLabel = (item: { label: string; layoutCode: string }): string => (item.layoutCode && item.layoutCode !== item.label ? `${item.label} (${item.layoutCode})` : item.label);

export const unreachableText = (item: { label: string; layoutCode: string }): string => `${endpointLabel(item)}: nicht erreichbar`;

/** Dashed outline slightly larger than the element so it stays visible next to the element's own stroke. */
export function unreachableMarkerBox(bounds: RouteBounds): { x: number; y: number; width: number; height: number } {
  const pad = 0.1;
  return { x: bounds.minX - pad, y: bounds.minY - pad, width: Math.round((bounds.maxX - bounds.minX + 2 * pad) * 1000) / 1000, height: Math.round((bounds.maxY - bounds.minY + 2 * pad) * 1000) / 1000 };
}
