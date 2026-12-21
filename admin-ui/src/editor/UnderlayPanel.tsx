import { formatNumber } from "../format";
import { useEffect, useMemo, useRef, useState, type MouseEvent } from "react";
import { ApiClientError, type ApiClient } from "../api/client";
import { alignFromReferences, RESIDUAL_WARN_M, type AlignmentResult } from "./underlayAlignment";
import { calibratedScale, calibrationRotation, prepareUnderlay, type ImagePoint, type LayoutUnderlay } from "./underlay";
import { confirmDialog } from "../ConfirmDialog";

interface Props {
  api: ApiClient;
  storeId: string;
  underlay: LayoutUnderlay | null;
  onChange: (value: LayoutUnderlay | null) => void;
}

interface RefInput { px: string; py: string; gx: string; gy: string }
const emptyRefs = (): RefInput[] => [0, 1, 2].map(() => ({ px: "", py: "", gx: "", gy: "" }));
const FIELD_LABELS = { px: "Bild X (px)", py: "Bild Y (px)", gx: "Rasterposition X (m)", gy: "Rasterposition Y (m)" };
const PREFIX = ["Punkt 1 ", "Punkt 2 ", "Kontrollpunkt "];
const REF_LABELS = ["Referenzpunkt 1", "Referenzpunkt 2", "Kontrollpunkt (optional)"];
const filled = (r: RefInput) => r.px !== "" && r.py !== "" && r.gx !== "" && r.gy !== "";
const toPairs = (refs: RefInput[]) => refs.filter(filled).map((r) => ({ pixel: { x: Number(r.px), y: Number(r.py) }, grid: { x: Number(r.gx), y: Number(r.gy) } }));
const touched = (r: RefInput) => r.px !== "" || r.py !== "" || r.gx !== "" || r.gy !== "";

const value = (raw: string, fallback: number) => raw === "" ? fallback : Number(raw);

export function UnderlayPanel({ api, storeId, underlay, onChange }: Props) {
  const [loading, setLoading] = useState(true);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [points, setPoints] = useState<ImagePoint[]>([]);
  const [meters, setMeters] = useState("");
  const [alignHorizontal, setAlignHorizontal] = useState(false);
  const [mode, setMode] = useState<"distance" | "reference">("distance");
  const [refs, setRefs] = useState<RefInput[]>(emptyRefs);
  const input = useRef<HTMLInputElement>(null);
  const dialog = useRef<HTMLDialogElement>(null);
  const path = `/api/stores/${encodeURIComponent(storeId)}/layout/underlay`;

  useEffect(() => {
    const controller = new AbortController();
    setLoading(true);
    api.get<LayoutUnderlay>(path, { signal: controller.signal })
      .then((result) => { if (!controller.signal.aborted) { onChange(result); setError(null); } })
      .catch((cause: unknown) => {
        if (controller.signal.aborted) return;
        if (cause instanceof ApiClientError && cause.status === 404) onChange(null);
        else setError(cause instanceof Error ? cause.message : "Grundrissbild konnte nicht geladen werden.");
      })
      .finally(() => { if (!controller.signal.aborted) setLoading(false); });
    return () => controller.abort();
  }, [api, path, onChange]);

  async function upload(file: File | undefined) {
    if (!file) return;
    setBusy(true);
    setError(null);
    try {
      const prepared = await prepareUnderlay(file);
      const saved = await api.put<LayoutUnderlay>(path, prepared);
      onChange(saved);
    } catch (cause) {
      // The browser's own decoder message is English.
      setError(cause instanceof DOMException ? "Das Bild konnte nicht gelesen werden. Bitte eine gültige PNG- oder JPEG-Datei wählen." : cause instanceof Error ? cause.message : "Bild konnte nicht hochgeladen werden.");
    } finally {
      setBusy(false);
      if (input.current) input.current.value = "";
    }
  }

  async function save(patch: Partial<LayoutUnderlay>): Promise<boolean> {
    if (!underlay) return false;
    setBusy(true);
    setError(null);
    try {
      onChange(await api.put<LayoutUnderlay>(path, patch));
      return true;
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Ausrichtung konnte nicht gespeichert werden.");
      return false;
    } finally {
      setBusy(false);
    }
  }

  async function remove() {
    if (!underlay) return;
    if (!await confirmDialog({ title: "Grundrissbild dieses Stores entfernen?", confirmLabel: "Entfernen", danger: true })) return;
    setBusy(true);
    try {
      await api.delete(path);
      onChange(null);
      setError(null);
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Grundrissbild konnte nicht entfernt werden.");
    } finally {
      setBusy(false);
    }
  }

  function choosePoint(event: MouseEvent<HTMLImageElement>) {
    if (!underlay) return;
    const bounds = event.currentTarget.getBoundingClientRect();
    const point = {
      x: (event.clientX - bounds.left) / bounds.width * underlay.widthPx,
      y: (event.clientY - bounds.top) / bounds.height * underlay.heightPx,
    };
    setPoints((current) => current.length >= 2 ? [point] : [...current, point]);
  }

  async function calibrate() {
    if (points.length !== 2) { setError("Zwei Punkte im Bild auswählen."); return; }
    try {
      const scaleMPerPx = calibratedScale(points[0], points[1], Number(meters));
      if (!await save({ scaleMPerPx, ...(alignHorizontal ? { rotationDeg: -calibrationRotation(points[0], points[1]) } : {}) })) return;
      dialog.current?.close();
      setPoints([]);
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Kalibrierung fehlgeschlagen.");
    }
  }

  const fit = useMemo<{ result: AlignmentResult | null; message: string | null }>(() => {
    if (!underlay || mode !== "reference" || !filled(refs[0]) || !filled(refs[1])) return { result: null, message: null };
    const pairs = toPairs(refs);
    try { return { result: alignFromReferences(pairs, underlay), message: null }; }
    catch (cause) { return { result: null, message: cause instanceof Error ? cause.message : "Ausrichtung nicht möglich." }; }
  }, [underlay, mode, refs]);

  function setRef(index: number, patch: Partial<RefInput>) {
    setRefs((current) => current.map((r, i) => i === index ? { ...r, ...patch } : r));
  }

  function chooseReference(event: MouseEvent<HTMLImageElement>) {
    if (!underlay) return;
    const bounds = event.currentTarget.getBoundingClientRect();
    const px = String(Math.round((event.clientX - bounds.left) / bounds.width * underlay.widthPx * 10) / 10);
    const py = String(Math.round((event.clientY - bounds.top) / bounds.height * underlay.heightPx * 10) / 10);
    setRefs((current) => {
      const free = current.findIndex((r) => r.px === "" || r.py === "");
      const index = free === -1 ? 0 : free;
      return current.map((r, i) => i === index ? { ...r, px, py } : r);
    });
  }

  async function alignByReferences() {
    if (!underlay) return;
    if (!filled(refs[0]) || !filled(refs[1])) { setError("Zwei Referenzpunkte mit Bild- und Rasterposition eingeben."); return; }
    if (touched(refs[2]) && !filled(refs[2])) { setError("Kontrollpunkt vollständig ausfüllen oder leeren."); return; }
    try {
      const pairs = toPairs(refs);
      const { scaleMPerPx, rotationDeg, offsetXM, offsetYM } = alignFromReferences(pairs, underlay);
      if (!await save({ scaleMPerPx, rotationDeg, offsetXM, offsetYM })) return;
      dialog.current?.close();
      setRefs(emptyRefs());
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Ausrichtung fehlgeschlagen.");
    }
  }

  const residual = fit.result?.residualM ?? null;
  const locked = Boolean(underlay?.locked);

  return <section className="le-underlay-panel" aria-label="Grundrissbild">
    <h2>Grundrissbild</h2>
    <p className="le-hint">PNG/JPEG bis 10 MB. PDF-Seiten zuerst als Bild exportieren. Das Bild bleibt nur im geschützten Layout-Editor.</p>
    <input ref={input} type="file" accept="image/png,image/jpeg" aria-label="Grundrissbild auswählen" onChange={(event) => void upload(event.target.files?.[0])} disabled={busy || underlay?.locked} />
    {loading && <p role="status">Grundrissbild wird geladen …</p>}
    {error && <p role="alert" className="le-underlay-error">{error}</p>}
    {!loading && underlay && <div className="le-underlay-controls">
      <p className="le-hint">{underlay.widthPx} × {underlay.heightPx} Pixel · {underlay.scaleMPerPx ? "kalibriert" : "Maßstab fehlt"}</p>
      <button type="button" onClick={() => { setPoints([]); setMeters(""); setRefs(emptyRefs()); setError(null); dialog.current?.showModal(); }} disabled={busy || underlay.locked}>Mit zwei Punkten kalibrieren</button>
      <label>Deckkraft {Math.round(underlay.opacity * 100)} %<input type="range" min="0" max="1" step="0.05" value={underlay.opacity} disabled={busy || underlay.locked} onChange={(event) => onChange({ ...underlay, opacity: Number(event.target.value) })} onPointerUp={() => void save({ opacity: underlay.opacity })} onKeyUp={() => void save({ opacity: underlay.opacity })} /></label>
      <label>X-Versatz (m)<input type="number" step="0.1" value={underlay.offsetXM} disabled={busy || underlay.locked} onChange={(event) => onChange({ ...underlay, offsetXM: value(event.target.value, underlay.offsetXM) })} onBlur={() => void save({ offsetXM: underlay.offsetXM })} /></label>
      <label>Y-Versatz (m)<input type="number" step="0.1" value={underlay.offsetYM} disabled={busy || underlay.locked} onChange={(event) => onChange({ ...underlay, offsetYM: value(event.target.value, underlay.offsetYM) })} onBlur={() => void save({ offsetYM: underlay.offsetYM })} /></label>
      <label>Drehung (°)<input type="number" step="1" value={underlay.rotationDeg} disabled={busy || underlay.locked} onChange={(event) => onChange({ ...underlay, rotationDeg: value(event.target.value, underlay.rotationDeg) })} onBlur={() => void save({ rotationDeg: underlay.rotationDeg })} /></label>
      <label className="le-underlay-lock"><input type="checkbox" checked={underlay.locked} disabled={busy} onChange={(event) => { const locked = event.target.checked; onChange({ ...underlay, locked }); void save({ locked }); }} /> Ausrichtung sperren</label>
      <button type="button" onClick={() => void remove()} disabled={busy || underlay.locked}>Bild entfernen</button>
    </div>}
    <dialog ref={dialog} className="le-underlay-dialog" aria-label="Bild kalibrieren">
      {underlay && <><h3>Bild kalibrieren</h3>
        <fieldset disabled={locked}><legend>Art der Kalibrierung</legend>
          <label><input type="radio" name="underlay-mode" checked={mode === "distance"} onChange={() => { setMode("distance"); setError(null); }} /> Entfernung</label>
          <label><input type="radio" name="underlay-mode" checked={mode === "reference"} onChange={() => { setMode("reference"); setError(null); }} /> Referenzpunkte</label>
        </fieldset>
        {mode === "distance" ? <p>Zwei Punkte mit bekannter Entfernung im Bild anklicken. Alternativ Koordinaten unten eingeben.</p>
          : <p>Zwei Bildpunkte mit bekannter Rasterposition (Meter, Ursprung oben links) angeben. Die Genauigkeit hängt von diesen Angaben ab.</p>}
        <div className="le-underlay-preview"><img src={`data:${underlay.contentType};base64,${underlay.imageBase64}`} alt="Grundrissbild für die Kalibrierung" onClick={mode === "distance" ? choosePoint : chooseReference} />
          {mode === "distance"
            ? points.map((point, index) => <span key={index} className="le-underlay-marker" style={{ left: `${point.x / underlay.widthPx * 100}%`, top: `${point.y / underlay.heightPx * 100}%` }}>{index + 1}</span>)
            : refs.map((r, index) => r.px !== "" && r.py !== "" && Number.isFinite(Number(r.px)) && Number.isFinite(Number(r.py))
              ? <span key={index} className="le-underlay-marker" style={{ left: `${Number(r.px) / underlay.widthPx * 100}%`, top: `${Number(r.py) / underlay.heightPx * 100}%` }}>{index === 2 ? "K" : index + 1}</span> : null)}
        </div>
        {error && <p role="alert" className="le-underlay-error">{error}</p>}
        {mode === "distance" ? <>
          <p role="status">{points.length} von 2 Punkten gewählt</p>
          {[0, 1].map((index) => <div className="le-underlay-point" key={index}><span>Punkt {index + 1}</span><label>X (px)<input type="number" min="0" max={underlay.widthPx} value={points[index]?.x ?? ""} onChange={(event) => setPoints((current) => { const next = [...current]; next[index] = { x: Number(event.target.value), y: next[index]?.y ?? 0 }; return next; })} /></label><label>Y (px)<input type="number" min="0" max={underlay.heightPx} value={points[index]?.y ?? ""} onChange={(event) => setPoints((current) => { const next = [...current]; next[index] = { x: next[index]?.x ?? 0, y: Number(event.target.value) }; return next; })} /></label></div>)}
          <label>Entfernung (m)<input type="number" min="0.001" step="any" value={meters} onChange={(event) => setMeters(event.target.value)} /></label>
          <label><input type="checkbox" checked={alignHorizontal} onChange={(event) => setAlignHorizontal(event.target.checked)} /> Punktlinie horizontal ausrichten</label>
        </> : <>
          {refs.map((r, index) => <fieldset className="le-underlay-point" key={index} disabled={locked} style={{ gridTemplateColumns: "1fr 1fr", minWidth: 0 }}><legend>{REF_LABELS[index]}</legend>
            {(["px", "py", "gx", "gy"] as const).map((key) => <label key={key}>{PREFIX[index]}{FIELD_LABELS[key]}<input type="number" min="0" max={key === "px" ? underlay.widthPx : key === "py" ? underlay.heightPx : 1000} step="any" value={r[key]} onChange={(event) => setRef(index, { [key]: event.target.value })} /></label>)}
          </fieldset>)}
          <div role="status">
            {fit.message && <p>{fit.message}</p>}
            {residual !== null && <p>Abweichung am Kontrollpunkt: {formatNumber(residual, 2)} m</p>}
            {residual !== null && residual > RESIDUAL_WARN_M && <p className="le-underlay-error">Warnung: Die Abweichung von {formatNumber(residual, 1)} m ist größer als {String(RESIDUAL_WARN_M).replace(".", ",")} m. Speichern ist trotzdem möglich.</p>}
          </div>
        </>}
        <div className="le-underlay-dialog-actions"><button type="button" onClick={() => dialog.current?.close()}>Abbrechen</button>
          {mode === "distance"
            ? <button type="button" className="le-button le-primary" disabled={busy || locked} onClick={() => void calibrate()}>Maßstab speichern</button>
            : <button type="button" className="le-button le-primary" disabled={busy || locked} onClick={() => void alignByReferences()}>Ausrichtung speichern</button>}</div>
      </>}
    </dialog>
  </section>;
}
