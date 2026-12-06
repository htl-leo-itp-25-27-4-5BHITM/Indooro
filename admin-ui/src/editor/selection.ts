import { unionBounds } from "./geometry";
import { clampGroupDelta, newElementIds, type LayoutDocument, type LayoutElement } from "./model";
import { nextAnchorId, shelfMetadata, shelfMetadataChanges } from "./metadata";

export interface PreparedCopies {
  elements: LayoutElement[];
  /** Beacons in the source list: a beacon identity belongs to one placement, so they are never copied. */
  skippedBeacons: number;
}

const round6 = (value: number) => Math.round(value * 1e6) / 1e6;

/**
 * Copies of `sources` (kept in the given order, normally document order; they need not be in the document any more) ready for one `createMany` step: new ids, unlocked, shifted by `shift` metres per axis
 * (clamped as a group so the shape is kept at the border), fresh anchor ids, no product bindings and a free
 * shelf section per category code. Pure: neither the document nor the sources are mutated.
 */
export function prepareCopies(document: LayoutDocument, sources: LayoutElement[], shift: number): PreparedCopies {
  const copyable = sources.filter((element) => element.type !== "beacon");
  const skippedBeacons = sources.length - copyable.length;
  if (!copyable.length) return { elements: [], skippedBeacons };

  const { dx, dy } = clampGroupDelta(unionBounds(copyable), document.gridSize, shift, shift);
  const ids = newElementIds(document, copyable.length);
  const usedSections = new Map<string, Set<number>>();
  const sectionsOf = (code: string) => {
    let used = usedSections.get(code);
    if (!used) {
      used = new Set(document.elements.filter((element) => element.type === "shelf" && shelfMetadata(element).code === code)
        .map((element) => shelfMetadata(element).section).filter((section): section is number => section !== null));
      usedSections.set(code, used);
    }
    return used;
  };

  const anchors = { ...document, elements: [...document.elements] };
  const elements = copyable.map((source, index) => {
    const copy: LayoutElement = { ...structuredClone(source), id: ids[index], locked: false, x: round6(source.x + dx), y: round6(source.y + dy) };
    if (copy.type === "anchor") {
      copy.anchorId = nextAnchorId(anchors);
      anchors.elements.push(copy);
    }
    if (copy.type === "shelf") {
      delete copy.layoutCode;
      delete copy.productPositions;
      const { code } = shelfMetadata(source);
      if (code) {
        const used = sectionsOf(code);
        let section = 1;
        while (used.has(section)) section++;
        used.add(section);
        Object.assign(copy, shelfMetadataChanges(source, { code, section }));
      }
    }
    return copy;
  });
  return { elements, skippedBeacons };
}
