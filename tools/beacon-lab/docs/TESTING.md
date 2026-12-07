# Teststrategie des Positioning Lab

Testzahlen stehen hier nicht fest; die aktuelle Anzahl nennt die Ausgabe der Befehle in der Tabelle.

| Ebene | Werkzeug | Umfang |
| --- | --- | --- |
| Unit / Integration | Vitest (jsdom, fake-indexeddb, Testing Library) | `cd tools/beacon-lab && npm ci && npm test` (`vitest run`) |
| End-to-End | Playwright (Chromium), gegen den Produktions-Build | `npm run test:e2e` (`playwright test`; Projekte Desktop 1440×900 und Mobil Pixel 7, dazu Screenshot-Tests) |

## Testpyramide

### Unit- und Integrationstests (Vitest)

Liegen neben dem Code als `*.test.ts(x)`. Bereiche:

- `src/core` – Typen, Einheiten und Maßstab (LE/Meter), Statistik.
- `src/data` – Import (CSV, Lab-JSON, Indooro-JSONL), Spaltenzuordnung, Zeitformate, Validierung und Qualitätsbericht, Export, Persistenz (IndexedDB), Beispieldateien unter `samples/`.
- `src/positioning` – Algorithmen (stärkster Beacon, gewichteter Schwerpunkt, Trilateration, kNN), RSSI- und Zeitfilter, Kalibrierung, Auswertung, Metriken, Referenzzuordnung, Datenleck-Schutz, Vergleich, Parameter-Sweep.
- `src/map` – Karte, Heatmap-Berechnung (Punkte, Raster, IDW), Overlays, Replay.
- `src/report` – Berichtsmodell, HTML-Rendering (Escaping, SVG-Bereinigung), Exporte.
- `src/ui` – Router, Komponenten, Diagramme, Seiten (Kampagnenliste, Daten, Positionierung, Bericht, Analyse).
- `src/integration` – Zusammenspiel mehrerer Schichten.
- `src/cli` – Kommandozeile ohne Browser: Argumente, Gates, Exit-Codes, Golden-Datei (`samples/cli/`), Import-Hülle ohne React/DOM, ein Smoke-Test mit `tsx` (überspringbar mit `BEACON_LAB_SKIP_SPAWN=1`).

### End-to-End-Tests (Playwright, `e2e/`)

Jeder Test startet mit leerem Browser-Speicher (IndexedDB je Testkontext) und schlägt bei jedem `console.error` oder `pageerror` fehl.

`workflow.spec.ts` (12 Szenarien)
1. Kampagne über „Neue Messkampagne“ mit fiktivem Demo-Markt anlegen.
2. Synthetische Läufe erzeugen (Evaluation und Kalibrierung); Demo-Kampagne laden (6 Läufe).
3. RSSI-Seite: Beacon wählen, Statistik-Kacheln gefüllt, Filter ändern (kein Filter → EMA), Filterwirkung ändert sich, Streuung sinkt.
4. Positionierung: Algorithmus wählen, Fehlerstatistik (13 numerische Kacheln), Einheit LE bei unbestätigtem Maßstab, Fehlschläge, Synthetik-Warnung, veraltetes Ergebnis nach Einstellungsänderung.
5. Heatmaps: Punkte, IDW (Hinweis „INTERPOLIERT“), Raster.
6. Replay: Abspielen, Pause (Zeit steht), Epoche vor.
7. Algorithmusvergleich: Konfiguration ergänzen, Kennzahlen- und Gemeinsame-Epochen-Tabelle mit je einer Zeile pro Konfiguration, alle Ergebnisse speichern.
8. Bericht: Ergebnis speichern, auswählen, Vorschau enthält „SYNTHETISCH“, Config-Hash, Interpretation und Kennzahlen; Download von HTML, JSON und CSV.
9. Kalibrierung mit Maximaldistanz und Übernahme als Kampagnenmodell; Übersicht zeigt „kalibriert“.
10. Datenleck-Schutz: Positionierung und Vergleich bieten keine Kalibrierungsläufe an; Replay eines Kalibrierungslaufs zeigt einen Fehler statt zu rechnen.
11. Maßstab bestätigen verlangt eine Prüfnotiz; danach Meter statt LE.
12. Beacon in der Plankarte auswählen.

`import.spec.ts` (5 Szenarien): CSV im Langformat (Zuordnung, Vorschau, Prüfung, Übernahme, Laufliste); Indooro-Aufnahme `.jsonl` in einer Kampagne mit importiertem Layout `layout-synthetic-testraum.json` (als synthetisch gekennzeichnet, Auswertbarkeit ausgewiesen); kaputte CSV ohne `rssi`-Spalte; kaputte CSV mit ungültigen Werten („übernehmen“ bleibt gesperrt); nicht unterstützte Dateiendung.

`statistics.spec.ts`, `beacon-diagnostics.spec.ts`, `planning.spec.ts` (je 1 Szenario): Mehrlauf-Auswertung mit gepoolter Zeile und Intervall im Format „2,19 [1,61 – 2,94] LE“; Beacon-Diagnose mit Tabelle, Karte und Export; Platzierungs-Simulation mit Banner „MODELLPROGNOSE – keine Messung“, Variante B und Δ-Ansicht.

`mobile.spec.ts` (Pixel 7): Kampagnenliste, Übersicht, Daten, Positionierung, Vergleich, Bericht und weitere Seiten ohne horizontalen Überlauf (`scrollWidth <= clientWidth + 1`); Navigationsmenü öffnet und schließt nach Navigation.

`screenshots.spec.ts`: erzeugt die Bilder unter `docs/screenshots/` (siehe unten) und prüft nebenbei, dass dabei keine Konsolenfehler auftreten.

## Ausführen

```bash
npm test                 # Vitest, einmalig
npm run test:watch       # Vitest im Watch-Modus
npm run typecheck        # tsc
npx playwright test      # E2E, beide Projekte (baut und startet Preview auf Port 4318)
npx playwright test import --project=desktop   # einzelne Datei / einzelnes Projekt
```

Der E2E-Lauf baut die App (`npm run build`) und startet `vite preview` auf `127.0.0.1:4318`. Ein bereits laufender Server wird außerhalb von CI wiederverwendet. Fehlgeschlagene Tests legen unter `test-results/` einen Trace ab (`npx playwright show-trace <datei>`).

## Screenshots

`e2e/screenshots.spec.ts` schreibt bei jedem E2E-Lauf nach `docs/screenshots/*.png` (Desktop 1440×900, Mobil Pixel 7, jeweils `deviceScaleFactor: 2`):
`campaigns`, `overview`, `plan`, `data-import-result`, `signals`, `calibration`, `positioning`, `compare`, `heatmap-idw`, `replay`, `report`, `mobile-overview`, `mobile-positioning`.
Nur den Screenshot-Lauf: `npx playwright test screenshots --project=desktop`. Die Dateien ändern sich bei jedem Lauf geringfügig (Zeitstempel, Rendering); nur committen, wenn die Ansicht sich wirklich geändert hat.

## Tests unter Last

Eine zweite Suite auf derselben Maschine (andere Agenten, CI-Runner, zweiter `npm test`) machte die Suite früher rot (EP-103). Zwei Mechanismen, beide belegt:

- **A. Langsamer Test ohne eigenes Timeout.** Der Vitest-Standard (5000 ms) lag nur um den Faktor 1,6 bis 2 über der Laufzeit allein (Epochen-Cap-Test: 500 000 Epochen, 2,6 bis 3,2 s allein; unter Last 5,2 bis 7,3 s).
- **B. Wanduhr-Assertion ohne Lastreserve** (`expect(dt).toBeLessThan(3000)` beim 200k-Zeilen-CSV-Import: 1,5 bis 1,9 s allein, 3,7 bis 3,9 s unter Last).

Regeln:

1. Jeder Test, der allein länger als 1000 ms braucht, trägt ein eigenes Timeout von etwa dem Zehnfachen der Laufzeit allein (`it("...", () => {...}, 30_000)`). Ein Test über 1000 ms ohne Timeout ist ein Defekt. Kein globales `testTimeout` (es würde auch echte Hänger bei allen übrigen Tests 30 s lang verdecken), kein `--retry`.
2. Wanduhr-Assertions verwenden `perfBudgetMs(base)` aus `src/test/perfBudget.ts`. Ein fester CPU-Loop (etwa 12 ms auf ruhiger Maschine) wird fünfmal gemessen, der Median geteilt durch `REFERENCE_MS` ergibt den Lastfaktor, begrenzt auf 1 bis 5. Ruhige Maschine: Faktor 1, Budget = Basiswert. Das Budget ist nie größer als das Fünffache der Basis. `budgetNote(base)` gibt Faktor und Budget in der Fehlermeldung aus. Der Aufruf steht direkt vor dem gemessenen Abschnitt; das Test-Timeout muss über `5 * base` liegen.
3. Die Verhaltens-Assertions der Tests bleiben unverändert.

Befehle (in `tools/beacon-lab`):

| Befehl | Zweck |
|---|---|
| `npm run test:slow` | führt die Suite aus und listet jeden Test, der **allein** länger als 1000 ms braucht und kein ausdrückliches Timeout hat (Exit 1, wenn es einen gibt). Lastbewusst: Tests über 1000 ms in der Gesamtausführung sind nur Kandidaten; jeder wird einzeln neu gemessen und die Dauer durch den Lastfaktor aus `src/test/perfBudget.ts` (1 bis 5) geteilt. Nur wer danach noch über der Schwelle liegt, ist ein Befund. Statische Prüfung des Quelltexts: ein per `vi.setConfig` oder `describe` gesetztes Timeout sieht sie nicht (die Suite nutzt keines). `SLOW_TEST_MS` ändert die Schwelle, `SLOW_TEST_REPORT=<json>` verwendet einen vorhandenen Vitest-JSON-Bericht. |
| `npm run test:load` | startet zwei `vitest run` gleichzeitig und endet mit Exit 1, wenn eine der beiden fehlschlägt. |

### Was jede Wanduhr-Assertion noch erkennt

Basis in ms; Laufzeit allein = Testdauer im Vitest-JSON-Bericht vom 2026-12-06 (Build-Maschine mit 4 Kernen, geteilt mit anderen Agenten, nicht ruhig; `simulated`-Zeitwerte, keine Teammessung). Die Testdauer enthält Vorbereitung und ist damit eine obere Schranke der gemessenen Strecke, die Verhältnisse sind untere Schranken. Keine Basis wurde angehoben (alle Basiswerte liegen unter 70 Prozent Anteil der Laufzeit allein).

| Test | Basis | allein | ruhig erkennt ab (Basis/allein) | bei Faktor 5 erkennt ab (5 mal Basis/allein) |
|---|---|---|---|---|
| `import.test.ts` 200k CSV | 3000 | 1511 | 2,0 fach | 9,9 fach |
| `pipeline.test.ts` 30 min x 5 Hz | 2000 | 773 | 2,6 fach | 12,9 fach |
| `planning.test.ts` simulate 30x20 | 2000 | 105 | 19 fach | 95 fach |
| `epochs.test.ts` buildEpochs | 500 | 244 | 2,0 fach | 10,2 fach |
| `synthetic.test.ts` createDemoCampaign | 300 | 94 | 3,2 fach | 16 fach |

Eine Verlangsamung um eine Größenordnung wird also auf ruhiger Maschine und in CI erkannt, unter maximaler Last nicht in jedem Fall; die Obergrenze 5 verhindert, dass daraus "nie" wird.

### Gefundene Tests ohne Timeout (EP-103, `test:slow`, 2026-12-06, ausgelastete Maschine, `simulated`)

| Test | Dauer | Timeout jetzt |
|---|---|---|
| `review-fixes.test.ts` epoch cap truncates a run | 3172 ms allein, 6130 und 7344 ms unter Last | 30 s |
| `review-fixes.test.ts` computeErrorMetrics 200k | 527 bis 1226 ms | 15 s |
| `DataPage.test.tsx` imports a CSV through the wizard | 1048 ms | 15 s |
| `synthetic`, `uncertainty`, `PositioningPage`, `ReportPage` (zwei Tests) | je 1000 bis 1250 ms auf der ausgelasteten Maschine | 15 bis 20 s |
| `pipeline.test.ts`, `planning.test.ts` Performance-Tests | Budget bis 10 s | 30 s bzw. 20 s |

## Umgebung

- Playwright nutzt Chromium. Die Konfiguration wählt den Browser in dieser Reihenfolge: `PW_CHROMIUM_PATH` (explizit gesetzt), erster Treffer `/opt/pw-browsers/chromium-*/chrome-linux*/chrome`, sonst Playwrights eigener Browser. Auf normalen Entwicklungsrechnern ist nichts zu setzen (`npx playwright install chromium` genügt).
- Beispiel: `PW_CHROMIUM_PATH=/usr/bin/chromium npx playwright test`.
- Node `^22.13.0 || ^24.0.0`.
- Hinweis zur Berichtsvorschau: Sie liegt in einem iframe mit `sandbox` ohne `allow-scripts` (bewusst). Playwright injiziert Skripte in jeden Frame, Chromium meldet dazu „Blocked script execution in 'about:srcdoc'“. Das ist mit einem nackten sandboxed iframe ohne die App reproduzierbar und wird in `e2e/helpers.ts` gezielt aus der Fehlerprüfung ausgenommen. Der Berichtsinhalt wird deshalb über das `srcdoc`-Attribut geprüft.

## Nicht getestet

- **Echte Hardware:** keine Messung mit realen BLE-Beacons oder Geräten; alle E2E-Daten sind synthetisch.
- **Echte iOS-Aufzeichnungen:** nur die synthetische Beispielaufnahme (`samples/synthetic-indooro-recording.jsonl`); reale Dateien, Gerätestreuung und Zeitstempelfehler sind nicht abgedeckt.
- **PDF-Ausgabe:** getestet wird das druckoptimierte HTML; die Ausgabe der Browser-Druckfunktion („Als PDF speichern“) wird nicht geprüft.
- Weitere Browser (Firefox, WebKit/Safari) und echte Mobilgeräte; die Mobilansicht ist Chromium-Emulation.
- Visuelle Regression: Screenshots werden erzeugt, aber nicht gegen Referenzbilder verglichen.
- Barrierefreiheit (automatisierte Audits) und Lasttests mit sehr großen Dateien.
