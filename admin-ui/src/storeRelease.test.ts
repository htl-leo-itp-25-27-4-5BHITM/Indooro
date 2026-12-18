import assert from "node:assert/strict";
import test from "node:test";
import type { ReadinessFinding } from "./api/readiness";
import { BEACON_COLLAPSE_ABOVE, BEACON_PREVIEW, canCollapseBeacons, releaseBlockers, releaseConfirmText, visibleBeacons } from "./storeRelease";

const finding = (message: string, severity: "BLOCKING" | "WARNING" = "BLOCKING"): ReadinessFinding =>
  ({ severity, code: "X", message, elementId: null, productId: null, layoutCode: null, beaconCode: null });

test("beacons collapse to a preview only when that hides a meaningful number of rows", () => {
  const list = (count: number) => Array.from({ length: count }, (_, index) => index);
  assert.equal(visibleBeacons(list(BEACON_COLLAPSE_ABOVE), false).length, BEACON_COLLAPSE_ABOVE);
  assert.equal(canCollapseBeacons(BEACON_COLLAPSE_ABOVE), false);
  assert.equal(visibleBeacons(list(15), false).length, BEACON_PREVIEW);
  assert.equal(canCollapseBeacons(15), true);
  assert.equal(visibleBeacons(list(15), true).length, 15);
  assert.deepEqual(visibleBeacons(list(15), false), [0, 1, 2, 3, 4]);
});

test("release blockers exist only for a checked layout with blocking findings", () => {
  const base = { layoutId: "layout-1", blockingCount: 2, findings: [finding("Regal fehlt"), finding("Hinweis", "WARNING"), finding("Eingang fehlt")] };
  assert.deepEqual(releaseBlockers(base), { count: 2, messages: ["Regal fehlt", "Eingang fehlt"] });
  assert.equal(releaseBlockers(null), null);
  assert.equal(releaseBlockers({ ...base, blockingCount: 0 }), null);
  assert.equal(releaseBlockers({ ...base, layoutId: null }), null);
});

test("the release confirmation names the blockers and stays plain without them", () => {
  assert.equal(releaseConfirmText("Markt A", null), "Markt A für Kunden freigeben? Der Markt erscheint sofort in der Marktliste.");
  const text = releaseConfirmText("Markt A", { count: 5, messages: ["Eins", "Zwei", "Drei", "Vier", "Fünf"] });
  assert.match(text, /noch 5 blockierende Befunde/);
  assert.match(text, /- Eins\n- Zwei\n- Drei\n- und 2 weitere/);
  assert.doesNotMatch(text, /Vier/);
  assert.match(releaseConfirmText("Markt A", { count: 1, messages: ["Eins"] }), /noch 1 blockierenden Befund:\n- Eins\n\nTrotzdem/);
});
