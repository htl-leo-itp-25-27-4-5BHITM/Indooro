import { useState } from "react";
import { DataTable } from "./DataTable";
import type { ApiClient } from "./api/client";
import { assignBeaconsToStore, assignNotice, type BeaconStore } from "./BeaconsPage";
import { canApply, decodeInventory, inventoryTemplate, parseInventoryCsv, reasonText, summariseResult, type InventoryResult } from "./beaconInventoryCsv";
import { describeError } from "./PageState";

type Filter = "ALL" | "NEW" | "UNCHANGED" | "REJECTED";
interface Created { id: string; beaconCode: string }

/** Panel „CSV-Import“: Datei oder eingefügter Text, serverseitige Vorschau, Anlegen nur ohne abgelehnte Zeile. */
export function BeaconInventoryImport({ api, stores, onImported }: { api: ApiClient; stores: BeaconStore[]; onImported: (message: string) => void }) {
  const [text, setText] = useState("");
  const [previewText, setPreviewText] = useState<string | null>(null);
  const [preview, setPreview] = useState<InventoryResult | null>(null);
  const [filter, setFilter] = useState<Filter>("ALL");
  const [storeId, setStoreId] = useState("");
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);

  const change = (value: string) => { setText(value); setError(""); };

  async function readFile(file: File | undefined) {
    if (file) change(decodeInventory(new Uint8Array(await file.arrayBuffer())));
  }

  async function send(dryRun: boolean) {
    const parsed = parseInventoryCsv(text);
    if (!parsed.ok) { setError(parsed.message); return; }
    setBusy(true); setError("");
    try {
      const result = await api.post<InventoryResult & { created?: Created[] }>("/api/beacons/inventory-import", { dryRun, rows: parsed.rows });
      if (dryRun) { setPreview(result); setPreviewText(text); setFilter("ALL"); return; }
      const store = stores.find((candidate) => candidate.id === storeId);
      let message = summariseResult(result);
      if (store && result.created?.length) message += ` ${assignNotice(await assignBeaconsToStore(api, result.created, store.id), store.name)}`;
      setPreview(null); setText("");
      onImported(message);
    } catch (caught) {
      setError(describeError(caught, "Der Import ist fehlgeschlagen. Bitte versuchen Sie es erneut."));
    } finally {
      setBusy(false);
    }
  }

  function downloadTemplate() {
    const url = URL.createObjectURL(new Blob([inventoryTemplate()], { type: "text/csv;charset=utf-8" }));
    const link = document.createElement("a");
    link.href = url; link.download = "beacon-inventar-vorlage.csv"; link.click();
    URL.revokeObjectURL(url);
  }

  const rows = preview?.rows.filter((row) => filter === "ALL" || row.status === filter) ?? [];
  return <section className="panel" aria-labelledby="beacon-import-title"><div className="panel-header"><h3 id="beacon-import-title">CSV-Import</h3></div>
    {error && <p role="alert" className="notice error">{error}</p>}
    <div className="form-grid">
      <label>CSV-Datei<input type="file" accept=".csv,text/csv" disabled={busy} onChange={(event) => void readFile(event.currentTarget.files?.[0])} /></label>
      <label>Direkt zuweisen an (optional)<select disabled={busy} value={storeId} onChange={(event) => setStoreId(event.currentTarget.value)}><option value="">Nicht zuweisen</option>{stores.map((store) => <option key={store.id} value={store.id}>{store.storeCode} · {store.name}</option>)}</select></label>
      <label className="span-2">Oder CSV einfügen<textarea rows={6} disabled={busy} value={text} onChange={(event) => change(event.currentTarget.value)} placeholder={"beaconCode;uuid;major;minor;notes"} /></label>
    </div>
    <div className="toolbar"><button type="button" onClick={downloadTemplate}>Vorlage herunterladen</button><button type="button" disabled={busy || !text.trim()} onClick={() => void send(true)}>{busy ? "Prüft …" : "Prüfen"}</button><button type="button" className="primary" disabled={busy || !canApply(preview, previewText, text)} onClick={() => void send(false)}>Anlegen</button></div>
    {preview && <div role="status"><p>{summariseResult(preview)}</p>
      <label>Anzeigen<select value={filter} onChange={(event) => setFilter(event.currentTarget.value as Filter)}><option value="ALL">Alle</option><option value="NEW">Neu</option><option value="UNCHANGED">Unverändert</option><option value="REJECTED">Abgelehnt</option></select></label>
      <DataTable label="Import-Prüfungstabelle"><thead><tr><th>Zeile</th><th>Beacon-Code</th><th>Ergebnis</th><th>Hinweis</th></tr></thead><tbody>{rows.map((row) => <tr key={row.line}><td>{row.line}</td><td>{row.beaconCode || "–"}</td><td>{{ NEW: "Neu", UNCHANGED: "Unverändert", REJECTED: "Abgelehnt" }[row.status]}</td><td>{row.status === "REJECTED" ? `${reasonText(row.code)} ${row.message}` : [row.message, ...(row.warnings ?? []).map(reasonText)].join(" ")}</td></tr>)}</tbody></DataTable></div>}
  </section>;
}
