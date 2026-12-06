// Editor chunk groups of the Admin UI build (EP-111, spec admin-ui-bundle-gate). Pure: no file access.
// Without this rule Rollup merges the whole editor core (about 149 KB raw) into one shared chunk. Groups are listed by module
// name on purpose (no glob): a new file under src/editor/ never lands in a group unseen and stays in the natural chunking.
// Order (dependency direction): editor-base is below editor-import and editor-analysis, which must not import each other.
// LayoutEditor.tsx imports every group and stays outside all of them, otherwise a group would import its own importer.
// The tests in src/chunkGroups.test.ts enforce the order from the static imports.

export const EDITOR_GROUPS = {
  "editor-base": [
    "metadata", "selection", "shelfTemplates", "underlay", "underlayAlignment",
    // reachability is imported by FloorplanImportPanel (editor-import) and useReachability (editor-analysis)
    "reachability",
    // planImport is imported by CoveragePanel (editor-analysis); it only needs model
    "planImport"
  ],
  "editor-import": [
    "floorplanApply", "floorplanClassify", "floorplanImport", "floorplanRepeat", "floorplanScale", "floorplanSvg", "floorplanXml",
    "useFloorplanImport", "FloorplanImportPanel", "UnderlayPanel", "RepeatLinePanel"
  ],
  "editor-analysis": [
    "coverage", "coverageView", "useReachability", "useCoverageOverlay", "ReachabilityPanel", "CoveragePanel",
    "useRoutePreview", "RoutePreviewPanel", "routePreviewView"
  ]
};

/**
 * Foundation modules that stay in the natural chunking on purpose: `anchors.ts` (AnchorPrintPage) imports `validation`, which
 * imports `geometry` and `model`, so Rollup already keeps them in a small shared chunk. Listing them in editor-base would make
 * AnchorPrintPage load the whole 41 KB base group (measured +25 KB on its route). They may be imported by every group because
 * they import nothing but each other, so they can never close a chunk cycle.
 */
export const EDITOR_FOUNDATION = ["geometry", "model", "validation"];

/** Higher rank may import lower rank; equal rank across two groups is not allowed. */
export const EDITOR_GROUP_RANK = { "editor-base": 0, "editor-import": 1, "editor-analysis": 1 };

const BY_MODULE = new Map(Object.entries(EDITOR_GROUPS).flatMap(([group, names]) => names.map((name) => [name, group])));

/** manualChunks helper: group name for a listed module of src/editor/, else undefined (natural chunking). */
export function editorChunk(id) {
  const path = id.replace(/\\/g, "/").split("?")[0];
  if (path.includes("/node_modules/")) return undefined;
  const match = /\/src\/editor\/([^/]+)\.(?:ts|tsx)$/.exec(path);
  return match ? BY_MODULE.get(match[1]) : undefined;
}
