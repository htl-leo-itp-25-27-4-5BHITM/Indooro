import type { ReadinessReport } from "./api/readiness";

// Pure helpers of the store detail page: how many beacons the first view lists and what the release control says
// while the readiness check still has blocking findings. No React, no clock.

/** More beacons than this collapse to the preview; a collapse that hides only a row or two is not worth a button. */
export const BEACON_COLLAPSE_ABOVE = 7;
export const BEACON_PREVIEW = 5;

/** The rows the first view lists and whether a toggle is offered. */
export function beaconView<T>(beacons: readonly T[], expanded: boolean): { shown: readonly T[]; collapsible: boolean } {
  const collapsible = beacons.length > BEACON_COLLAPSE_ABOVE;
  return { shown: collapsible && !expanded ? beacons.slice(0, BEACON_PREVIEW) : beacons, collapsible };
}

type Checked = Pick<ReadinessReport, "layoutId" | "blockingCount" | "findings">;

/**
 * The readiness report when it has blocking findings, else null (also when the check did not run). The release does not
 * depend on this (specification "The release SHALL NOT depend on the readiness verdict"); it only changes the wording
 * and the weight of the release button.
 */
export function releaseBlockers<T extends Checked>(report: T | null): T | null {
  return report?.layoutId && report.blockingCount > 0 ? report : null;
}

const CONFIRM_LISTED = 3;

/** Text of the release confirmation; names the blockers (the first three, then an ellipsis) when there are any. */
export function releaseConfirmText(storeName: string, blockers: Checked | null): string {
  const base = `${storeName} für Kunden freigeben? Der Store erscheint sofort in der Store-Liste.`;
  if (!blockers) return base;
  const listed = blockers.findings.filter((finding) => finding.severity === "BLOCKING").slice(0, CONFIRM_LISTED).map((finding) => finding.message);
  return `${base}\n\nBlockierende Befunde in der Pilot-Bereitschaft: ${blockers.blockingCount}\n${listed.join("\n")}${blockers.blockingCount > CONFIRM_LISTED ? "\n…" : ""}`;
}
