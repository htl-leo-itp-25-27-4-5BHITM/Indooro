import { useMemo, useState } from "react";
import type { BenchmarkAggregate, BenchmarkCell, BenchmarkComparison, BenchmarkResult } from "../../../data/benchmarkResult";
import { Badge, Callout, Card, EmptyState, Field, PageHeader, ProvenanceBadge, Select } from "../../components";
import { benchmarkOriginToData } from "../../state/provenance";
import { AISLE_SHARES, ALL_METRICS, calibrationOf, formatSigned, formatStat, formatValue, GATED_METRICS, OTHER_METRICS, ROLE_CALLOUT, strategyDisplay, worseStat, type MetricDef } from "./metrics";
import { useChosenBenchmark } from "./useChosenBenchmark";

const ALL = "__all__";
const th = "px-3 py-2 text-left text-xs font-semibold text-muted";
const td = "tabular px-3 py-2 align-top";

/** Estimator comparison from the benchmark file: numbers of the file only, nothing is recomputed. */
export function BenchmarkComparePage() {
  const { benchmarks, chosen, choose } = useChosenBenchmark();
  if (!chosen) {
    return (
      <div className="space-y-6" data-testid="benchmark-compare">
        <PageHeader title="Benchmark-Vergleich" breadcrumbs={["Benchmark"]} />
        <Callout tone="info" title="Rolle des Labs" className="" >
          <span data-testid="role-callout">{ROLE_CALLOUT}</span>
        </Callout>
        <EmptyState title="Noch kein Ergebnis geladen" description="Importieren Sie zuerst eine Ergebnisdatei unter „Ergebnis-Übersicht“." />
      </div>
    );
  }
  return <CompareBody result={chosen.result} fileName={chosen.fileName} benchmarks={benchmarks.map((b) => ({ id: b.id, label: `${b.fileName} · ${b.result.suite}` }))} chosenId={chosen.id} onChoose={choose} />;
}

function CompareBody({ result, fileName, benchmarks, chosenId, onChoose }: { result: BenchmarkResult; fileName: string; benchmarks: { id: string; label: string }[]; chosenId: string; onChoose: (id: string) => void }) {
  const [scenario, setScenario] = useState(ALL);
  const [family, setFamily] = useState(ALL);
  const [a, setA] = useState<string>(result.strategies[0]?.id ?? "");
  const [b, setB] = useState<string>(result.strategies[1]?.id ?? result.strategies[0]?.id ?? "");
  const origin = benchmarkOriginToData(result.origin);

  const scenarios = useMemo(() => [...new Set(result.cells.map((c) => c.scenario))].sort(), [result]);
  const cells = useMemo(() => result.cells.filter((c) => (scenario === ALL || c.scenario === scenario) && (family === ALL || c.family === family)), [result, scenario, family]);
  const aggregates = useMemo(
    () => result.aggregates.filter((g) => g.scenario === (scenario === ALL ? null : scenario) && g.family === (family === ALL ? null : (family as "matched" | "mismatched"))),
    [result, scenario, family],
  );
  const paired = useMemo(
    () =>
      (result.comparisons ?? []).find(
        (c) => c.a === a && c.b === b && (c.scenario ?? null) === (scenario === ALL ? null : scenario) && (c.family ?? null) === (family === ALL ? null : family),
      ),
    [result, a, b, scenario, family],
  );
  const failedAudit = result.audit.checks.filter((c) => c.passed === false);
  const missingAudit = result.audit.checks.filter((c) => c.status === "missing");

  return (
    <div className="space-y-6" data-testid="benchmark-compare">
      <PageHeader
        title="Benchmark-Vergleich"
        breadcrumbs={["Benchmark"]}
        origin={origin}
        description={`Strategien nach den Kennzahlen der Datei „${fileName}“ (Suite ${result.suite}). Mittelwert über Seeds mit 95-%-Intervall; das Lab rechnet keine Statistik nach.`}
      />
      <Callout tone="info" title="Rolle des Labs">
        <span data-testid="role-callout">{ROLE_CALLOUT}</span>
      </Callout>
      <Callout tone={result.origin === "measured" ? "info" : "synthetic"} title="Herkunft der Zahlen">
        <span data-testid="benchmark-label">{result.label}</span>
      </Callout>
      {(failedAudit.length > 0 || missingAudit.length > 0) && (
        <Callout tone={failedAudit.length > 0 ? "danger" : "warning"} title="Audit-Status der Datei" >
          <span data-testid="compare-audit">
            {failedAudit.length > 0 ? `Nicht bestanden: ${failedAudit.map((c) => c.id).join(", ")}. ` : ""}
            {missingAudit.length > 0 ? `Fehlt: ${missingAudit.map((c) => c.id).join(", ")} (z. B. kein externer Gegencheck mit echten Daten angehängt).` : ""}
          </span>
        </Callout>
      )}

      <Card title="Auswahl">
        <div className="grid gap-3 sm:grid-cols-3">
          {benchmarks.length > 1 && (
            <Field label="Ergebnisdatei">
              <Select id="bench-file" value={chosenId} onChange={(e) => onChoose(e.target.value)}>
                {benchmarks.map((x) => (
                  <option key={x.id} value={x.id}>
                    {x.label}
                  </option>
                ))}
              </Select>
            </Field>
          )}
          <Field label="Szenario-Familie">
            <Select id="bench-family" value={family} onChange={(e) => setFamily(e.target.value)} data-testid="bench-family">
              <option value={ALL}>beide Familien</option>
              <option value="matched">matched (Annahmen passen)</option>
              <option value="mismatched">mismatched (Annahmen verletzt)</option>
            </Select>
          </Field>
          <Field label="Szenario">
            <Select id="bench-scenario" value={scenario} onChange={(e) => setScenario(e.target.value)} data-testid="bench-scenario">
              <option value={ALL}>alle Szenarien</option>
              {scenarios.map((s) => (
                <option key={s} value={s}>
                  {s}
                </option>
              ))}
            </Select>
          </Field>
        </div>
      </Card>

      <HeadlineCard result={result} origin={origin} />

      <Card title="Kennzahlen je Zelle" subtitle="Mittelwert [95-%-Intervall] · n = Anzahl Seeds. Zeilen mit „explorativ“ haben weniger als 10 Seeds." flush>
        <MetricsTable cells={cells} metrics={OTHER_METRICS} origin={origin} testId="compare-table" />
      </Card>

      <Card title="Gang-Aufteilung (alle vier Anteile zusammen)" subtitle="Korrekt, falsch, unentschieden und ausgefallen ergeben zusammen 100 % der Epochen im Gang." flush>
        <MetricsTable cells={cells} metrics={AISLE_SHARES} origin={origin} testId="aisle-share-table" showSum />
      </Card>

      <CalibrationCard cells={cells} />

      <Card title="Aggregat laut Datei" subtitle="Zellen gleich gewichtet; Fehlerperzentile über alle Epochen gepoolt, Intervalle über ganze Läufe (siehe tools/sim-lab/docs/BENCHMARK.md)." flush>
        <AggregateTable aggregates={aggregates} origin={origin} />
      </Card>

      <Card title="Gepaarter Unterschied" subtitle="Aus der Datei, je Aufnahme gepaart. Kein eigener Test des Labs.">
        <div className="grid gap-3 sm:grid-cols-2">
          <Field label="Strategie A">
            <Select id="bench-a" value={a} onChange={(e) => setA(e.target.value)} data-testid="bench-a">
              {result.strategies.map((s) => (
                <option key={s.id} value={s.id}>
                  {strategyDisplay(s.id)}
                </option>
              ))}
            </Select>
          </Field>
          <Field label="Strategie B">
            <Select id="bench-b" value={b} onChange={(e) => setB(e.target.value)} data-testid="bench-b">
              {result.strategies.map((s) => (
                <option key={s.id} value={s.id}>
                  {strategyDisplay(s.id)}
                </option>
              ))}
            </Select>
          </Field>
        </div>
        <div className="mt-3" data-testid="paired-difference">
          {paired ? <PairedTable comparison={paired} origin={origin} /> : <p className="text-sm text-muted">Die Datei enthält für diese Auswahl keinen gepaarten Unterschied.</p>}
        </div>
      </Card>
    </div>
  );
}

function ExploratoryMarker() {
  return (
    <Badge variant="warning" data-testid="exploratory-marker" title="Weniger als 10 Seeds: nur explorativ">
      explorativ
    </Badge>
  );
}

function HeadlineCard({ result, origin }: { result: BenchmarkResult; origin: ReturnType<typeof benchmarkOriginToData> }) {
  const rows = result.strategies.map((s) => {
    const matched = result.aggregates.find((g) => g.strategy === s.id && g.scenario === null && g.family === "matched");
    const mismatched = result.aggregates.find((g) => g.strategy === s.id && g.scenario === null && g.family === "mismatched");
    return { id: s.id, matched, mismatched, any: result.aggregates.find((g) => g.strategy === s.id && g.scenario === null && g.family === null) };
  });
  const hasFamilies = rows.some((r) => r.matched || r.mismatched);
  return (
    <Card title="Kopfzeile: schlechtere der beiden Familien" subtitle="Nie nur „matched“ (wie im Benchmark-Bericht): je Kennzahl der schlechtere Wert von matched und mismatched." flush>
      {!hasFamilies ? (
        <p className="px-5 py-3 text-sm text-muted">Die Datei enthält keine Aggregate je Familie.</p>
      ) : (
        <div className="overflow-x-auto">
          <table className="w-full text-sm" data-testid="headline-table">
            <caption className="sr-only">Schlechtere Familie je Strategie und Kennzahl</caption>
            <thead>
              <tr className="border-b border-line bg-page">
                <th className={th}>Strategie</th>
                <th className={th}>Herkunft</th>
                {GATED_METRICS.map((m) => (
                  <th key={m.key} className={th}>
                    {m.label}
                  </th>
                ))}
              </tr>
            </thead>
            <tbody>
              {rows.map((r) => (
                <tr key={r.id} className="border-b border-line">
                  <th scope="row" className="px-3 py-2 text-left font-normal">
                    {strategyDisplay(r.id)}
                  </th>
                  <td className="px-3 py-2">
                    <ProvenanceBadge origin={origin} />
                  </td>
                  {GATED_METRICS.map((m) => (
                    <td key={m.key} className={td}>
                      {formatStat(worseStat(r.matched?.metrics[m.key], r.mismatched?.metrics[m.key], m.lowerIsBetter), m.unit)}
                    </td>
                  ))}
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </Card>
  );
}

function MetricsTable({ cells, metrics, origin, testId, showSum }: { cells: BenchmarkCell[]; metrics: MetricDef[]; origin: ReturnType<typeof benchmarkOriginToData>; testId: string; showSum?: boolean }) {
  if (cells.length === 0) return <p className="px-5 py-3 text-sm text-muted">Keine Zellen für diese Auswahl.</p>;
  return (
    <div className="overflow-x-auto">
      <table className="w-full text-sm" data-testid={testId}>
        <caption className="sr-only">Kennzahlen je Zelle (Strategie, Layout, Szenario, Welt)</caption>
        <thead>
          <tr className="border-b border-line bg-page">
            <th className={th}>Strategie</th>
            <th className={th}>Szenario · Layout · Welt</th>
            <th className={th}>Herkunft</th>
            <th className={th}>Seeds</th>
            {metrics.map((m) => (
              <th key={m.key} className={th}>
                {m.label}
              </th>
            ))}
            {showSum && <th className={th}>Summe</th>}
          </tr>
        </thead>
        <tbody>
          {cells.map((c, i) => {
            const sum = showSum ? metrics.reduce((s, m) => s + (c.summary[m.key]?.value ?? 0), 0) : null;
            return (
              <tr key={`${c.strategy}|${c.layout}|${c.scenario}|${c.world}|${i}`} className="border-b border-line" data-testid="compare-row" data-origin={origin}>
                <th scope="row" className="px-3 py-2 text-left font-normal">
                  <span data-testid="strategy-label">{strategyDisplay(c.strategy)}</span>
                  {c.exploratory && (
                    <>
                      {" "}
                      <ExploratoryMarker />
                    </>
                  )}
                </th>
                <td className="px-3 py-2 text-xs text-muted">
                  {c.scenario} · {c.layout} · {c.world} · {c.family}
                </td>
                <td className="px-3 py-2">
                  <ProvenanceBadge origin={origin} />
                </td>
                <td className={td} data-testid="cell-n">
                  {c.n}
                </td>
                {metrics.map((m) => (
                  <td key={m.key} className={td} data-metric={m.key}>
                    {formatStat(c.summary[m.key], m.unit)}
                  </td>
                ))}
                {showSum && <td className={td}>{formatValue(sum, "share")}</td>}
              </tr>
            );
          })}
        </tbody>
      </table>
    </div>
  );
}

function CalibrationCard({ cells }: { cells: BenchmarkCell[] }) {
  const rows = cells.map((c) => ({ cell: c, cal: calibrationOf(c) }));
  return (
    <Card title="Kalibrierung der Gang-Wahrscheinlichkeit und der Streuradius" subtitle="Zuverlässigkeit, Expected Calibration Error (ECE) und Abdeckung des angegebenen Radius, mit Anzahlen. Strategien ohne diese Angaben zeigen „n/a“." flush>
      {rows.length === 0 ? (
        <p className="px-5 py-3 text-sm text-muted">Keine Zellen für diese Auswahl.</p>
      ) : (
        <div className="overflow-x-auto">
          <table className="w-full text-sm" data-testid="calibration-table">
            <caption className="sr-only">Kalibrierung je Zelle</caption>
            <thead>
              <tr className="border-b border-line bg-page">
                <th className={th}>Strategie</th>
                <th className={th}>Szenario · Welt</th>
                <th className={th}>ECE</th>
                <th className={th}>Gang-Wahrscheinlichkeiten (Anzahl / fehlend)</th>
                <th className={th}>Zuverlässigkeit (Klassen)</th>
                <th className={th}>Radius-Abdeckung (beobachtet / nominal)</th>
                <th className={th}>Abdeckung (Anzahl / abgedeckt / fehlend)</th>
              </tr>
            </thead>
            <tbody>
              {rows.map(({ cell, cal }, i) => (
                <tr key={`${cell.strategy}|${cell.scenario}|${cell.world}|${cell.layout}|${i}`} className="border-b border-line" data-testid="calibration-row">
                  <th scope="row" className="px-3 py-2 text-left font-normal">
                    {strategyDisplay(cell.strategy)}
                  </th>
                  <td className="px-3 py-2 text-xs text-muted">
                    {cell.scenario} · {cell.world}
                  </td>
                  <td className={td}>{cell.summary.ece && cell.summary.ece.value !== null ? formatStat(cell.summary.ece, "share") : "n/a"}</td>
                  <td className={td}>
                    {cal.aisleN} / {cal.aisleMissing}
                  </td>
                  <td className={td}>
                    {cal.reliability.length === 0
                      ? "n/a"
                      : cal.reliability.map((r) => `${r.low.toFixed(1)}: ${formatValue(r.observed, "share")} (n = ${r.n})`).join("; ")}
                  </td>
                  <td className={td}>{cal.coverageN === 0 ? "n/a" : `${formatValue(cal.coverageCovered / cal.coverageN, "share")} / ${cal.nominal === null ? "–" : formatValue(cal.nominal, "share")}`}</td>
                  <td className={td}>
                    {cal.coverageN} / {cal.coverageCovered} / {cal.coverageMissing}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </Card>
  );
}

function AggregateTable({ aggregates, origin }: { aggregates: BenchmarkAggregate[]; origin: ReturnType<typeof benchmarkOriginToData> }) {
  if (aggregates.length === 0) return <p className="px-5 py-3 text-sm text-muted">Die Datei enthält für diese Auswahl kein Aggregat.</p>;
  return (
    <div className="overflow-x-auto">
      <table className="w-full text-sm" data-testid="aggregate-table">
        <caption className="sr-only">Aggregate der Datei</caption>
        <thead>
          <tr className="border-b border-line bg-page">
            <th className={th}>Strategie</th>
            <th className={th}>Herkunft</th>
            <th className={th}>Zellen / Läufe</th>
            {ALL_METRICS.map((m) => (
              <th key={m.key} className={th}>
                {m.label}
              </th>
            ))}
          </tr>
        </thead>
        <tbody>
          {aggregates.map((g) => (
            <tr key={`${g.strategy}|${g.scenario}|${g.family}`} className="border-b border-line" data-testid="aggregate-row">
              <th scope="row" className="px-3 py-2 text-left font-normal">
                {strategyDisplay(g.strategy)} {g.exploratory && <ExploratoryMarker />}
              </th>
              <td className="px-3 py-2">
                <ProvenanceBadge origin={origin} />
              </td>
              <td className={td}>
                {g.cells} / {g.runs}
              </td>
              {ALL_METRICS.map((m) => (
                <td key={m.key} className={td}>
                  {formatStat(g.metrics[m.key], m.unit)}
                </td>
              ))}
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

function PairedTable({ comparison, origin }: { comparison: BenchmarkComparison; origin: ReturnType<typeof benchmarkOriginToData> }) {
  const keys = Object.keys(comparison.metrics);
  return (
    <div className="overflow-x-auto">
      <p className="mb-2 text-xs text-muted">
        {comparison.difference ?? "Unterschied"}: {strategyDisplay(comparison.b)} gegen {strategyDisplay(comparison.a)} · <ProvenanceBadge origin={origin} />
      </p>
      <table className="w-full text-sm" data-testid="paired-table">
        <thead>
          <tr className="border-b border-line bg-page">
            <th className={th}>Kennzahl</th>
            <th className={th}>Unterschied [95-%-Intervall] · n</th>
          </tr>
        </thead>
        <tbody>
          {keys.map((k) => {
            const def = ALL_METRICS.find((m) => m.key === k);
            return (
              <tr key={k} className="border-b border-line">
                <th scope="row" className="px-3 py-2 text-left font-normal">
                  {def?.label ?? k}
                </th>
                <td className={td}>{formatSigned(comparison.metrics[k], def?.unit ?? "m")}</td>
              </tr>
            );
          })}
        </tbody>
      </table>
    </div>
  );
}
