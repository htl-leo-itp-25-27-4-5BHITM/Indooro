import assert from "node:assert/strict";
import test from "node:test";
import type { ReadinessFinding } from "./api/readiness";
import { BEACON_COLLAPSE_ABOVE, BEACON_PREVIEW, beaconView, releaseBlockers, releaseConfirmText } from "./storeRelease";

const finding = (message: string, severity: "BLOCKING" | "WARNING" = "BLOCKING"): ReadinessFinding =>
  ({ severity, code: "X", message, elementId: null, productId: null, layoutCode: null, beaconCode: null });

test("beacons collapse to a preview only when that hides a meaningful number of rows", () => {
  const list = (count: number) => Array.from({ length: count }, (_, index) => index);
  assert.deepEqual(beaconView(list(BEACON_COLLAPSE_ABOVE), false), { shown: list(BEACON_COLLAPSE_ABOVE), collapsible: false });
  assert.deepEqual(beaconView(list(15), false), { shown: [0, 1, 2, 3, 4], collapsible: true });
  assert.equal(beaconView(list(15), false).shown.length, BEACON_PREVIEW);
  assert.equal(beaconView(list(15), true).shown.length, 15);
  assert.equal(beaconView(list(15), true).collapsible, true);
});

const checked = (blocking: number, findings: ReadinessFinding[]) => ({ layoutId: "layout-1" as string | null, blockingCount: blocking, findings });

test("release blockers exist only for a checked layout with blocking findings", () => {
  const report = checked(2, [finding("Regal fehlt"), finding("Hinweis", "WARNING"), finding("Eingang fehlt")]);
  assert.equal(releaseBlockers(report), report);
  assert.equal(releaseBlockers(null), null);
  assert.equal(releaseBlockers({ ...report, blockingCount: 0 }), null);
  assert.equal(releaseBlockers({ ...report, layoutId: null }), null);
});

test("the release confirmation names the blockers and stays plain without them", () => {
  assert.equal(releaseConfirmText("Store A", null), "Store A für Kunden freigeben? Der Store erscheint sofort in der Store-Liste.");
  const many = checked(5, ["Eins", "Zwei", "Drei", "Vier", "Fünf"].map((message) => finding(message)));
  const text = releaseConfirmText("Store A", many);
  assert.match(text, /Blockierende Befunde in der Pilot-Bereitschaft: 5\nEins\nZwei\nDrei\n…$/);
  assert.doesNotMatch(text, /Vier/);
  assert.match(releaseConfirmText("Store A", checked(1, [finding("Eins"), finding("Hinweis", "WARNING")])), /Pilot-Bereitschaft: 1\nEins$/);
});
