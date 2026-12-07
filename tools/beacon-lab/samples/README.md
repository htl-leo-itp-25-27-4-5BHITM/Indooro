# Beispieldateien

Alle Dateien hier sind **SYNTHETISCH** (vom Lab-Generator bzw. aus der synthetischen iOS-Test-Fixture) oder **SIMULIERT**
(Ausgabe von `simlab`, Herkunft `simulated`) – keine Messergebnisse. Sie dienen zum Ausprobieren des Imports (Format-Details: `docs/IMPORT_FORMATS.md`) und werden im Test
`src/data/samples.test.ts` automatisch importiert.

| Datei | Format | Gehört zu Layout | Zeigt |
|---|---|---|---|
| `synthetic-example-long-format.csv` | CSV, Semikolon, deutsche Spaltennamen (`Zeit;Beacon;Signal;Gerät;x_ref;y_ref;Marker;Hinweis`) | **fiktiver Demo-Markt** (`demoFloorPlan()`, Beacons `LAB-B01`, `LAB-B05`, `LAB-B08`) | automatische Spaltenzuordnung per Synonymen, Dezimalkomma-Umwandlung (nur wegen `;`, mit Eintrag in den Transformationen), Referenzpositionen (`x_ref`/`y_ref`/`Marker`) auf der ersten und letzten Zeile jeder Haltephase, nicht zugeordnete Spalte `Hinweis` |
| `synthetic-example.json` | Indooro Lab JSON (`samples` + `references`) | **fiktiver Demo-Markt** (gleiche drei Beacons) | getrennte Referenzliste, Metadaten (`origin: "synthetic"`, `runName`, `kind`) als Vorschläge |
| `synthetic-indooro-recording.jsonl` | echte Indooro-Aufzeichnung (JSON Lines, iOS `NavigationRecorder`), erste 200 Zeilen der synthetischen Fixture `synthetic-testraum-2026-10-19-1.jsonl` | **synthetischer Testraum** (`layout-synthetic-testraum.json`, Beacons `Indooro1`–`Indooro4`) | `measurement`, `truth`, `layout` und `scan`-Zeilen (Info „unmatched iBeacon major-minor“ für Major/Minor 7‑99) |
| `layout-synthetic-testraum.json` | Indooro-Layout-JSON | – | Layout zum JSONL-Beispiel; Name enthält „SYNTHETISCH“ → `origin: "synthetic"`. Import über „Grundriss aus Indooro-Layout“ |
| `simulated-straight-seed1.jsonl` und `simulated-straight-seed1.layout.json` | Indooro-Aufzeichnung `indooro-recording/3`, Herkunft **`simulated`**, erzeugt mit `simlab generate straight --seed 1 --out <dir>` (simlab 0.1.0, aus `tools/sim-lab`; `.world.json` nicht übernommen) | eigenes Layout derselben Quelle (Beacons `SIM01`…) | 21 kontinuierliche Wahrheitszeilen (`kind: continuous`), kein Marker: der Import legt sie als Wahrheitsspur an (0 Referenzpunkte), die Auswertung berechnet Fehlerkennzahlen, markiert SIMULIERT. Die Zahlen sind simuliert und keine Benchmark-Kennzahlen |
| `synthetic-position-comparison-2.json` | `indooro-position-comparison/2`, Ausgabe von `indooro-replay` (Strategie `trilateration`) auf der synthetischen Fixture | – | noch nicht vom Lab gelesen (EP-11); der Swift-Test `ReplaySampleTests` prüft die Datei gegen einen frischen Lauf |
| `synthetic-position-comparison.json` | `indooro-position-comparison/1`, Ausgabe des früheren Werkzeugs `compare-positioning` (inzwischen durch `indooro-replay` ersetzt) auf der synthetischen Fixture; der Swift-Test dafür entfiel mit dem Werkzeug | – (enthält Positionen, kein Layout nötig) | zwei Verfahren (aktuelle Pipeline, PositioningEngine) auf denselben Epochen mit Referenz; gelesen von `parsePositionComparison`, nicht vom Messdaten-Import. Wird vom Swift-Test `ComparisonSampleTests` gegen einen frischen Lauf geprüft |

Hinweise

* CSV und Lab‑JSON passen zum **Demo-Markt**; wird eine andere Kampagne gewählt, erscheint die Warnung „unbekannte Beacon-IDs“
  (die Zeilen bleiben erhalten, können aber nicht positioniert werden).
* Die Zeitstempel der CSV/JSON sind relative Sekunden, die der Aufzeichnung Epoch-Sekunden (iOS).
* Echte SPAR-Layouts sind bewusst **nicht** enthalten (keine dokumentierte Nutzungserlaubnis).
