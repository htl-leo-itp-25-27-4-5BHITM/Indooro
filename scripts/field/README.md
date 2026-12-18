# Auswertungsskripte Feldmessung (`scripts/field/`)

Python 3, nur Standardbibliothek. Alle Aufrufe aus dem Repo-Wurzelverzeichnis mit `python -I`.
Grundlage: `docs/pilot-readiness/hardware/MEASUREMENT_PROTOCOL.md`, Abschnitt 7.

## Dateien

| Datei | Zweck | Task |
| --- | --- | --- |
| `check_recording_anonymized.py` | Prueft Aufnahmen (JSON Lines) auf Geraete-, Personen- und Freitext-Kennungen | 4.5 |
| `anonymize_recording.py` | Entfernt `shopName` und ersetzt Stopp-Titel durch `stop-<id>` | 4.5 |
| `validate_recording.py` | Prueft eine Aufnahme als Zeitachse (Uhrspruenge, Luecken, fehlende Marker) und die Anonymitaet | harden-field-scripts |
| `import_recordings.py` | Anonymisiert, prueft und uebernimmt Aufnahmen nach `NavigationFixtures/recordings/` | 4.5, 5.2 |
| `tune_quality_thresholds.py` | Reliability table (correct-aisle rate per confidence bin 0.1 and spread bin 1 m) from the replay quality CSV; chooses nothing | EP-07 5.3 |
| `field_stats.py` | Positionsfehler je Marker, Gang-Anteil, Reroutes, Stoppwechsel, Replay-Tabelle | 4.4 |
| `analyze_walk.sh` / `analyze_walk.py` | Eine Aufnahme in einem Befehl: anonymisieren, Replay, Statistik, Report | 5.1, 5.2 |
| `walk_report.py` | Hoerbare Beacons je Position, Spruenge, fremde iBeacons (Baustein von `analyze_walk`) | 5.2 |
| `fetch_layout.py` | Aktives Layout eines Marktes lesend holen (zwei GET-Aufrufe) | 5.1 |
| `compare_positioning.sh` / `compare_positioning.py` | Eine Aufnahme mit `indooro-replay` durch eine oder mehrere Positionierungsstrategien spielen und auswerten | #195 |
| `positioning_verdict.py` | Wendet die Entscheidungsregel `POSITIONING_DECISION.md` auf mehrere Vergleiche an | #195 |
| `make_synthetic_walk.py` | Erzeugt die synthetische Probe-Aufnahme `NavigationFixtures/synthetic/` (keine Messung) | 5.1 |

Tests: `python -I -m unittest discover scripts/field`

## Eine Aufnahme in einem Befehl (Feldtag)

```text
python -I scripts/field/fetch_layout.py --store SPAR-Leonding-002 --out swift/indooro-EinkaeuferFinal/NavigationFixtures/layouts/spar-leonding-002.json
scripts/field/analyze_walk.sh swift/indooro-EinkaeuferFinal/NavigationFixtures/incoming/<datei>.jsonl \
  --layout swift/indooro-EinkaeuferFinal/NavigationFixtures/layouts/spar-leonding-002.json \
  [--markers docs/pilot-readiness/hardware/sites/testraum.md] [--site testraum] [--out REPORT.md]
```

- Ohne Dateiargument gilt die neueste `*.jsonl` in `NavigationFixtures/incoming/`. Das Original bleibt unveraendert.
- Ablauf: anonymisierte Kopie und Pruefung (bei Verstoss Exit 1, kein Replay) -> `swift test --filter FieldExportTests/testFieldReplayOfSingleRecording`
  (unveraenderte App-Pipeline, Standardkonfiguration) -> `field_stats.py` -> Report.
- Ausgabe in `NavigationFixtures/exports/` (gitignored): `<name>.anon.jsonl`, `<name>-ticks.csv`, `<name>-replay.txt`, `<name>-report.md`.
  Der Report folgt `hardware/reports/0000-synthetic-baseline.md` (Replay-Zeile) und ergaenzt Spruenge, Fehler je Marker und hoerbare Beacons je Position.
- Layout: `--layout`, sonst `sites/layout-<site>.json`, `Tests/.../Resources/layout-<site>.json`, `NavigationFixtures/layouts/<site>.json`.
  Akzeptiert auch die Antwort von `layout/current` (mit `layout`-Schluessel).
- Dateien, deren Name mit `synthetic-` beginnt, bekommen im Report den Kasten SYNTHETISCH. Alle anderen gelten als Feldaufnahme.
- Exit 0 Report geschrieben, 1 Anonymisierung oder Replay fehlgeschlagen, 2 Aufruf- oder Eingabefehler (fehlendes Layout, Datei).
- Der Gang-Anteil braucht eine Gang-Tabelle in der Standort-Datei; Layouts aus dem Backend haben keine Elemente vom Typ `aisle`.
- `scan`-Zeilen (iBeacons ohne Layout-Treffer) listet der Report; der Replay ignoriert sie.

## Strategien auf einer Aufnahme auswerten (`indooro-replay`)

Spielt eine Aufnahme durch eine oder mehrere Positionierungsstrategien (Standard: `trilateration`, die bisherige App-Pipeline) und liefert Kennzahlen je Strategie.
Nichts wird eingeschaltet, nichts ans Backend geschrieben. Regel für die Entscheidung: `docs/pilot-readiness/hardware/POSITIONING_DECISION.md`.

```text
scripts/field/compare_positioning.sh swift/indooro-EinkaeuferFinal/NavigationFixtures/incoming/<datei>.jsonl --store SPAR-Leonding-002
scripts/field/compare_positioning.sh <datei>.jsonl --layout <layout.json> [--warmup SEKUNDEN] [--work-dir DIR]
python -I scripts/field/positioning_verdict.py swift/indooro-EinkaeuferFinal/NavigationFixtures/exports/*-comparison.json
```

- Ohne Dateiargument gilt die neueste `*.jsonl` in `NavigationFixtures/incoming/`. Das Original bleibt unverändert; ausgewertet wird eine anonymisierte, geprüfte Kopie (wie bei `analyze_walk.sh`).
- Layout: `--layout`, sonst mit `--store` die Datei `NavigationFixtures/layouts/<storeCode klein>.json`. Fehlt sie, wird das Layout **lesend** geholt (zwei GET-Aufrufe, `fetch_layout.py`); `--refresh-layout` holt es neu. Ohne beides sucht das Skript wie `analyze_walk.sh` (synthetische Aufnahmen finden ihr Layout daneben).
- Ablauf: Anonymisierung und Prüfung -> `swift run --package-path swift/indooro-EinkaeuferFinal/Packages/IndooroKit indooro-replay` (läuft auf macOS und Linux, baut beim ersten Mal einige Minuten) -> Kurzfassung auf der Standardausgabe.
- Alle Strategien (Standard: `trilateration`, weitere mit `--strategies a,b`) bekommen dieselben Beobachtungen, dieselbe virtuelle Uhr (Tick 0,35 s ab der ersten Zeile), dieselbe Aufwärmphase und dasselbe Layout. Die Kennzahlen (Median, P90, P95, Anteil ≤ 2/3/5 m, Ausfallrate, Sprungrate) folgen `tools/beacon-lab/docs/METRICS.md`.
- Ausgabe in `NavigationFixtures/exports/` (gitignored): `<name>-comparison.csv` (eine Zeile je Tick mit Wahrheit und allen Strategien), `<name>-comparison.json` (Schema `indooro-position-comparison/2`; das Lab liest bis EP-11 nur `/1`: `tools/beacon-lab/docs/IMPORT_FORMATS.md`), `<name>-comparison.txt` (Kurzfassung), `<name>-<strategie>-ticks.csv`, z. B. `<name>-trilateration-ticks.csv` (Format von `NavigationReplay.csv`, lesbar für `field_stats.py`).
- Die Herkunft (`origin`: `measured`, `simulated`, `external`, `unknown`) kommt nur aus einer ausdrücklichen Angabe in der `session`-Zeile (Format `/3`); der Dateiname zählt nicht. `simulated` und `external` tragen in jeder Ausgabe die Kennzeichnung SYNTHETIC (not a measurement), `unknown` (alle `/2`-Aufnahmen) zählt nicht als gemessen. Diese Zahlen nie zitieren.
- **Grenze:** Der Replay vergleicht Schätzer auf denselben Eingaben, nicht die Funkschicht. Mit nur einer Strategie (Standard) gibt es keinen Kandidaten und keine Entscheidung (`positioning_verdict.py`: "no candidate strategy: no decision applicable").
- Exit 0 fertig, 1 Anonymisierung oder Vergleich fehlgeschlagen, 2 Aufruf- oder Eingabefehler (Datei, Layout, Markt-Code), 3 keine Epoche mit Referenz (keine Wahrheitsmarken; die Positionen sind geschrieben, Kennzahlen fehlen).
- Direkter Aufruf ohne Wrapper: `swift run --package-path swift/indooro-EinkaeuferFinal/Packages/IndooroKit indooro-replay <datei>.jsonl --layout <layout.json> [--strategies a,b] [--out DIR] [--name NAME] [--warmup S]`. Ohne `--out` wird nichts geschrieben.

## Auswertung mit einem Befehl

Nach dem Feldtag alle Aufnahmen eines Ordners auf einmal auswerten und die Entscheidung nach `POSITIONING_DECISION.md` ableiten (braucht macOS mit Xcode, weil Replay und Vergleich `swift` nutzen):

```text
scripts/field/evaluate_field_day.sh <ordner-mit-aufnahmen> [--out <dir>] [--no-lab-import]
scripts/field/evaluate_field_day.sh swift/indooro-EinkaeuferFinal/NavigationFixtures/incoming --store SPAR-Leonding-002
```

- Ablauf: (1) jede Aufnahme anonymisieren und prüfen, bei einem Verstoß Abbruch, bevor etwas ausgewertet wird (Originale bleiben unverändert); (2) je Aufnahme `analyze_walk` und der Replay mit `indooro-replay`; (3) `positioning_verdict` über alle Läufe mit Rolle `evaluation`; (4) Übergabeordner fürs Positioning Lab (`--no-lab-import` überspringt ihn, ohne `tools/beacon-lab` wird er übersprungen); (5) `BERICHT.md`; (6) `KOMMENTAR_195.md`.
- Layout: `--layout DATEI` oder `--store` (Standard `SPAR-Leonding-002`; lokale Datei, sonst lesend vom Backend wie bei `compare_positioning.sh`). Offline (ohne Netz) nur mit `--layout`; `--offline` verbietet jeden Netzzugriff und bricht mit Exit 2 ab, wenn das Layout lokal fehlt.
- Ausgabe in `--out` (Standard `NavigationFixtures/exports/feldtag-<Datum>/`, gitignored): `BERICHT.md` (Ergebnis BESSER / GLEICHWERTIG / SCHLECHTER / GEMISCHT / EXPLORATIV, Tabelle je Lauf, erfüllte und nicht erfüllte Bedingungen in Klartext, nicht gezählte Läufe mit Grund), `KOMMENTAR_195.md` (zum Einfügen als GitHub-Kommentar in #195), `VERDICT.txt`, `reports/`, `work/`, `anonymized/`, `lab-import/`.
- Grenzfall Raten: Ein Unterschied von genau 1 Prozentpunkt (Ausfall- oder Sprungrate, in beide Richtungen) liegt noch in der Toleranz und zählt als gleich; Bedingung 4 und 5 („höchstens +1 Prozentpunkt“) sind dann erfüllt. Erst mehr als 1 Prozentpunkt ist schlechter oder besser.
- Läufe zählen nur nach Abschnitt 3 des Dokuments. Zusätzlich zur Rolle und den 100 Epochen schließt das Werkzeug Läufe aus, in denen ein Layout-Beacon nie gehört wurde oder der Report nicht durchlief. Ob alle Wahrheitsmarken da sind und die Aufnahme unverändert ist, prüft der Mensch (steht im Bericht).
- Exit 0, sobald ein Bericht geschrieben ist, **auch bei SCHLECHTER** (das ist ein gültiges Ergebnis). Exit 1 bei einem Fehler (Anonymisierung, Werkzeug), Exit 2 bei Aufruffehlern (Ordner, Layout, kein `swift`).
- **Schattenbetrieb:** `shadow_comparison()` in `evaluate_field_day.py` ist der Einhängepunkt. Liefert sie den Pfad einer `<name>-comparison.json`, ersetzt das den Replay-Vergleich; Regel, Bericht und Kommentar bleiben gleich.
- **Probelauf ohne iPhone:** `python -I scripts/field/make_synthetic_recordings.py --out-dir /tmp/probe --layout-out /tmp/probe/layout.json`, dann `scripts/field/evaluate_field_day.sh /tmp/probe --layout /tmp/probe/layout.json --no-lab-import`. Die Dateien heißen `rehearsal-*` (drei gute Bewertungsläufe, ein absichtlich schlechter ohne Beacon 4, eine Kalibrierung); der Bericht trägt den Kasten PROBELAUF. Diese Zahlen nie zitieren.
- Tests: `python3 -I -m unittest discover -s scripts/field -p 'test_*.py'` (läuft auch auf Linux, CI `field-tools.yaml`). Die Swift-Schritte sind dort durch `stub_swift.py` ersetzt; der echte Replay und Vergleich laufen nur auf macOS.

## Import und Anonymisierungspruefung

```text
python -I scripts/field/import_recordings.py --site testraum --date 2026-10-20 --move
```

- Liest alle `*.jsonl` aus `swift/indooro-EinkaeuferFinal/NavigationFixtures/incoming/` (sortiert).
- Schreibt akzeptierte Dateien als `testraum-2026-10-20-<n>.jsonl` nach `.../recordings/`.
  `n` laeuft ab der hoechsten vorhandenen Nummer fuer dieselbe Standort- und Datumskombination.
- Vorhandene Dateien werden nie ueberschrieben. Abgelehnte Dateien werden nie geschrieben und nie verschoben.
- Ohne `--move` bleibt das Original erhalten. Mit `--move` wird es nach dem Schreiben entfernt.
- `--dry-run` zeigt nur, was passieren wuerde.
- Exit 1, wenn eine Datei abgelehnt wurde. Exit 2 bei Aufrufsfehlern.
- Eigene Ordner: `--incoming DIR` und `--recordings DIR`.

Einzelne Datei pruefen oder anonymisieren:

```text
python -I scripts/field/check_recording_anonymized.py aufnahme.jsonl
python -I scripts/field/check_recording_anonymized.py --allow-uuid 1234ABCD-... aufnahme.jsonl
python -I scripts/field/anonymize_recording.py roh.jsonl anonym.jsonl
```

Format `indooro-recording/2`: Die Pruefung akzeptiert zusaetzlich `session` (Schema, App, Hardware-Modell, iOS-Version, optional Szenario/Rolle), `sync` (`label` = `sync-<n>`) und das optionale Feld `marker` (`M<n>`) in `truth`. Alle drei haben feste Muster und keinen Freitext; `session` mit weiteren Feldern wird abgelehnt. Die Analyse-Skripte ignorieren `session` und `sync`.

Format `indooro-recording/3` (`recording/README.md`): Der Pruefer akzeptiert die Sitzungszeile mit `origin` (`measured`, `simulated`, `external`), `receiver`, `environment`, `beacons` und `source` mit herkunftsabhaengigen Pflichtfeldern, `truth.kind`, `shadow`-Zeilen und prueft, dass die `/3`-Sitzungszeile die erste und einzige ist. `/2` verhaelt sich wie zuvor. `make_synthetic_recordings.py` schreibt `/3` mit `origin: simulated`. Die Herkunft einer Auswertung kommt aus der Kopfzeile (`recording_origin.py`), nie aus dem Dateinamen: `/2`-Aufnahmen und Aufnahmen ohne `origin` sind UNBEKANNT und zaehlen in `positioning_verdict.py` nicht als Messnachweis; nur `origin: measured` zaehlt, simulierte Aufnahmen nur mit `--allow-rehearsal` (Generalprobe).

- `--allow-uuid` erlaubt zusaetzliche Beacon-UUIDs. Standardmaessig erlaubt ist die Projekt-UUID aus `BEACON_STANDARD.md`.
- `--allow-free-text` erlaubt `shopName` und Stopp-Titel. Fuer Import und Anonymisierung nicht noetig.
- Exit 1 bei Verstoessen, Ausgabe `<datei>:<zeile>: <grund>`. Exit 2, wenn eine Datei nicht lesbar ist.
- `anonymize_recording.py` schreibt die Ausgabe nur, wenn die Pruefung danach keinen Verstoss meldet.

## Anonymisierung

`anonymize_recording.py [Optionen] IN OUT` (Details: `openspec/changes/archive/2026-12-12-add-recording-anonymisation-tool/`).

**Ohne Optionen** (wie bisher, Ausgabe byteidentisch): `layout.shopName` wird entfernt, Stopp-Titel werden zu `stop-<id>`, Zeilen werden
sortiert und kompakt neu geschrieben. **Bleibt bewusst:** Layout-Beacon-Kennungen (`Indooro1`, Teil des Ladenlayouts), Wahrheitspositionen
und Wegpunkte, `scenario`, `role` und die gesamte Herkunft (`schema`, `origin`, `source`, `beacons`, `environment`, `shadowMode`).
Kein Schritt aendert die Herkunft; ein Waechter bricht sonst mit Exit 1 ab, ein `/2` wird nie zu `/3` und bekommt nie ein `origin`.

| Option | Wirkung | Beispiel |
| --- | --- | --- |
| `--time relative` | kleinstes `t` wird `0.0`, Abstaende bleiben (auf 1e-6 s). Besuchstag und -uhrzeit entfallen. Ein Verweis ueber die Uhrzeit (Papiernotiz zu `sync`) geht verloren, nur das `label` bleibt. `validate_recording.py` meldet danach den Hinweis `t-implausible` (nur Hinweis, Exit 0). | `... --time relative roh.jsonl anonym.jsonl` |
| `--scan-ids pseudonymise` | jedes fremde (`major`, `minor`) der `scan`-Zeilen wird durch ein anderes zufaelliges Paar ersetzt (gleiches Paar, gleiches Ergebnis; nie ein Paar der Eingabe). Die Zuordnung wird weder gespeichert noch ausgegeben. | `--scan-ids pseudonymise` |
| `--scan-ids drop` | alle `scan`-Zeilen entfernen | `--scan-ids drop` |
| `--seed N` | nur mit `pseudonymise`, fuer Tests. **Warnung:** ein veroeffentlichter Seed erlaubt, die Paare bei kleinem Kennungsraum zurueckzurechnen; im Betrieb weglassen. | `--scan-ids pseudonymise --seed 1` |
| `--coarsen-session` | `deviceModel` auf die Familie (`iPhone15,3` wird `iPhone`), `os` auf die Hauptversion (`iOS 18.1.1` wird `iOS 18`), bei `measured` /3 folgt `receiver`. `simulated` und `external` bleiben unveraendert. **Nicht fuer Kalibrierungsdaten** (Kalibrierung je Geraet braucht das exakte Modell). | `--coarsen-session` |
| `--drop-denied-keys` | verbotene Schluessel der Pruefung (`deviceName`, `udid`, ...) in jeder Tiefe entfernen, nie hashen. Ohne die Option lehnt die Pruefung die Datei weiter ab. | `--drop-denied-keys` |
| `--manifest PATH` | Manifestpfad statt `OUT.anonymisation.json` | |

Manifest `indooro-anonymisation-manifest/1` (neben jeder Ausgabe): SHA-256 und Zeilenzahl je Typ von Eingabe und Ausgabe, `schema`,
aufgeloeste `origin`, angewendete `steps` mit Zaehlern (bei `drop-denied-keys` die Schluesselnamen), `checker: passed`. Nie enthalten:
Dateinamen, Pfade, Seed, Zuordnungen, entfernte Werte, Zeitstempel des Laufs. Das Manifest ist kein Beleg fuer die Herkunft; das ist die
Kopfzeile. `import_recordings.py` und `analyze_walk.py` nutzen weiter nur die Standardschritte und schreiben kein Manifest.

Exit: 0 geschrieben (Ausgabe und Manifest); 1 Pruefung oder Herkunftswaechter lehnt ab, nichts geschrieben; 2 Aufruf oder Ein-/Ausgabe
(gleiche Datei, Ausgabe oder Manifest existiert, `--seed` ohne `pseudonymise`, Manifest nicht schreibbar: die Ausgabe wird wieder entfernt).

## Aufnahme auf Zeitachse pruefen

`check_recording_anonymized.py` prueft jede Zeile fuer sich. `validate_recording.py` prueft zusaetzlich, ob die Zeilenfolge
als Aufnahme brauchbar ist (Change `harden-field-scripts`). Es aendert, sortiert oder repariert die Aufnahme nie; der Replay
sortiert weiterhin nach `t`.

```text
python3 -I scripts/field/validate_recording.py [--strict] [--json] DATEI...
python3 -I scripts/field/validate_recording.py swift/indooro-EinkaeuferFinal/NavigationFixtures/synthetic/synthetic-testraum-2026-10-19-1.jsonl
```

Ausgabe (echter Lauf auf der committed Probe-Aufnahme):

```text
swift/indooro-EinkaeuferFinal/NavigationFixtures/synthetic/synthetic-testraum-2026-10-19-1.jsonl: in Ordnung (1002 Zeilen, 206 s, 788 Messungen)
```

Beispiele fuer Befunde (Form, je Zeile `<datei>:<zeile>: <Schwere> [<code>] <Meldung>`):

```text
aufnahme.jsonl:57: Fehler [time-backwards] t=1000.0 liegt 62.0 s vor dem bisherigen Maximum 1062.0 (Uhr zurueckgestellt?)
aufnahme.jsonl:121: Warnung [measurement-gap] 14.2 s ohne Messung (Zeile 120 bis 121)
```

| Code | Schwere | Bedeutung | Schwelle (vorlaeufig) |
| --- | --- | --- | --- |
| `empty` | Fehler | keine nicht-leere Zeile | – |
| `time-backwards` | Fehler | Zeile liegt mehr als 5 s vor dem bisherigen Maximum von `t` (einmal je Ausreisser) | 5 s |
| `time-jump` | Fehler | mehr als 3600 s zwischen zwei aufeinanderfolgenden Zeilen | 3600 s |
| `time-backwards-small` | Hinweis | 1 s bis 5 s zu frueh (zwei Schreib-Threads oder Uhr) | 1 s |
| `t-implausible` | Hinweis | `t` ausserhalb 2020-01-01 bis 2100-01-01 UTC (einmal je Datei mit Anzahl) | – |
| `measurement-gap` | Hinweis | mehr als 10 s zwischen zwei `measurement`-Zeilen | 10 s |
| `no-measurement` | Hinweis | keine `measurement`-Zeile | – |
| `no-truth` | Hinweis | keine getippte `truth`-Zeile (`kind: continuous` zaehlt nicht); nicht bei Rolle `calibration`, nicht bei Herkunft `simulated`/`external` mit Wahrheitsspur (dann `truth-track`) | – |
| `truth-track` | Info | keine getippte `truth`-Zeile, Herkunft `simulated` oder `external` (nach `recording/README.md`), mindestens eine `truth`-Zeile `kind: continuous`; nennt Punktzahl und Herkunft; zaehlt nie als Warnung (nicht fuer `--strict`, Zusammenfassung, Importnotizen, Exit). `--json`: Liste `infos`, `stats.trackPoints` | – |
| `short-recording` | Hinweis | kuerzer als 30 s (nur ohne Zeitachsenfehler) | 30 s |
| `marker-moved` | Hinweis | derselbe `marker` auf `truth`-Zeilen mehr als 1 m auseinander | 1 m |
| `rssi-implausible` | Hinweis | `measurement.rssi` ausserhalb -110 bis -20 (0 heisst meist unbekannt) | -110 / -20 |

`step`- und `session`-Zeilen zaehlen nicht fuer die Reihenfolge (der Schrittzaehler stempelt das Intervallende). Je Code werden
hoechstens 5 Vorkommen aufgelistet, der Rest wird gezaehlt (`... und N weitere`).

**Alle Schwellen sind vorlaeufige Schaetzwerte, keine Messwerte.** Sie stehen in `validate_recording.Limits`. Echte Werte
brauchen die ersten Feldaufnahmen des Teams; ein Hinweis ist ein Anlass zum Nachsehen, kein Urteil ueber die Aufnahme.

Exit: 0 kein Verstoss und kein Fehler (Hinweise stoeren nicht), 1 Verstoss der Anonymitaetspruefung oder Zeitachsenfehler
(mit `--strict` auch ein Hinweis), 2 Datei nicht lesbar (eine Zeile `Fehler: ...` auf stderr). `--json` schreibt ein Dokument je Datei
und Zeile mit sortierten Schluesseln (`file`, `ok`, `violations`, `errors`, `warnings`, `stats`, `totals`), bei gleicher Eingabe
byte-gleich.

Wo die Pruefung laeuft: `import_recordings.py` lehnt eine Datei mit Zeitachsenfehler ab (`Zeile N: [code] ...`) und druckt
Hinweise als `Hinweis:` unter der uebernommenen Datei (Exit-Code unveraendert). `analyze_walk.sh`, `compare_positioning.sh` und
`evaluate_field_day.sh` brechen bei einem Zeitachsenfehler vor dem Swift-Schritt ab; der Report von `analyze_walk` hat bei
Hinweisen den Abschnitt „Aufnahmequalitaet“, der Feldtag-Bericht nennt sie je Aufnahme unter „Fehler und Hinweise der Werkzeuge“.
`evaluate_field_day.sh` prueft zuerst, ob der Ordner existiert (Exit 2), dann ob Swift da ist.

## Statistik

```text
# 1. Ticks exportieren (im Ordner swift/indooro-EinkaeuferFinal)
FIELD_EXPORT_DIR=/pfad/zu/exports swift test --filter FieldExport

# 2. Statistik (im Repo-Wurzelverzeichnis)
python -I scripts/field/field_stats.py \
  --layout docs/pilot-readiness/hardware/sites/layout-testraum.json \
  --markers docs/pilot-readiness/hardware/sites/testraum.md \
  --ticks /pfad/zu/exports/testraum-1-ticks.csv /pfad/zu/exports/testraum-2-ticks.csv \
  --source est --replay-lines replay.txt --out tabelle.md
```

- `--ticks`: eine oder mehrere `*-ticks.csv`-Dateien. Mehrere Aufnahmen werden zusammen gepoolt.
- `--markers`: Standort-Datei mit Marker-Tabelle (`| Marker | x_m | y_m | Beschreibung |`) und optionaler Gang-Tabelle (`| Gang | x_m | y_m | width_m | height_m |`). Zeilen mit `(Mensch` sind Platzhalter und werden ignoriert.
- `--layout`: Gaenge aus dem Layout-JSON (Elemente mit `type: "aisle"`), nur wenn die Standort-Datei keine Gang-Tabelle hat.
- `--source est|proj`: Positionsquelle, Standard `est`.
- `--min-window SEKUNDEN`: Mindestdauer einer Standzeit, Standard 20.
- `--replay-lines FILE`: Zeilen `REPLAY <name> key=value ...` aus `swift test` als Zusatztabelle.
- `--out FILE.md`: Tabellen in Datei schreiben. Ohne Angabe Ausgabe auf der Standardausgabe.

Berechnung:

- Standzeit-Fenster: Truth-Ticks mit gleicher Koordinate, zeitlich nah beieinander (Start und Ende des Long-Press), mindestens `--min-window` lang. Jedes Fenster wird dem naechsten Marker innerhalb von 0,75 m zugeordnet, sonst als `kein Marker (x / y)` gefuehrt.
- Fehler: Abstand zwischen Schaetzung und Wahrheit (Mittel der Truth-Koordinaten des Fensters) fuer alle Ticks im Fenster.
- Gehzeit: Ticks ausserhalb der Standzeit-Fenster zwischen erstem und letztem Truth-Tick. Die Wahrheit wird zwischen den Gruppenmitten zeitlich interpoliert. Der Anteil zaehlt Ticks mit Schaetzung im selben Gang-Rechteck wie die Wahrheit. Wahrheit ausserhalb aller Gaenge wird ausgeschlossen und separat gezaehlt.
- Reroutes: Ticks mit `route_rebuild = 1`. Stoppwechsel: Ticks mit `stop_change = 1`. Die CSV enthaelt keine Events, deshalb ist die Zuordnung zu Events nicht moeglich.
