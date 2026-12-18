import { formatNumber } from "../format";
import type { ElementId } from "./model";
import type { RouteEndpoint, RoutePreviewResult } from "./routePreview";
import { endpointLabel, endpointMessage, pathPoints, resultLine, unreachableMarkerBox, unreachableText, type ResultLineInput } from "./routePreviewView";
import type { RoutePreviewState } from "./useRoutePreview";

const valueOf = (endpoint: RouteEndpoint | null): string => (endpoint === null ? "" : endpoint.kind === "point" ? "point" : `${endpoint.kind}:${String(endpoint.elementId)}`);

function lineInput(state: RoutePreviewState): ResultLineInput | null {
  const { result, failed, busy } = state;
  if (failed) return "error";
  if (busy) return "busy";
  if (!result) return null;
  if (!result.computed) return "not-computed";
  return result.route;
}

/** Left-panel block: toggle, start and end choice, result line and the list of targets that cannot be reached. */
export function RoutePreviewPanel({ state, onSelect }: { state: RoutePreviewState; onSelect: (id: ElementId) => void }) {
  const { enabled, setEnabled, result, endpoints, picking, setPicking, setEndpoint, clear, clearedNotice } = state;
  const options = result?.options;
  const shown = (which: "start" | "end"): RouteEndpoint | null => {
    if (endpoints[which]) return endpoints[which];
    return which === "start" && result?.startIsDefault && options ? { kind: "entrance", elementId: options.entrances[0].elementId } : null;
  };
  const decode = (value: string): RouteEndpoint | null => {
    if (value === "") return null;
    const [kind, ...rest] = value.split(":");
    const key = rest.join(":");
    if (kind === "entrance") { const found = options?.entrances.find((item) => String(item.elementId) === key); return found ? { kind, elementId: found.elementId } : null; }
    if (kind === "target") { const found = options?.targets.find((item) => String(item.elementId) === key); return found ? { kind, elementId: found.elementId } : null; }
    return null;
  };
  const chooser = (which: "start" | "end", title: string, letter: string) => {
    const current = shown(which);
    const resolution = result?.[which];
    return <fieldset className="le-route-endpoint">
      <legend>{title}</legend>
      <label>{letter}: Element
        <select value={valueOf(current)} onChange={(event) => {
          const next = event.target.value === "point" ? endpoints[which] : decode(event.target.value);
          setEndpoint(which, next);
        }}>
          <option value="">{which === "start" && options?.entrances.length === 1 ? "Eingang (Standard)" : "Bitte wählen"}</option>
          {current?.kind === "point" && <option value="point">Punkt im Plan ({formatNumber(current.x, 1)} | {formatNumber(current.y, 1)})</option>}
          {!!options?.entrances.length && <optgroup label="Eingänge">{options.entrances.map((item) => <option key={String(item.elementId)} value={`entrance:${String(item.elementId)}`}>{item.label}</option>)}</optgroup>}
          {!!options?.targets.length && <optgroup label="Ziele">{options.targets.map((item) => <option key={String(item.elementId)} value={`target:${String(item.elementId)}`}>{endpointLabel(item)}</option>)}</optgroup>}
        </select>
      </label>
      <button type="button" className="le-route-pick" aria-pressed={picking === which} onClick={() => setPicking(picking === which ? null : which)}>
        {picking === which ? "Klick im Plan erwartet …" : "Punkt im Plan wählen"}
      </button>
      {resolution && !resolution.ok && <p className="le-hint le-route-problem" role="status">{endpointMessage(resolution.reason, which)}</p>}
      {clearedNotice.includes(which) && <p className="le-hint le-route-problem" role="status">{endpointMessage("missing", which)}</p>}
    </fieldset>;
  };
  const line = lineInput(state);
  const startOk = !!result?.start?.ok;
  return <section className="le-route-panel" aria-label="Routenvorschau">
    <h2>Routenvorschau</h2>
    <label className="le-coverage-toggle"><input type="checkbox" checked={enabled} onChange={(event) => setEnabled(event.target.checked)} /> Routenvorschau anzeigen</label>
    {enabled && <>
      <p className="le-hint">Reine Ansicht, wird nicht gespeichert. Regeln wie in der App; Ziel ist die Zugangszelle des Regals.</p>
      {chooser("start", "Start (A)", "A")}
      {chooser("end", "Ziel (B)", "B")}
      <div className="le-route-result" role="status" aria-live="polite" aria-busy={state.busy}>{line !== null && <p>{resultLine(line)}</p>}</div>
      {result?.computed && startOk && <div className="le-route-unreachable">
        <h3>{result.unreachable.length === 0 ? "Erreichbarkeit vom Start aus" : "Vom Start aus nicht erreichbar"}</h3>
        {result.unreachable.length === 0 ? <p>Alle Ziele erreichbar</p> : <ul>{result.unreachable.map((item, index) => <li key={`${String(item.elementId)}-${index}`}>
          <button type="button" disabled={item.elementId === null} onClick={() => item.elementId !== null && onSelect(item.elementId)}><span aria-hidden="true">⬚</span> {unreachableText(item)}</button>
        </li>)}</ul>}
      </div>}
      <button type="button" className="le-route-clear" onClick={clear} disabled={!endpoints.start && !endpoints.end}>Auswahl löschen</button>
    </>}
  </section>;
}

function marker(cell: [number, number], letter: string) {
  return <g key={letter}>
    <circle cx={cell[0] + 0.5} cy={cell[1] + 0.5} r={0.45} fill="#0b3d78" stroke="#fff" strokeWidth={0.08} />
    <text x={cell[0] + 0.5} y={cell[1] + 0.5} textAnchor="middle" dominantBaseline="central" fontSize={0.6} fontWeight={700} fill="#fff">{letter}</text>
  </g>;
}

/** Overlay inside the canvas transform: path as a solid line, markers A and B with letters, unreachable targets dashed. */
export function RoutePreviewLayer({ result }: { result: RoutePreviewResult | null }) {
  if (!result?.computed) return null;
  const route = result.route;
  const start = result.start?.ok ? result.start.cell : null;
  const end = result.end?.ok ? result.end.cell : null;
  return <g className="le-route-layer" pointerEvents="none" aria-hidden="true">
    {result.unreachable.map((item, index) => { const box = unreachableMarkerBox(item.bounds); return <rect key={index} className="le-route-unreachable-box le-overlay-danger" {...box} fill="none" strokeWidth={0.12} strokeDasharray="0.3 0.2" />; })}
    {route?.status === "route" && <>
      <polyline points={pathPoints(route.cells)} fill="none" stroke="#fff" strokeWidth={0.34} strokeLinejoin="round" strokeLinecap="round" />
      <polyline className="le-route-path" points={pathPoints(route.cells)} fill="none" stroke="#0b5cad" strokeWidth={0.18} strokeLinejoin="round" strokeLinecap="round" />
    </>}
    {start && marker(start, "A")}
    {end && marker(end, "B")}
  </g>;
}
