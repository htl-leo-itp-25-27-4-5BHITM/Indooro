import { useMemo, useState } from "react";
import { originLabel } from "../../../core/origin";
import type { DataIssue } from "../../../core/types";
import { downloadText } from "../../../data/export";
import { floorPlanFromIndooroLayout } from "../../../data/layout";
import { runBaseName, parseRecordingForRun, type RecordingForRun } from "../../../data/recordingTruth";
import { pairRun } from "../../../data/runPairing";
import { Button, Callout, Card, EmptyState, FileDrop, IssueList, PageHeader, ProvenanceBadge, Select, Field } from "../../components";
import { LineChart, seriesColor } from "../../charts";
import { FloorPlanMap } from "../../../map";
import { aisleShares, buildConfusion, COLUMN_FAILED, COLUMN_NONE, wrongAisleEpochs } from "../../../positioning/aisleMetrics";
import { useLab } from "../../state/LabContext";
import type { LoadedRun } from "../../state/loaded";
import { readFileText } from "../workflow/files";
import { ROLE_CALLOUT, formatValue } from "./metrics";
import { buildAisleRunView, type AisleRunView, buildErrorSeries, buildRunCsv, buildRunJson, buildTruthSpeed, countFailures, describeSource, summarizeRun } from "./runData";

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
    let layout: unknown | null = null;
    let layoutFileName: string | null = null;
    for (const l of layouts) {
      try {
        const parsed = floorPlanFromIndooroLayout(JSON.parse(l.text), l.name);
        if (parsed.issues.some((i) => i.severity === "error")) reports.push({ fileName: l.name, issues: parsed.issues });
        else {
          plan ??= parsed.plan;
          layout ??= JSON.parse(l.text);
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
        const id = lab.addRunFile({ fileName: c.name, comparison: paired.comparison, recording, plan, layout, layoutFileName });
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
  const aisleView = useMemo(() => (run && comparison ? buildAisleRunView(comparison, run.recording, run.layout) : null), [run, comparison]);
  const [aisleStrategy, setAisleStrategy] = useState<string | null>(null);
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

          {aisleView ? (
            <AisleSection view={aisleView} plan={run.plan} chosen={aisleStrategy} onChoose={setAisleStrategy} origin={comparison.dataOrigin} originText={originText} />
          ) : (
            <Callout tone="warning" title="Gang-Auswertung nicht verfügbar">
              <span data-testid="aisle-blocked">Für die Gang-Kennzahlen, die Verwechslungstabelle und die Karte falscher Gänge werden die Wahrheit der Aufnahme (continuous truth) und das Layout der Aufnahme (.layout.json) gebraucht; mindestens eines davon fehlt.</span>
            </Callout>
          )}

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

function AisleSection({ view, plan, chosen, onChoose, origin, originText }: { view: AisleRunView; plan: LoadedRun["plan"]; chosen: string | null; onChoose: (id: string) => void; origin: LoadedRun["comparison"]["dataOrigin"]; originText: string }) {
  const current = view.strategies.find((s) => s.id === chosen) ?? view.strategies[0];
  const confusion = buildConfusion(current.run.epochs);
  const wrong = wrongAisleEpochs(current.run.epochs);
  const colLabel = (c: string) => (c === COLUMN_NONE ? "kein Gang (unentschieden)" : c === COLUMN_FAILED ? "ausgefallen" : c);
  return (
    <>
      <Card title="Gang-Anteile je Strategie (alle vier zusammen)" subtitle="Epochen, deren Wahrheit in einem Gang liegt; Gänge nach dem gemeinsamen Raummodell (spatial/reference)." flush>
        <div className="overflow-x-auto">
          <table className="w-full text-sm" data-testid="run-aisle-shares">
            <caption className="sr-only">Gang-Anteile je Strategie</caption>
            <thead>
              <tr className="border-b border-line bg-page">
                {["Strategie", "Herkunft", "Gang-Epochen", "Gang korrekt", "Falscher Gang", "Unentschieden", "Ausgefallen", "ECE", "Gang-Wahrscheinlichkeiten (Anzahl / fehlend)", "Radius-Abdeckung (Anzahl / abgedeckt / fehlend)"].map((h) => (
                  <th key={h} className={th}>
                    {h}
                  </th>
                ))}
              </tr>
            </thead>
            <tbody>
              {view.strategies.map((s) => {
                const sh = aisleShares(s.run.epochs);
                const cal = s.run.metrics.calibration;
                return (
                  <tr key={s.id} className="border-b border-line" data-testid="run-aisle-row">
                    <th scope="row" className="px-3 py-2 text-left font-normal">
                      {s.label}
                    </th>
                    <td className="px-3 py-2">
                      <ProvenanceBadge origin={origin} />
                    </td>
                    <td className={td}>{sh.epochs}</td>
                    <td className={td}>{formatValue(sh.correct, "share")}</td>
                    <td className={td}>{formatValue(sh.wrong, "share")}</td>
                    <td className={td}>{formatValue(sh.undecided, "share")}</td>
                    <td className={td}>{formatValue(sh.failed, "share")}</td>
                    <td className={td}>{cal.ece === null ? "n/a" : formatValue(cal.ece, "share")}</td>
                    <td className={td}>
                      {cal.aisleN} / {cal.aisleMissing}
                    </td>
                    <td className={td}>
                      {cal.coverage.n} / {cal.coverage.covered} / {cal.coverage.missing}
                    </td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
      </Card>

      <Card title="Verwechslungstabelle: Wahrheits-Gang nach geschätztem Gang" subtitle={`${confusion.total} Epochen mit Wahrheit in einem Gang · Herkunft ${originText}`}>
        <div className="mb-3 max-w-sm">
          <Field label="Strategie">
            <Select id="aisle-strategy" value={current.id} onChange={(e) => onChoose(e.target.value)} data-testid="aisle-strategy">
              {view.strategies.map((s) => (
                <option key={s.id} value={s.id}>
                  {s.label}
                </option>
              ))}
            </Select>
          </Field>
        </div>
        {confusion.total === 0 ? (
          <p className="text-sm text-muted">Keine Epoche mit Wahrheit in einem Gang.</p>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full text-sm" data-testid="aisle-confusion">
              <caption className="sr-only">Wahrheits-Gang (Zeilen) nach geschätztem Gang (Spalten)</caption>
              <thead>
                <tr className="border-b border-line bg-page">
                  <th className={th}>Wahrheit \ Schätzung</th>
                  {confusion.columns.map((c) => (
                    <th key={c} className={th}>
                      {colLabel(c)}
                    </th>
                  ))}
                </tr>
              </thead>
              <tbody>
                {confusion.rows.map((r) => (
                  <tr key={r} className="border-b border-line">
                    <th scope="row" className="px-3 py-2 text-left font-normal">
                      {r}
                    </th>
                    {confusion.columns.map((c) => (
                      <td key={c} className={td} data-cell={`${r}|${c}`}>
                        {confusion.counts[r]?.[c] ?? 0}
                      </td>
                    ))}
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </Card>

      {plan && (
        <Card title="Karte: Epochen im falschen Gang" subtitle="Je Strategie farbig markiert: Position der Schätzung in einer Epoche, deren Wahrheit in einem anderen Gang lag.">
          <div data-testid="wrong-aisle-map">
            <FloorPlanMap
              plan={plan}
              height={420}
              availableLayers={["grid", "elements", "labels"]}
              overlays={
                <g data-testid="wrong-aisle-markers" pointerEvents="none">
                  {view.strategies.map((s, si) =>
                    wrongAisleEpochs(s.run.epochs).map((e, i) => (
                      <circle key={`${s.id}-${i}`} cx={e.estimate![0]} cy={e.estimate![1]} r={0.45} fill={seriesColor(si)} fillOpacity={0.8} stroke="#ffffff" strokeWidth={1} vectorEffect="non-scaling-stroke" data-strategy={s.id} data-testid="wrong-aisle-marker" />
                    )),
                  )}
                </g>
              }
            />
          </div>
          <p className="mt-2 text-xs text-muted" data-testid="wrong-aisle-count">
            {view.strategies.map((s) => `${s.label}: ${wrongAisleEpochs(s.run.epochs).length}`).join(" · ")} (gewählt: {wrong.length} Epochen)
          </p>
        </Card>
      )}
    </>
  );
}
