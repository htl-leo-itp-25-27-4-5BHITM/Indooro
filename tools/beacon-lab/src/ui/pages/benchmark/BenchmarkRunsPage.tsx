import { useState } from "react";
import { originLabel } from "../../../core/origin";
import type { DataIssue } from "../../../core/types";
import { downloadText } from "../../../data/export";
import { floorPlanFromIndooroLayout } from "../../../data/layout";
import { runBaseName, parseRecordingForRun, type RecordingForRun } from "../../../data/recordingTruth";
import { pairRun } from "../../../data/runPairing";
import { Button, Callout, Card, EmptyState, FileDrop, IssueList, PageHeader, ProvenanceBadge, Select, Field } from "../../components";
import { LineChart } from "../../charts";
import { useLab } from "../../state/LabContext";
import type { LoadedRun } from "../../state/loaded";
import { readFileText } from "../workflow/files";
import { ROLE_CALLOUT, formatValue } from "./metrics";
import { buildErrorSeries, buildRunCsv, buildRunJson, buildTruthSpeed, countFailures, describeSource, summarizeRun } from "./runData";

interface Classified {
  comparisons: { name: string; text: string }[];
  recordings: { name: string; text: string }[];
  layouts: { name: string; text: string }[];
}

/** `*.jsonl` is a recording, `*.layout.json` a layout, any other `.json` a comparison file. */
function classify(files: { name: string; text: string }[]): Classified {
  const out: Classified = { comparisons: [], recordings: [], layouts: [] };
  for (const f of files) {
    if (f.name.endsWith(".jsonl")) out.recordings.push(f);
    else if (f.name.endsWith(".layout.json")) out.layouts.push(f);
    else out.comparisons.push(f);
  }
  return out;
}

const th = "px-3 py-2 text-left text-xs font-semibold text-muted";
const td = "tabular px-3 py-2";

/** Per-run inspection: comparison file (`indooro-position-comparison/1` or `/2`) with its recording and layout. */
export function BenchmarkRunsPage() {
  const lab = useLab();
  const [issues, setIssues] = useState<{ fileName: string; issues: DataIssue[] }[]>([]);
  const [busy, setBusy] = useState(false);
  const [chosenId, setChosenId] = useState<string | null>(null);
  const run = lab.runFiles.find((r) => r.id === chosenId) ?? lab.runFiles[lab.runFiles.length - 1] ?? null;

  const onFiles = async (files: File[]) => {
    setBusy(true);
    const read = await Promise.all(files.map(async (f) => ({ name: f.name, text: await readFileText(f) })));
    const { comparisons, recordings, layouts } = classify(read);
    const reports: { fileName: string; issues: DataIssue[] }[] = [];
    let recording: RecordingForRun | null = null;
    for (const r of recordings) {
      const parsed = parseRecordingForRun(r.text, r.name);
      if (parsed.ok && parsed.recording) recording ??= parsed.recording;
      else reports.push({ fileName: r.name, issues: parsed.issues });
    }
    let plan: LoadedRun["plan"] = null;
    let layoutFileName: string | null = null;
    for (const l of layouts) {
      try {
        const parsed = floorPlanFromIndooroLayout(JSON.parse(l.text), l.name);
        if (parsed.issues.some((i) => i.severity === "error")) reports.push({ fileName: l.name, issues: parsed.issues });
        else {
          plan ??= parsed.plan;
          layoutFileName ??= l.name;
        }
      } catch {
        reports.push({ fileName: l.name, issues: [{ severity: "error", code: "layout-invalid", message: "Das Layout ist kein gültiges JSON." }] });
      }
    }
    for (const c of comparisons) {
      const base = runBaseName(c.name);
      const paired = pairRun(c.text, recording);
      if (paired.ok && paired.comparison) {
        const note: DataIssue[] = [];
        if (recording && base && runBaseName(recording.name) !== base) {
          note.push({ severity: "info", code: "pair-by-hash", message: `Aufnahme „${recording.name}“ und Vergleichsdatei „${c.name}“ haben verschiedene Basisnamen; die Zuordnung beruht auf dem SHA-256.` });
        }
        const id = lab.addRunFile({ fileName: c.name, comparison: paired.comparison, recording, plan, layoutFileName });
        setChosenId(id);
        if (paired.issues.length + note.length > 0) reports.push({ fileName: c.name, issues: [...paired.issues, ...note] });
      } else {
        reports.push({ fileName: c.name, issues: paired.issues });
      }
    }
    setIssues(reports);
    setBusy(false);
  };

  const comparison = run?.comparison ?? null;
  const dataset = comparison && comparison.dataOrigin === "external" && run?.recording?.source && typeof run.recording.source.datasetId === "string" ? run.recording.source.datasetId : null;
  const exportInput = run && comparison ? { fileName: run.fileName, comparison, source: run.recording?.source ?? null, recordingName: run.recording?.name ?? null, recordingSha256: run.recording?.sha256 ?? comparison.recordingSha256 } : null;
  const summary = comparison ? summarizeRun(comparison) : [];
  const failures = comparison ? countFailures(comparison) : {};
  const originText = comparison ? originLabel(comparison.dataOrigin, dataset) : "";

  return (
    <div className="space-y-6" data-testid="benchmark-runs">
      <PageHeader
        title="Einzelläufe prüfen"
        breadcrumbs={["Benchmark"]}
        origin={comparison?.dataOrigin}
        description="Eine Vergleichsdatei (indooro-position-comparison/1 oder /2) zusammen mit ihrer Aufnahme und ihrem Layout prüfen: Fehler über die Zeit je Strategie."
      />
      <Callout tone="info" title="Rolle des Labs">
        {ROLE_CALLOUT}
      </Callout>

      <Card title="Dateien importieren" subtitle="Vergleichsdatei (.json) zusammen mit der Aufnahme (.jsonl) und dem Layout (.layout.json) wählen. Die Aufnahme muss den SHA-256 haben, den die Vergleichsdatei nennt.">
        <FileDrop accept=".json,.jsonl" onFiles={(f) => void onFiles(f)} disabled={busy}>
          Vergleichsdatei, Aufnahme und Layout hierher ziehen
        </FileDrop>
        {issues.map((r) => (
          <div key={r.fileName} className="mt-4" data-testid="runs-import-issues">
            <p className="mb-1 text-sm font-semibold">{r.fileName}</p>
            <IssueList issues={r.issues} />
          </div>
        ))}
        {lab.runFiles.length > 1 && (
          <div className="mt-4 max-w-md">
            <Field label="Lauf">
              <Select id="run-file" value={run?.id ?? ""} onChange={(e) => setChosenId(e.target.value)}>
                {lab.runFiles.map((r) => (
                  <option key={r.id} value={r.id}>
                    {r.fileName}
                  </option>
                ))}
              </Select>
            </Field>
          </div>
        )}
      </Card>

      {!run || !comparison ? (
        <EmptyState title="Noch kein Lauf geladen" description="Beispiel: samples/position-comparison-v2-sample.comparison.json zusammen mit der gleichnamigen .jsonl und .layout.json." />
      ) : (
        <>
          <Callout tone={comparison.dataOrigin === "real" ? "info" : "synthetic"} title={`Herkunft: ${originText}`}>
            <div className="flex flex-wrap items-center gap-2">
              <ProvenanceBadge origin={comparison.dataOrigin} dataset={dataset} />
              <span>
                Datei {run.fileName} · Aufnahme {run.recording?.name ?? comparison.recordingName}
                {comparison.layoutName ? ` · Layout ${comparison.layoutName}` : ""}
              </span>
            </div>
          </Callout>

          <Card
            title="Quelle der Aufnahme"
            subtitle="Wie die Daten entstanden sind (aus der session-Zeile der Aufnahme)"
            actions={
              exportInput && (
                <>
                  <Button size="sm" variant="secondary" data-testid="run-export-json" onClick={() => downloadText(`lauf-${run.fileName.replace(/\.json$/, "")}.json`, buildRunJson(exportInput), "application/json")}>
                    JSON
                  </Button>
                  <Button size="sm" variant="secondary" data-testid="run-export-csv" onClick={() => downloadText(`lauf-${run.fileName.replace(/\.json$/, "")}.csv`, buildRunCsv(exportInput), "text/csv")}>
                    CSV
                  </Button>
                </>
              )
            }
          >
            {run.recording?.source ? (
              <dl className="grid gap-x-8 gap-y-2 text-sm sm:grid-cols-2" data-testid="run-source">
                {describeSource(run.recording.source).map((r) => (
                  <div key={r.label}>
                    <dt className="text-xs text-muted">{r.label}</dt>
                    <dd className="break-all">{r.value}</dd>
                  </div>
                ))}
              </dl>
            ) : (
              <p className="text-sm text-muted" data-testid="run-source-missing">
                Keine Quelle bekannt: {run.recording ? "die Aufnahme nennt keine „source“." : "keine Aufnahme geladen."}
              </p>
            )}
            <p className="mt-2 text-xs text-muted" data-testid="run-hash">
              Aufnahme SHA-256 laut Datei: {comparison.recordingSha256 ?? "nicht genannt"}
              {run.recording ? ` · geladene Aufnahme: ${run.recording.sha256}` : ""}
            </p>
          </Card>

          {!comparison.hasTruth && (
            <Callout tone="warning" title="Keine Wahrheitspositionen">
              Weder die Vergleichsdatei noch eine Aufnahme liefert Wahrheit; ohne sie gibt es keine Fehlerkurve und keine Kennzahlen.
            </Callout>
          )}

          <Card title="Fehler über die Zeit" subtitle="Eine Linie je Strategie; wo eine Strategie nichts anzeigt, ist die Linie unterbrochen (Ausfall). Das Band unten ist die Wahrheitsgeschwindigkeit.">
            <div data-testid="error-chart">
              <LineChart
                title="Positionsfehler über die Zeit je Strategie"
                description={`Herkunft ${originText}`}
                series={buildErrorSeries(comparison)}
                yLabel="Fehler (m)"
                unit="m"
                yDigits={2}
                originLabel={comparison.dataOrigin === "real" ? undefined : originText}
                height={300}
              />
            </div>
            <div className="mt-3" data-testid="speed-band">
              <LineChart
                title="Geschwindigkeit der Wahrheit"
                series={[{ id: "speed", label: "Wahrheit (m/s)", points: buildTruthSpeed(comparison), style: "thin" }]}
                yLabel="m/s"
                unit="m/s"
                yDigits={2}
                originLabel={comparison.dataOrigin === "real" ? undefined : originText}
                height={140}
              />
            </div>
            <p className="mt-2 text-xs text-muted" data-testid="chart-gap-note">
              Ausfälle (Epochen mit Wahrheit, aber ohne Position): {comparison.methods.map((m) => `${m.label}: ${failures[m.id] ?? 0}`).join(" · ")}. Ausfallfenster der Aufnahme werden nicht markiert, weil die Aufnahme keine deklariert.
            </p>
          </Card>

          <Card title="Kennzahlen dieses Laufs (im Lab berechnet)" subtitle="Nach docs/METRICS.md aus den Epochen der Datei; ein Lauf ist kein Ergebnis, sondern ein Beispiel." flush>
            <div className="overflow-x-auto">
              <table className="w-full text-sm" data-testid="run-summary">
                <caption className="sr-only">Kennzahlen je Strategie</caption>
                <thead>
                  <tr className="border-b border-line bg-page">
                    {["Strategie", "Herkunft", "Epochen mit Referenz", "gültig", "Ausfälle", "Ausfallrate", "Median", "P90", "P95", "Sprungrate"].map((h) => (
                      <th key={h} className={th}>
                        {h}
                      </th>
                    ))}
                  </tr>
                </thead>
                <tbody>
                  {summary.map((r) => (
                    <tr key={r.id} className="border-b border-line" data-testid="run-summary-row">
                      <th scope="row" className="px-3 py-2 text-left font-normal">
                        {r.label}
                      </th>
                      <td className="px-3 py-2">
                        <ProvenanceBadge origin={comparison.dataOrigin} dataset={dataset} />
                      </td>
                      <td className={td}>{r.epochsWithTruth}</td>
                      <td className={td}>{r.valid}</td>
                      <td className={td}>{r.failed}</td>
                      <td className={td}>{formatValue(r.failureRate, "share")}</td>
                      <td className={td}>{formatValue(r.median, "m")}</td>
                      <td className={td}>{formatValue(r.p90, "m")}</td>
                      <td className={td}>{formatValue(r.p95, "m")}</td>
                      <td className={td}>{formatValue(r.jumpRate, "share")}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </Card>

          {comparison.summaryMismatches.length > 0 && (
            <Callout tone="warning" title="Lab und Datei rechnen unterschiedlich">
              <ul className="list-disc pl-5" data-testid="summary-mismatches">
                {comparison.summaryMismatches.map((m) => (
                  <li key={m}>{m}</li>
                ))}
              </ul>
            </Callout>
          )}

          <Callout tone="warning" title="Gang-Auswertung nicht verfügbar" >
            <span data-testid="aisle-blocked">
              Die Gang-Kennzahlen, die Verwechslungstabelle und die Karte falscher Gänge brauchen die Gangsegmentierung des TypeScript-Läufers von define-spatial-store-model. Dieser Läufer existiert noch nicht; das Lab bringt bewusst keine eigene Gangberechnung mit (eine fünfte Implementierung wäre ein Verstoß gegen AD-4). Die Gang-Anteile des Benchmarks stehen unter „Vergleich“.
            </span>
          </Callout>

          {comparison.warnings.length > 0 && (
            <Callout tone="info" title="Hinweise der Datei">
              <ul className="list-disc pl-5">
                {comparison.warnings.map((w) => (
                  <li key={w}>{w}</li>
                ))}
              </ul>
            </Callout>
          )}
        </>
      )}
    </div>
  );
}
