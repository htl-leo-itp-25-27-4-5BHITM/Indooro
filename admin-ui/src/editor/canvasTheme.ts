// Colours of the editor canvas that do not come from the theme: the fill of each element type, and the choice of
// label ink on such a fill. Sheet, grid, outlines, selection and overlays follow the colour theme through the tokens
// `--ind-color-admin-editor-sheet*`, `-grid-line`, `-element-outline`, `-issue-stroke`, `-overlay-*` (design-tokens).

/** Default fill of each element type. A stored colour of an element wins (`elementFill`). */
export const ELEMENT_COLORS = {
  shelf: "#557b8f",
  counter: "#8e6989",
  cooler: "#5a87ac",
  freezer: "#598ca0",
  entrance: "#3b9a81",
  checkout: "#b98049",
  wall: "#667085",
  poi: "#947da6",
  beacon: "#b6635f",
  anchor: "#1f2937"
} as const;

/** Must equal the token `editor-label-on-light-fill`; `canvasTheme.test.ts` compares both. */
export const LABEL_INK = "#0b1a21";

function channel(value: number): number {
  const unit = value / 255;
  return unit <= 0.03928 ? unit / 12.92 : ((unit + 0.055) / 1.055) ** 2.4;
}

/** WCAG relative luminance of a `#rgb`, `#rrggbb` or `#rrggbbaa` colour (alpha ignored); null for anything else. */
export function relativeLuminance(color: string): number | null {
  const match = /^#([\da-f]{3}|[\da-f]{6}|[\da-f]{8})$/i.exec(color);
  if (!match) return null;
  let hex = match[1];
  if (hex.length === 3) hex = [...hex].map((digit) => digit + digit).join("");
  const [r, g, b] = [0, 2, 4].map((offset) => channel(Number.parseInt(hex.slice(offset, offset + 2), 16)));
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

export function contrastRatio(a: string, b: string): number {
  const first = relativeLuminance(a) ?? 0;
  const second = relativeLuminance(b) ?? 0;
  const [lighter, darker] = first >= second ? [first, second] : [second, first];
  return (lighter + 0.05) / (darker + 0.05);
}

/** True when dark ink reads better than white on this fill. Mid-tones fail 4.5:1 with white, so the label ink follows the fill. */
export function labelNeedsDarkInk(fill: string): boolean {
  if (relativeLuminance(fill) === null) return false;
  return contrastRatio(fill, LABEL_INK) > contrastRatio(fill, "#ffffff");
}
