import { useState } from "react";
import type { Point } from "./floorplanSvg";
import type { RepeatOptions } from "./floorplanRepeat";

interface Props {
  disabled?: boolean;
  /** Returns an error message, or null when the review dialog was opened. */
  onStart: (a: Point, b: Point, options: RepeatOptions) => string | null;
}

const parse = (raw: string) => Number(raw.trim().replace(",", "."));

/** "Regal entlang Linie wiederholen": numeric entry in grid metres, usable while tracing a raster underlay. */
export function RepeatLinePanel({ disabled, onStart }: Props) {
  const [values, setValues] = useState({ ax: "", ay: "", bx: "", by: "", length: "2,4", depth: "1", gap: "0" });
  const [error, setError] = useState<string | null>(null);
  const field = (key: keyof typeof values, label: string, hint?: string) =>
    <label>{label}<input type="text" inputMode="decimal" value={values[key]} aria-label={hint ?? label} onChange={(event) => { setValues({ ...values, [key]: event.target.value }); setError(null); }} /></label>;
  const run = () => {
    const numbers = Object.fromEntries(Object.entries(values).map(([key, raw]) => [key, raw.trim() === "" ? NaN : parse(raw)])) as Record<keyof typeof values, number>;
    const failure = onStart({ x: numbers.ax, y: numbers.ay }, { x: numbers.bx, y: numbers.by }, { length: numbers.length, depth: numbers.depth, gap: numbers.gap });
    setError(failure);
  };
  return <section className="le-plan-import le-repeat-panel" aria-label="Regal entlang Linie wiederholen">
    <h2>Regalreihe</h2>
    <p className="le-hint">Regal entlang Linie wiederholen: Anfang und Ende der Reihe in Metern (Raster-Koordinaten, zum Beispiel von einer kalibrierten Unterlage abgelesen).</p>
    <div className="le-number-grid">{field("ax", "A x (m)", "Punkt A x in Metern")}{field("ay", "A y (m)", "Punkt A y in Metern")}{field("bx", "B x (m)", "Punkt B x in Metern")}{field("by", "B y (m)", "Punkt B y in Metern")}</div>
    <div className="le-number-grid">{field("length", "Länge (0,3–10 m)", "Modullänge in Metern")}{field("depth", "Tiefe (0,3–3 m)", "Modultiefe in Metern")}{field("gap", "Abstand (0–2 m)", "Modulabstand in Metern")}</div>
    <button type="button" className="le-button" disabled={disabled} onClick={run}>Reihe berechnen</button>
    {error && <p className="le-fp-error" role="alert">{error}</p>}
  </section>;
}
