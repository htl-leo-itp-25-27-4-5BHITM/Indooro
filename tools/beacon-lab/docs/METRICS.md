# Metriken – Indooro Positioning Lab

Implementierung: `src/positioning/metrics.ts`, Referenzen: `src/positioning/reference.ts`. Alle Funktionen sind rein.

## Einheiten-Politik

- Intern rechnen alle Positionen in **Layout-Einheiten (LE)**.
- Ausgegeben werden Distanzen über `toDisplayDistance`: **Meter nur bei `scale.confirmed === true`**, sonst bleibt der Wert in **LE** und `unit = "LE"`.
- Die Schwellen `within2/3/5` gelten **in der Anzeigeeinheit**. Bei unbestätigtem Maßstab bedeutet „within2“ daher **2 LE**, nicht 2 m. Dasselbe gilt für die
  Sprunggeschwindigkeit (`jumpSpeedMps`, Standard 2): bei LE ist es 2 LE/s.
- Die Pipeline fügt bei unbestätigtem Maßstab eine Warnung hinzu.

## Referenz (Ground Truth)

- **Haltepunkt (Hold):** ≥ 2 **aufeinanderfolgende** Referenzpunkte mit identischer Position (|Δ| < 10⁻⁶ LE) ⇒ Gerät stand im Intervall [t_erster, t_letzter] still.
  Konvention der Messprotokolle. Ein stationärer Lauf mit genau einem Referenzpunkt wird als Halt über die gesamte Sample-Dauer behandelt (Warnung).
- `hold-or-nearest`: innerhalb eines Halts → Haltposition; sonst nächster Referenzpunkt innerhalb `toleranceSec` → dessen Position; sonst keine Referenz (Epoche zählt nicht).
- `interpolate`: innerhalb eines Halts → Haltposition; zwischen zwei Referenzpunkten **linear interpoliert**; außerhalb des Referenzbereichs keine Referenz.
  **Annahme: konstante Gehgeschwindigkeit** auf der Geraden zwischen zwei Referenzpunkten. Die interpolierte Referenz ist selbst unsicher (Kurven, Stehenbleiben);
  Fehler bis zu dieser Unsicherheit sind nicht dem Verfahren anzulasten.

## Referenz bei kontinuierlicher Wahrheit

Eine Aufnahme mit Herkunft `simulated` oder `external` kann `truth`-Zeilen der Art `continuous` enthalten (eine Position je Zeitschritt, vom Simulator oder
Datensatzkonverter geschrieben). Das Lab uebernimmt sie als **Wahrheitsspur** des Laufs, getrennt von den Referenzpunkten (Marker). Wahrheit zur Zeit `t`:

- `t` liegt in [erster, letzter Spurpunkt] (beide eingeschlossen): **lineare Interpolation** zwischen den beiden Nachbarpunkten (untere Schranke, bei genauem Treffer dieser Punkt, bei gleichen Zeiten der erste, dazwischen der naechste Punkt). Die Spur hat dort Vorrang vor Markern, unabhaengig von `referenceMatching`.
- ausserhalb: keine Extrapolation, kein Klemmen; es gelten die Regeln der Marker oben (kann `null` ergeben).
- Dieselbe Regel wie Swift `TruthTrack.position(at:)` (`swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroReplay/TruthTrack.swift`) und, bei streng steigender Zeit, `np.interp` in `tools/sim-lab/indooro_sim/bench/metrics.py`. Gemeinsame Vektoren: `recording/schema/truth-at-time-vectors.json` (TypeScript, Python, Swift).
- Haltepunkte (Stillstand) bleiben marker-basiert. Längs-/Querfehler und Verzögerung (`lagSec`) nutzen dieselbe Wahrheit.
- Eine Spur wird nur bei Lauf-Herkunft `simulated` oder `external` verwendet. Wird eine simulierte Datei mit `--origin real` ausgewertet, bleibt die Spur ungenutzt (Warnung `continuous-truth-unused-origin`).

**Lab-Kennzahlen sind keine Benchmark-Kennzahlen.** Der Wahrheitswert ist derselbe wie im Benchmark, die Epochenmenge nicht: Das Lab wertet an den Schaetzzeitpunkten seiner eigenen Pipeline aus, ohne Warm-up und ohne Frische-Regel; der Benchmark nutzt ein 1-Hz-Raster nach 5 s Warm-up. Entscheidungen beruhen auf dem Benchmark (AD-6). Lab-Ergebnis und Benchmark-Ergebnis werden nie zu einem Aggregat zusammengefasst. Zahlen auf Simulator-Wahrheit sind `simulated`.

## Fehlermetriken (`ErrorMetrics`)

Fehler einer Epoche: `e = |Position − Truth|` (euklidisch, in Anzeigeeinheit). **Position = Endposition nach zeitlichem Filter.**

| Größe | Definition | Nenner |
|---|---|---|
| `epochsWithTruth` | Epochen mit Referenz | – |
| `validEstimates` | davon mit Positionsschätzung | – |
| `failedEstimates` | `epochsWithTruth − validEstimates` | – |
| `failureRate` | `failed / epochsWithTruth` | `epochsWithTruth` |
| `mean`, `median`, `max` | über gültige Schätzungen | `validEstimates` (bedingt) |
| `rmse` | `sqrt(Σ e² / validEstimates)` | `validEstimates` (bedingt) |
| `p90`, `p95` | Perzentil, siehe unten | `validEstimates` (bedingt) |
| `within2/3/5` | Anteil gültiger Schätzungen mit `e ≤ Schwelle` | **`epochsWithTruth`** (Gesamtsicht) |

**Fehlschlag-Politik:** Fehlschläge (keine Position) zählen in `failureRate` und bei `within*` als „nicht innerhalb“. Sie fließen **nicht** in mean/median/rmse/p90/p95/max ein
(dort steht der Fehler gar nicht zur Verfügung). Wer nur „mean“ vergleicht, übersieht daher, dass ein Verfahren in schwierigen Epochen ausfällt
(Survivorship-Bias) – immer `failureRate` und `within*` mitlesen. Bei `epochsWithTruth = 0` sind alle Kennzahlen `null` und `failureRate = 0` (dann ist `epochsWithTruth` zu prüfen).

**Perzentildefinition:** lineare Interpolation zwischen Ordnungsstatistiken (Hyndman-Fan **Typ 7**, NumPy-Standard, Excel `PERCENTILE.INC`):
`h = (n − 1) · p/100`, `x = x[⌊h⌋] + (h − ⌊h⌋)(x[⌊h⌋+1] − x[⌊h⌋])`. Beispiel: Fehler [1,2,3,4] ⇒ Mittel 2,5; Median 2,5; RMSE √7,5; P90 = 3,7; P95 = 3,85.

**Fehler-CDF** (`errorCdf`): sortierte Fehler, `p = Rang / epochsWithTruth` – gleicher Nenner wie `within*`, die Kurve endet also bei `1 − failureRate`.

## Gang korrekt („Im richtigen Gang“)

Seit EP-87 hat das Ergebnis der Lab-Auswertung (`EvaluationResult.aisle`) eine Gang-Kennzahl, sobald ein Layout-Dokument vorliegt (importiertes Layout-JSON,
beim Import als `Campaign.layoutDocument` gespeichert, im Kommandozeilenwerkzeug `--layout`). Ohne Layout-Dokument fehlt der Schlüssel (Ergebnisse, Exporte und
`configHash` bleiben unverändert), die Oberfläche zeigt „Gang-Auswertung: kein Layout mit Regalen“.

**Definition** (die Aufteilung des Benchmarks, `benchmarkMetrics.ts` und `tools/sim-lab/indooro_sim/bench/metrics.py`; die Lab-Seite enthält kein eigenes
Segmentierungsverfahren, die Gänge kommen aus `deriveAisleModel` des gemeinsamen räumlichen Modells): Für jede Epoche, deren Wahrheitsposition in einem Gang liegt, ist das Ergebnis

- `correct`: die Schätzung liegt im selben Gang,
- `wrong`: die Schätzung liegt in einem anderen Gang,
- `undecided`: die Schätzung liegt in keinem Gang (auch nicht endliche Koordinaten),
- `failed`: keine Schätzung.

Die vier Anteile werden immer zusammen ausgewiesen und ergeben 1. Nenner = Epochen mit Wahrheit in einem Gang; Ausfälle zählen im Nenner (wie bei `within2/3/5`).
Epochen, deren Wahrheit in keinem Gang liegt, stehen separat in `truthOutsideAisle` und zählen nicht. `correctShare` kommt mit einem Wilson-Intervall (Annahme
unabhängiger Epochen, bei einem Lauf eher zu eng), `exploratory` ist wahr unter 100 Epochen in Gängen. Zusätzlich gibt es dieselben Zahlen für **gehende** Epochen
(außerhalb von Marker-Haltepunkten, wie die Python-Kennzahl, die Standzeiten auslässt); ohne Haltepunkte sind beide gleich.

**Einheit:** Zellen. Das Gangmodell liegt auf dem Zellraster des Layouts (1 Zelle = 1 LE); ist der Maßstab nicht 1 m je Zelle, steht die Warnung „Gang-Auswertung in Zellen,
nicht in Metern“. Die Kennzahl liest nur Wahrheits- und Schätzposition: keine Streuung, keine Gangwahrscheinlichkeit, keine Kalibrierung. Sie setzt **keine Schwelle** und hat
kein Gate und kein Urteil; was ein guter Wert ist, ist nicht entschieden. Auf Simulator- oder Datensatz-Wahrheit ist sie eine Lab-Näherung (`simulated` bzw. `extern`), kein Benchmark-Wert.

**Unterschiede zu `scripts/field/field_stats.py` („Gehzeit im richtigen Gang“):**

| | Lab | `field_stats.py` |
| --- | --- | --- |
| Gänge | disjunkte Segmente aus dem Layout (Regeln des räumlichen Modells) | Rechtecke aus Standort-Tabelle oder `type: aisle`-Elementen, dürfen überlappen |
| Schätzung in keinem Gang | `undecided`, im Nenner | zählt als nicht richtig, im Nenner |
| Tick ohne Schätzung | `failed`, im Nenner | nicht ausgewertet |
| Wahrheit in keinem Gang | `truthOutsideAisle`, nicht im Nenner | „ausgeschlossen“ |
| Standzeiten | `all` und `walking` getrennt | nur gehend |
| Wahrheit | Lab-Pipeline (Marker oder kontinuierliche Spur) | Wahrheit je Tick aus der Tick-CSV |

Der Test `src/positioning/aisleParity.test.ts` rechnet einen Fixture (`src/positioning/fixtures/aisle-parity.*`, erfundene Testdaten) auf beiden Wegen: gleiche Anzahl
„richtig“ (12) und „ausgeschlossen“ (2); die Anteile unterscheiden sich genau um die Ausfälle (Lab 12/18, Python 12/16).

## Dynamische Metriken (`DynamicMetrics`)

Berechnet auf den Endpositionen (nach zeitlichem Filter), unabhängig davon, ob Referenz vorliegt.

- **Paare:** aufeinanderfolgende gültige Schätzungen (Fehlschläge dazwischen werden übersprungen) mit `0 < dt ≤ maxGapSec` (Standard 2 s). Größere Lücken zählen nicht.
- **Sprung:** Geschwindigkeit `Schritt/dt > jumpSpeedMps` (Standard 2, in Anzeigeeinheit pro Sekunde). `jumpRate = Sprünge / Paare`; `meanStepDistance` = mittlere Schrittlänge der Paare.
  Hinweis: Echte Gehgeschwindigkeit liegt meist bei ≈ 1–1,5 m/s; 2 ist eine **Annahme** für „unplausibel“, kein Messwert.
- **Lag (`lagSec`):** nur für **Walk-Läufe mit interpolierter Referenz**. Suche `τ ∈ [−3, 3] s` (Schritt 0,1 s), das `mean |est(t) − truth(t − τ)|` minimiert. `τ > 0` heißt: die Schätzung
  hinkt der Wirklichkeit um τ hinterher. Es wird eine feste Menge von Schätzungen verwendet (jene, deren `t − τ` für alle τ im Referenzbereich liegt); `null`, wenn < 10 Punkte oder die Referenz sich nicht bewegt.
  Auflösung 0,1 s; setzt die Interpolationsannahme voraus.
- **Stationäre Präzision (`stationaryPrecision`):** je Halt (mit ≥ 2 Schätzungen) Schwerpunkt der Schätzungen; gepoolter **RMS-Abstand** der Schätzungen zu ihrem eigenen Schwerpunkt
  (Nenner = Anzahl Punkte, leichte Unterschätzung bei kleinen n).
- **Stationärer Bias (`stationaryBias`):** mittlerer Abstand Schwerpunkt → Haltposition über diese Halte.

## Präzision ≠ Genauigkeit, Glättung ≠ Genauigkeit

- **Genauigkeit (Accuracy)** = Nähe zur Wahrheit (mean/median/rmse/P95/Bias). **Präzision (Precision)** = Streuung um den eigenen Schwerpunkt (Wiederholbarkeit). Ein Verfahren kann sehr präzise
  und trotzdem falsch sein (großer Bias, z. B. falsches Pfadverlustmodell oder falscher Maßstab). Deshalb werden `stationaryPrecision` und `stationaryBias` getrennt ausgewiesen.
- **Glättung ≠ Genauigkeit:** EMA/Kalman/Geschwindigkeits-Gate reduzieren Sprünge und Streuung (bessere Präzision, weniger `jumpRate`), erzeugen aber Verzögerung (`lagSec`) und können den Bias oder
  den Fehler in Bewegung erhöhen. Eine ruhigere Spur ist **nicht** automatisch eine genauere. Bewertung immer gemeinsam: Fehler, `failureRate`, Lag, Sprungrate. Die Pipeline weist bei aktivem zeitlichen Filter darauf hin.

## Vergleiche zwischen Verfahren (`compareAlgorithms`)

Zusätzlich zu den Einzel-Metriken werden `common`-Metriken berechnet, beschränkt auf Epochen (gleiches `t`), in denen **alle** Konfigurationen eine gültige Schätzung **und** Referenz hatten
(`commonEpochs`). So wird verhindert, dass ein Verfahren besser aussieht, weil es schwierige Epochen auslässt. Auf der gemeinsamen Menge ist `failureRate = 0` (per Konstruktion); die Einzel-Metriken
bleiben daneben maßgeblich für die Verfügbarkeit. Vergleiche nur mit gleichem `stepSec` (sonst gibt es kaum identische Zeitpunkte).

## Mindeststichproben (Orientierung, keine Garantie)

- **P95 braucht ≥ 100 gültige Schätzungen**; P90 ≥ 50 als Faustregel. Darunter ist die Perzentilschätzung von Einzelwerten dominiert. Die Pipeline warnt unter 100 ausgewerteten Epochen mit „explorativ“.
- **Epochen eines Laufs sind autokorreliert** (benachbarte Sekunden sind fast dieselbe Messung). 1800 Epochen eines Laufs sind nicht 1800 unabhängige Beobachtungen.
- **≥ 3 Läufe pro Bedingung** (Standort/Gerät/Tageszeit/Personendichte) für belastbare Aussagen; weniger ⇒ **explorativ**. Aussagen über „Verfahren A ist besser als B“ benötigen wiederholte Läufe,
  unterschiedliche Pfade und idealerweise Unsicherheitsintervalle (z. B. Bootstrap über Läufe, nicht über Epochen).
- **Synthetische Daten** belegen die Funktion der Software und das Verhalten unter *angenommenen* Störungen – keine Aussage über reale Hardware (`origin` wird mitgeführt).
- **Stationäre Läufe** sagen wenig über Gehen aus (Dynamik, Verzögerung); **Walk-Läufe mit interpolierter Referenz** sind durch die Referenz selbst unsicher.

## Warnungen der Pipeline (Auswahl)

Unkalibriertes/manuelles Pfadverlustmodell (nur Verfahren, die es nutzen), unbestätigter Maßstab, keine Referenzpunkte, < 100 ausgewertete Epochen („explorativ“), synthetische Daten,
Interpolations-Annahme, unbekannte Beacon-IDs im Lauf, aktive zeitliche Glättung, fehlende Fingerprints.

## Unsicherheit und Mehrlauf-Auswertung

Implementierung: `src/positioning/uncertainty.ts`, `aggregate.ts`, `trackError.ts`; Oberfläche: Seite „Statistik & Mehrlauf“. Alle Funktionen sind rein und deterministisch (Seed).

### Wilson-Intervall (Anteile)

Für Trefferquoten (`within2/3/5`) und die Ausfallrate (k Erfolge bei n Versuchen, p = k/n, z = 1,96 für 95 %):

```
Mitte = (p + z²/2n) / (1 + z²/n)
Halbbreite = z · sqrt( p(1−p)/n + z²/4n² ) / (1 + z²/n)
Intervall = Mitte ± Halbbreite   (auf [0, 1] begrenzt)
```

Beispiel: 8 von 10 → [0,490; 0,943]. n = 0 → kein Intervall. Nenner und Zählung wie in `computeErrorMetrics`: Nenner = Epochen mit Referenz, Fehlschläge zählen als „nicht innerhalb“.
Das Wilson-Intervall setzt **unabhängige** Versuche voraus; Epochen eines Laufs sind autokorreliert, das Intervall ist daher eher **zu eng**.

### Block-Bootstrap (Mittel, Median, P90, P95)

Aufeinanderfolgende RSSI-Epochen sind autokorreliert (fast dieselbe Messung im Sekundentakt). Würden einzelne Epochen neu gezogen, entstünden Intervalle, die so tun, als gäbe es 1800 unabhängige Beobachtungen.
Deshalb werden **ganze Blöcke** mit Zurücklegen gezogen (Standard 2000 Wiederholungen, Seed fest und im Export/Bericht dokumentiert), die Statistik wird auf den zusammengesetzten Fehlern berechnet und das
Intervall ist das **Perzentilintervall** (2,5 % / 97,5 % bei 95 %). Die Statistiken sind – wie in `computeErrorMetrics` – bedingt auf eine gültige Schätzung.

**Blockdefinition:**

| Fall | Block |
| --- | --- |
| stationärer Lauf | ein Halt (identische aufeinanderfolgende Referenzen); Epochen außerhalb von Halten: feste 10-s-Segmente |
| Gehversuch | festes 10-s-Zeitsegment (ab der ersten Epoche mit Referenz) |
| mehrere Läufe gepoolt, Ebene „Läufe“ | ein Lauf = ein Block |

**Mindestzahl:** weniger als **5** nicht leere Blöcke → kein Intervall (`lo`/`hi` = null, Grund „zu wenige Blöcke“, in der Oberfläche „n. b.“). Mit weniger als 5 Läufen fällt die gepoolte Zeile daher auf
**Zeitblöcke innerhalb der Läufe** zurück; dieses Intervall erfasst nur die Streuung innerhalb der Läufe, **nicht** die zwischen Läufen (Standort, Tag, Gerät). Die Ebene „Läufe als Blöcke“ wird ab 5 Läufen verwendet.
Zusätzlich wird die Streuung der Lauf-Mediane (Min, Max, Standardabweichung) ausgewiesen.

### Einheiten

Alle Werte folgen der Anzeigeeinheit: Meter nur bei bestätigtem Maßstab, sonst Layout-Einheiten (LE); die Schwellen 2/3/5 gelten in derselben Einheit.

### Längs- und Querfehler (Gehversuche mit interpolierter Referenz)

Lokale Richtung u = normierter Vektor vom vorigen zum nächsten Referenzpunkt (zentrale Differenz). Fehlervektor e = Schätzung − Referenz.

- **Längsfehler** `along = e · u`: positiv = Schätzung **vor** der Referenz, negativ = hinterher. Eine Verzögerung (Lag) erscheint als `along ≈ −Lag · Geschwindigkeit`.
- **Querfehler** `cross = e · n`, n = (−u_y, u_x): positiv = **rechts** der Gehrichtung (Layout-y zeigt nach unten). Ein seitlicher Versatz ist reiner Querfehler.
- Stillstand (lokale Referenzgeschwindigkeit < 0,2 LE/s), Lücken > 5 s zwischen den Nachbarn und Fehlschläge werden übersprungen und gezählt. Kennzahlen: Mittel (vorzeichenbehaftet, = systematischer Anteil), Median |·|, P95 |·|.

### Regeln zur Interpretation

- **Überlappende Intervalle sind kein Beleg für Gleichheit**, nicht überlappende kein formaler Test. Für „A besser als B“ braucht es wiederholte Läufe unter derselben Bedingung und idealerweise gepaarte Vergleiche.
- Intervalle beschreiben nur die **statistische** Unsicherheit der vorliegenden Messung, nicht systematische Fehler (falscher Maßstab, unkalibriertes Pfadverlustmodell, unsichere interpolierte Referenz).
- **Synthetische** Intervalle beschreiben nur die Simulation (angenommene Störungen), keine reale Hardware.
- **Explorativ** gekennzeichnet: weniger als 3 Läufe oder weniger als 100 Epochen mit Referenz. Nur Läufe unter gleicher Bedingung poolen; die Eingabe „Bedingung“ wird in den Export übernommen.
- Leckageregeln (keine Auswertung auf Kalibrierungsläufen, kein Pfadverlustmodell vom selben Lauf) gelten unverändert; ein Verstoß bricht die Mehrlauf-Auswertung mit `LeakageError` ab.
