/**
 * Channel profiles (channel/profiles/indooro-channel-profiles.json), GENERATOR side only.
 * Estimator defaults (core/defaults.ts, positioning/*) never read this file (AD-6, tested in model.test.ts).
 * Every profile is simulated: nothing in it is a measurement.
 */
import profileFile from "../../../../channel/profiles/indooro-channel-profiles.json";

export interface ChannelParams {
  p1m_dbm?: number;
  path_loss_n?: number;
  d0_m?: number;
  sigma_shadow_db?: number;
  d_corr_m?: number;
  sigma_fast_db?: number;
  obstacle_model?: string;
  shelf_loss_db?: number;
  max_shelf_loss_db?: number;
  shelf_loss_db_per_m?: number;
  body_loss_db?: number;
  device_offset_db?: number;
  beacon_offset_sigma_db?: number;
  loss_base?: number;
  sensitivity_dbm?: number;
}

export interface ChannelProfile {
  id: string;
  origin: "simulated";
  usedBy: string[];
  sourceClass: "literature" | "external_data" | "assumption";
  reason: string;
  modelledTerms: string[];
  params: ChannelParams;
}

const PROFILES = (profileFile as unknown as { profiles: ChannelProfile[] }).profiles;

export function getProfile(id: string): ChannelProfile {
  const profile = PROFILES.find((p) => p.id === id);
  if (!profile) throw new Error(`Unknown channel profile: ${id}`);
  return profile;
}

/** A numeric parameter of a profile; fails loudly when the profile lacks it. */
export function profileNumber(id: string, name: keyof ChannelParams): number {
  const v = getProfile(id).params[name];
  if (typeof v !== "number") throw new Error(`Channel profile ${id} has no numeric ${name}`);
  return v;
}
