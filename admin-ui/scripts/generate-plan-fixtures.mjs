#!/usr/bin/env node
/**
 * Writes an SVG floor plan from a layout JSON (round-trip fixtures for the vector import).
 * Usage: node scripts/generate-plan-fixtures.mjs <layout.json> <out.svg>
 *
 * Root width/height are in mm with a matching viewBox (1 user unit = 1 mm). Layers are groups with
 * `inkscape:label`: Regale, Wände, Kassen, Eingang, Kühlung, Tiefkühlung, Theken. Rotated elements become
 * `transform="rotate(deg cx cy)"` rects (rotation clockwise on screen about the centre, like the editor).
 * Beacons, anchors and POIs are not part of a plan and are skipped. No dependencies.
 */
import { readFileSync, writeFileSync } from "node:fs";

const LAYERS = [
  ["Regale", ["shelf"]],
  ["Wände", ["wall"]],
  ["Kassen", ["checkout"]],
  ["Eingang", ["entrance"]],
  ["Kühlung", ["cooler"]],
  ["Tiefkühlung", ["freezer"]],
  ["Theken", ["counter"]],
];
const MM = 1000;
const num = (value) => String(Math.round(value * MM * 1000) / 1000);

export function layoutToSvg(layout) {
  const { width, height } = layout.gridSize;
  const lines = [
    `<?xml version="1.0" encoding="UTF-8"?>`,
    `<svg xmlns="http://www.w3.org/2000/svg" xmlns:inkscape="http://www.inkscape.org/namespaces/inkscape" width="${width * MM}mm" height="${height * MM}mm" viewBox="0 0 ${width * MM} ${height * MM}">`,
  ];
  for (const [layer, types] of LAYERS) {
    const elements = layout.elements.filter((element) => types.includes(element.type) && Number(element.width) > 0 && Number(element.height) > 0);
    if (!elements.length) continue;
    lines.push(`  <g id="${layer}" inkscape:groupmode="layer" inkscape:label="${layer}">`);
    for (const element of elements) {
      const rotation = Number(element.rotation) || 0;
      const cx = element.x + element.width / 2;
      const cy = element.y + element.height / 2;
      const transform = rotation ? ` transform="rotate(${rotation} ${num(cx)} ${num(cy)})"` : "";
      lines.push(`    <rect x="${num(element.x)}" y="${num(element.y)}" width="${num(element.width)}" height="${num(element.height)}"${transform}/>`);
    }
    lines.push(`  </g>`);
  }
  lines.push(`</svg>`, ``);
  return lines.join("\n");
}

const [input, output] = process.argv.slice(2);
if (import.meta.url === `file://${process.argv[1]}`) {
  if (!input || !output) {
    console.error("Usage: node scripts/generate-plan-fixtures.mjs <layout.json> <out.svg>");
    process.exit(2);
  }
  writeFileSync(output, layoutToSvg(JSON.parse(readFileSync(input, "utf8"))));
}
