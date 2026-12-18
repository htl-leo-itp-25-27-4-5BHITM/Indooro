// Coverage profile names and the beacon check codes. Kept apart from readiness.ts so the store page can show them without the finding labels and the Markdown export.

/** Display name of a coverage profile id. Unknown ids are shown as they are. */
export function profileLabel(profile: string): string {
  if (profile === "market") return "Store";
  if (profile === "testroom") return "Testraum";
  return profile;
}

export const READINESS_PROFILE_OPTIONS: readonly { value: string; label: string }[] = [
  { value: "market", label: "Store (Standard)" },
  { value: "testroom", label: "Testraum" }
];

/** Codes of the beacon registry checks (uuid, major/minor, duplicates, layout against registry). */
export const BEACON_CONSISTENCY_CODES: readonly string[] = [
  "BEACON_UUID_ALL_ZERO",
  "BEACON_MAJOR_MINOR_MISSING",
  "BEACON_IDENTITY_DUPLICATE",
  "BEACON_IDENTITY_MISMATCH",
  "LAYOUT_BEACON_NOT_REGISTERED"
];
