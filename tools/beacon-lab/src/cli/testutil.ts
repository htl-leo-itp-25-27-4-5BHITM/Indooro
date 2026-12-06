/** Test helpers for the CLI: in-memory IO and the committed synthetic samples. */
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import type { CliIo } from "./main";

const SAMPLES = resolve(__dirname, "../../samples");
export const sample = (name: string): string => readFileSync(resolve(SAMPLES, name), "utf8");
export const RECORDING = "synthetic-indooro-recording.jsonl";
export const LAYOUT = "layout-synthetic-testraum.json";
export const NOW = "2026-01-01T00:00:00.000Z";

export interface MemIo extends CliIo {
  files: Map<string, string>;
  out: string[];
  err: string[];
}

export function memIo(files: Record<string, string> = {}): MemIo {
  const map = new Map(Object.entries(files));
  const io: MemIo = {
    files: map,
    out: [],
    err: [],
    readFile: async (p) => {
      const v = map.get(p);
      if (v === undefined) throw new Error(`ENOENT ${p}`);
      return v;
    },
    writeFile: async (p, t) => void map.set(p, t),
    stdout: (t) => void io.out.push(t),
    stderr: (t) => void io.err.push(t),
    now: () => new Date("2030-05-05T05:05:05.000Z"),
  };
  return io;
}

/** Standard file set: recording + layout under short names. */
export function sampleIo(extra: Record<string, string> = {}): MemIo {
  return memIo({ [RECORDING]: sample(RECORDING), [LAYOUT]: sample(LAYOUT), ...extra });
}

export const BASE_ARGS = ["evaluate", "--recording", RECORDING, "--layout", LAYOUT, "--now", NOW];
