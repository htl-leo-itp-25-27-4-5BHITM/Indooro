import { ApiClientError } from "./api/client";
import {
  MAX_READINESS_RADIUS,
  MIN_READINESS_RADIUS,
  type ReadinessCounts,
  type ReadinessFinding,
  type ReadinessReport,
  type ReadinessStatus
} from "./api/readiness";
import { describeError, formatMetres, formatNumber, formatShare, localizeDecimals } from "./PageState";
import { findingLabel, isKnownFindingCode } from "./findingCodes";

const plain = (text: string): string => text.replace(/\u00a0/g, " ");

// Pure readiness helpers. No React and no clock access here: the caller passes the date for exports.

export function statusLabel(status: ReadinessStatus): string {
  if (status === "RED") return "Nicht bereit";
  if (status === "YELLOW") return "Bereit mit Hinweisen";
  return "Bereit";
}

export function statusColorName(status: ReadinessStatus): string {
  if (status === "RED") return "Rot";
  if (status === "YELLOW") return "Gelb";
  return "Grün";
}

export function groupFindings(findings: readonly ReadinessFinding[]): { blocking: ReadinessFinding[]; warnings: ReadinessFinding[] } {
  return {
    blocking: findings.filter((finding) => finding.severity === "BLOCKING"),
    warnings: findings.filter((finding) => finding.severity === "WARNING")
  };
}

/** Codes of the reachability checks (shown under "Erreichbarkeit"). */
export const REACHABILITY_CODES: readonly string[] = [
  "SHELF_UNREACHABLE",
  "SHELF_ACCESS_BLOCKED",
  "WALKABLE_DISCONNECTED",
  "ENTRANCE_NOT_CONNECTED",
  "CHECKOUT_NOT_CONNECTED",
  "AISLE_TOO_NARROW",
  "REACHABILITY_NOT_COMPUTED"
];

export const isReachabilityFinding = (finding: Pick<ReadinessFinding, "code">): boolean => REACHABILITY_CODES.includes(finding.code);

/** "x ≈ 12,5 m, y ≈ 8,5 m", or null without a location. */
export function locationText(finding: Pick<ReadinessFinding, "location">): string | null {
  if (!finding.location) return null;
  return `x ≈ ${formatMetres(finding.location.x)}, y ≈ ${formatMetres(finding.location.y)}`;
}

/** Reachability line of a report. States "nicht berechnet" instead of "keine Probleme" when nothing was analysed. */
export function reachabilitySummaryText(report: Pick<ReadinessReport, "findings" | "reachability">): string {
  if (report.reachability && !report.reachability.computed) return "Erreichbarkeit nicht berechnet";
  if (!report.reachability) return "Erreichbarkeit nicht geprüft";
  const issues = report.findings.filter(isReachabilityFinding).length;
  return issues === 0 ? "Keine Erreichbarkeitsprobleme" : `${issues} Erreichbarkeitshinweis${issues === 1 ? "" : "e"}`;
}

/** Codes of the beacon registry checks (uuid, major/minor, duplicates, layout against registry). */
export const BEACON_CONSISTENCY_CODES: readonly string[] = [
  "BEACON_UUID_ALL_ZERO",
  "BEACON_MAJOR_MINOR_MISSING",
  "BEACON_IDENTITY_DUPLICATE",
  "BEACON_IDENTITY_MISMATCH",
  "LAYOUT_BEACON_NOT_REGISTERED"
];

export function beaconConsistencyFindings(findings: readonly ReadinessFinding[]): ReadinessFinding[] {
  return findings.filter((finding) => BEACON_CONSISTENCY_CODES.includes(finding.code));
}

/**
 * One line on whether registered beacons and layout beacons agree. It says "nothing to compare" instead of
 * "consistent" when the store has no beacons at all.
 */
export function beaconConsistencyText(report: Pick<ReadinessReport, "counts" | "findings">): string {
  const issues = beaconConsistencyFindings(report.findings).length;
  if (issues > 0) return `${issues} Abweichung${issues === 1 ? "" : "en"} zwischen Registrierung und Layout`;
  if (report.counts.placedBeacons === 0 && report.counts.assignedBeacons === 0) return "Keine Beacons zum Vergleichen";
  return "Registrierung und Layout stimmen überein";
}

export function formatRadius(radius: number): string {
  return formatNumber(radius, { min: 0, max: 2 });
}

/**
 * State of the radius field on the readiness page. The first request carries no radius, so the server
 * answers with the default radius of the store's coverage profile and the field shows it. A value typed by
 * the user wins until the profile of a later report differs; then the field falls back to the profile default.
 */
export interface RadiusFieldState {
  /** Text in the input. */
  input: string;
  /** Radius sent to the server; null asks for the default radius of the store's profile. */
  radius: number | null;
  /** True once the user changed the input or applied a radius. */
  touched: boolean;
  /** Profile of the last report; null before the first one. */
  profile: string | null;
}

export const INITIAL_RADIUS_FIELD: RadiusFieldState = { input: "", radius: null, touched: false, profile: null };

function radiusInputText(radius: number): string {
  return Number.isInteger(radius) ? radius.toFixed(1) : String(radius);
}

export function radiusFieldTyped(state: RadiusFieldState, input: string): RadiusFieldState {
  return { ...state, input, touched: true };
}

export function radiusFieldApplied(state: RadiusFieldState, radius: number): RadiusFieldState {
  return { ...state, input: radiusInputText(radius), radius, touched: true };
}

/** Applies a report that was requested with state.radius. */
export function radiusFieldAfterReport(state: RadiusFieldState, report: Pick<ReadinessReport, "radius" | "profile">): RadiusFieldState {
  const profileChanged = state.profile !== null && state.profile !== report.profile;
  const requestedDefault = state.radius === null;
  // After a profile change with an explicit radius the radius resets to null, which requests a new report that sets the input.
  const touched = profileChanged ? false : state.touched;
  const showDefault = !touched && requestedDefault;
  return {
    input: showDefault ? radiusInputText(report.radius) : state.input,
    radius: profileChanged ? null : state.radius,
    touched,
    profile: report.profile
  };
}

/** Accepts "8", "8.0" or "8,0"; the radius must be inside the server-side range 0.5 to 30. */
export function parseRadiusInput(raw: string): { radius: number } | { error: string } {
  const normalized = raw.trim().replace(",", ".");
  if (!/^\d+(\.\d+)?$/.test(normalized)) return { error: "Bitte eine Zahl eingeben, z. B. 8,0." };
  const radius = Number(normalized);
  if (radius < MIN_READINESS_RADIUS || radius > MAX_READINESS_RADIUS) {
    return { error: "Der Radius muss zwischen 0,5 und 30 Metern liegen." };
  }
  return { radius };
}

/** Coverage is the share of walkable cells with fewer than three placed beacons within the radius. */
export function coverageText(counts: Pick<ReadinessCounts, "walkableCells" | "lowCoverageCells">): string {
  if (counts.walkableCells <= 0) return "Keine begehbaren Zellen";
  // One decimal place: 563 of 564 cells must not read as 100 %.
  const share = formatShare(counts.lowCoverageCells / counts.walkableCells);
  return `${formatNumber(counts.lowCoverageCells)} von ${formatNumber(counts.walkableCells)} begehbaren Zellen unter 3 Beacons (${share})`;
}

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

/** The rule the coverage was measured against, or null when the server did not send its values. */
export function ruleText(report: Pick<ReadinessReport, "radius" | "minBeaconsPerCell" | "maxLowCoverageShare">): string | null {
  if (report.minBeaconsPerCell === null || report.maxLowCoverageShare === null) return null;
  return `mindestens ${report.minBeaconsPerCell} Beacons im Radius ${formatRadius(report.radius)}\u00a0m, höchstens ${formatShare(report.maxLowCoverageShare)} der begehbaren Zellen darunter`;
}

/** Coverage line of a report. States "nicht berechnet" instead of a share when nothing was calculated. */
export function coverageSummary(report: Pick<ReadinessReport, "counts" | "coverageComputed">): string {
  return report.coverageComputed ? coverageText(report.counts) : "Abdeckung nicht berechnet";
}

export function describeReadinessError(error: unknown): { kind: "forbidden" | "unauthorized" | "retryable"; title: string; message: string } {
  if (error instanceof ApiClientError && error.kind === "forbidden") {
    return { kind: "forbidden", title: "Zugriff verweigert", message: "Für diesen Store fehlt Ihnen die Berechtigung." };
  }
  if (error instanceof ApiClientError && error.kind === "unauthorized") {
    return { kind: "unauthorized", title: "Sitzung abgelaufen", message: describeError(error) };
  }
  const message = error instanceof ApiClientError ? error.message : "Die Prüfung konnte nicht geladen werden.";
  return { kind: "retryable", title: "Pilot-Bereitschaft konnte nicht geladen werden", message };
}

/** The backend message with decimal commas and the label of the coverage profile used in the UI. */
export function findingMessage(finding: Pick<ReadinessFinding, "message">): string {
  return localizeDecimals(finding.message).replace(/\bProfil market\b/, `Profil ${profileLabel("market")}`);
}

function findingReferences(finding: ReadinessFinding): string {
  return [
    finding.elementId ? `Element ${finding.elementId}` : null,
    finding.productId != null ? `Produkt ${finding.productId}` : null,
    finding.layoutCode ? `Layout-Code ${finding.layoutCode}` : null,
    finding.beaconCode ? `Beacon ${finding.beaconCode}` : null
  ].filter(Boolean).join(" · ");
}

function findingLine(finding: ReadinessFinding): string {
  const references = [findingReferences(finding), locationText(finding)].filter(Boolean).join(" · ");
  return `- [ ] ${isKnownFindingCode(finding.code) ? `${findingLabel(finding.code)} (\`${finding.code}\`)` : `\`${finding.code}\``}: ${plain(findingMessage(finding))}${references ? ` (${plain(references)})` : ""}`;
}

export function readinessToMarkdown(report: ReadinessReport, options: { storeName: string; checkedOn: string }): string {
  const { blocking, warnings } = groupFindings(report.findings);
  const reachability = report.findings.filter(isReachabilityFinding);
  const { counts } = report;
  const layout = report.layoutVersionNo != null ? `Version ${report.layoutVersionNo}` : "kein aktives Layout";
  const lines = [
    `# Pilot-Bereitschaft: ${options.storeName}`,
    "",
    `Stand: ${options.checkedOn}`,
    `Ampel: ${statusLabel(report.status)} (${statusColorName(report.status)})`,
    `Layout: ${layout}`,
    `Abdeckungsprofil: ${profileLabel(report.profile)}`,
    ...(ruleText(report) ? [`Abdeckungsregel: ${ruleText(report)}`] : []),
    `Beacon-Radius: ${formatRadius(report.radius)} m`,
    `Blockierend: ${blocking.length}`,
    `Warnungen: ${warnings.length}`,
    "",
    "## Zähler",
    `- Regale: ${counts.shelves}`,
    `- Eingänge: ${counts.entrances}`,
    `- Produkte: ${counts.products}`,
    ...(counts.skippedGlobalProducts > 0 ? [`- Globale Produkte nicht geprüft: ${counts.skippedGlobalProducts}`] : []),
    `- Beacons platziert: ${counts.placedBeacons}`,
    `- Beacons zugewiesen: ${counts.assignedBeacons}`,
    `- Beacon-Registrierung: ${beaconConsistencyText(report)}`,
    `- Abdeckung: ${coverageSummary(report)}`,
    `- Erreichbarkeit: ${reachabilitySummaryText(report)}`,
    "",
    `## Blockierend (${blocking.length})`,
    ...(blocking.length ? blocking.map(findingLine) : ["Keine blockierenden Punkte."]),
    "",
    `## Warnungen (${warnings.length})`,
    ...(warnings.length ? warnings.map(findingLine) : ["Keine Warnungen."]),
    "",
    `## Erreichbarkeit (${reachability.length})`,
    ...(reachability.length ? reachability.map(findingLine) : [reachabilitySummaryText(report)]),
    ""
  ];
  return plain(lines.join("\n"));
}
