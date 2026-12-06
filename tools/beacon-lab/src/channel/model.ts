/**
 * Deterministic part of the generator-side channel model (channel/README.md), TypeScript side.
 * Only the terms the lab models: log-distance path loss with floor distance, obstacle loss by crossing count,
 * the receive decision and integer quantisation. Random terms stay in the generators (own seeded streams).
 * The operations and their order are the ones the generators used before the adoption (golden.test.ts).
 */

export interface PathLossParams {
  p1m_dbm: number;
  path_loss_n: number;
  /** floor distance in metres */
  d0_m: number;
}

/** p1m - 10 n log10(max(d, d0)); d in metres. */
export function meanPathLossRssi(distanceM: number, p: PathLossParams): number {
  return p.p1m_dbm - 10 * p.path_loss_n * Math.log10(Math.max(distanceM, p.d0_m));
}

/** Obstacle model `count`: dB per crossed element times the crossings. The lab has no cap (declared in the README). */
export function obstacleLossDb(crossings: number, p: { shelf_loss_db: number }): number {
  return crossings * p.shelf_loss_db;
}

/** A packet at the sensitivity limit is received. */
export function isReceived(rssiDbm: number, p: { sensitivity_dbm: number }): boolean {
  return rssiDbm >= p.sensitivity_dbm;
}

/** Integer RSSI, round half to even (JavaScript Math.round rounds ties up). Away from ties it equals Math.round. */
export function quantizeRssi(value: number): number {
  const lower = Math.floor(value);
  if (value - lower === 0.5) return lower % 2 === 0 ? lower : lower + 1;
  return Math.round(value);
}
