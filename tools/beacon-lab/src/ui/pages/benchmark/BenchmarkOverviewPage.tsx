import { useState } from "react";
import type { DataIssue } from "../../../core/types";
import { parseBenchmarkResult } from "../../../data/benchmarkResult";
import { Badge, Button, Callout, Card, DataTable, EmptyState, FileDrop, IssueList, PageHeader, ProvenanceBadge, type DataColumn } from "../../components";
import { useLab } from "../../state/LabContext";
import { benchmarkOriginToData } from "../../state/provenance";
import { readFileText } from "../workflow/files";
import { ROLE_CALLOUT } from "./metrics";
import { useChosenBenchmark } from "./useChosenBenchmark";

const CHECK_LABEL: Record<string, string> = {
  "blind-input": "Blinde Eingabe (keine Wahrheitszeilen im Schätzer)",
  "no-shared-parameters": "Keine gemeinsamen Parameter von Simulator und Schätzer",
  "mismatch-margin": "Abstand der Fehlanpassungs-Szenarien",
  "held-out": "Zurückgehaltene Layouts und Seeds",
  families: "Familien matched und mismatched",
  "external-cross-check": "Externer Gegencheck mit echten Daten",
  labels: "Kennzeichnung der Herkunft",
};

interface AuditRow {
  id: string;
  label: string;
  state: "passed" | "failed" | "present" | "missing";
}

/** Benchmark section start: import of result files and the facts of the chosen file. */
export function BenchmarkOverviewPage() {
  const lab = useLab();
  const { chosen, benchmarks, choose } = useChosenBenchmark();
  const [issues, setIssues] = useState<{ fileName: string; issues: DataIssue[] }[]>([]);
  const [busy, setBusy] = useState(false);

  const onFiles = async (files: File[]) => {
    setBusy(true);
    const reports: { fileName: string; issues: DataIssue[] }[] = [];
    for (const file of files) {
      const text = await readFileText(file);
      const res = parseBenchmarkResult(text);
      if (res.ok && res.result) lab.addBenchmark({ fileName: file.name, result: res.result });
      else reports.push({ fileName: file.name, issues: res.issues });
    }
    setIssues(reports);
    setBusy(false);
  };

  const result = chosen?.result ?? null;
  const audit: AuditRow[] = (result?.audit.checks ?? []).map((c) => ({
    id: c.id,
    label: CHECK_LABEL[c.id] ?? c.id,
    state: c.status ?? (c.passed ? "passed" : "failed"),
  }));
  const auditColumns: DataColumn<AuditRow>[] = [
    { key: "label", header: "Prüfung", render: (r) => r.label },
    {
      key: "state",
      header: "Status",
      render: (r) => (
        <Badge variant={r.state === "passed" || r.state === "present" ? "success" : r.state === "failed" ? "danger" : "warning"} data-audit-state={r.state}>
          {r.state === "passed" ? "bestanden" : r.state === "failed" ? "nicht bestanden" : r.state === "present" ? "vorhanden" : "fehlt"}
        </Badge>
      ),
    },
  ];
  const exploratory = result?.cells.filter((c) => c.exploratory).length ?? 0;

  return (
    <div className="space-y-6" data-testid="benchmark-overview">
      <PageHeader
        title="Benchmark-Ergebnis"
        breadcrumbs={["Benchmark"]}
        origin={result ? benchmarkOriginToData(result.origin) : undefined}
        description="Ergebnisdateien des Positionierungs-Benchmarks (indooro-benchmark-result/1) ansehen. Das Lab zeigt die Zahlen der Datei und rechnet nichts nach."
      />
      <Callout tone="info" title="Rolle des Labs">
        {ROLE_CALLOUT}
      </Callout>

      <Card title="Ergebnisdatei importieren" subtitle="Dateien werden nur im Speicher gehalten und nicht gespeichert; nach einem Neuladen erneut importieren.">
        <FileDrop accept=".json" onFiles={(f) => void onFiles(f)} disabled={busy}>
          Ergebnisdatei (result.json) hierher ziehen
        </FileDrop>
        {issues.map((r) => (
          <div key={r.fileName} className="mt-4" data-testid="benchmark-import-issues">
            <Callout tone="danger" title={`„${r.fileName}“ wurde nicht importiert`}>
              Die Datei wurde abgelehnt; es wurde nichts übernommen.
            </Callout>
            <div className="mt-2">
              <IssueList issues={r.issues} />
            </div>
          </div>
        ))}
        {benchmarks.length > 0 && (
          <ul className="mt-4 divide-y divide-line rounded-lg border border-line text-sm" data-testid="benchmark-file-list">
            {benchmarks.map((b) => (
              <li key={b.id} className="flex flex-wrap items-center gap-3 px-3 py-2">
                <ProvenanceBadge origin={benchmarkOriginToData(b.result.origin)} />
                <span className="min-w-0 flex-1 truncate">
                  {b.fileName} · Suite {b.result.suite}
                </span>
                <Button size="sm" variant={chosen?.id === b.id ? "primary" : "secondary"} onClick={() => choose(b.id)}>
                  {chosen?.id === b.id ? "Angezeigt" : "Anzeigen"}
                </Button>
                <Button size="sm" variant="secondary" onClick={() => lab.removeBenchmark(b.id)}>
                  Entfernen
                </Button>
              </li>
            ))}
          </ul>
        )}
      </Card>

      {!result ? (
        <EmptyState title="Noch kein Ergebnis geladen" description="Importieren Sie eine result.json aus „simlab benchmark run“ oder die Beispieldatei samples/benchmark-result-sample.json." />
      ) : (
        <>
          <Callout tone={result.origin === "measured" ? "info" : "synthetic"} title={`Herkunft: ${result.origin === "simulated" ? "SIMULIERT" : result.origin === "external" ? "EXTERN" : "GEMESSEN"}`}>
            <span data-testid="benchmark-label">{result.label}</span>
          </Callout>

          <Card title="Lauf" subtitle={`Datei ${chosen!.fileName}`}>
            <dl className="grid gap-x-8 gap-y-2 text-sm sm:grid-cols-2" data-testid="benchmark-facts">
              <Fact k="Suite" v={result.suite} />
              <Fact k="Korpus-Version" v={result.corpus.version} />
              <Fact k="Korpus-Hash (SHA-256)" v={result.corpus.sha256} mono />
              <Fact k="Simulator-Version" v={result.simlab.version} />
              <Fact k="Replay-Programm" v={`${result.replay.binary}${result.replay.version ? ` ${result.replay.version}` : ""}`} />
              <Fact k="Replay-Hash (SHA-256)" v={result.replay.sha256} mono />
              <Fact k="Strategien" v={result.strategies.map((s) => `${s.id} (${s.pipelineRevision})`).join(", ")} />
              <Fact k="Zellen / Aggregate" v={`${result.cells.length} / ${result.aggregates.length}`} />
            </dl>
          </Card>

          <Card title="Prüfungen gegen Zirkularität (Audit)" subtitle="Eine bestandene Prüfung ist notwendig, nicht hinreichend." flush>
            <DataTable columns={auditColumns} rows={audit} rowKey={(r) => r.id} caption="Audit-Prüfungen der Ergebnisdatei" />
          </Card>

          {(result.warnings?.length ?? 0) > 0 || exploratory > 0 ? (
            <Callout tone="warning" title="Hinweise der Datei">
              <ul className="list-disc pl-5">
                {(result.warnings ?? []).map((w) => (
                  <li key={w}>{w}</li>
                ))}
                {exploratory > 0 && <li data-testid="benchmark-exploratory-count">{exploratory} Zellen sind explorativ (weniger als 10 Seeds).</li>}
              </ul>
            </Callout>
          ) : null}
        </>
      )}
    </div>
  );
}

function Fact({ k, v, mono }: { k: string; v: string; mono?: boolean }) {
  return (
    <div>
      <dt className="text-xs text-muted">{k}</dt>
      <dd className={`break-all ${mono ? "font-mono text-xs" : ""}`}>{v}</dd>
    </div>
  );
}
