import type { ElementId, LayoutElement } from "./model";
import type { ReachabilityFinding, ReachabilityResult } from "./reachability";
import type { ReachabilityState } from "./useReachability";

const CODE_LABEL: Record<string, string> = {
  SHELF_UNREACHABLE: "Regal nicht erreichbar",
  SHELF_ACCESS_BLOCKED: "Zugangsseite blockiert",
  WALKABLE_DISCONNECTED: "Isolierter Bereich",
  ENTRANCE_NOT_CONNECTED: "Eingang nicht verbunden",
  CHECKOUT_NOT_CONNECTED: "Kasse nicht erreichbar",
  AISLE_TOO_NARROW: "Gang zu schmal",
  REACHABILITY_NOT_COMPUTED: "Erreichbarkeit nicht berechnet",
};

const metre = (value: number): string => value.toLocaleString("de-AT", { minimumFractionDigits: 1, maximumFractionDigits: 1 });

/** Shape marker next to the text so a finding is not distinguished by colour alone. */
const marker = (finding: ReachabilityFinding): string => (finding.code === "AISLE_TOO_NARROW" ? "▬" : finding.code === "WALKABLE_DISCONNECTED" ? "▨" : finding.severity === "BLOCKING" ? "✖" : "▲");

/** Left-panel block: toggle and list of findings. Selecting a finding selects its element. */
export function ReachabilityPanel({ state, elements, onSelect }: { state: ReachabilityState; elements: LayoutElement[]; onSelect: (id: ElementId) => void }) {
  const { enabled, setEnabled, result, busy } = state;
  const findings = result?.findings ?? [];
  const idOf = (finding: ReachabilityFinding): ElementId | null => {
    const wanted = finding.elementId ?? finding.location?.elementIds[0] ?? null;
    return wanted === null ? null : elements.find((element) => element.id !== undefined && String(element.id) === wanted)?.id ?? null;
  };
  return <section className="le-reachability-panel" aria-label="Erreichbarkeit">
    <h2>Erreichbarkeit</h2>
    <label className="le-coverage-toggle"><input type="checkbox" checked={enabled} onChange={(event) => setEnabled(event.target.checked)} /> Erreichbarkeit anzeigen</label>
    {enabled && <div className="le-reachability-summary" aria-live="polite" aria-busy={busy}>
      {!result && <p>{busy ? "Erreichbarkeit wird berechnet …" : ""}</p>}
      {result && !result.computed && <p>Erreichbarkeit nicht berechnet: Das Gitter fehlt, ist kleiner als 1 m oder zu groß.</p>}
      {result?.computed && findings.length === 0 && <p>Keine Erreichbarkeitsprobleme.</p>}
      {result?.computed && !result.aisleWidthComputed && <p className="le-hint">Gangbreite bei diesem Gitter nicht berechnet.</p>}
      {result?.computed && findings.length > 0 && <ul>
        {findings.map((finding, index) => {
          const id = idOf(finding);
          const where = finding.location ? `x ≈ ${metre(finding.location.x)} m, y ≈ ${metre(finding.location.y)} m` : "";
          return <li key={`${finding.code}-${finding.elementId}-${index}`} className={`le-reach-${finding.severity.toLowerCase()}`}>
            <button type="button" disabled={id === null} onClick={() => id !== null && onSelect(id)}>
              <span aria-hidden="true">{marker(finding)}</span> <strong>{CODE_LABEL[finding.code] ?? finding.code}</strong> ({finding.severity === "BLOCKING" ? "blockierend" : "Warnung"}) {finding.message} {where}
            </button>
          </li>;
        })}
      </ul>}
    </div>}
  </section>;
}

/** Overlay inside the canvas transform: unreachable shelves outlined (dashed), isolated regions hatched, narrow aisles dotted amber. */
export function ReachabilityLayer({ result }: { result: ReachabilityResult | null }) {
  if (!result?.computed || result.findings.length === 0) return null;
  return <g className="le-reachability-layer" pointerEvents="none" aria-hidden="true">
    <defs>
      <pattern id="le-reach-hatch" width={0.5} height={0.5} patternUnits="userSpaceOnUse" patternTransform="rotate(45)"><line className="le-overlay-danger" x1={0} y1={0} x2={0} y2={0.5} strokeWidth={0.1} /></pattern>
    </defs>
    {result.findings.map((finding, index) => {
      const b = finding.location?.bounds;
      if (!b) return null;
      const w = b.maxX - b.minX;
      const h = b.maxY - b.minY;
      if (finding.code === "WALKABLE_DISCONNECTED") return <rect key={index} x={b.minX} y={b.minY} width={w} height={h} className="le-overlay-danger" fill="url(#le-reach-hatch)" strokeWidth={0.08} strokeDasharray="0.4 0.2" />;
      if (finding.code === "AISLE_TOO_NARROW") return <rect key={index} x={b.minX} y={b.minY} width={w} height={h} className="le-overlay-warning" fill="#e0a100" fillOpacity={0.5} strokeWidth={0.06} strokeDasharray="0.1 0.1" />;
      return <rect key={index} x={b.minX} y={b.minY} width={w} height={h} className={finding.severity === "BLOCKING" ? "le-overlay-danger" : "le-overlay-warning"} fill={finding.severity === "BLOCKING" ? "#d64550" : "#e0a100"} fillOpacity={0.35} strokeWidth={0.1} strokeDasharray="0.3 0.15" />;
    })}
  </g>;
}
