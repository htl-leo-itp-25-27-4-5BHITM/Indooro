export type Size = { raw: number; gzip: number };
export type ManifestChunk = { file: string; isEntry?: boolean; imports?: string[]; dynamicImports?: string[] };
export type Manifest = Record<string, ManifestChunk>;
export type Measured = { initialJS: Size; totalJS: Size; css: Size; routeJS: Record<string, Size>; routeOwnJS: Record<string, Size>; chunkJS: Size & { file: string } };
export const CHUNK_WARN_RAW: number;
export function computeSets(manifest: Manifest): { initial: Set<string>; routes: Record<string, Set<string>> };
export function roundLimit(measured: number): number;
export function measure(manifest: Manifest, sizes: Record<string, Size>): Measured;
export function verdicts(measured: Measured, budgets: Record<string, Size>): { exitCode: 0 | 1; messages: string[]; warnings: string[] };
