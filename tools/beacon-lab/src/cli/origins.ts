
import { DATA_ORIGINS } from "../core/origin";

export { DATA_ORIGINS };
/** Accepted values of `--origin` (the list lives in src/core/origin.ts). */
export type CliOrigin = (typeof DATA_ORIGINS)[number];

/**
 * Origins whose numbers are never a measurement by the team. `cli.resolved.simulated` is true for exactly these
 * (synthetic generated in the Lab, simulated by an external generator); `external` and `unknown` are not measured
 * either but are not simulator output, so they are labelled by `origin` itself.
 */
export function isSimulatedOrigin(origin: CliOrigin): boolean {
  return origin === "synthetic" || origin === "simulated";
}
