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
 * Copies of `sources` ready for one `createMany` step: new ids, unlocked, shifted by `shift` metres per axis
 * (clamped as a group so the shape is kept at the border), fresh anchor ids, no product bindings and a free
 * shelf section per category code. Pure: neither the document nor the sources are mutated.
 */
export function prepareCopies(document: LayoutDocument, sources: LayoutElement[], shift: number): PreparedCopies {
  const wanted = new Set(sources.map((element) => element.id));
  const ordered = document.elements.filter((element) => wanted.has(element.id));
  // Sources that are not (or no longer) in the document are still copied, after the ones in document order.
  const extra = sources.filter((element) => !document.elements.some((other) => other.id === element.id));
  const all = [...ordered, ...extra];
  const copyable = all.filter((element) => element.type !== "beacon");
  const skippedBeacons = all.length - copyable.length;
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
