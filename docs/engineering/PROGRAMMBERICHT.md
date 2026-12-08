# Indooro: Bericht über die drei Programme A, B und C

Stand: 8. Dezember 2026. Für Erik und das Team, ohne Vorwissen über die letzten Wochen.

Dieser Bericht beschreibt alles, was im Engineering-Programm gebaut wurde, geordnet nach den drei Programmen:

- **A: Indoor Positioning Engineering.** Die App soll genauer wissen, wo im Markt sie ist.
- **B: Indooro Simulation & Research Lab.** Werkzeuge, die Beacon-Signale und Wege am Computer nachspielen und Verfahren vergleichen.
- **C: Supermarket Digitalization Pipeline.** Der Weg vom echten Markt zu Daten: Grundriss, Produkte, Beacons, Prüfung und Freigabe.

Die Admin-Oberfläche und die App-Tour stehen schon im **Abschlussbericht** (`docs/engineering/ABSCHLUSS.md`, PDF `output/Indooro-Abschlussbericht.pdf`) und werden hier nicht wiederholt.

**Zu den Zahlen.** Jede Zahl ist gekennzeichnet: **gemessen** (echte Messung des Teams), **simuliert** (am Computer erzeugt) oder **Beispieldaten** (Testmuster aus dem Repository). Eine gemessene Genauigkeit der Positionsbestimmung gibt es bis heute nicht.

**Zu den Bildern.** Alle Bilder stammen aus Läufen am 8. Dezember 2026 auf Eriks Mac. Was dabei nicht echt war (zum Beispiel nachgestellte Server-Antworten), steht direkt unter dem Bild. Es sind keine Zugangsdaten zu sehen.

**Statusbegriffe in den Tabellen:**

| Status | Bedeutung |
|---|---|
| gebaut und nutzbar | Liegt auf `main` und lässt sich heute verwenden. |
| gebaut, nur hinter Debug-Schalter | Liegt auf `main`, ist aber nur in Debug-Builds wählbar. Kunden sehen es nicht. |
| gebaut, nie an der Realität geprüft | Code und Tests sind da, aber es lief nie mit echten Daten aus einem Markt. |
| nur geplant | Es gibt eine Planung (OpenSpec-Change oder Backlog-Text), aber keinen Code auf `main`. |
| nicht begonnen | Nur ein Eintrag im Backlog. |

## 1. Ist das auf `main`? Ja.

Erik hat gefragt, ob das Ganze je nach `main` gemergt wird. Es ist bereits gemergt. Alles, was in diesem Bericht als „gebaut“ steht, liegt auf `main`.

| PR | Gemergt (UTC) | Commit | Inhalt |
|---|---|---|---|
| #611 | 7. 12. 2026, 17:41 | `7ac53207` | Sammelstand `eng/integration` nach `main` (Programme A, B, C) |
| #614 | 7. 12. 2026, 21:16 | `907fce82` | Release 2: Fehlerbehebungen Admin und App, Positionierungs-Optionen im Debug-Build |
| #615 | 7. 12. 2026, 21:33 | `05c7558f` | Abschlussbericht (Deutsch) |
| #618 | 7. 12. 2026, 21:38 | `e7b99074` | Protokoll des LeoCloud-Rollouts |
| #620 | 8. 12. 2026, 08:37 | `c04ccc82` | Keycloak-Nacharbeit auf LeoCloud |

Auf LeoCloud lief ab 7. Dezember das Backend-Image `907fce8` (Stand von #614). Admin-Anmeldung im Browser und Smoke-Check wurden am 8. Dezember geprüft. Am 8. Dezember hat eine andere Sitzung danach `340d234` ausgerollt (#621 Theme-Umschalter, protokolliert in #624, Rückfallpunkt `907fce8`). Das laufende Image ist mit `kubectl` geprüft; der Smoke-Check dieses Rollouts stammt aus dem Protokoll in `RELEASES.md`, nicht aus einem eigenen Lauf. `main` und `eng/integration` unterscheiden sich nur noch in geparkten Planungen (OpenSpec-Changes), die absichtlich nicht auf `main` liegen.

## 2. Das Ergebnis auf einer Seite

| Programm | Urteil | Größte Lücke |
|---|---|---|
| A: Positionierung | **Nicht produktreif.** Die neuen Verfahren sind nur im Debug-Build wählbar; Standard bleibt das alte Verfahren (Trilateration). | Keine echte Messung. Partikelfilter, Schrittzähler-Fusion und Fingerabdruck wurden nicht gebaut. Die neuen Verfahren erfüllen ihre Abnahme nicht einmal in der Simulation. |
| B: Simulation und Labor | **Als Laborwerkzeug nutzbar**, als Beleg für Genauigkeit im echten Markt nicht. | Nie an eigenen Messungen des Teams kalibriert. Es gibt nur eine Anpassung an einen öffentlichen Fremddatensatz (Bibliothek, Android-Handys). |
| C: Digitalisierung | **Größter echter Fortschritt; brauchbarer Prototyp**, noch nicht produktreif. | Lief nie mit echtem Plan oder echter Händlerdatei. Gemeinsame Beacon-Kennung (EP-14) und Bereitschaftsstufen (EP-16) fehlen ganz. |


## 3. Programm A: Indoor Positioning Engineering

Stand: 2026-12-08, Branch `main` (Commit `c04ccc82`). Alle Zahlen in diesem Kapitel sind **simuliert** oder **Beispieldaten**. Es gibt keine **gemessene** Zahl.

### A.1 Was das Programm liefern sollte

Das Programm sollte die Position in der App verlässlicher machen. Es hatte drei Teile.

- **Fundament (EP-01 bis EP-03):** Der Navigationskern läuft auch auf Linux. Der Laden hat ein festes Raummodell (begehbare Zellen, Regalzugang). Aufnahmen haben ein Format, das sagt, ob sie gemessen oder simuliert sind.
- **Berechnung der Position (EP-04 bis EP-06, EP-31, EP-33, EP-35 bis EP-37):** Fehler in der alten Berechnung beheben. Die Berechnung austauschbar machen. Neue Verfahren als Kandidaten bauen: Bayes-Gitter, Partikelfilter, Schrittzähler-Fusion, Fingerabdruck-Karte. Ausreißer abfangen. Handy-Unterschiede ausgleichen.
- **Nutzung in der Navigation (EP-07, EP-39, EP-40, EP-78):** Die App nutzt Gangvertrauen und Unsicherheit. Sie berechnet bei Abweichung neu. Sie zeigt Abbiege-Hinweise.

### A.2 Stand je Punkt

Pfade relativ zu `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/` (kurz `Kit/`), falls nicht anders angegeben.

| EP | Name | Kategorie | Wo | Beleg |
| --- | --- | --- | --- | --- |
| EP-01 | Navigationskern auf Linux | gebaut und nutzbar | `.github/workflows/swift-linux.yaml`, `Kit/IndooroNavigation/SIMDShim.swift` (Models) | PR #286 (gemergt); Datei gefunden |
| EP-02 | Raummodell des Ladens | gebaut und nutzbar | `openspec/specs/spatial-store-model/`, `Kit/IndooroNavigation/SpatialAisles.swift`, `AccessCells.swift` | PR #287; Archiv `2026-12-07-define-spatial-store-model` |
| EP-03 | Aufnahmeformat mit Herkunft | gebaut und nutzbar | `recording/schema/indooro-recording-3.schema.json` | PR #285; Datei gefunden |
| EP-04 | Fehler der Pipeline beheben | gebaut, nie an der Realität geprüft | `Kit/IndooroNavigation/PositioningPipeline.swift` (Standardweg, kein Schalter) | PR #387; Zahlen nur simuliert (`NavigationFixtures/BASELINE.md`) |
| EP-05 | Schnittstelle für Verfahren | gebaut und nutzbar | `Kit/IndooroNavigation/PositionEstimating.swift`, `PositioningStrategyRegistry.swift`, `indooroApp/Managers/BeaconManager.swift` | PR #346, Einbau in die App PR #610 |
| EP-06 | Bayes-Gitter-Verfahren | gebaut, nur hinter Debug-Schalter | `Kit/IndooroNavigation/GridBayes/` (5 Dateien); App: Einstellungen, Abschnitt Debug | PR #427 (geschlossen), im Code über PR #610 auf `main`; `docs/engineering/research/grid-bayes-benchmark-run-1.md` |
| EP-07 | Gangvertrauen in der Navigation | gebaut, nur hinter Debug-Schalter | `Kit/IndooroNavigation/AisleTracker.swift`, `NavigationSessionCore.swift`, `indooroApp/App/AppEnvironment.swift` | PR #429 (geschlossen), im Code über PR #610 |
| EP-31 | Partikelfilter | nur geplant | nur Text in `docs/engineering/CHANGE-BACKLOG.md`; kein Code, kein OpenSpec-Ordner | Suche in `swift/` ohne Treffer; `backlog.yaml`: geparkt |
| EP-33 | Schrittzähler-Fusion (PDR) | nicht begonnen | nur Text im Backlog | Suche ohne Treffer; `backlog.yaml`: "nie gestartet" |
| EP-34 | Qualitätswert je Schätzung | nicht begonnen | Ein anderer, kleinerer Qualitätstyp (`NavigationEstimateQuality`) kam mit EP-07 | `EstimateQuality` nicht gefunden; `backlog.yaml`: "nie gestartet" |
| EP-35 | Handy-Offset-Kalibrierung | gebaut, nie an der Realität geprüft | `Kit/IndooroNavigation/DeviceRSSIOffsetEstimator.swift`, Werkzeug `indooro-device-offsets` | PR #507; keine echten Messpaare |
| EP-36 | Fingerabdruck-Verfahren (Swift) | nur geplant | nur Backlog-Text. Eine Lab-Näherung `knn-fingerprint` gibt es nur in TypeScript: `tools/beacon-lab/src/positioning/fingerprint.ts` | Kein Swift-Treffer; `backlog.yaml`: geparkt |
| EP-37 | Ausreißer und alte Beacons | nur geplant | OpenSpec-Ordner `openspec/changes/add-positioning-outlier-and-stale-beacon-handling/` (0 Aufgaben abgehakt) | Code nur in PR #497 (geschlossen, nicht gemergt) |
| EP-39 | Neu berechnen bei Sperrung | nicht begonnen | nur Backlog-Text; `removingCells` nicht gefunden | `backlog.yaml`: "nie gestartet" |
| EP-40 | Abbiege-Hinweise (Modell) | gebaut, nie an der Realität geprüft | `Kit/IndooroNavigation/GuidanceInstructions.swift`, `GuidanceText.swift`; in der App nicht verdrahtet | PR #433 |
| EP-78 | Hinweis-Banner (Oberfläche) | gebaut, nie an der Realität geprüft | `Kit/IndooroNavigation/GuidanceBannerState.swift`, `indooroApp/Views/Components/GuidanceBannerView.swift`; View wird nirgends benutzt | PR #466 |

Die ursprüngliche Behauptung "EP-32 Kartenabgleich" gehört nicht zur Liste, ist aber verwandt: PR #512, geschlossen (siehe unten).

#### Prüfung der Behauptungen

- **Neue Logik nur hinter Debug-Schalter, Standard bleibt Trilateration: stimmt, mit einer Ergänzung.** Der Standard ist `trilateration` (`indooroApp/Views/Main/SettingsSheet.swift`: "Standard (Trilateration)"). Gitter-Bayes und Gangvertrauen lassen sich nur in Debug-Builds wählen (`#if DEBUG` in `indooroApp/App/AppEnvironment.swift`; Release liefert für Gangvertrauen immer `false`). **Aber:** Die Korrekturen aus EP-04 stecken im Standardweg selbst. Sie sind also nicht hinter einem Schalter. Auch sie wurden nur simuliert geprüft.
- **Keine echte Messung vorhanden: stimmt.** Im Repository gibt es keine Aufnahme mit Herkunft `measured` (nur synthetische Fixtures und Beispiel-Exporte). `docs/engineering/ABSCHLUSS.md` nennt die Genauigkeit "noch nicht gemessen". Die Messung ist für den Messtag geplant.
- **Fingerabdruck (EP-36), Partikelfilter (EP-31), PDR-Fusion (EP-33) nie gebaut: stimmt.** In `swift/` gibt es keinen Treffer für `fingerprint`, `particleFilter` oder `pdrFusion`. Es gibt nur eine TypeScript-Näherung im Lab für Fingerabdruck.
- **PR #497 und #512 erfüllen ihr eigenes Abnahmekriterium nicht: stimmt.** Beide sind **geschlossen, nicht gemergt**, Basis `eng/integration`, Entwurf. Das Kapitel muss also sagen: Der Code ist nicht in `main`.
  - **#497 (EP-37, Ausreißer-Filter):** Aufgabe 4.2 verlangt, dass der Filter nicht schlechter ist als ohne. Im simulierten Lauf: Kalman 3 Sprünge statt 2, größter Schritt 4,01 m statt 3,97 m (simuliert). Der Test blieb absichtlich rot.
  - **#512 (EP-32, Kartenabgleich):** Zwei Szenarien aus Aufgabe 1.3 schlagen fehl (simuliert): Bei 5 Ausreißern springt der Abgleich 2-mal statt höchstens 1-mal. Bei Messfehler quer zum Regal gibt es 2 Regalquerungen statt 0.
- **Zusätzlich gefunden:** Auch Gitter-Bayes (#427) und Gangvertrauen (#429) haben ihre Abnahme nicht erfüllt (simuliert: Gangvertrauen-Fehler ECE 0,10 bis 0,24, Grenze 0,10). Die PRs wurden geschlossen. Der Code kam über #610 als Option auf `main`. `backlog.yaml` führt sie noch als `blocked-team` (TD-18, TD-19).

### A.3 Wozu das gut ist

Im Laden ist die Position aus Bluetooth-Signalen ungenau. Das Programm macht die Berechnung austauschbar und prüfbar. So kann das Team am Messtag alte und neue Verfahren auf denselben Aufnahmen vergleichen. Die Navigation soll später merken, wenn die Position unsicher ist.

### A.4 So startet und benutzt man es

Alle Befehle und Bilder stammen aus Läufen am 8. Dezember 2026 auf Eriks Mac.

#### 1. Debug-Einstellungen in der App

Die App lief im iOS-Simulator (iPhone, iOS 26.3) als Debug-Build. Der Build stammt vom 7. Dezember aus dem Branch mit Commit `49503998` „DEBUG settings entry for positioning strategy and aisle confidence“; derselbe Inhalt ist über #614 auf `main`. Ein frischer Build war wegen des vollen Speichers nicht möglich. Das Backend lief dabei nicht; die Märkte kommen aus dem Zwischenspeicher der App.

So kommt man hin: Tab **Karte** → Knopf mit den Schiebereglern oben rechts → **Einstellungen** → ganz unten Abschnitt **Debug**.

<figure><img src="programmbericht-bilder/A/a-01-debug-einstellungen.png" alt="Einstellungen mit Abschnitt Debug"><figcaption>Einstellungen im Debug-Build: „Positionierung“ steht auf „Standard (Trilateration)“, „Gangvertrauen (Test)“ ist aus. So ist der Auslieferungszustand.</figcaption></figure>

<figure><img src="programmbericht-bilder/A/a-02-strategie-auswahl.png" alt="Auswahl des Positionierungsverfahrens"><figcaption>Auswahl „Positionierung“: „Standard (Trilateration)“ oder „Gitter-Bayes (Test)“. In Release-Builds gibt es diesen Abschnitt nicht.</figcaption></figure>

Für den Messtag bleiben beide auf Standard; der Vergleich läuft danach mit dem Replay-Werkzeug.

#### 2. Replay-Werkzeug `indooro-replay`

Das Werkzeug spielt eine Aufnahme durch mehrere Verfahren und vergleicht sie mit den Wahrheitsmarken. Gelaufen mit einer **simulierten** Aufnahme aus dem Simulationslabor (Programm B, `simlab generate`, Szenario „straight“, Seed 1):

```bash
cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit
swift build --product indooro-replay --scratch-path /tmp/replaybuild   # 28 s
/tmp/replaybuild/debug/indooro-replay straight-seed1.jsonl \
  --layout straight-seed1.layout.json \
  --strategies trilateration,gridBayes --out out --name straight-seed1
# Exit 0, schreibt Vergleich als TXT, CSV und JSON
```

<figure><img src="programmbericht-bilder/A/a-03-replay-ausgabe.png" alt="Ausgabe von indooro-replay"><figcaption>Ausgabe von `indooro-replay`. Alle Zahlen sind <b>simuliert</b>, keine Messung; das Werkzeug schreibt das selbst in die erste Zeile. Eine Aufnahme ist ein Lauf; die Entscheidungsregel verlangt mindestens drei.</figcaption></figure>

#### 3. Positioning Lab, Kommandozeile

Das Lab (`tools/beacon-lab`) kann eine Aufnahme ohne Browser auswerten. Weil `node_modules` fehlte und der Speicher knapp war, lief nur `tsx` aus einem Scratch-Ordner; die Weboberfläche des Labs zeigt Kapitel B.

```bash
cd tools/beacon-lab
npx tsx src/cli/main.ts evaluate \
  --recording samples/synthetic-indooro-recording.jsonl \
  --layout samples/layout-synthetic-testraum.json \
  --origin synthetic --now 2026-12-08T00:00:00.000Z --out lab-evaluate.json
# Exit 0
```

<figure><img src="programmbericht-bilder/A/a-04-lab-cli-ausgabe.png" alt="Ausgabe des Positioning Lab"><figcaption>Ausschnitt der Lab-Ausgabe: `hasSyntheticData: true`, Verfahren „weighted-centroid“, 16 Zeitpunkte. Alle Werte sind <b>Beispieldaten</b> in Layout-Einheiten, nicht gemessen. Das Lab rechnet mit einer Näherung, nicht mit dem iOS-Code.</figcaption></figure>

### A.5 Ist es produktreif?

**Nein.** Ehrlich:

- Die Schnittstelle, das Raummodell und das Aufnahmeformat sind gebaut und getestet. Sie sind nutzbar.
- Die neuen Verfahren (Gitter-Bayes, Gangvertrauen) sind nur in Debug-Builds wählbar. Ihre Abnahmekriterien sind in der Simulation **nicht** erfüllt.
- Es gibt **keine gemessene** Genauigkeit. Alle Aussagen wie "3-mal kleinerer Fehler" kommen aus der Simulation.
- Fehlt ganz: Partikelfilter, Schrittzähler-Fusion, Fingerabdruck in Swift, Qualitätswert (EP-34), Neuberechnung bei Sperrung (EP-39). Nicht in `main`: Ausreißer-Filter (EP-37) und Kartenabgleich (EP-32).
- Abbiege-Hinweise (EP-40, EP-78) sind als Bausteine da, aber nicht in die App eingebaut.
- Fehlt für den Produktstart: Messtag mit echten Aufnahmen, Entscheidungen zu TD-18, TD-19, TD-23, TD-24.

#### Was nicht gefunden wurde oder nicht lief

**Zeilen "nicht gefunden":** EP-31 (Partikelfilter), EP-33 (PDR-Fusion), EP-34 (`EstimateQuality`), EP-36 (Swift-Fingerabdruck), EP-39 (`removingCells`): kein Code in `swift/`. EP-37 und EP-32: Code nur in geschlossenen PRs #497 und #512.

**Werkzeuge, die nicht liefen:** keines. Einschränkungen: App-Bilder aus dem Debug-Build vom 7. Dezember (gleicher Inhalt wie `main`), kein frischer Build wegen vollem Speicher; Lab-Weboberfläche siehe Kapitel B.


## 4. Programm B: Indooro Simulation & Research Lab

### B.1 Was das Programm liefern sollte

Programm B ist das Labor für Simulation und Forschung. Es sollte beantworten: Wo hängt man Beacons auf, und wie genau wird die Position? Und zwar ohne jedes Mal in einen echten Markt zu gehen.

- Einen Simulator, der aus Grundriss, Beacon-Plan und virtuellem Kunden Aufnahmen erzeugt (EP-08, EP-27, EP-59, EP-58).
- Einen Benchmark, der die echten Schätzverfahren der App auf diesen Aufnahmen vergleicht (EP-09, EP-62).
- Echte Fremddaten (UJI-Bibliothek) als Gegenprobe für das Funkmodell (EP-10).
- Studien, welche Größe wie stark wirkt, etwa Beacon-Abstand oder Sendeleistung (EP-26).
- Bewertung und Vorschlag von Beacon-Plänen per Simulation (EP-17, EP-60), Anzeige im Editor (EP-53).
- Ein Positioning Lab im Browser plus Kommandozeile (EP-11, EP-29).
- Eine Inbetriebnahme-Begehung im Markt mit Messung (EP-18) und ein gemeinsames Kanalmodell (EP-25).

### B.2 Stand je Punkt

Quelle der Status-Spalte: `docs/engineering/backlog.yaml`. "PR" ist der gemergte Arbeits-PR auf GitHub. Alle landeten gesammelt über #611 und #614 in `main`. Alle Zahlen im Labor sind simuliert, keine ist gemessen.

| EP | Punkt | Status | Wo | Beleg |
| --- | --- | --- | --- | --- |
| 08 | Simulator-Kern | gebaut, nie an der Realität geprüft | `tools/sim-lab`, `simlab generate` | `tools/sim-lab/indooro_sim/signal.py`, PR #368 |
| 09 | Benchmark-Harness | gebaut, nie an der Realität geprüft | `simlab benchmark run\|check` | `tools/sim-lab/benchmark/baseline.json`, PR #393 |
| 10 | Fremddaten-Import | gebaut und nutzbar | `simlab dataset fetch\|calibrate` | `tools/sim-lab/datasets/registry.json`, PR #375 |
| 11 | Lab: Benchmark-Import | gebaut und nutzbar | Browser, Seite "Benchmark" | `tools/beacon-lab/samples/benchmark-result-sample.json`, PR #404 |
| 26 | Sensitivitätsstudien | gebaut, nie an der Realität geprüft | `simlab sensitivity run` | `tools/sim-lab/studies/*.json`, PR #408 |
| 27 | Bewegungs-Simulation (Schritte, Kompass) | gebaut, nie an der Realität geprüft | `simlab generate --motion` | `tools/sim-lab/indooro_sim/motion.py`, PR #383 |
| 59 | Menschen und Körper als Abschattung | gebaut, nie an der Realität geprüft | `simlab generate --crowd` | `tools/sim-lab/indooro_sim/crowd.py`, PR #414 |
| 62 | HTML-Bericht zum Benchmark | gebaut und nutzbar | `simlab benchmark html` | `tools/sim-lab/docs/samples/benchmark-report-fixture.html`, PR #425 |
| 58 | Generator für Testmärkte | gebaut und nutzbar | `simlab storegen generate` | `tools/sim-lab/indooro_sim/storegen/`, PR #384 |
| 17 | Beacon-Pläne per Simulation bewerten | gebaut, nie an der Realität geprüft | `simlab plan-eval` | `tools/sim-lab/docs/PLAN_EVALUATION.md`, PR #401 |
| 60 | Beacon-Platzierung vorschlagen | gebaut, nie an der Realität geprüft | `simlab plan-optimize` | `tools/sim-lab/docs/PLAN_OPTIMIZATION.md`, PR #419 |
| 53 | Plan-Prüfung im Editor | gebaut und nutzbar | Admin-UI, Layout-Editor | `admin-ui/src/editor/planReport.ts`, PR #451 |
| 18 | Inbetriebnahme-Begehung | nicht begonnen | geplant: `simlab commission` | kein Befehl im CLI; Backlog: "nie gestartet", geparkt |
| 25 | Gemeinsames Kanalmodell | gebaut und nutzbar | Ordner `channel/` | `channel/reference/channel_model.py`, PR #377 |
| 29 | Lab-Kommandozeile | gebaut und nutzbar | `npm run cli -- evaluate` | `tools/beacon-lab/src/cli/main.ts`, PR #358 |

Hinweise zur Tabelle:

- Kein Punkt liegt hinter einem Debug-Schalter. Alle Werkzeuge laufen auf dem Rechner und kommen nicht in die App.
- "Nutzbar" heißt: Das Werkzeug läuft und tut, was es soll. Es heißt nicht, dass seine Zahlen stimmen.
- EP-10 hat den Befehl `calibrate`. Er braucht die UJI-Daten, die nicht im Git liegen. Ohne Download bricht er mit `E_NOT_FETCHED` ab (siehe B.4).
- EP-18 fehlt, weil es echte Geräte und Beacons im Markt braucht. Das Backlog nennt es "nie gestartet, Abhängigkeiten nicht gemergt".
- Der Planer `scripts/beacon-planner` (nicht in der Tabelle) ist älter als Programm B und wird von EP-17 und EP-60 genutzt.

### B.3 Wozu das gut ist

Das Labor lässt das Team Beacon-Pläne und Positionierungsverfahren vergleichen, bevor jemand im Markt Beacons klebt. Es zeigt zum Beispiel, welche Stellen eines Plans schwach sind und wie sehr der Abstand der Beacons wirkt. Es ersetzt keine Messung. Es sagt, in welche Richtung ein Plan besser oder schlechter ist, nicht wie genau er in echt wäre.

### B.4 So startet und benutzt man es

Alle Befehle unten habe ich am 2026-12-08 selbst ausgeführt. Ausgaben liegen in `/private/tmp/claude-501/s/436764140284/scratchpad/progreport/B/run/`. Der Simulator brauchte nur `numpy`. Ich nutzte ein eigenes venv und `PYTHONPATH`, damit nichts im Repo geschrieben wird.

**Wichtig:** Die Adresse `http://127.0.0.1:4317` ist das Positioning Lab (`tools/beacon-lab`), nicht der Simulator. Der Simulator `tools/sim-lab` hat keine Weboberfläche, nur die Kommandozeile `simlab`.

#### 1. Positioning Lab im Browser (Beispieldaten, synthetisch)

```bash
cd tools/beacon-lab
npm ci
npm run dev          # http://127.0.0.1:4317 (Server lief, HTTP 200)
# im Browser: "Demo-Kampagne laden (synthetisch)"
```

Hier liefen `npm ci` und `npm run dev` nicht im Repo, sondern in einer Kopie mit vorhandenen `node_modules` (kein Platz auf der Platte). Die Oberfläche startet fehlerfrei.

<figure><img src="programmbericht-bilder/B/lab-uebersicht.png" alt="Positioning Lab, Kampagnen-Übersicht mit Hinweis SYNTHETISCH"><figcaption>Abb. B.1: Kampagnenansicht der Demo-Kampagne. Alle Daten sind Beispieldaten und mit "SYNTHETISCH" markiert. Das Pfadverlustmodell ist als "nicht kalibriert" gekennzeichnet.</figcaption></figure>

<figure><img src="programmbericht-bilder/B/lab-grundriss.png" alt="Grundriss des fiktiven Demo-Markts mit zehn Beacons"><figcaption>Abb. B.2: Grundriss des fiktiven Demo-Markts mit zehn Beacons (Beispieldaten, Maßstab nicht bestätigt, Einheiten in LE).</figcaption></figure>

<figure><img src="programmbericht-bilder/B/lab-positionierung.png" alt="Seite Positionierung im Positioning Lab"><figcaption>Abb. B.3: Positionierung auf der Demo-Kampagne (Beispieldaten, synthetisch).</figcaption></figure>

<figure><img src="programmbericht-bilder/B/lab-algorithmen.png" alt="Algorithmusvergleich im Positioning Lab"><figcaption>Abb. B.4: Algorithmusvergleich (Beispieldaten, synthetisch). Die Lab-Algorithmen sind Näherungen, keine Entscheidungsgrundlage.</figcaption></figure>

<figure><img src="programmbericht-bilder/B/lab-benchmark-import.png" alt="Importierte Benchmark-Ergebnisdatei mit Herkunft SIMULIERT"><figcaption>Abb. B.5: Importierte Benchmark-Ergebnisdatei aus dem Repo (`samples/benchmark-result-sample.json`, Suite "smoke", simuliert). Das Lab zeigt die Zahlen nur an und rechnet nichts nach.</figcaption></figure>

#### 2. Lab ohne Browser

```bash
npm run cli -- evaluate --recording samples/synthetic-indooro-recording.jsonl \
  --layout samples/layout-synthetic-testraum.json --algorithm weighted-centroid \
  --origin synthetic --now 2026-01-01T00:00:00.000Z --out out/lab-cli.json
# Exit 0. Warnungen u.a.: "Synthetische Daten: Ergebnisse gelten nur für die Simulation",
# "Maßstab nicht bestätigt", "Nur 16 ausgewertete Epochen (< 100): explorativ"
```

Die Ergebnisdatei trägt `engine: lab-approximation` und eine Liste `limitations` (Beispieldaten, 16 Epochen).

#### 3. Simulator: Aufnahme erzeugen (simuliert)

```bash
simlab describe scenarios
simlab generate straight --seed 1 --out run/gen
# erzeugt straight-seed1.jsonl, .layout.json, .world.json (origin: simulated)
```

#### 4. Beacon-Planer auf dem Demo-Layout

```bash
python3 -I scripts/beacon-planner/plan.py \
  swift/indooro-EinkaeuferFinal/Fixtures/Layouts/layout-demosupermarkt.json --out out/planner
# Layout 40 x 60 m, 262 Kandidaten, 73 Beacons, 95,0 % Abdeckung (Regel: 3 Beacons im Umkreis 8 m)
# Readiness-Prüfung OK (4,6 % unter k). Ausgabe: beacons-plan.csv, coverage.svg, layout-with-beacons.json
```

<figure><img src="programmbericht-bilder/B/planner-coverage.png" alt="Abdeckungskarte des Beacon-Planers mit 73 Beacons"><figcaption>Abb. B.6: Plan für das Demo-Layout, 73 Beacons. Grün: mindestens 3 Beacons im Umkreis. Rot und gelb: zu wenig (Planung per Regel, keine Messung).</figcaption></figure>

#### 5. Plan per Simulation bewerten (nur Geometrie, ohne Swift)

```bash
simlab plan-eval --layout tools/sim-lab/benchmark/corpus/layouts/gen-a.json \
  --plan tools/sim-lab/benchmark/corpus/plans/gen-a-planner.csv \
  --suite quick --no-replay --out out/eval        # rund 3 s
```

Ergebnis (Plan `gen-a-planner`, 58 Beacons, simuliert, "Modellprognose, keine Messung"): Regelabdeckung 95,0 %, Modellabdeckung 91,8 % in der nominalen und 0,0 % in der pessimistischen Funkwelt. Der Bericht listet sechs Feldprüfungen, die er nicht ersetzt.

<figure><img src="programmbericht-bilder/B/model-coverage-nominal.png" alt="Modellabdeckung nominale Welt"><figcaption>Abb. B.7: Modellabdeckung, nominale Funkwelt (simuliert, Modellprognose, keine Messung).</figcaption></figure>

<figure><img src="programmbericht-bilder/B/model-coverage-pessimistic.png" alt="Modellabdeckung pessimistische Welt"><figcaption>Abb. B.8: Gleicher Plan in der pessimistischen Funkwelt (simuliert). Rot heißt: zu wenig hörbare Beacons.</figcaption></figure>

#### 6. Sensitivitätsstudie

```bash
simlab sensitivity run tools/sim-lab/studies/density.json --no-replay --out out/sens --jobs 4
# "ok density: 400 recordings", 16 s
```

Ausschnitt (simuliert, nur Funk, ohne Schätzverfahren): Bei 4 m Beacon-Abstand hören 100 % der Messpunkte mindestens 3 Beacons, bei 8 m etwa 54 %, bei 16 m etwa 4 %.

#### 7. Mit den echten Schätzverfahren (Nachlauf am 8. Dezember, nachmittags)

Vormittags fehlte der Platz für den Swift-Build. Nachmittags lief alles mit der echten Swift-Binärdatei `indooro-replay`, also mit denselben Schätzverfahren wie in der App. **Alle Zahlen sind simuliert** (synthetische Aufnahmen, Modellprognose, keine Messung). Ausgaben liegen in `/private/tmp/claude-501/s/436764140284/scratchpad/progreport/B/run2/`.

```bash
cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit
swift build -c release --product indooro-replay --scratch-path <scratch>/replaybuild   # Exit 0, 59 s
export INDOORO_REPLAY_BIN=<scratch>/replaybuild/release/indooro-replay
cd tools/sim-lab
simlab benchmark run --suite smoke --out smoke                  # Exit 0, 4 s, 18 Aufnahmen
simlab benchmark check --result smoke/result.json               # "check passed" gegen benchmark/baseline.json
simlab benchmark html --result smoke/result.json --out smoke/report.html   # Exit 0
simlab plan-optimize --layout benchmark/corpus/layouts/gen-a.json --budget 20 \
  --suite quick --jobs 2 --out optimize                         # Exit 0, 4 min 44 s
simlab plan-eval --layout benchmark/corpus/layouts/gen-a.json \
  --plan benchmark/corpus/plans/gen-a-planner.csv --suite quick --jobs 2 --out eval   # Exit 0, 2 min 9 s
```

Die Binärdatei meldet „provenance: unstamped“, weil sie nicht über `stamp-replay-build.sh` gebaut wurde. `numpy` kam aus einem vorhandenen venv (Version wie in `constraints.txt`), damit nichts heruntergeladen werden musste.

Ergebnisse (alle simuliert):

- **Benchmark `smoke`** (nur Trilateration, Gitter-Bayes ist nicht in dieser Suite): schlechteste Familie p90 15,4 m, richtiger Gang in 1,0 % der Fälle, falscher Gang 11,4 %, Ausfälle 13,4 %. Bei passendem Funkmodell: p50 7,2 m, p90 11,0 m, richtiger Gang 18,0 %. Die Prüfung gegen die Referenzwerte (`benchmark check`) besteht. Das Werkzeug warnt selbst: ein Layout, weniger als 10 Seeds je Zelle, „kein Score“.
- **`plan-eval` mit beiden Verfahren** auf dem Testmarkt `gen-a` (58 Beacons vom Planer): in der pessimistischen Funkwelt richtiger Gang 16,7 % mit Gitter-Bayes und 2,8 % mit Trilateration. Gitter-Bayes liegt dort aber in 46,4 % der Fälle im falschen Gang (Trilateration 1,4 %). In der nominalen Welt: 44,5 % gegen 46,8 %.
- **`plan-optimize`** mit Budget 20 Beacons (Budget von mir gewählt): Vorschlag 2,2 % richtiger Gang in der pessimistischen Welt, gleichmäßiges Raster mit 20 Beacons 0,9 %, Planer mit 58 Beacons 9,3 %. Die Suche hat nach 120 Auswertungen ohne Konvergenz aufgehört (1 angenommener Schritt). Der Vorschlag ist also nur knapp besser als ein Raster und taugt nicht als Empfehlung.

Was weiter nicht lief:

```bash
simlab dataset calibrate uji-ble-db --out out/cal
# error: E_NOT_FETCHED: no data in the dataset directory; run `simlab dataset fetch uji-ble-db`
```

Der Download der UJI-Fremddaten braucht Eriks Zustimmung und wurde nicht gemacht.

### B.5 Ist es produktreif?

Als Laborwerkzeug ja, als Beleg für die Genauigkeit in einem echten Markt nein.

- Die Werkzeuge starten und liefern reproduzierbare Ergebnisse (gleiche Eingabe, gleiche Datei). Jede Ausgabe ist als simuliert gekennzeichnet. Der Benchmark mit den echten Swift-Verfahren läuft und besteht die eigene Referenzprüfung. Die Planoptimierung lief, hat aber nicht konvergiert; ihr Vorschlag ist kaum besser als ein gleichmäßiges Raster.
- Das Funkmodell ist nicht an eigenen Messungen geprüft. In der Parameterliste `tools/sim-lab/docs/MODEL.md` stehen 52 Werte als "assumption" (Annahme), 7 als "literature", keiner als "measured".
- **Korrektur an der Aussage "B wurde nie gegen echte Messungen kalibriert":** Ganz richtig ist sie nicht. Es gibt eine Kalibrierung gegen echte Fremdmessungen, nämlich den öffentlichen UJI-Bibliotheksdatensatz (`docs/engineering/research/beacon-signal/RESULTS.md`, `uji_library_results.json`, Befehl `simlab dataset calibrate`). Daraus kommen etwa 1 dB Regalverlust je durchquertem Regal und der Streuwert von rund 6 dB. Aber: andere Hardware (Android-Handys), eine Bibliothek statt eines Supermarkts. Das Dokument sagt selbst: "Das Team besitzt noch keine eigene Aufnahme." Eine Kalibrierung gegen Messungen des Teams (Beacons im Testraum, iPhone) gibt es nicht. Im Repo liegen nur Schema-Beispiele mit `origin: measured` (`recording/schema/samples/valid/v3-measured-*.jsonl`), keine echte Aufnahme.
- Ein Teil der UJI-Anpassung ist laut RESULTS.md auf beiden Kampagnen erfolgt (Datenleck in die Testkampagne). Das Ergebnis ist also zusätzlich vorsichtig zu lesen.
- Es fehlt: eine echte Begehung mit den Beacons (EP-18), Messung von Referenz-RSSI bei 1 m und Sendeintervall, Dämpfung gefüllter Regale. Danach müssten die Parameter ersetzt und der Benchmark neu gerechnet werden.

#### Was nicht gefunden wurde oder nicht lief

**Nicht gefunden / nicht begonnen**

- EP-18 `simlab commission`: kein Befehl, kein Code, Backlog-Status "parked, nie gestartet". Status "nicht begonnen".
- Eigene Aufnahme des Teams mit `origin: measured`: nicht gefunden (nur Schema-Beispiele).
- Einzel-PR-Nummern gibt es nur über `gh pr list` (gemergt je EP), Sammel-PRs für `main` sind #611 und #614.
- Eine Oberfläche für den Simulator `sim-lab`: nicht vorhanden (nur CLI). Der Auftrag nannte Port 4317; dort läuft das Positioning Lab.

**Nicht gestartet / nicht gelaufen**

- `simlab benchmark run`, `plan-optimize` und `plan-eval` mit Schätzverfahren: am Nachmittag nachgeholt, siehe B.4 Abschnitt 7 (alle Exit 0).
- `simlab dataset calibrate uji-ble-db`: `error: E_NOT_FETCHED: no data in the dataset directory; run simlab dataset fetch uji-ble-db`. Nicht behoben (Download der Fremddaten braucht Erlaubnis und Platz).
- Die Plattenreste waren knapp (zeitweise unter 400 MB). Darum lief die Lab-Oberfläche aus einer Kopie mit gemeinsamen `node_modules`. `npm ci` selbst lief nicht. Am Nachmittag war wieder Platz (68 GB frei); die Lab-Bilder habe ich nicht neu aufgenommen.


## 5. Programm C: Supermarket Digitalization Pipeline

### C.1 Was das Programm liefern sollte

Programm C sollte aus einem Supermarkt Daten machen. Das ist die „Digitalisierungs-Pipeline“ in der Admin-Web-Oberfläche und im Backend. Geplant waren 17 Punkte:

- **Grundriss**: Plan aus SVG einlesen (EP-13), Bild am Raster ausrichten (EP-19), Regale in Gruppen bearbeiten und Vorlagen (EP-23), Probe-Route im Editor (EP-24), Entwurf lokal sichern (EP-54).
- **Prüfen**: Erreichbarkeit der Regale (EP-12), Bereitschaft in Stufen (EP-16), Prüfung des simulierten Beacon-Plans (EP-53).
- **Beacons**: eine gemeinsame Beacon-Kennung (EP-14), Beacon-Liste als CSV einlesen (EP-66).
- **Sortiment**: CSV-Import mit Trockenlauf (EP-15), Belegplan-PDF-Import (EP-22), stabiler Produktschlüssel (EP-21), nicht lieferbar / verlegt (EP-44), Angebote (EP-45).
- **Freigabe**: Versionen, Wiederherstellen, Veröffentlichen (EP-20, EP-52).

### C.2 Stand je Punkt

Stand: `origin/main` bei `c04ccc82`, Datum 2026-12-08. Quellen: `docs/engineering/backlog.yaml` (Status), Dateien per `ls`/`grep`, Pull Requests per `gh pr list`. Alle PRs gingen zuerst nach `eng/integration` und kamen mit #611 und #614 nach `main`.
„gebaut und nutzbar“ heißt: Code ist auf `main`, die Seite startet, automatische Tests laufen mit Beispieldaten. „nie an der Realität geprüft“ heißt: es fehlt ausdrücklich ein Lauf mit echten Daten (steht in `docs/engineering/routine/HUMAN-TODO.md`). Der Status „nur hinter Debug-Schalter“ kam in Programm C nicht vor.

| EP | Punkt | Status | Wo | Beleg |
|---|---|---|---|---|
| 12 | Erreichbarkeit prüfen | gebaut und nutzbar | `.../admin/readiness/LayoutReachabilityAnalyzer.java`, Editor-Fenster „Erreichbarkeit“ | `admin-ui/src/editor/reachability.ts`, #289 |
| 13 | Grundriss-Import (SVG) | gebaut, nie an der Realität geprüft | Editor, „Grundriss importieren“ | `admin-ui/src/editor/floorplanXml.ts`, #318. Vektor-PDF fehlt, echter Plan fehlt (HUMAN-TODO 8.1) |
| 14 | Einheitliche Beacon-Kennung | nur geplant | nichts im Code | `grep measured_power` in `backend/` ohne Treffer; `status: parked` in `backlog.yaml` |
| 15 | CSV-Import mit Trockenlauf | gebaut, nie an der Realität geprüft | `/api/stores/{id}/catalog/import-sessions`, Seite „Produkte“ | `.../admin/catalogimport/`, `V21__catalog_import_sessions.sql`, #288. Echte Händlerdatei fehlt (8.4) |
| 16 | Bereitschaft in Stufen | nur geplant | nichts im Code | `grep DATA_COMPLETE`/`baseVersionId` ohne Treffer; `status: parked` |
| 19 | Bild am Raster ausrichten | gebaut und nutzbar | Editor, `UnderlayPanel.tsx` | `admin-ui/src/editor/underlayAlignment.ts`, #369 |
| 20 | Versionsverlauf, Wiederherstellen | gebaut und nutzbar (nur Teil) | `POST .../versions/{layoutId}/restore` | `StoreLayoutAdminResource.java`, `versionDiff.ts`, #374. Schutz gegen gleichzeitiges Speichern (409) fehlt, hängt an EP-16 |
| 21 | Stabiler Produktschlüssel | gebaut und nutzbar | Produktsuche, Import | `admin-ui/src/productKeys.ts`, `IncomingRow.java`, #339 |
| 22 | Belegplan-PDF-Import | gebaut, nie an der Realität geprüft | `.../import-sessions/belegplan`, Reiter „Belegplan (PDF)“ | `BelegplanImportResource.java`, `V22__belegplan_import_reports.sql`, #366. Nur synthetische PDFs |
| 23 | Mehrfachauswahl, Vorlagen | gebaut und nutzbar | Editor, `TemplatePanel.tsx` | `selection.ts`, `shelfTemplates.ts`, #370 |
| 24 | Probe-Route im Editor | gebaut und nutzbar | Editor, `RoutePreviewPanel.tsx` | `routePreview.ts`, #431 |
| 44 | Nicht lieferbar / verlegt | gebaut und nutzbar | `POST /api/admin/products/availability`, `ProductAvailabilityDialog.tsx` | `AdminProductAvailabilityResource.java`, #379 |
| 45 | Angebote | gebaut und nutzbar | `/api/stores/{id}/offers`, Seite „Angebote“ | `StoreOfferAdminResource.java`, `V26__store_offers.sql`, `OffersPage.tsx`, #448. App-Teil nicht Teil davon |
| 52 | Veröffentlichen, Rücknahme | gebaut und nutzbar | `/layout/publications`, Editor „Veröffentlichen“ | `V25__layout_publications.sql`, `LayoutPublicationEntity.java`, #381 |
| 53 | Prüfung des Beacon-Plans | gebaut und nutzbar | Editor, `PlanReviewPanel.tsx` | `admin-ui/src/editor/planReport.ts`, #451. Zeigt nur simulierte Werte |
| 54 | Entwurf lokal sichern | gebaut und nutzbar | Editor, `DraftRestoreBanner.tsx` | `admin-ui/src/editor/localDraft.ts`, #474 |
| 66 | Beacon-Liste als CSV | gebaut und nutzbar (nur Teil) | `POST /api/beacons/inventory-import`, Seite „Beacons“ | `BeaconInventoryImport.tsx`, `BeaconInventoryPlanner.java`, #385. Funkwerte werden nicht gespeichert (wartet auf EP-14) |

Zählung: 15 von 17 Punkten sind auf `main` gebaut. EP-14 und EP-16 sind geparkt und haben keinen Code. „nicht begonnen“: keiner. „nicht gefunden“: keine Beweislücke.

### C.3 Wozu das gut ist

Ein Markt soll sich selbst in Daten verwandeln. Man zeichnet oder importiert den Plan, lädt das Sortiment hoch und trägt die Beacons ein. Die Oberfläche zeigt vor jedem Schreiben, was sich ändern würde (Trockenlauf), und das System prüft, ob Regale erreichbar sind. Erst danach wird die Version veröffentlicht und die App darf sie lesen.

### C.4 So startet und benutzt man es

**Lauf gegen das echte lokale Backend (8. Dezember, etwa 14:40 bis 14:50).** Nach dem Neustart von Docker Desktop lief der lokale Dev-Stack `indooro-dev` (Postgres, Keycloak, OpenSearch) mit dem Quarkus-Backend im Dev-Modus auf Stand `main` `57ba5533`. `scripts/dev/stack.sh seed` war gelaufen. Ich habe die Admin-Oberfläche `/admin/next/` mit einem Playwright-Skript bedient (Chromium, Fenster 1400 × 900). Angemeldet habe ich mich über das lokale Keycloak mit dem Test-Login des Dev-Stacks (`indooro-admin`); das Passwort kommt aus der lokalen `.env` und ist weder im Skript noch in einem Bild zu sehen. Jede Zahl in den Bildern hat das lokale Backend berechnet. Die Daten sind **Beispieldaten** aus dem Demo-Kit `docs/pilot-readiness/kit/demo/` und kein echter Markt.

```bash
curl -s -o /dev/null -w "%{http_code}" http://127.0.0.1:8080/q/health/ready   # 200
# Anmeldung nur über http://localhost:8080/admin/next/ (siehe Befund 1 unten)
```

Reihenfolge wie im Demo-Ablauf (`DEMO_ABLAUF.md`), in einem neuen Test-Markt `DEMO-BERICHT`:

1. Markt `DEMO-BERICHT` über „Stores → Store anlegen“ angelegt.
2. Beacons `DEMO-B1` bis `DEMO-B4` über „Beacons → CSV-Import“ angelegt und direkt dem Markt zugewiesen (Werte aus `dataset.json` des Kits).
3. Im Editor `demo-layout.json` über „JSON importieren“ geladen und als Entwurf gespeichert (Version 1). Die Prüfung meldete „4 Fehler: beacon gehört nicht zu dieser Filiale“, solange die Beacon-Plätze nicht bestätigt waren. Nach „Zugeordneter Beacon“ je Platz: „Bereit, keine Probleme gefunden“, gespeichert als Version 2, dann veröffentlicht.
4. Produkte: `demo-markt-fehler.csv` geprüft, mit dem Markt abgeglichen (Trockenlauf), die abgelehnte Zeile übersprungen und angewendet.
5. Belegplan-PDF geprüft.
6. Pilot-Bereitschaft geöffnet.

**1. Sortiment als CSV laden.** Datei `demo-markt-fehler.csv` (15 Zeilen, Zeile 11 zeigt auf das Regal `230/1`, das es im aktiven Layout nicht gibt). Die Oberfläche meldet „15 Zeilen · 14 gültig · 1 ungültig“. Die Regalprüfung nutzt das aktive Layout des Markts aus dem Backend.

<figure><img src="programmbericht-bilder/C/c-01-katalog-csv-vorschau.png" alt="Produkte-Seite mit CSV-Prüfung: 15 Zeilen, 14 gültig, 1 ungültig"><figcaption>Abb. C.1: CSV-Prüfung für den Markt `DEMO-BERICHT`, echter Lauf gegen das lokale Backend. Daten: Demo-Kit (Beispieldaten).</figcaption></figure>

**2. Abgleich mit dem Markt (Trockenlauf) und Anwenden.** „Mit Markt abgleichen“ legt im Backend eine Import-Sitzung an (`POST /api/stores/{id}/catalog/import-sessions`). Ergebnis: Neu 14, Abgelehnt 1 mit Grund `SHELF_NOT_FOUND`. Anwenden bleibt gesperrt, bis man die abgelehnte Zeile überspringt. Danach „Änderungen anwenden“ (`POST …/apply`): „Import abgeschlossen: 14 neu, 0 geändert, 0 entfernt, 0 unverändert“. Die Produktliste zeigt danach 14 Produkte des Markts.

<figure><img src="programmbericht-bilder/C/c-02-katalog-trockenlauf-diff.png" alt="Abgleich mit dem Markt: Neu 14, Abgelehnt 1 mit Grund SHELF_NOT_FOUND"><figcaption>Abb. C.2: Trockenlauf, vom Backend berechnet: 14 neu, 1 abgelehnt (`SHELF_NOT_FOUND`). Anwenden ist gesperrt, bis die Zeile übersprungen wird. Daten: Demo-Kit (Beispieldaten).</figcaption></figure>

**3. Belegplan-PDF.** Reiter „Belegplan (PDF)“. Erst habe ich die Demo-Datei `assets/Demo_Belegplan.pdf` aus dem Repo geprüft. Das Backend lehnt sie mit HTTP 422 ab: „Im PDF wurde keine Artikelzeile (B<Fach>-P<Position> Artikelnummer Name Layout-Code) gefunden.“ Die Datei hat ein älteres Format (siehe Befund 2). Das Bild zeigt deshalb das synthetische Testmuster `backend/indooro_server/src/test/resources/belegplan/damaged-lines.pdf`. Das Backend meldet: 4 erkannt, 1 ignoriert, 1 uneinheitlich, Layout-Code `310/2/1/2` doppelt, „Entfernen gesperrt“.

<figure><img src="programmbericht-bilder/C/c-03-belegplan-bericht.png" alt="Bericht zum PDF mit nicht gelesenen Zeilen, doppeltem Layout-Code und gesperrtem Entfernen"><figcaption>Abb. C.3: Belegplan-Bericht, vom lokalen Backend erzeugt. Eingabe ist ein synthetisches Testmuster des Projekts, kein Händler-PDF.</figcaption></figure>

**4. Layout-Editor mit Demo-Markt.** Das Demo-Layout (6 × 10 Rastereinheiten, Eingang, 6 Regale, 4 Beacon-Plätze) nach dem Veröffentlichen: „Version 2 · Aktiv“, Prüfung „Bereit“. Der Filialname im Layout („Demo-Markt Sprint-Review“) kommt aus der Kit-Datei.

<figure><img src="programmbericht-bilder/C/c-04-editor-demo-layout.png" alt="Layout-Editor mit Demo-Markt, Regalen, Eingang und Beacon-Plätzen"><figcaption>Abb. C.4: Editor nach dem Veröffentlichen von Version 2, echter Lauf gegen das lokale Backend. Daten: Demo-Kit (Beispieldaten).</figcaption></figure>

**5. Versionen und Veröffentlichung.** Unter dem Editor: die Mobile-Vorschau, die direkt vom öffentlichen Mobile-Endpunkt geladen wird, die Versionen v1 (Entwurf) und v2 (Aktiv) mit Zeitstempel und Benutzer sowie die Veröffentlichung mit Notiz. Die Vorschau meldet „Routing: Mobile Route nicht geprüft“.

<figure><img src="programmbericht-bilder/C/c-05-versionen-veroeffentlichung.png" alt="Versionsliste v2 Aktiv, v1 Entwurf und eine Veröffentlichung"><figcaption>Abb. C.5: Versionen und Veröffentlichung aus dem lokalen Backend (8. 12. 2026, 14:45 und 14:46). Daten: Demo-Kit (Beispieldaten).</figcaption></figure>

**6. Bereitschaft.** Die Seite „Pilot-Bereitschaft“ für `DEMO-BERICHT`: „Bereit“, 0 blockierend, 0 Warnungen, Layout Version 2, 6 Regale, 1 Eingang, 14 Produkte, 4 Beacons platziert und zugewiesen, Abdeckung „0 von 48 begehbaren Zellen unter 3 Beacons“. Das ist eine Regelprüfung auf dem Plan (3 Beacons im Radius 8 m), keine Messung. „Bereit“ heißt: technisch vollständig eingerichtet. Über die Genauigkeit der Ortung sagt es nichts.

<figure><img src="programmbericht-bilder/C/c-06-bereitschaft.png" alt="Pilot-Bereitschaft: Bereit, 0 blockierend, 0 Warnungen"><figcaption>Abb. C.6: Bereitschaftsbericht, vom lokalen Backend berechnet. Abdeckung ist eine Regelprüfung auf dem Plan, keine Messung. Daten: Demo-Kit (Beispieldaten).</figcaption></figure>

**Befunde aus diesem Lauf** (nicht behoben, weil keiner davon ein kleiner Produktfehler ist):

1. Anmeldung über `http://127.0.0.1:8080/admin/next/` scheitert im lokalen Keycloak mit „Invalid parameter: redirect_uri“. Der Client `indooro-admin-web` in `keycloak/realm/indooro-realm.json` erlaubt nur `http://localhost:8080/*`, `scripts/dev/stack.sh` nennt aber `127.0.0.1`. Umgehung: `localhost` benutzen. Eine Änderung an der Realm-Datei betrifft die Anmeldung und gehört in einen eigenen PR.
2. `assets/Demo_Belegplan.pdf` (identisch mit `backend/indooro_server/Demo_Belegplan.pdf`) passt nicht zum Format des PDF-Imports: HTTP 422, „keine Artikelzeile gefunden“. Die einzige Belegplan-Datei im Repo, die der Import liest, ist das synthetische Testmuster. Ein echtes Händler-PDF fehlt weiter.
3. Der Editor fragt bei jedem Öffnen `GET /api/stores/{id}/layout/underlay` ab und bekommt 404, wenn kein Grundrissbild hinterlegt ist. Die Oberfläche zeigt dazu nichts an; es ist nur Rauschen in der Konsole.

### C.5 Ist es produktreif?

**Urteil: Nein, noch nicht. Es ist ein brauchbarer Prototyp mit dem größten Funktionsumfang des Projekts.**

Die Behauptung „C hat den größten echten Fortschritt und ist nutzbar“ stimmt nur teilweise.

- Richtig: 15 von 17 Punkten sind auf `main` und haben Oberfläche und Tests. Kein anderes Programm hat so viele nutzbare Seiten.
- Falsch, wenn man „echt“ meint: Nichts davon lief je mit einem echten Markt, einem echten Plan oder einem echten Belegplan-PDF. Das sind offene Aufgaben für Menschen.
- EP-14 und EP-16 sind geparkt und haben **keinen Code**. Damit fehlen die gemeinsame Beacon-Kennung und die Bereitschaftsstufen. EP-20 und EP-66 sind nur zum Teil geliefert (kein 409 bei gleichzeitigem Speichern, keine Funkwerte).
- Der ganze Weg (Markt anlegen, Beacons, Layout importieren und veröffentlichen, CSV mit Trockenlauf und Anwenden, Belegplan-Bericht, Bereitschaft) lief am 8. Dezember gegen das echte lokale Backend mit echter Datenbank. Die Eingaben waren Beispieldaten aus dem Demo-Kit und ein synthetisches Test-PDF, kein echter Markt. Die Demo-PDF des Repos liest der Import nicht (HTTP 422).

Fehlt für „produktreif“: ein Lauf mit echter Händlerdatei, echtem Belegplan-PDF und echtem Plan, Schutz beim gleichzeitigen Speichern, Entscheid zu EP-14/EP-16.

#### Was nicht gefunden wurde oder nicht lief

**Nicht gefunden:** keine Zeile (alle 17 Punkte haben Beleg). Kein Punkt mit „nur hinter Debug-Schalter“.

**Fehlgeschlagene Schritte am 8. Dezember (Lauf gegen das lokale Backend):**
- Anmeldung über `http://127.0.0.1:8080/admin/next/`: Keycloak meldet „Invalid parameter: redirect_uri“. Über `http://localhost:8080` geht es.
- Belegplan-Prüfung mit `assets/Demo_Belegplan.pdf`: HTTP 422 auf `POST /api/stores/{id}/catalog/import-sessions/belegplan`, Meldung „Im PDF wurde keine Artikelzeile (B<Fach>-P<Position> Artikelnummer Name Layout-Code) gefunden.“

Der Vormittags-Fehler des Dev-Stacks (`FATAL: could not open file "global/pg_filenode.map": I/O error`, Docker `input/output error`) ist nach Platz schaffen und Neustart von Docker Desktop weg.


## 6. Nächste Schritte in Reihenfolge

Wer: **Erik**, **Team** (Menschen im Projekt), **KI** (Claude-Sitzungen). Ein Schritt mit Blocker beginnt erst, wenn der Blocker weg ist.

| # | Schritt | Wer | Blocker |
|---|---|---|---|
| 1 | ~~Platz auf dem Mac schaffen und Docker Desktop neu starten.~~ **Erledigt am 8. Dezember** (68 GB frei, I/O-Fehler weg). | Erik | – |
| 2 | ~~Dev-Stack neu starten und die Bilder aus Kapitel 5 gegen das echte lokale Backend wiederholen.~~ **Erledigt am 8. Dezember**, ohne `reset` (alte lokale Daten blieben). Befunde siehe C.4. | KI | – |
| 3 | **Messtag:** echte Aufnahmen im Testraum mit Debug-App, Beacons und Wahrheitsmarken (Herkunft `measured`). Ablauf: Abschlussbericht, Kapitel 8. | Erik, Team | Termin, Mess-iPhone, Beacons |
| 4 | Aufnahmen mit `indooro-replay` und dem Positioning Lab auswerten; Funkmodell des Simulationslabors an diesen Daten neu anpassen und den Benchmark neu rechnen. | KI | Schritt 3 |
| 5 | Entscheiden, ob Gitter-Bayes und Gangvertrauen Standard werden (TD-18, TD-19). Regel: nur bei Ergebnis „BESSER“ auf echten Daten. | Team | Schritt 4 |
| 6 | Echten Grundriss (SVG) und echte Händlerdatei oder Belegplan-PDF eines Markts beschaffen und durch Import, Editor, Prüfung und Freigabe schicken. | Team | Daten vom Markt |
| 7 | Entscheiden: gemeinsame Beacon-Kennung (EP-14) und Bereitschaftsstufen (EP-16), dazu Ausreißer-Filter und Kartenabgleich (TD-23, TD-24). | Team | keiner |
| 8 | Nach den Entscheidungen bauen: EP-14, dann Funkwerte im Beacon-Import (EP-66); EP-16 mit Schutz beim gleichzeitigen Speichern; ggf. EP-37 und EP-32 neu. | KI | Schritt 7 |
| 9 | Abbiege-Hinweise (EP-40, EP-78) in die App einbauen und im Simulator prüfen. | KI | Mac mit Xcode und Platz |
| 10 | Vor dem Pilot: Passwörter rotieren nach `docs/pilot-readiness/operations/SECRET_ROTATION.md`. | Erik | Cluster-Zugang |
| 11 | `backlog.yaml` nachziehen: EP-06 und EP-07 stehen noch auf `blocked-team`, der Code ist als Debug-Option auf `main`. | KI | keiner |

Nicht vor dem Messtag sinnvoll: Partikelfilter (EP-31), Fingerabdruck in Swift (EP-36), Schrittzähler-Fusion (EP-33) und die Inbetriebnahme-Begehung im Simulationslabor (EP-18). Ob sie nötig sind, zeigt erst der Vergleich auf echten Daten.
