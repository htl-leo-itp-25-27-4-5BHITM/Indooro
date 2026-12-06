import type { DataOrigin } from "../core/types";

/**
 * Accepted values of `--origin`. Keep in step with `DataOrigin` (src/core/types.ts); a change of the union
 * (for example EP-11) is a compile error here until this list is updated.
 */
export const DATA_ORIGINS = ["real", "synthetic"] as const satisfies readonly DataOrigin[];
export type CliOrigin = (typeof DATA_ORIGINS)[number];
// compile-time exhaustiveness: every DataOrigin must be listed
const _exhaustive: DataOrigin extends CliOrigin ? true : never = true;
void _exhaustive;
