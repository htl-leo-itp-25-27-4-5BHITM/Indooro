import type { FloorPlan } from "../../core/types";
import type { BenchmarkResult } from "../../data/benchmarkResult";
import type { PositionComparison } from "../../data/positionComparison";
import type { RecordingForRun } from "../../data/recordingTruth";
import type { EstimatorDebugStream } from "../../data/estimatorDebug";

/** Files of the benchmark section that live in the app state only (not persisted; they are re-imported from files). */
export interface LoadedBenchmark {
  id: string;
  fileName: string;
  result: BenchmarkResult;
}

/** One inspected run: comparison file, the recording it was paired with (if any) and the layout (if any). */
export interface LoadedRun {
  id: string;
  fileName: string;
  comparison: PositionComparison;
  recording: RecordingForRun | null;
  plan: FloorPlan | null;
  /** the layout document (`gridSize`, `elements`) the aisle segmentation is derived from */
  layout: unknown | null;
  /** layout file name, for the export */
  layoutFileName: string | null;
}

export interface LoadedDebug {
  id: string;
  fileName: string;
  stream: EstimatorDebugStream;
}
