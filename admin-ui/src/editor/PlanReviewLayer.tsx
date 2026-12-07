import { useMemo } from "react";
import type { LayoutElement } from "./model";
import { layerGeometry } from "./planReportView";
import type { PlanReviewState } from "./usePlanReview";

/** View-only layer inside the canvas transform: hot cells in three steps (hatch on the top step) and rings on critical beacons. */
export default function PlanReviewLayer({ state, gridSize, elements }: { state: PlanReviewState; gridSize: { width: number; height: number }; elements: LayoutElement[] }) {
  const { strategy, layerOn, highlight } = state;
  const geometry = useMemo(() => layerGeometry(layerOn ? strategy : null, gridSize, elements), [layerOn, strategy, gridSize, elements]);
  if (!layerOn || (!geometry.cells.length && !geometry.rings.length && !highlight)) return null;
  return <g className="le-plan-review-layer" pointerEvents="none" aria-hidden="true">
    <defs>
      <pattern id="le-plan-review-hatch" width={0.5} height={0.5} patternUnits="userSpaceOnUse" patternTransform="rotate(45)"><line x1={0} y1={0} x2={0} y2={0.5} stroke="#fff" strokeWidth={0.12} /></pattern>
    </defs>
    {geometry.cells.map((cell) => <g key={`${cell.x}:${cell.y}`} data-testid="plan-review-cell" data-step={cell.step}>
      <rect className={`le-pr-step-${cell.step}`} x={cell.x} y={cell.y} width={1} height={1} fillOpacity={0.55} />
      {cell.hatched && <rect x={cell.x} y={cell.y} width={1} height={1} fill="url(#le-plan-review-hatch)" />}
    </g>)}
    {geometry.rings.map((ring) => <circle key={ring.minor} data-testid="plan-review-ring" className="le-plan-ring-svg" cx={ring.x} cy={ring.y} r={0.7} fill="none" strokeWidth={0.08} strokeDasharray="0.2 0.15" />)}
    {highlight && <rect data-testid="plan-review-highlight" className="le-plan-highlight" x={highlight.x - 0.1} y={highlight.y - 0.1} width={1.2} height={1.2} fill="none" strokeWidth={0.12} />}
  </g>;
}
