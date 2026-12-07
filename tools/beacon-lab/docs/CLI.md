# Kommandozeile (Headless-Auswertung)

`npm run cli -- evaluate` wertet **eine** Aufzeichnung ohne Browser aus: gleiche Pipeline (`runPositioning`), gleiche Metriken, Ergebnis als JSON.
Zweck: wiederholbare Auswertung, Diff zweier Läufe, Regressionsprüfung in CI.

## Grenze: kein Entscheidungswerkzeug

Das Lab rechnet **Näherungen** (AD-6), keine Portierung der iOS-Schätzer. Die Kommandozeile gibt dieselben Zahlen aus und sagt das im Ergebnis:
`cli.engine` ist immer `"lab-approximation"`, `cli.engineNote` erklärt es. Entscheidungen über die App-Verfahren stützen sich auf den Benchmark des
Swift-Replay-Werkzeugs (EP-09), nicht auf diese Ausgabe. Nicht in dieser Kommandozeile: Swift-Schätzer, Stapelläufe über viele Dateien,
Kalibrier-Fit des Pfadverlustmodells, HTML-/PDF-Bericht, Kampagnen-Bundles aus dem Browser.

## Aufruf

```bash
cd tools/beacon-lab
npm run cli -- evaluate --recording samples/synthetic-indooro-recording.jsonl --layout samples/layout-synthetic-testraum.json --origin synthetic
npm run cli -- evaluate --demo-plan --recording samples/synthetic-example.json --out ergebnis.json
npm run cli -- --help
```

Hinweis: `npm run` schreibt bei manchen Einstellungen eigene Kopfzeilen auf stdout. Für Pipes `npm run -s cli -- …` oder `--out DATEI` verwenden.

## Optionen

| Option | Bedeutung |
| --- | --- |
| `--recording DATEI` | Aufzeichnung: Indooro JSON Lines, Lab-JSON oder CSV (die Formate des Imports). Pflicht. |
| `--layout DATEI` / `--demo-plan` | Indooro-Layout-JSON oder der eingebaute fiktive Demo-Markt (synthetisch). Genau eines von beiden. |
| `--calibration DATEI` | Kalibrierungsaufzeichnung für `knn-fingerprint`, mehrfach erlaubt. Rolle `calibration`; dieselben Rohdaten wie die Auswertung ergeben Exit 3. |
| `--algorithm ID` | `strongest-beacon`, `weighted-centroid` (Standard), `trilateration`, `knn-fingerprint`. Überschreibt `algorithm` aus `--config`. |
| `--config DATEI` | JSON-Objekt mit Überschreibungen von `PositioningConfig`. Strikt: unbekannte Schlüssel, falsche Typen oder nicht endliche Zahlen sind Exit 1; es wird nichts begrenzt oder korrigiert. |
| `--matching MODUS`, `--tolerance-sec SEK` | Referenzzuordnung `hold-or-nearest` (Standard) oder `interpolate`; Zeittoleranz (Standard 1 s). |
| `--kind ART` | `stationary` oder `walk`. Standard: Vorschlag der Datei, sonst `walk` (`cli.resolved.kindSource`). |
| `--origin HERKUNFT` | `real`, `synthetic`, `simulated`, `external` oder `unknown`. Standard: Herkunft laut session-Zeile der Aufnahme bzw. Vorschlag der Datei (`file`; eine CSV/JSON-Spalte `origin` liefert auch `simulated`, `external` oder `unknown`), dann Dateiname `synthetic…`/`synthetisch…` (`filename`), sonst `unknown` (`default`; eine Herkunft ohne ausdrückliche Erklärung gilt nie als `real`). `cli.resolved.simulated` ist `true` bei `synthetic` und `simulated`. Nichts außer `real` wird als gemessen dargestellt. |
| `--rssi-at-1m DBM`, `--exponent N` | Manuelles Pfadverlustmodell, nur beide zusammen (Quelle `manual`, Lab-Warnung bleibt). |
| `--meters-per-unit ZAHL` | Meter pro Layout-Einheit. Der Maßstab bleibt **unbestätigt**, solange `--confirm-scale` fehlt. |
| `--confirm-scale NOTIZ` | Maßstab bestätigen, die Notiz (wie wurde vor Ort geprüft) ist Pflicht und darf nicht leer sein. Nur dann sind Fehler in Metern (`m`), sonst in Layout-Einheiten (`LE`). |
| `--out DATEI` | Ergebnis in die Datei schreiben (stdout bleibt leer). |
| `--format json\|csv` | `json` (Standard) oder `csv` (eine Zeile wie `resultsToCsv`; mit Gang-Auswertung zusätzlich die Spalte `aisle_label`). |
| `--include-estimates` | Schätzungen je Epoche im JSON mitliefern. |
| `--now ISO` | Feste Uhrzeit. Alle IDs stammen aus Inhalts-Hashes; mit `--now` ist die Ausgabe für gleiche Eingaben byte-identisch. |
| `--git-commit HASH` | Wird als `tool.gitCommit` eingetragen. |
| `--max-median`, `--max-p90`, `--max-failure-rate`, `--min-within3`, `--min-epochs` | Gates, siehe unten. |

## Exit-Codes und Ströme

| Code | Bedeutung |
| --- | --- |
| 0 | Auswertung fertig, alle Gates erfüllt (oder keine angegeben) |
| 1 | Aufruffehler (unbekannte Option, fehlendes `--recording`, ungültige Zahl, ungültige `--config`); Hilfetext auf stderr |
| 2 | Datenfehler: Datei nicht lesbar, blockierender Importfehler (z. B. `mixed-time-formats`), ungültiges Layout, keine Messwerte, `knn-fingerprint` ohne `--calibration` |
| 3 | Datenleck (`LeakageError`): Kalibrierung und Auswertung überschneiden sich |
| 4 | Mindestens ein Gate nicht erfüllt (das Ergebnis wird trotzdem geschrieben) |

Ergebnis nur auf stdout oder in `--out`. Hinweise des Imports und Warnungen der Auswertung stehen auf stderr, eine pro Zeile.

## Gates

Ein Gate vergleicht den Grenzwert mit dem Feld von `metrics` in der Einheit des Ergebnisses (`metrics.unit`, `LE` oder `m`). Jeder Eintrag in
`cli.gates.evaluated` enthält `metric`, `op`, `limit`, `unit`, `value`, `passed`. Anteile haben die Einheit `fraction`, Epochenzahlen `epochs`.
Ein fehlender Wert (`null`, kein Referenzpunkt) **besteht das Gate nicht**. Das gilt auch für Anteile ohne Epoche mit Referenz.
Alle Gates werden ausgewertet. Gates entfernen oder verändern keine Epoche, Schätzung oder Warnung.

## Ausgabe

Das Format `indooro-positioning-lab-results/1` des Labs bleibt unverändert. Neu sind zwei Schlüssel auf oberster Ebene:

- `limitations`: die Einschränkungen des Berichtsmodells (`buildLimitations`).
- `cli`: `engine`, `engineNote`, `resolved` (Algorithmus, Herkunft und Quelle, Art und Quelle, Maßstab bestätigt, Einheit, Pfadverlust-Quelle,
  Referenzzuordnung, `simulated`), `inputs` (nur Dateiname und SHA-256) und `gates`.

Kontinuierliche Wahrheit (Aufnahme `/3` mit Herkunft `simulated` oder `external` und `truth`-Zeilen `kind: continuous`, Regel in `docs/METRICS.md`): Das Ergebnis
bekommt `results[i].reference` (`source` `continuous-track` oder `markers+continuous-track`, `trackPoints`, `markerPoints`, `trackStart`, `trackEnd`,
`interpolation` `linear`, `originOfTruth`, `note`) und `cli.resolved.reference` (derselbe `source`-Wert). Ohne Spur fehlen beide Schluessel (nicht `none`), die Ausgabe
bleibt unveraendert. Mit `--origin real` oder `synthetic` auf einer simulierten Datei wird die Spur nicht verwendet (Warnung `continuous-truth-unused-origin`, `epochsWithTruth` 0).
Die Zahlen sind `simulated` und keine Benchmark-Kennzahlen.

Gang-Auswertung (EP-87): Mit `--layout` bekommt jedes Ergebnis den optionalen Block `results[i].aisle` (Anteil „Im richtigen Gang“ mit Wilson-Intervall,
Zähler `correct`/`wrong`/`undecided`/`failed`, Anteil nur für gehende Epochen, `exploratory`, `note`). Die Gänge kommen aus der Layout-Datei über das gemeinsame
räumliche Modell (kein zweites Segmentierungsverfahren). Der Block liest nur Wahrheits- und Schätzposition, setzt keine Schwelle und hat kein Gate. Mit `--demo-plan`
fehlt der Schlüssel (Ausgabe sonst unverändert), und stderr nennt „Gang-Auswertung: kein Layout mit Regalen“. Die Zahlen sind eine Lab-Näherung, bei simulierter
Wahrheit `simulated`. Im CSV (`--format csv`) trägt jede Zeile mit Gang-Wert die letzte Spalte `aisle_label` mit Herkunft und Hinweis, z. B. `SIMULIERT · Lab-Näherung` (leer ohne Gang-Wert; ohne Layout gibt es die Spalte nicht). Definition und Unterschiede zu `field_stats.py` stehen in `docs/METRICS.md` („Gang korrekt“).

`origin`, `metrics.unit`, `warnings` und `configHash` jedes Ergebnisses stammen unverändert aus der Pipeline. **Zahlen auf synthetischen Daten
sind simuliert** (`cli.resolved.simulated: true`), Zahlen auf Fremddaten sind extern. Nur mit echten Geräten vom Team aufgenommene Daten
sind Messwerte; die beiliegenden Beispiele sind es nicht.

## CI-Beispiel und Golden-Datei

```bash
npm run cli -- evaluate --recording samples/synthetic-indooro-recording.jsonl --layout samples/layout-synthetic-testraum.json --origin synthetic \
  --max-failure-rate 1 --min-epochs 1 --now 2026-01-01T00:00:00.000Z --out "$RUNNER_TEMP/cli-result.json"
jq -e '.cli.engine == "lab-approximation" and .hasSyntheticData == true' "$RUNNER_TEMP/cli-result.json"
```

Die Grenzen sind absichtlich locker: Der Schritt prüft die Verkabelung, nicht die Genauigkeit der synthetischen Probe.

`samples/cli/expected-weighted-centroid.json` ist die Golden-Datei (synthetische Beispielaufnahme, Algorithmus `weighted-centroid`).
Der Test `src/cli/golden.test.ts` vergleicht Zahlen mit relativer Toleranz 1e-9, alles andere exakt, und schreibt die Datei nie.
Nach einer gewollten Änderung der Algorithmen oder des Imports neu erzeugen und im Diff prüfen:

```bash
npm run cli:golden
```

## Tests

`src/cli/*.test.ts`: Argumente, Gates, Headless-Aufbau, `runCli` mit eingebautem Datei-Ersatz, Golden-Datei, Import-Hülle (Text-Prüfung, kein Bundler)
und ein Smoke-Test, der `tsx` startet (`BEACON_LAB_SKIP_SPAWN=1` überspringt ihn).
