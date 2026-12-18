import { useEffect, useMemo, useRef, useState, type MouseEvent } from "react";
import type { ApplyPlan, ImportSource } from "./floorplanApply";
import { PROPOSAL_KINDS, type ProposalKind } from "./floorplanClassify";
import { snapStats, SNAP_STEPS, type Proposal, type SnapStep } from "./floorplanImport";
import { extentOf, EXTENT_MAX_M, EXTENT_MIN_M, EXTENT_WARN_M } from "./floorplanScale";
import type { Point } from "./floorplanSvg";
import { analyzeReachability } from "./reachability";
import type { FloorplanImport } from "./useFloorplanImport";
import type { LayoutDocument } from "./model";
import { confirmDialog } from "../ConfirmDialog";

const KIND_LABEL: Record<ProposalKind, string> = {
  shelf: "Regal", wall: "Wand", counter: "Theke", cooler: "Kühlregal", freezer: "Tiefkühlregal", checkout: "Kasse", entrance: "Eingang", ignore: "Ignorieren",
};
const KIND_COLOR: Record<ProposalKind, string> = {
  shelf: "#557b8f", wall: "#667085", counter: "#8e6989", cooler: "#5a87ac", freezer: "#598ca0", checkout: "#b98049", entrance: "#3b9a81", ignore: "#98a2b3",
};
const DIAGNOSTIC_LABEL: Record<string, string> = {
  UNSUPPORTED_ELEMENT: "Nicht unterstütztes Element", UNSUPPORTED_PATH_COMMAND: "Nicht unterstützter Pfadbefehl (Kurven)", UNSUPPORTED_TRANSFORM: "Nicht unterstützte Transformation",
  LINE_NOT_IMPORTED: "Linien werden nicht importiert", OPEN_SHAPE: "Offene Form", INVALID_NUMBER: "Ungültige Zahl", HIDDEN_ELEMENT: "Ausgeblendetes Element",
};
const REASON_LABEL: Record<string, string> = { NOT_RECTANGLE: "kein Rechteck", SIZE_OUT_OF_RANGE: "Größe unpassend", LAYER_IGNORED: "Ebene ignoriert" };
const REACHABILITY_LABEL: Record<string, string> = {
  SHELF_UNREACHABLE: "Regal nicht erreichbar", SHELF_ACCESS_BLOCKED: "Zugangsseite blockiert", WALKABLE_DISCONNECTED: "Isolierter Bereich",
  ENTRANCE_NOT_CONNECTED: "Eingang nicht verbunden", CHECKOUT_NOT_CONNECTED: "Kasse nicht erreichbar", AISLE_TOO_NARROW: "Gang zu schmal",
};
const PREVIEW_LIMIT = 3000;
const TABLE_LIMIT = 400;
const STEP_LABEL = (step: SnapStep) => step === 0 ? "Aus" : `${String(step).replace(".", ",")} m`;
const fmt = (value: number, digits = 1) => value.toLocaleString("de-AT", { minimumFractionDigits: digits, maximumFractionDigits: digits });
const polygonPoints = (points: Point[]) => points.map((p) => `${p.x},${p.y}`).join(" ");

interface Props {
  open: boolean;
  session: FloorplanImport;
  document: LayoutDocument;
  disabled?: boolean;
  onClose: () => void;
  onApply: (plan: Extract<ApplyPlan, { ok: true }>, source: ImportSource) => void;
}

/** Preview of the parsed geometry (never the original file). In the scale step it also picks calibration points. */
function PlanPreview({ session, onPick }: { session: FloorplanImport; onPick?: (point: Point) => void }) {
  const svg = useRef<SVGSVGElement>(null);
  const review = session.phase === "review";
  const geometry = useMemo(() => {
    if (review) {
      const items = session.proposals.slice(0, PREVIEW_LIMIT).map((proposal) => ({ proposal, outline: proposal.polygon }));
      const grid = session.set?.gridSize;
      const extent = extentOf(session.proposals.map((p) => p.polygon));
      const width = Math.max(grid?.width ?? 0, (extent?.minX ?? 0) + (extent?.widthM ?? 0), 1);
      const height = Math.max(grid?.height ?? 0, (extent?.minY ?? 0) + (extent?.heightM ?? 0), 1);
      return { items, box: { x: -0.5, y: -0.5, w: width + 1, h: height + 1 }, total: session.proposals.length };
    }
    const shapes = session.plan?.shapes ?? [];
    const lists = shapes.slice(0, PREVIEW_LIMIT).map((shape) => shape.points);
    const extent = extentOf(shapes.map((shape) => shape.points));
    const margin = extent ? Math.max(extent.widthM, extent.heightM) * 0.03 : 1;
    return { lists, box: extent ? { x: extent.minX - margin, y: extent.minY - margin, w: Math.max(extent.widthM, 1e-6) + 2 * margin, h: Math.max(extent.heightM, 1e-6) + 2 * margin } : { x: 0, y: 0, w: 1, h: 1 }, total: shapes.length };
  }, [review, session.proposals, session.plan, session.set]);
  const box = geometry.box;
  const markerRadius = Math.max(box.w, box.h) / 60;

  const pick = (event: MouseEvent<SVGSVGElement>) => {
    if (!onPick || !svg.current || !session.plan) return;
    const matrix = svg.current.getScreenCTM();
    if (!matrix) return;
    const raw = new DOMPoint(event.clientX, event.clientY).matrixTransform(matrix.inverse());
    const pixel = box.w / svg.current.getBoundingClientRect().width;
    let best: Point | null = null;
    let bestDistance = 8 * pixel;
    for (const shape of session.plan.shapes) for (const vertex of shape.points) {
      const distance = Math.hypot(vertex.x - raw.x, vertex.y - raw.y);
      if (distance <= bestDistance) { best = vertex; bestDistance = distance; }
    }
    onPick(best ?? { x: raw.x, y: raw.y });
  };

  return <figure className="le-fp-preview">
    <svg ref={svg} viewBox={`${box.x} ${box.y} ${box.w} ${box.h}`} role="img" aria-label="Vorschau des gelesenen Grundrisses" onClick={pick} data-testid="floorplan-preview" className={onPick ? "is-picking" : undefined}>
      {review && geometry.items?.map(({ proposal }) => proposal.accepted && proposal.rect
        ? <polygon key={proposal.id} points={polygonPoints(proposalOutline(proposal))} fill={KIND_COLOR[proposal.kind]} fillOpacity="0.75" stroke="#123f40" strokeWidth="1" vectorEffect="non-scaling-stroke" />
        : <polygon key={proposal.id} points={polygonPoints(proposal.polygon)} fill="none" stroke="#98a2b3" strokeDasharray="4 3" strokeWidth="1" vectorEffect="non-scaling-stroke" />)}
      {!review && geometry.lists?.map((points, index) => <polygon key={index} points={polygonPoints(points)} fill="#d7e1e8" fillOpacity="0.6" stroke="#475467" strokeWidth="1" vectorEffect="non-scaling-stroke" />)}
      {!review && session.points.map((point, index) => <g key={index}><circle cx={point.x} cy={point.y} r={markerRadius} fill="#b6635f" /><text x={point.x} y={point.y} fontSize={markerRadius * 1.6} textAnchor="middle" dominantBaseline="central" fill="#fff">{index + 1}</text></g>)}
      {!review && session.points.length === 2 && <line x1={session.points[0].x} y1={session.points[0].y} x2={session.points[1].x} y2={session.points[1].y} stroke="#b6635f" strokeWidth="2" vectorEffect="non-scaling-stroke" />}
    </svg>
    {geometry.total > PREVIEW_LIMIT && <figcaption className="le-hint">Die Vorschau zeigt die ersten {PREVIEW_LIMIT} von {geometry.total} Formen.</figcaption>}
  </figure>;
}

function proposalOutline(proposal: Proposal): Point[] {
  const { x, y, width, height, rotation } = proposal.rect!;
  const radians = rotation * Math.PI / 180;
  const cos = Math.cos(radians);
  const sin = Math.sin(radians);
  const cx = x + width / 2;
  const cy = y + height / 2;
  return ([[-1, -1], [1, -1], [1, 1], [-1, 1]] as const).map(([sx, sy]) => ({ x: cx + sx * width / 2 * cos - sy * height / 2 * sin, y: cy + sx * width / 2 * sin + sy * height / 2 * cos }));
}

export function FloorplanImportPanel({ open, session, document, disabled, onClose, onApply }: Props) {
  const dialog = useRef<HTMLDialogElement>(null);
  const fileInput = useRef<HTMLInputElement>(null);
  const [refusal, setRefusal] = useState<string[]>([]);

  useEffect(() => {
    const element = dialog.current;
    if (!element) return;
    if (open && !element.open) element.showModal();
    if (!open && element.open) element.close();
  }, [open]);
  useEffect(() => { if (!open) setRefusal([]); }, [open]);

  const accepted = session.proposals.filter((proposal) => proposal.accepted);
  const stats = snapStats(session.proposals);
  const review = session.phase === "review";
  const set = session.set;
  const layers = useMemo(() => {
    const map = new Map<string, number[]>();
    for (const proposal of session.proposals) map.set(proposal.layer, [...(map.get(proposal.layer) ?? []), proposal.id]);
    return [...map.entries()].sort((a, b) => a[0].localeCompare(b[0]));
  }, [session.proposals]);
  const kindsPresent = useMemo(() => PROPOSAL_KINDS.filter((kind) => session.proposals.some((proposal) => proposal.kind === kind)), [session.proposals]);

  // Dry run of "Anwenden": refusal reasons and the reachability of the accepted set (soft dependency on EP-12).
  const dryRun = useMemo(() => (review ? session.planApply(document) : null),
    [review, session.proposals, document]);
  const reachability = useMemo(() => {
    if (!dryRun?.ok) return null;
    const gridSize = dryRun.gridSize ?? document.gridSize;
    if (gridSize.width * gridSize.height > 250_000) return null;
    return analyzeReachability({ gridSize, elements: [...document.elements, ...dryRun.elements] });
  }, [dryRun, document]);
  const reachabilityCounts = useMemo(() => {
    const counts = new Map<string, number>();
    for (const finding of reachability?.findings ?? []) counts.set(finding.code, (counts.get(finding.code) ?? 0) + 1);
    return [...counts.entries()];
  }, [reachability]);

  const diagnostics = session.plan?.diagnostics ?? [];
  const extent = set?.extent ?? null;
  const sizeText = extent ? `Plan misst ${fmt(extent.widthM)} × ${fmt(extent.heightM)} m` : null;
  const statusText = !set ? null : set.extentStatus === "block" ? `Die Planausdehnung muss zwischen ${EXTENT_MIN_M} und ${EXTENT_MAX_M} m je Kante liegen. Bitte den Maßstab ändern.`
    : set.extentStatus === "empty" ? "Keine importierbaren Formen gefunden (alles ignoriert oder keine Rechtecke). Maßstab oder Ebenenregeln prüfen."
    : set.extentStatus === "warn" ? `Mehr als ${EXTENT_WARN_M} m je Kante ist ungewöhnlich für eine Filiale. Bitte den Maßstab prüfen.` : null;

  const apply = async () => {
    const plan = session.planApply(document);
    if (!plan.ok) { setRefusal(plan.reasons); return; }
    const source = session.importSource();
    if (!source) return;
    if (plan.gridSize && !await confirmDialog({ title: `Das Raster wächst von ${document.gridSize.width} × ${document.gridSize.height} auf ${plan.gridSize.width} × ${plan.gridSize.height} m.`, body: "Fortfahren?", confirmLabel: "Fortfahren" })) return;
    setRefusal([]);
    onApply(plan, source);
  };
  const close = () => { session.reset(); onClose(); };
  const setPointFromText = (index: 0 | 1, axis: "x" | "y", value: string) => {
    const current = session.points[index] ?? { x: 0, y: 0 };
    const parsed = Number(value.replace(",", "."));
    if (value.trim() === "" || !Number.isFinite(parsed)) return;
    session.setPoint(index, { ...current, [axis]: parsed });
  };
  const pickPoint = (point: Point) => {
    if (session.points.length >= 2) { session.setPoint(0, point); session.setPoint(1, null); return; }
    session.setPoint(session.points.length === 0 ? 0 : 1, point);
  };

  return <dialog ref={dialog} className="le-fp-dialog" aria-labelledby="le-fp-title" onClose={() => { if (open) close(); }} onCancel={(event) => { event.preventDefault(); close(); }}>
    <div className="le-fp-content">
      <header className="le-fp-head"><h3 id="le-fp-title">{session.source === "repeat" ? "Regalreihe prüfen" : "Grundriss importieren"}</h3><button type="button" onClick={close}>Schließen</button></header>
      {session.source === "plan" && <div className="le-fp-file">
        <label>SVG-Grundriss wählen
          <input ref={fileInput} type="file" accept=".svg,image/svg+xml" disabled={disabled || session.phase === "reading"} onChange={(event) => { void session.openFile(event.target.files?.[0]); if (fileInput.current) fileInput.current.value = ""; }} />
        </label>
        <p className="le-hint">Es wird nur SVG gelesen (höchstens 5 MiB). Die Datei wird im Browser verarbeitet und nicht hochgeladen. PNG und JPEG bleiben als Unterlage verfügbar.</p>
      </div>}
      {session.phase === "reading" && <p role="status">Datei wird gelesen …</p>}
      {session.error && <p className="le-fp-error" role="alert">{session.error}</p>}

      {session.phase === "scale" && session.plan && <section className="le-fp-section" aria-label="Maßstab">
        <h4>1. Maßstab</h4>
        <p><strong>{session.fileName}</strong>: {session.plan.shapes.length} Formen gelesen.</p>
        <fieldset className="le-fp-radios"><legend>Quelle des Maßstabs</legend>
          <label><input type="radio" name="le-fp-scale" checked={session.scaleMode === "declared"} disabled={!session.declared?.ok} onChange={() => session.setScaleMode("declared")} /> {session.declared?.ok ? `Aus der Datei: ${session.plan.root.width} × ${session.plan.root.height}` : "Aus der Datei (nicht verfügbar)"}</label>
          {session.declared && !session.declared.ok && <p className="le-hint">{session.declared.message}</p>}
          <label><input type="radio" name="le-fp-scale" checked={session.scaleMode === "calibrate"} onChange={() => session.setScaleMode("calibrate")} /> Zwei Punkte mit bekanntem Abstand</label>
        </fieldset>
        {session.scaleMode === "calibrate" && <div className="le-fp-calibrate">
          <p className="le-hint">Klicken Sie in der Vorschau zwei Punkte an (sie rasten an Eckpunkten ein) oder geben Sie die Koordinaten ein, und tragen Sie den echten Abstand ein.</p>
          {([0, 1] as const).map((index) => <div className="le-fp-point" key={index}><span>Punkt {index + 1}</span>
            <label>x<input type="number" step="any" aria-label={`Punkt ${index + 1} x`} value={session.points[index]?.x ?? ""} onChange={(event) => setPointFromText(index, "x", event.target.value)} /></label>
            <label>y<input type="number" step="any" aria-label={`Punkt ${index + 1} y`} value={session.points[index]?.y ?? ""} onChange={(event) => setPointFromText(index, "y", event.target.value)} /></label>
          </div>)}
          <label>Abstand in m (0,5 bis 500)<input type="text" inputMode="decimal" aria-label="Abstand in Metern" value={session.distance} onChange={(event) => session.setDistance(event.target.value)} /></label>
          <button type="button" onClick={session.applyCalibration}>Maßstab berechnen</button>
          {session.calibrationError && <p className="le-fp-error" role="alert">{session.calibrationError}</p>}
        </div>}
        <PlanPreview session={session} onPick={session.scaleMode === "calibrate" ? pickPoint : undefined} />
        {session.metersPerUnit !== null && <div className="le-fp-confirm" aria-live="polite">
          {sizeText && <p><strong>{sizeText}</strong></p>}
          {statusText && <p className={set?.extentStatus === "warn" ? "le-hint" : "le-fp-error"} role={set?.extentStatus === "warn" ? undefined : "alert"}>{statusText}</p>}
          <button type="button" className="le-primary" disabled={!set || set.extentStatus === "block" || set.extentStatus === "empty"} onClick={session.confirmScale}>Maßstab und Größe bestätigen</button>
        </div>}
        {diagnostics.length > 0 && <Diagnostics diagnostics={diagnostics} />}
      </section>}

      {review && <section className="le-fp-section" aria-label="Prüfung">
        {session.source === "plan" && <p><strong>{sizeText}</strong> · <button type="button" className="le-link" onClick={session.backToScale}>Maßstab ändern</button></p>}
        <div className="le-fp-options">
          <label>Einrasten<select aria-label="Einrasten" value={String(session.step)} onChange={(event) => session.setStep(Number(event.target.value) as SnapStep)}>{SNAP_STEPS.map((step) => <option key={step} value={String(step)}>{STEP_LABEL(step)}</option>)}</select></label>
          {session.source === "plan" && session.points.length === 2 && <label className="le-inline"><input type="checkbox" checked={session.align} onChange={(event) => session.setAlign(event.target.checked)} /> an Strecke ausrichten</label>}
        </div>
        <p aria-live="polite">Größte Verschiebung {fmt(stats.max, 2)} m, mittlere {fmt(stats.mean, 2)} m{stats.flagged ? `; ${stats.flagged} Formen stark verschoben (SNAP_LARGE)` : ""}. Das Einrasten mit 1 m kann schmale Gänge verschwinden lassen; 0,5 m erhält sie eher.</p>

        {session.source === "plan" && <details className="le-fp-rules"><summary>Ebenenregeln ({session.rules.length})</summary>
          <p className="le-hint">Die erste passende Regel gewinnt (Groß-/Kleinschreibung egal). Ohne Treffer entscheidet die Größe.</p>
          {session.rules.map((rule, index) => <div className="le-fp-rule" key={index}>
            <select aria-label={`Regel ${index + 1} Art`} value={rule.kind} onChange={(event) => session.setRules(session.rules.map((item, at) => at === index ? { ...item, kind: event.target.value as ProposalKind } : item))}>{PROPOSAL_KINDS.map((kind) => <option key={kind} value={kind}>{KIND_LABEL[kind]}</option>)}</select>
            <input aria-label={`Regel ${index + 1} Ausdruck`} value={rule.pattern} onChange={(event) => session.setRules(session.rules.map((item, at) => at === index ? { ...item, pattern: event.target.value } : item))} />
            <button type="button" aria-label={`Regel ${index + 1} entfernen`} onClick={() => session.setRules(session.rules.filter((_, at) => at !== index))}>Entfernen</button>
          </div>)}
          {session.ruleErrors.map((message) => <p className="le-fp-error" role="alert" key={message}>{message}</p>)}
          <div className="le-fp-rule-actions"><button type="button" onClick={() => session.setRules([...session.rules, { kind: "shelf", pattern: "" }])}>Regel hinzufügen</button><button type="button" onClick={session.resetRules}>Standard wiederherstellen</button></div>
        </details>}

        <div className="le-fp-bulk" role="group" aria-label="Sammelaktionen">
          {layers.map(([layer, ids]) => <span key={layer || "(ohne)"} className="le-fp-bulk-row"><span>Ebene „{layer || "ohne Ebene"}“ ({ids.length})</span>
            <button type="button" aria-label={`Ebene ${layer || "ohne Ebene"} annehmen`} onClick={() => session.setAccepted(ids.filter((id) => session.proposals.find((p) => p.id === id)?.rect), true)}>Annehmen</button>
            <button type="button" aria-label={`Ebene ${layer || "ohne Ebene"} ablehnen`} onClick={() => session.setAccepted(ids, false)}>Ablehnen</button></span>)}
          {kindsPresent.map((kind) => <span key={kind} className="le-fp-bulk-row"><span>Art {KIND_LABEL[kind]}</span>
            <button type="button" aria-label={`Alle ${KIND_LABEL[kind]} annehmen`} onClick={() => session.setAccepted(session.proposals.filter((p) => p.kind === kind && p.rect).map((p) => p.id), true)}>Annehmen</button>
            <button type="button" aria-label={`Alle ${KIND_LABEL[kind]} ablehnen`} onClick={() => session.setAccepted(session.proposals.filter((p) => p.kind === kind).map((p) => p.id), false)}>Ablehnen</button></span>)}
        </div>

        <PlanPreview session={session} />

        <div className="le-fp-table" role="region" aria-label="Vorschläge" tabIndex={0}>
          <table><caption>{session.proposals.length} Vorschläge, {accepted.length} angenommen</caption>
            <thead><tr><th scope="col">Annehmen</th><th scope="col">Art</th><th scope="col">Ebene</th><th scope="col">Größe (m)</th><th scope="col">Regel</th><th scope="col">Hinweise</th></tr></thead>
            <tbody>{session.proposals.slice(0, TABLE_LIMIT).map((proposal, index) => <tr key={proposal.id}>
              <td><input type="checkbox" aria-label={`Vorschlag ${index + 1} annehmen`} checked={proposal.accepted} disabled={!proposal.rect || proposal.kind === "ignore"} onChange={(event) => session.setAccepted([proposal.id], event.target.checked)} /></td>
              <td><select aria-label={`Vorschlag ${index + 1} Art`} value={proposal.kind} onChange={(event) => session.setKind(proposal.id, event.target.value as ProposalKind)}>{PROPOSAL_KINDS.map((kind) => <option key={kind} value={kind}>{KIND_LABEL[kind]}</option>)}</select></td>
              <td>{proposal.layer || "–"}</td>
              <td>{proposal.rect ? `${fmt(proposal.rect.width, 2)} × ${fmt(proposal.rect.height, 2)}` : "–"}</td>
              <td><code>{proposal.rule}</code>{proposal.reason ? ` (${REASON_LABEL[proposal.reason] ?? proposal.reason})` : ""}</td>
              <td>{proposal.flags.length ? <span title="Um mehr als einen halben Schritt verschoben">SNAP_LARGE ({fmt(proposal.displacement, 2)} m)</span> : ""}</td>
            </tr>)}</tbody></table>
        </div>
        {session.proposals.length > TABLE_LIMIT && <p className="le-hint">Die Tabelle zeigt die ersten {TABLE_LIMIT} Vorschläge; Sammelaktionen wirken auf alle.</p>}
        {diagnostics.length > 0 && <Diagnostics diagnostics={diagnostics} />}

        {reachability && <section className="le-fp-reach" aria-label="Erreichbarkeit der Auswahl">
          <h4>Erreichbarkeit mit dem aktuellen Layout</h4>
          {!reachability.computed ? <p className="le-hint">Erreichbarkeit nicht berechnet.</p> : reachabilityCounts.length === 0 ? <p>Keine Erreichbarkeitsprobleme.</p>
            : <ul>{reachabilityCounts.map(([code, count]) => <li key={code}>{REACHABILITY_LABEL[code] ?? code}: {count}</li>)}</ul>}
          <p className="le-hint">Vorschau für die Auswahl; ein fehlender Eingang oder fehlende Kassen führen hier zu Hinweisen.</p>
        </section>}

        {(refusal.length > 0 || (dryRun && !dryRun.ok && accepted.length > 0)) && <div className="le-fp-error" role="alert"><p>Anwenden ist nicht möglich:</p><ul>{(refusal.length ? refusal : dryRun && !dryRun.ok ? dryRun.reasons : []).map((reason) => <li key={reason}>{reason}</li>)}</ul></div>}
        <div className="le-fp-actions">
          <button type="button" className="le-primary" disabled={disabled || accepted.length === 0 || !dryRun?.ok} onClick={apply}>Anwenden ({accepted.length})</button>
          <button type="button" onClick={close}>Abbrechen</button>
        </div>
        <p className="le-hint">Kategorie, Meter, Beschriftung, Beacons und Produkte werden nicht gesetzt und müssen danach von Hand ergänzt werden. Nach dem Anwenden ist „Veröffentlichen“ gesperrt, bis ein Entwurf gespeichert wurde.</p>
      </section>}
    </div>
  </dialog>;
}

function Diagnostics({ diagnostics }: { diagnostics: Array<{ code: string; detail: string; count: number }> }) {
  return <details className="le-fp-diagnostics"><summary>Nicht importiert ({diagnostics.reduce((sum, d) => sum + d.count, 0)})</summary>
    <ul>{diagnostics.map((item) => <li key={`${item.code}-${item.detail}`}>{DIAGNOSTIC_LABEL[item.code] ?? item.code}{item.detail ? ` „${item.detail}“` : ""}: {item.count} <code>{item.code}</code></li>)}</ul></details>;
}
