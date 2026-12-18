import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { ELEMENT_COLORS, LABEL_INK, contrastRatio, labelNeedsDarkInk, relativeLuminance } from "./canvasTheme";

// Reads the token source, so a changed token value is judged by the same rules as the code that uses it.
const tokens = JSON.parse(readFileSync(new URL("../../../design-tokens/tokens.json", import.meta.url), "utf8")) as {
  color: { palette: Record<string, { $value: { hex: string } }>; admin: Record<string, { $value: string; $extensions?: { "indooro.dark"?: { components: number[] } } }> };
};
const hexOf = (components: number[]) => `#${components.map((value) => Math.round(value * 255).toString(16).padStart(2, "0")).join("")}`;
function themed(name: string): { light: string; dark: string } {
  const token = tokens.color.admin[name];
  assert.ok(token, `token ${name} exists`);
  const alias = /^\{color\.palette\.(.+)\}$/.exec(token.$value);
  assert.ok(alias, `${name} aliases a palette colour`);
  const light = tokens.color.palette[alias[1]].$value.hex;
  const dark = token.$extensions?.["indooro.dark"];
  return { light, dark: dark ? hexOf(dark.components) : light };
}

const sheet = themed("editor-sheet");
const outline = themed("editor-element-outline");
const select = themed("editor-handle-stroke");
const issue = themed("editor-issue-stroke");
const overlays = [themed("editor-overlay-danger"), themed("editor-overlay-warning")];

test("the plan sheet is white in the light theme and dark in the dark theme", () => {
  assert.equal(sheet.light, "#ffffff");
  assert.ok((relativeLuminance(sheet.dark) ?? 1) < 0.05, `dark sheet ${sheet.dark} is dark`);
  assert.notEqual(themed("editor-sheet-border").light, themed("editor-sheet-border").dark);
  assert.notEqual(themed("editor-grid-line").light, themed("editor-grid-line").dark);
});

test("label ink and the token agree", () => {
  assert.equal(themed("editor-label-on-light-fill").light, LABEL_INK);
  assert.equal(themed("editor-label-on-dark-fill").light, "#ffffff");
});

test("every element label reaches 4.5:1 with the ink the editor picks", () => {
  for (const [type, fill] of Object.entries(ELEMENT_COLORS)) {
    if (type === "beacon") continue; // a beacon is a dot without a label
    const ink = labelNeedsDarkInk(fill) ? LABEL_INK : "#ffffff";
    assert.ok(contrastRatio(fill, ink) >= 4.5, `${type} ${fill} with ${ink}: ${contrastRatio(fill, ink).toFixed(2)}`);
  }
  assert.equal(labelNeedsDarkInk("not a colour"), false);
  assert.equal(labelNeedsDarkInk("#4CAF50"), true);
  assert.equal(labelNeedsDarkInk("#112233"), false);
});

test("element graphics keep 3:1 against the sheet in both themes", () => {
  for (const theme of ["light", "dark"] as const) {
    for (const [type, fill] of Object.entries(ELEMENT_COLORS)) {
      // The boundary of an element is its fill or, where the fill is as dark as the sheet, its outline.
      const edge = Math.max(contrastRatio(fill, sheet[theme]), contrastRatio(outline[theme], sheet[theme]));
      assert.ok(edge >= 3, `${theme} ${type}: ${edge.toFixed(2)}`);
    }
    for (const [name, color] of [["selection", select], ["issue", issue], ["overlay danger", overlays[0]], ["overlay warning", overlays[1]]] as const) {
      assert.ok(contrastRatio(color[theme], sheet[theme]) >= 3, `${theme} ${name}: ${contrastRatio(color[theme], sheet[theme]).toFixed(2)}`);
    }
  }
  // In the light theme the fill alone carries every element; the white outline only separates neighbours.
  for (const [type, fill] of Object.entries(ELEMENT_COLORS)) assert.ok(contrastRatio(fill, sheet.light) >= 3, `light fill ${type}`);
});

test("the outline of an element differs from the selection stroke in both themes", () => {
  for (const theme of ["light", "dark"] as const) assert.notEqual(outline[theme], select[theme]);
});
