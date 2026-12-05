import { ApiClientError, type ApiClient } from "./client";

// Mirrors ReadinessDtos.java (GET /api/stores/{storeId}/readiness).
export type ReadinessSeverity = "BLOCKING" | "WARNING";
export type ReadinessStatus = "RED" | "YELLOW" | "GREEN";

export interface ReadinessFinding {
  severity: ReadinessSeverity;
  code: string;
  message: string;
  elementId: string | null;
  productId: number | null;
  layoutCode: string | null;
  beaconCode: string | null;
  /** Reachability findings only: where the problem is (metres). Null for all other findings. */
  location?: FindingLocation | null;
}

export interface FindingLocation {
  x: number;
  y: number;
  bounds: { minX: number; minY: number; maxX: number; maxY: number };
  elementIds: string[];
  componentId: string | null;
}

export interface ReachabilitySummary {
  /** False when the reachability analysis did not run; it is then not "no problems". */
  computed: boolean;
  aisleWidthComputed: boolean;
  cellSizeMeters: number;
  componentCount: number;
  referenceComponentIds: string[];
  isolatedRegions: Array<{ id: string; cells: number; bounds: FindingLocation["bounds"]; containsShelves: boolean }>;
}

export interface ReadinessCounts {
  shelves: number;
  entrances: number;
  products: number;
  placedBeacons: number;
  assignedBeacons: number;
  walkableCells: number;
  lowCoverageCells: number;
  /** Global catalog products left out because the store has its own products; 0 when the global catalog was checked. */
  skippedGlobalProducts: number;
}

export interface ReadinessReport {
  storeId: string;
  layoutId: string | null;
  layoutVersionNo: number | null;
  radius: number;
  status: ReadinessStatus;
  blockingCount: number;
  warningCount: number;
  counts: ReadinessCounts;
  findings: ReadinessFinding[];
  /** Coverage profile id the store was checked with ("market" by default). */
  profile: string;
  /** False when no coverage was calculated; the cell counts are then not a result. */
  coverageComputed: boolean;
  /** Rule values of the profile; null when the server did not send them. */
  minBeaconsPerCell: number | null;
  maxLowCoverageShare: number | null;
  /** Null when the server predates the reachability check or no layout is active. */
  reachability?: ReachabilitySummary | null;
}

export const MIN_READINESS_RADIUS = 0.5;
export const MAX_READINESS_RADIUS = 30;

/** radius null: no radius parameter, the server uses the default radius of the store's coverage profile. */
export function readinessPath(storeId: string, radius: number | null = null): string {
  const path = `/api/stores/${encodeURIComponent(storeId)}/readiness`;
  return radius === null ? path : `${path}?radius=${encodeURIComponent(String(radius))}`;
}

const statuses: readonly string[] = ["RED", "YELLOW", "GREEN"];
const severities: readonly string[] = ["BLOCKING", "WARNING"];
// skippedGlobalProducts is read leniently: a server from before that field counts as "none skipped".
const countKeys = ["shelves", "entrances", "products", "placedBeacons", "assignedBeacons", "walkableCells", "lowCoverageCells"] as const;

function isRecord(value: unknown): value is Record<string, unknown> {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function isFinding(value: unknown): value is ReadinessFinding {
  return isRecord(value)
    && typeof value.severity === "string" && severities.includes(value.severity)
    && typeof value.code === "string"
    && typeof value.message === "string";
}

function parseLocation(value: unknown): FindingLocation | null {
  if (!isRecord(value) || typeof value.x !== "number" || typeof value.y !== "number" || !isRecord(value.bounds)) return null;
  const b = value.bounds;
  if (typeof b.minX !== "number" || typeof b.minY !== "number" || typeof b.maxX !== "number" || typeof b.maxY !== "number") return null;
  return {
    x: value.x,
    y: value.y,
    bounds: { minX: b.minX, minY: b.minY, maxX: b.maxX, maxY: b.maxY },
    elementIds: Array.isArray(value.elementIds) ? value.elementIds.filter((id): id is string => typeof id === "string") : [],
    componentId: typeof value.componentId === "string" ? value.componentId : null
  };
}

function parseReachability(value: unknown): ReachabilitySummary | null {
  if (!isRecord(value) || typeof value.computed !== "boolean") return null;
  return {
    computed: value.computed,
    aisleWidthComputed: value.aisleWidthComputed === true,
    cellSizeMeters: typeof value.cellSizeMeters === "number" ? value.cellSizeMeters : 1,
    componentCount: typeof value.componentCount === "number" ? value.componentCount : 0,
    referenceComponentIds: Array.isArray(value.referenceComponentIds) ? value.referenceComponentIds.filter((id): id is string => typeof id === "string") : [],
    isolatedRegions: Array.isArray(value.isolatedRegions) ? value.isolatedRegions as ReachabilitySummary["isolatedRegions"] : []
  };
}

/** Shape check for the server response. Optional id fields are normalized to null when absent. */
export function parseReadinessReport(value: unknown): ReadinessReport {
  if (!isRecord(value) || typeof value.status !== "string" || !statuses.includes(value.status)
    || !isRecord(value.counts) || !Array.isArray(value.findings) || !value.findings.every(isFinding)
    || typeof value.blockingCount !== "number" || typeof value.warningCount !== "number" || typeof value.radius !== "number"
    || !countKeys.every((key) => typeof (value.counts as Record<string, unknown>)[key] === "number")) {
    throw new ApiClientError("invalid-response", null, "Ungültige Antwort der Pilot-Bereitschaftsprüfung.");
  }
  const findings = (value.findings as unknown[]).map((item): ReadinessFinding => {
    const finding = item as Record<string, unknown>;
    return {
      severity: finding.severity as ReadinessSeverity,
      code: finding.code as string,
      message: finding.message as string,
      elementId: typeof finding.elementId === "string" ? finding.elementId : null,
      productId: typeof finding.productId === "number" ? finding.productId : null,
      layoutCode: typeof finding.layoutCode === "string" ? finding.layoutCode : null,
      beaconCode: typeof finding.beaconCode === "string" ? finding.beaconCode : null,
      location: parseLocation(finding.location)
    };
  });
  return {
    storeId: String(value.storeId ?? ""),
    layoutId: typeof value.layoutId === "string" ? value.layoutId : null,
    layoutVersionNo: typeof value.layoutVersionNo === "number" ? value.layoutVersionNo : null,
    radius: value.radius,
    status: value.status as ReadinessStatus,
    blockingCount: value.blockingCount,
    warningCount: value.warningCount,
    counts: {
      ...(value.counts as unknown as ReadinessCounts),
      skippedGlobalProducts: typeof (value.counts as Record<string, unknown>).skippedGlobalProducts === "number"
        ? (value.counts as Record<string, number>).skippedGlobalProducts : 0
    },
    findings,
    profile: typeof value.profile === "string" && value.profile ? value.profile : "market",
    // A server that does not send the flag gets "computed" only when it reported walkable cells.
    coverageComputed: typeof value.coverageComputed === "boolean" ? value.coverageComputed : (value.counts as unknown as ReadinessCounts).walkableCells > 0,
    minBeaconsPerCell: typeof value.minBeaconsPerCell === "number" ? value.minBeaconsPerCell : null,
    maxLowCoverageShare: typeof value.maxLowCoverageShare === "number" ? value.maxLowCoverageShare : null,
    reachability: parseReachability(value.reachability)
  };
}

export async function fetchStoreReadiness(
  api: ApiClient,
  storeId: string,
  radius: number | null = null,
  options: { signal?: AbortSignal } = {}
): Promise<ReadinessReport> {
  const payload = await api.get<unknown>(readinessPath(storeId, radius), { signal: options.signal });
  return parseReadinessReport(payload);
}
