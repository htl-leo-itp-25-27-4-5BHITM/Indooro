import type { Point } from "./geometry";
import { newElementIds, type LayoutDocument, type LayoutElement } from "./model";
import { shelfMetadata, shelfMetadataChanges } from "./metadata";

export type ShelfTemplateId = "gondola" | "wall" | "cooler";

export interface ShelfTemplate {
  id: ShelfTemplateId;
  label: string;
  type: "shelf" | "cooler";
  rows: number;
  /**
   * Editor defaults only. They follow the 3 m sections of existing layouts and are NOT measurements of any store;
   * the operator is expected to edit them.
   */
  defaults: { count: number; length: number; depth: number };
}

export const SHELF_TEMPLATES: readonly ShelfTemplate[] = [
  { id: "gondola", label: "Gondel (zweiseitig)", type: "shelf", rows: 2, defaults: { count: 4, length: 3, depth: 1 } },
  { id: "wall", label: "Wandregal", type: "shelf", rows: 1, defaults: { count: 4, length: 3, depth: 1 } },
  { id: "cooler", label: "Kühlregal", type: "cooler", rows: 1, defaults: { count: 4, length: 3, depth: 1 } },
];

export interface ShelfTemplateParams {
  id: ShelfTemplateId;
  count: number;
  length: number;
  depth: number;
  orientation: "horizontal" | "vertical";
  /** Category code, empty for none. */
  code: string;
  firstSection: number | null;
}

export type ShelfRowResult = { ok: true; elements: LayoutElement[] } | { ok: false; error: string };

export const MAX_TEMPLATE_ELEMENTS = 60;
const CODE_PATTERN = /^[1-9]\d{0,3}$/;
const MAX_SECTION = 999;
const round6 = (value: number) => Math.round(value * 1e6) / 1e6;

/** Builds the modules of one template insertion centred on `center` (layout units). Pure, ids are random. */
export function buildShelfRow(document: LayoutDocument, params: ShelfTemplateParams, center: Point): ShelfRowResult {
  const template = SHELF_TEMPLATES.find((item) => item.id === params.id);
  if (!template) return { ok: false, error: "Unbekannte Vorlage." };
  const { count, length, depth } = params;
  const code = params.code.trim();
  if (!Number.isInteger(count) || count < 1) return { ok: false, error: "Die Anzahl der Module muss eine ganze Zahl ab 1 sein." };
  if (count * template.rows > MAX_TEMPLATE_ELEMENTS) return { ok: false, error: `Höchstens ${MAX_TEMPLATE_ELEMENTS} Elemente pro Einfügen (hier ${count * template.rows}).` };
  if (!Number.isFinite(length) || length < 0.5 || length > 10) return { ok: false, error: "Die Modullänge muss zwischen 0,5 und 10 m liegen." };
  if (!Number.isFinite(depth) || depth < 0.5 || depth > 3) return { ok: false, error: "Die Tiefe muss zwischen 0,5 und 3 m liegen." };
  if (code && !CODE_PATTERN.test(code)) return { ok: false, error: "Der Kategoriecode muss aus 1 bis 4 Ziffern bestehen und darf nicht mit 0 beginnen." };
  if (params.firstSection !== null && (!Number.isInteger(params.firstSection) || params.firstSection < 1 || params.firstSection > MAX_SECTION)) {
    return { ok: false, error: `Der erste Abschnitt muss eine ganze Zahl von 1 bis ${MAX_SECTION} sein.` };
  }

  const horizontal = params.orientation !== "vertical";
  const footprintWidth = horizontal ? count * length : template.rows * depth;
  const footprintHeight = horizontal ? template.rows * depth : count * length;
  if (footprintWidth > document.gridSize.width + 1e-9 || footprintHeight > document.gridSize.height + 1e-9) {
    return { ok: false, error: "Die Reihe passt nicht in das Layout. Weniger Module, kürzere Module oder ein größeres Raster wählen." };
  }
  const x0 = round6(Math.min(Math.max(Math.round(center.x - footprintWidth / 2), 0), document.gridSize.width - footprintWidth));
  const y0 = round6(Math.min(Math.max(Math.round(center.y - footprintHeight / 2), 0), document.gridSize.height - footprintHeight));

  const numbered = template.type === "shelf" && code !== "";
  const used = new Set(numbered
    ? document.elements.filter((element) => element.type === "shelf" && shelfMetadata(element).code === code)
      .map((element) => shelfMetadata(element).section).filter((section): section is number => section !== null)
    : []);
  let previous = (params.firstSection ?? 1) - 1;
  const ids = newElementIds(document, count * template.rows);
  const elements: LayoutElement[] = [];
  for (let row = 0; row < template.rows; row++) {
    for (let index = 0; index < count; index++) {
      const element: LayoutElement = {
        id: ids[elements.length], type: template.type,
        x: round6(horizontal ? x0 + index * length : x0 + row * depth),
        y: round6(horizontal ? y0 + row * depth : y0 + index * length),
        width: horizontal ? length : depth, height: horizontal ? depth : length,
        rotation: 0, accessAngle: 90,
      };
      if (numbered) {
        let section = previous + 1;
        while (used.has(section)) section++;
        if (section > MAX_SECTION) return { ok: false, error: `Abschnitte über ${MAX_SECTION} sind nicht möglich. Anderen Code oder ersten Abschnitt wählen.` };
        used.add(section);
        previous = section;
        Object.assign(element, shelfMetadataChanges(element, { code, section }));
      }
      elements.push(element);
    }
  }
  return { ok: true, elements };
}
