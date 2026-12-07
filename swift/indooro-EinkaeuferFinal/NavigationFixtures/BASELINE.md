# Navigation Baseline

Gemessen mit `swift test` (`BaselineDefectTests`) vor jeder Verhaltensaenderung.

- Basis-Commit: `d372414` (Branch `codex/stabilize-ios-navigation`)
- Datum: 2026-10-15
- Layout: `layout-demosupermarkt.json` (Raster 40 x 60) plus Test-Beacon-Raster
- Zufall: SplitMix64, feste Seeds. MapMatcher-Sprungwerte und Routenform-Anzahl haengen
  zusaetzlich von Tie-Breaks in Graph/A* (Hash-Reihenfolge) ab und schwanken zwischen
  Laeufen (12 Laeufe: Sprungverschiebung 0 bis 2 m, Routenformen 4 bis 8); die Tabelle zeigt den haeufigsten Wert
- Quelle der Defekte: `docs/NAVIGATION_REVIEW.md` C.1-C.13

Die Tests bestanden zum Messzeitpunkt, weil sie den Defekt behaupteten. Sie wurden in den Tasks
6.10 (PoseFusion, MapMatcher), 8.6 (Routenform) und 9.10 (Nearest-Neighbour) invertiert; `BaselineDefectTests.swift` existiert nicht mehr.

| Kennzahl | Wert |
| --- | --- |
| `mapmatcher.aisleChange.snappedY_m` | 55.500 |
| `mapmatcher.heading.leftSnapsHorizontal` | 0.000 |
| `mapmatcher.heading.rightSnapsHorizontal` | 1.000 |
| `mapmatcher.jump20m.snappedShiftX_m` | 0.000 |
| `mapmatcher.jump2m.snappedShiftX_m` | 0.000 |
| `mapmatcher.jump4m.snappedShiftX_m` | 0.000 |
| `mapmatcher.jump8m.snappedShiftX_m` | 0.000 |
| `posefusion.lag10s_1.2mps_conf0.7.noPredict_m` | 5.676 |
| `posefusion.lag10s_1.2mps_conf0.7.predict20Hz_m` | 0.828 |
| `posefusion.lag20s_1.3mps_conf0.2_m` | 12.099 |
| `posefusion.lag20s_1.3mps_conf0.5_m` | 8.942 |
| `posefusion.lag20s_1.3mps_conf1.0_m` | 5.942 |
| `posefusion.stationary27s_sigma1.path.noPredict_m` | 8.182 |
| `posefusion.stationary27s_sigma1.path.predict20Hz_m` | 38.122 |
| `posefusion.stationary27s_sigma1.path.ratio` | 4.659 |
| `routing.distinctEdgeSequencesFor40Starts` | 4.000 (Bereich 4-8) |
| `routing.nearestNeighbour.distinctFirstStops` | 2.000 |

## Nach den Gruppen 5-6 (Messschicht, Schaetzer, Projektion)

Gemessen mit `swift test` (`PoseEstimatorTests`, `WalkableProjectorTests`; Ausgabe `AFTER56 key=value`).
Gleiche Szenarien wie oben, Tick 0.35 s, exakte Messpunkte beim Lag-Test, Seed 42 beim Stand-Test.
Alle Schaetzer-Werte sind provisional (Spec-Defaults, Kalibrierung in Gruppe 12).

| Kennzahl | Baseline | Nach 5-6 |
| --- | --- | --- |
| Lag 20 s, 1.3 m/s, Konfidenz 1.0 | 5.942 m | 0.534 m |
| Lag 20 s, 1.3 m/s, Konfidenz 0.5 | 8.942 m | 0.967 m |
| Lag 20 s, 1.3 m/s, Konfidenz 0.2 | 12.099 m | 0.816 m (Sprung-Gate greift, siehe unten) |
| Lag 10 s, 1.2 m/s, Konfidenz 0.7 (ohne Prediction) | 5.676 m | 0.697 m |
| Pfadlaenge im Stand 27 s, sigma 1 m (Rohpunkte) | - | 128.634 m |
| Pfadlaenge im Stand 27 s, sigma 1 m (Schaetzwert) | 8.182 m ohne / 38.122 m mit 20-Hz-Prediction | 23.716 m (keine Prediction, kein Mehrfach-Update je Tick) |
| Bestaetigter 20-m-Sprung, projizierte Verschiebung x | 0.000 m (MapMatcher haengt am alten Segment) | 20.000 m |
| Gangwechsel durch Regal, projiziertes y (Zielgang y = 59.5) | 55.500 m (alter Gang) | 59.500 m |
| Links gehen, Abweichung von der horizontalen Gangmitte | Kante hing von der Blickrichtung ab | 0.000 m |

Hinweise:

- Der Stand-Pfad liegt ueber dem Baseline-Wert ohne Prediction (8.2 m), weil alpha jetzt 0.376 statt 0.22 betraegt
  (Konfidenz 0.7); gegenueber den Rohpunkten wird der Jitter um 82 % reduziert, und die 20-Hz-Verstaerkung (38 m) entfaellt.
  Ob 0.46/0.18 im Stand zu unruhig sind, entscheidet die Kalibrierung (Task 12.4).
- Bei Konfidenz 0.2 und 1.3 m/s liegt der stationaere Lag (v * dt * (1 - a) / a, ca. 1.5 m) plus ein Tick Weg ueber dem Gate
  (2.5 * 0.35 + 0.85 = 1.725 m). Folgepunkte werden gehalten und nach drei Bestaetigungen uebernommen (Sagezahn); der gemessene
  Lag ist dort kleiner, die Anzeige springt aber periodisch. Kandidat fuer die Kalibrierung (maxPlausibleSpeed / jumpMargin).

## Nach den Gruppen 7-8 (Routing, Navigations-Session)

Gemessen mit `swift test` (`RoutingTests`, `NavigationSessionTests`; Ausgabe `AFTER78 key=value`), Debug-Build.

| Kennzahl | Baseline | Nach 7-8 |
| --- | --- | --- |
| Verschiedene Kantenfolgen fuer 40 Starts innerhalb +-0.4 m (Zellmitte, ein Startknoten) | 4 (Bereich 4-8, Startpunkt an der Zellecke) | 1 |
| Verschiedene Kantenfolgen je Startknoten, Starts an der Zellecke (4 Startknoten) | - | 1 je Startknoten |
| A* auf `layout-demosupermarkt` (40 x 60), 50 Routen quer durch den Laden | Linearsuche im offenen Set (nicht gemessen) | ca. 4.9 ms je Route (Debug, M-Serie) |
| Neu gebaute Routen bei 60 s Rauschen im Stand zwischen zwei gleich weit entfernten Stopps | Route und Stopp wechselten je Positionsupdate | 0 (aktiver Stopp bleibt) |
| Neu gebaute Routen bei 3.5 s Aufenthalt in falscher Gasse (> 4 m) | Cooldown 20 s, 6 s Hold, 8 m | genau 1 (Hold 2.5 s) |
| Nearest-Neighbour-Test (`routing.nearestNeighbour.distinctFirstStops`) | 2 | 2 (wird in Gruppe 9 invertiert) |

Hinweise:

- Der Baseline-Test startete bei (20, 8), einer Zellecke: vier Startknoten sind moeglich, daher zaehlte er 4 Formen. Die Zielvorgabe
  „identisch nach dem ersten Knoten“ gilt je Startknoten (ein Start im selben Knoten ergibt immer dieselbe Kantenfolge).
  Der invertierte Test prueft deshalb an einer Zellmitte (1 Form) und an der Zellecke je Startknoten (1 Form).
- Abbiegestrafe 1.5 m, Off-Route 4.0 m / 2.5 s, Backtrack 3.0 m, Konfidenz 0.35/0.55 sind provisional (Kalibrierung Gruppe 12).

## Nach den Gruppen 9-10 (Tourenplanung, Karten-UI)

Gemessen mit `swift test` (`TourPlannerTests`; Ausgabe `AFTER910 key=value`), Debug-Build, M-Serie.
Stichprobe: 10 Touren mit je 25 zufaelligen Stopps im Demo-Layout (40 x 60), Start (20.5, 8.5), Seeds 500-509.

| Kennzahl | Baseline | Nach 9-10 |
| --- | --- | --- |
| Erster Stopp kippt bei Jitter <= 0.85 m um den Startpunkt (`routing.nearestNeighbour.distinctFirstStops`) | 2 | entfaellt: geplant wird nur bei Ereignissen; 100 Jitter-Updates aendern Plan und aktiven Stopp nie (0 Planwechsel) |
| Mittlere Pfadlaenge Nearest Neighbor, 25 Stopps | - | 271.8 m |
| Mittlere Pfadlaenge Nearest Neighbor + 2-opt, 25 Stopps | - | 251.3 m (-7.6 %) |
| Planungszeit 25 Stopps (Distanzmatrix + NN + 2-opt, Maximum aus 10 Laeufen) | A* je Vergleich (~25^2/2 Routen a ~4.9 ms) | 55.8 ms |

Hinweise:

- Die Planungszeit ist ein Debug-Wert und fast vollstaendig Dijkstra (26 Laeufe ueber den Graphen); sie faellt nur bei Planungsereignissen an.
- 2-opt-Parameter (Mindestgewinn 0.01 m, 50 Durchgaenge) sind provisional.

## Nach Task 6.1 (establish-pilot-field-measurement): 17-m-Schritt in `determinism` und `wrongAisle`

Befund: **Szenario-Artefakt, kein Pipeline-Defekt.** Beide Szenarien lassen die Bodenwahrheit im Funkloch
in einem einzigen Tick von (10.5, 9.5) nach (10.5, 26.5) springen (`SyntheticRecording.blackout(seconds:truth:)`, 17.0 m).
Ein Mensch kann das nicht (bei 1.2 m/s dauert der Weg ca. 14 s). Das Sprung-Gate des Schaetzers haelt die ersten
Folgepunkte und uebernimmt den Cluster nach `jumpConfirmations` (3) Bestaetigungen genau einmal; der groesste Schritt der
projizierten Position (17.13 m / 17.16 m) entspricht dem Sprung der Wahrheit, `projectedJumps = 1`, kein zweiter Sprung.
Auch `lagP95 = 17.14 m` stammt aus dieser einen Messung direkt nach dem Wahrheitssprung.

Folge: Aenderung nur an der Erwartung, nicht an der Pipeline. `testWrongAisleCausesExactlyOneReroute` prueft jetzt
zusaetzlich `projectedJumps == 1` und `maxProjectedStepMeters ≈ 17.0 ± 0.5`; ein Pipeline-Defekt (Gate gibt zu frueh frei,
Projektion springt auf eine ferne Kante) wuerde diesen Wert ueberschreiten oder zusaetzliche Spruenge erzeugen.
Echte Aufnahmen kennen diesen Sprung nicht: dort ist der Weg zwischen Gaengen stetig, und `maxStep` ist eine echte Kennzahl.

## Nach improve-positioning-with-motion 2.1 und 3.1-3.3 (Flag `motionAided` aus)

Beweis, dass das Verhalten mit Flag aus bitgenau gleich bleibt: Die `REPLAY ...`-Zeilen der zehn synthetischen Szenarien
(`NavigationReplayTests`, ohne den nicht deterministischen Teil `planning=`) sind vor und nach der Aenderung Zeichen fuer Zeichen
identisch (`swift test 2>&1 | grep REPLAY | sed 's/ planning=.*//'`, Diff leer; 170 Tests davor, 193 danach). Die Tabellen
oben bleiben unveraendert gueltig. Zusaetzlich pruefen `MotionRecordingTests` und `MotionAidedTests` mit `ReplayMetrics ==`:

- eine Aufnahme mit eingestreuten `step`/`heading`-Zeilen (auch ausserhalb des Zeitbereichs) liefert mit Flag aus dieselben Metriken wie ohne;
- Flag an, aber keine Bewegungszeilen (alte Aufnahme), liefert dieselben Metriken wie Flag aus (walkClean, stationary60s, dropout);
- `PoseFusionService.update` mit `motion: nil` und ohne den Parameter liefert identische Punkte.

Synthetische Kennzahlen des Bewegungsmodells (Flag an, Seeds fest, **keine Evidenz**, nur Plausibilitaet; Parameter provisional):

| Kennzahl | Flag aus | Flag an |
| --- | --- | --- |
| Pfadlaenge im Stand (stationary-Szenario, ab 5 s) | 2.92 m | 0.87 m |
| Mittlerer Lag beim Gehen (gerader Gang, Schritte + Kompass) | 3.22 m | 2.01 m |
| Tick der Uebernahme eines BLE-Sprungs im Stand | 11 | 20 |
| Tick der Uebernahme eines BLE-Sprungs beim Gehen | gleich | gleich (0 Ticks Verzoegerung) |

Die Auswertung mit echten Aufnahmen (Task 4.1) steht aus und braucht >= 5 Aufnahmen mit Truth-Markern aus zwei Orten.

## Fixtures ohne Zirkularitaet (fix-positioning-pipeline-defects, Tasks 5.1-5.4, 6.3, 6.4)

Regressionswerte, keine Feldgenauigkeit. Alle Zahlen stammen aus synthetischen Aufzeichnungen (`simulated`), erzeugt mit
festen Seeds; sie sagen nichts ueber echte Beacons, Telefone oder Maerkte.

Der Generator `SyntheticRecording` hat jetzt zwei Modelle (`signalModel`):

- `.signalTruth(SignalTruth())` (Standard): Signalkonstanten, die bewusst nicht die des Loesers sind. Referenz-RSSI -65 dBm
  (Loeser -72), Exponent 2.3 (Loeser 2.8), je Beacon ein fester Offset N(0; 1.5 dB), je Paket Fading N(0; 3.5 dB),
  Pakete alle 0.5 s mit 10 % Verlust, Empfindlichkeit -95 dBm. Ranging-Zeilen entstehen einmal pro Sekunde aus dem Mittel
  der Pakete des Fensters (nicht einmal je 0.35-s-Tick). `SyntheticFixtureConstantsTests` schlaegt fehl, wenn die
  Generatorkonstanten den Loeserdefaults gleichen oder Ranging nicht 55-65 Zeilen je Beacon und 60 s liefert.
- `.legacyCircular`: der alte Generator (Distanz plus Gauss in Metern, RSSI mit den Konstanten des Loesers). Nur fuer die
  Golden Traces und fuer den Vergleich in dieser Tabelle.

### Alt gegen neu je Szenario (`REPLAY`-Zeilen von `NavigationReplayTests`, Tick 0.35 s)

Spalten: mittlerer Lag in m / projizierte Spruenge / groesster Schritt in m / Low-Confidence-Wechsel / Reroutes.
"alt" = `.legacyCircular` mit Kalman (Zustand vor dieser Aenderung), "neu, Kalman" = `.signalTruth` mit `filterKind = .kalman`,
"neu, Zeitkonstante" = `.signalTruth` mit `filterKind = .timeConstant`, tau 2.0 s (neuer Standard).

| Szenario | alt | neu, Kalman | neu, Zeitkonstante |
| --- | --- | --- | --- |
| `stationary60s` (Stand, Jitter) | 0.09 / 0 / 0.14 / 0 / 0 | 0.91 / 0 / 0.79 / 1 / 0 | 0.98 / 0 / 1.02 / 2 / 0 |
| `walkClean` | 3.22 / 2 / 3.91 / 0 / 0 | 6.65 / 4 / 8.55 / 3 / 0 | 3.89 / 3 / 6.68 / 2 / 0 |
| `walkOutliers` | 3.08 / 2 / 3.97 / 0 / 0 | 6.28 / 3 / 9.43 / 1 / 0 | 4.20 / 3 / 6.63 / 2 / 0 |
| `dropout` | 3.60 / 1 / 5.64 / 2 / 0 | 5.21 / 4 / 8.60 / 3 / 0 | 3.86 / 4 / 5.06 / 4 / 0 |
| `longBlackout` (5 s) | 2.76 / 0 / 1.48 / 2 / 0 | 5.25 / 2 / 5.68 / 1 / 0 | 3.31 / 5 / 5.10 / 4 / 0 |
| `entranceStart` | 0.12 / 0 / 0.13 / 2 / 0 | 1.62 / 0 / 1.00 / 1 / 0 | 2.09 / 0 / 1.06 / 2 / 1 |
| `wrongAisle` | 1.50 / 1 / 17.16 / 2 / 1 | 2.70 / 1 / 18.63 / 2 / 1 | 2.31 / 2 / 16.00 / 4 / 1 |
| `determinism` | 2.41 / 1 / 17.13 / 2 / 1 | 3.29 / 1 / 14.23 / 2 / 1 | 3.68 / 2 / 17.39 / 2 / 1 |
| `events` | 1.00 / 1 / 3.77 / 0 / 0 | 1.46 / 1 / 6.51 / 2 / 1 | 0.96 / 2 / 4.90 / 2 / 0 |
| `rssiOnly` | 0.12 / 0 / 0.13 / 0 / 0 | 0.84 / 0 / 0.76 / 0 / 0 | 0.79 / 0 / 1.01 / 0 / 0 |

Lesart: Mit realistischem Rauschen (3.5 dB Fading statt 0.3 m) ist der Stand-Jitter rund zehnmal so gross wie im alten
Generator; der alte Wert war ein Artefakt. Der Kalman-Filter liegt beim Gehen mit dem 1-Hz-Ranging um 3-4 m hinter der
Wahrheit, die Zeitkonstante halbiert das, bei etwas mehr Spruengen.

### Geaenderte Schwellen auf den neuen Fixtures (Task 5.3)

Die Originalschwellen gelten unveraendert weiter: `testOriginalStrictThresholdsStillHoldOnTheLegacyGenerator` fuehrt vier der
Szenarien mit `.legacyCircular` und dem neuen Standardfilter mit den alten, strengen Erwartungen aus (gruen).
Auf `.signalTruth` gelten diese Werte (Szenarioparameter nur, wo der Generator die Semantik aendert):

| Test | alt | neu | Grund |
| --- | --- | --- | --- |
| `entranceStart` | `rerouteCount == 0`, `routeBuildCount == 2` | `rerouteCount <= 1`, `routeBuildCount in 2...3` | 3.5 dB Fading kann die Schaetzung im Stand einmal aus dem 4-m-Korridor tragen |
| `stationary60s` | `lowConfidenceToggles == 0` | `<= 2` | Konvergenzphase am Anfang schaltet einmal hin und zurueck |
| `wrongAisle` | `projectedJumps == 1`, `maxStep = 17.0 +/- 0.5` | `projectedJumps in 1...2`, `maxStep in (10, 18]` | zusaetzlicher Sprung durch Rauschen; Schritt bleibt unter Wahrheitssprung + 1 m |
| `longBlackout` | `lowConfidenceToggles == 2` | `>= 2` und gerade | Rauschen schaltet um die 5-s-Luecke herum mehrfach |
| `testRecordLinesRoundTripThroughJSONLines` | 1 s Stand | 3 s Stand | Ranging kommt jetzt einmal je Sekunde, 1 s ergibt keine Messzeile |

### A/B der Distanzfilter (Task 6.3)

Auf der committeten synthetischen Fixture `synthetic-testraum-2026-10-19-1` (`FilterKindComparisonTests`, Zeilen `FILTERAB`,
Strategie `trilateration`; Fehler gegen die Referenzspur in m, simulated):

| Filter | median | p90 | p95 | within2 | within3 | jumpRate |
| --- | --- | --- | --- | --- | --- | --- |
| Kalman (alt) | 3.09 | 5.67 | 6.15 | 0.31 | 0.48 | 0.019 |
| tau 0.5 s | 0.59 | 2.44 | 3.12 | 0.82 | 0.94 | 0.082 |
| tau 1.0 s | 0.57 | 2.62 | 3.27 | 0.78 | 0.93 | 0.068 |
| **tau 2.0 s (Standard)** | 0.60 | 3.20 | 3.67 | 0.69 | 0.87 | 0.073 |
| tau 3.0 s | 0.60 | 3.61 | 4.15 | 0.65 | 0.77 | 0.060 |

Stand-Jitter in `stationary60s` (groesster Schritt / Low-Confidence-Wechsel, ein Seed): Kalman 0.79 m / 1; tau 1.0 s 4.41 m / 4;
tau 2.0 s 1.02 m / 2; tau 3.0 s 1.12 m / 2; tau 4.0 s 1.01 m / 2.

Entscheidung: Standard `.timeConstant`, tau 2.0 s. Der Kalman-Filter ist auf der Fixture klar schlechter (Median 3.09 m
statt 0.60 m). Im Stand ist die Zeitkonstante etwas unruhiger als Kalman (1.02 gegen 0.79 m groesster Schritt), ein
groesseres tau (3.0 s, 4.0 s) aendert das kaum (1.12 m, 1.01 m), kostet aber Lag (walkClean 4.46 m, 4.59 m gegen 3.89 m) und
Genauigkeit auf der Fixture; ein kleineres tau (1.0 s) ist im Stand deutlich schlechter. tau 2.0 s ist zugleich der Wert der
Spezifikation und bleibt provisional bis zur Kalibrierung mit echten Aufnahmen. Ein Seed je Szenario, die Unterschiede
von wenigen Zehntelmetern liegen im Rauschen der Seeds.

### Hinweis zum Lag der Distanzfilter (Task 6.4)

Die Werte "ca. 5 s" (RSSI-Tick, 0.35 s) und "ca. 15 s" (Ranging, ca. 1 Hz) im Audit sind Rechnung, keine Messung:
Kalman im eingeschwungenen Zustand mit Q = 4.0 und R = 0.02 hat die Verstaerkung K = 0.068 je Update, die Zeitkonstante
betraegt rund 14.7 Updates. Die Zeitkonstante des neuen Filters ist in Sekunden definiert (Verstaerkung `1 - exp(-dt / tau)`,
63.2 % eines Sprungs nach tau, unabhaengig von der Update-Rate); die Replay-Tabelle oben misst den Lag am synthetischen
Szenario, nicht an echten Aufnahmen.

## Outlier and stale handling (simulated)

Change `add-positioning-outlier-and-stale-beacon-handling` (EP-37). Flag `BeaconPositioningConfig.outlierRejection`, default
off; all thresholds provisional. Synthetic fixtures; regression values, not field evidence. Existing rows above are unchanged.
Values come from `swift test --filter NavigationReplayTests` (Linux, swift:6.2-noble, 2026-12-07); each row is one seed.

Recording `walkOutliers` of `testIsolatedOutliersAddNoJumpsAndNoReroute` (seed 33, every 9th tick +6 m on the nearest beacon),
generator `.legacyCircular` (distance plus Gaussian metres, consistent distances), jump gate and estimator unchanged:

| Filter | Flag | jumps | max step (m) | reroutes | gated | dropped ticks |
| --- | --- | --- | --- | --- | --- | --- |
| timeConstant | off | 1 | 3.53 | 0 | 0 | 0 |
| timeConstant | on | 1 | 4.00 | 0 | 6 | 0 |
| kalman | off | 2 | 3.97 | 0 | 0 | 0 |
| kalman | on | 3 | 4.01 | 0 | 6 | 0 |

Clean recording (same walk, no spikes, `.legacyCircular`): flag on equals flag off in every metric, nothing gated, nothing
dropped (`testWalkCleanGated`). Result: the flag is marginally worse than off on `projectedJumps` (kalman, +1) and
`maxProjectedStepMeters` (+0.4 to +0.5 m) on this one seed; the requirement "not worse" of tasks.md 4.2 is therefore not met
(open, see the PR). The default stays off.

Same walk with the default generator `SignalTruth` (RSSI converted with constants that differ from the solver's on purpose,
distances biased by up to several metres, see "Fixtures ohne Zirkularitaet"):

| Recording | Filter | Flag | jumps | max step (m) | gated | dropped ticks (of 67) |
| --- | --- | --- | --- | --- | --- | --- |
| walkClean | timeConstant | off | 3 | 6.68 | 0 | 0 |
| walkClean | timeConstant | on | 4 | 5.95 | 1 | 17 |
| walkClean | kalman | off | 3 | 8.66 | 0 | 0 |
| walkClean | kalman | on | 4 | 9.68 | 1 | 39 |
| walkOutliers | timeConstant | off | 3 | 6.63 | 0 | 0 |
| walkOutliers | timeConstant | on | 8 | 6.35 | 4 | 27 |
| walkOutliers | kalman | off | 3 | 8.42 | 0 | 0 |
| walkOutliers | kalman | on | 4 | 7.80 | 4 | 47 |

On biased distances the leave-one-out step drops a beacon in 25 to 70 percent of the ticks of a clean walk, because the largest
residual is a systematic bias and not an inconsistent beacon. The values show that the residual limit 3.0 m and the factor 0.6
are not suitable for such data; they are guesses (design D2) and are not changed here.

Property P5 (spiked input never solved worse with the flag): worst excess of the flagged error over the clean error in 200
seeded cases (simulated): 1.38 m; the literal bound in `PositioningRobustnessPropertyTests.spikeErrorBoundMeters` is 2.0 m
(provisional). Scenarios `allBeaconsStep` (all beacons +6 m at one tick, dense layout, ranging): 0 reroutes, 0 s unknown, 2
readings gated, both filters; `clockBackStep` (clock steps back 30 s, silence after the step): 4 beacons expired by the clock
rule, position live again afterwards.
