import type { DataOrigin } from "../core/types";

/**
 * Accepted values of `--origin`. Keep in step with `DataOrigin` (src/core/types.ts); a change of the union
 * (for example EP-11) is a compile error here until this list is updated.
 */
export const DATA_ORIGINS = ["real", "synthetic", "simulated", "external", "unknown"] as const satisfies readonly DataOrigin[];
export type CliOrigin = (typeof DATA_ORIGINS)[number];
// compile-time exhaustiveness: every DataOrigin must be listed
const _exhaustive: DataOrigin extends CliOrigin ? true : never = true;
void _exhaustive;

/**
 * Origins whose numbers are never a measurement by the team. `cli.resolved.simulated` is true for exactly these
 * (synthetic generated in the Lab, simulated by an external generator); `external` and `unknown` are not measured
 * either but are not simulator output, so they are labelled by `origin` itself.
 */
export function isSimulatedOrigin(origin: CliOrigin): boolean {
  return origin === "synthetic" || origin === "simulated";
}
