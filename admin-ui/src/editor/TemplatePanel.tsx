import { useState } from "react";
import { SHELF_TEMPLATES, type ShelfTemplateId, type ShelfTemplateParams } from "./shelfTemplates";

interface Props {
  disabled?: boolean;
  /** Returns a German error message, or null when the modules were inserted. */
  onInsert: (params: ShelfTemplateParams) => string | null;
}

const parse = (raw: string) => raw.trim() === "" ? NaN : Number(raw.trim().replace(",", "."));

/** "Regalreihen": parameterised shelf rows inserted at the centre of the view as one undoable step. */
export function TemplatePanel({ disabled, onInsert }: Props) {
  const [id, setId] = useState<ShelfTemplateId>("wall");
  const defaults = SHELF_TEMPLATES.find((item) => item.id === id)!.defaults;
  const [count, setCount] = useState(String(defaults.count));
  const [length, setLength] = useState(String(defaults.length));
  const [depth, setDepth] = useState(String(defaults.depth));
  const [orientation, setOrientation] = useState<"horizontal" | "vertical">("horizontal");
  const [code, setCode] = useState("");
  const [first, setFirst] = useState("");
  const [error, setError] = useState<string | null>(null);
  const edit = (setter: (value: string) => void) => (event: { target: { value: string } }) => { setter(event.target.value); setError(null); };
  const insert = () => {
    const failure = onInsert({ id, count: parse(count), length: parse(length), depth: parse(depth), orientation, code: code.trim(), firstSection: first.trim() === "" ? null : parse(first) });
    setError(failure);
  };
  return <section className="le-plan-import le-template-panel" aria-label="Regalreihen einfügen">
    <h2>Regalreihen</h2>
    <p className="le-hint">Fügt nummerierte Regalmodule in der Mitte der Ansicht ein. Die Vorgaben sind Editor-Standardwerte, keine Messwerte eines Marktes.</p>
    <label>Vorlage<select value={id} onChange={(event) => { setId(event.target.value as ShelfTemplateId); setError(null); }}>{SHELF_TEMPLATES.map((item) => <option key={item.id} value={item.id}>{item.label}</option>)}</select></label>
    <div className="le-number-grid">
      <label>Module je Reihe<input type="text" inputMode="numeric" value={count} onChange={edit(setCount)} /></label>
      <label>Modullänge (0,5–10 m)<input type="text" inputMode="decimal" value={length} onChange={edit(setLength)} /></label>
      <label>Tiefe (0,5–3 m)<input type="text" inputMode="decimal" value={depth} onChange={edit(setDepth)} /></label>
      <label>Ausrichtung<select value={orientation} onChange={(event) => { setOrientation(event.target.value as "horizontal" | "vertical"); setError(null); }}><option value="horizontal">Horizontal</option><option value="vertical">Vertikal</option></select></label>
      <label>Kategorie-Code (optional)<input type="text" inputMode="numeric" maxLength={8} value={code} placeholder="z. B. 510" onChange={edit(setCode)} /></label>
      <label>Erste Nummer (optional)<input type="text" inputMode="numeric" value={first} onChange={edit(setFirst)} /></label>
    </div>
    <button type="button" className="le-button" disabled={disabled} aria-describedby={error ? "le-template-error" : undefined} onClick={insert}>Einfügen</button>
    {error && <p id="le-template-error" className="le-fp-error" role="status">{error}</p>}
  </section>;
}
