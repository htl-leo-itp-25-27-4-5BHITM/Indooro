import { useState } from "react";
import type { LoadedBenchmark } from "../../state/loaded";
import { useLab } from "../../state/LabContext";

/** The benchmark result the page shows: the chosen one, else the most recently imported. */
export function useChosenBenchmark(): { benchmarks: LoadedBenchmark[]; chosen: LoadedBenchmark | null; choose: (id: string) => void } {
  const { benchmarks } = useLab();
  const [id, setId] = useState<string | null>(null);
  const chosen = benchmarks.find((b) => b.id === id) ?? benchmarks[benchmarks.length - 1] ?? null;
  return { benchmarks, chosen, choose: setId };
}
