import type { ReadinessFinding, ReadinessReport } from "./api/readiness";

// Pure helpers of the store detail page: how many beacons the first view lists and what the release control says
// while the readiness check still has blocking findings. No React, no clock.

/** More beacons than this collapse to the preview; a collapse that hides only a row or two is not worth a button. */
export const BEACON_COLLAPSE_ABOVE = 7;
export const BEACON_PREVIEW = 5;

export function visibleBeacons<T>(beacons: readonly T[], expanded: boolean): T[] {
  return expanded || beacons.length <= BEACON_COLLAPSE_ABOVE ? [...beacons] : beacons.slice(0, BEACON_PREVIEW);
}

export function canCollapseBeacons(count: number): boolean {
  return count > BEACON_COLLAPSE_ABOVE;
}

export interface ReleaseBlockers { count: number; messages: string[] }

/**
 * Blocking readiness findings of a store, or null when there are none or the check did not run. The release does not
 * depend on this (specification "The release SHALL NOT depend on the readiness verdict"); it only changes the wording
 * and the weight of the release button.
 */
export function releaseBlockers(report: Pick<ReadinessReport, "layoutId" | "blockingCount" | "findings"> | null): ReleaseBlockers | null {
  if (!report || !report.layoutId || report.blockingCount <= 0) return null;
  const messages = report.findings.filter((finding: ReadinessFinding) => finding.severity === "BLOCKING").map((finding) => finding.message);
  return { count: report.blockingCount, messages };
}

export function blockerPhrase(count: number): string {
  return count === 1 ? "1 blockierenden Befund" : `${count} blockierende Befunde`;
}

const CONFIRM_LISTED = 3;

/** Text of the release confirmation; names the blockers when there are any. */
export function releaseConfirmText(storeName: string, blockers: ReleaseBlockers | null): string {
  const base = `${storeName} für Kunden freigeben? Der Markt erscheint sofort in der Marktliste.`;
  if (!blockers) return base;
  const listed = blockers.messages.slice(0, CONFIRM_LISTED).map((message) => `- ${message}`);
  const more = blockers.count - listed.length;
  return [
    base,
    "",
    `Die Pilot-Bereitschaft meldet noch ${blockerPhrase(blockers.count)}:`,
    ...listed,
    ...(more > 0 ? [`- und ${more} weitere`] : []),
    "",
    "Trotzdem freigeben?"
  ].join("\n");
}
