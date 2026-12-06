# Kurskontrolle

Neuester Eintrag oben. Regeln: `../CLOUD-ROUTINE.md` Abschnitt 8.

## 2026-12-06 22:40 UTC, Ergebnis: unvollständig

**Stand.** Zweite Kontrolle. Zeitraum 2026-12-06 10:57 bis 22:40 UTC, `eng/integration` @ 21390a05 (661 Commits seit
cdaf6eeb). `origin/main` unverändert bei 61a3ab4d (0 Commits). Repository öffentlich (`private=false`). `mode: full`.

### 1 Echter Fortschritt: ok (mit Einschränkungen)
- 75 Changes `merged`/`merged-open-human-tasks` (vorher 34), jeder mit gemergtem PR gegen `eng/integration`
  (192 gemergte PRs gesamt, inklusive Planung und Support). Tasks 1903 von 2131 angehakt; offen: 191 markierte
  Mensch/Lokal/Gerät-Tasks, 37 unmarkierte.
- Vollständig ohne offene Tasks (10): EP-02, 25, 26, 30, 68, 95, 98, 99, 103, 111.
- Szenarien in den Delta-Specs der 75 Changes: 1444. `SCENARIO-MATRIX.md` ordnet 1200 davon (60 Changes) zu:
  1134 mit Test, 36 an markierte Tasks gebunden, 11 `fehlt`, 19 `partial`. Stichprobe: 14 zufällige Zeilen,
  16 genannte Tests, alle 16 im Code gefunden (`git grep`). 15 gemergte Changes (244 Szenarien) fehlen in der
  Matrix: EP-45, 49, 53, 54, 74, 78, 79, 80, 98, 104, 105, 106, 109, 110, 111.
- **EP-54** (#474, gemergt 21:10) hat die Prüf-Tasks 4.3 (Playwright `editor-autosave.spec.ts`) und 5.1
  (`npm test && lint && typecheck && build && test:browser`) offen und unmarkiert. Gemergt ohne abgehakte Prüfung.
- Weitere offene unmarkierte Tasks: EP-13 7.1 bis 7.4 (PDF-Stufe, Team-Entscheid 0.5), EP-45 3.1/3.2 (bewusst nicht
  umgesetzt, PR-Abweichung), EP-10 2.5/7.2/7.4, EP-49 0.1/6.1 und EP-72 0.4, EP-92 0.5/6.3 (Docker-Läufe),
  EP-17 6.1/6.5, EP-50 5.5/5.6, Rest Buchhaltungs-Tasks (EP-59 6.3, EP-73 5.3, EP-74 7.4, EP-78 6.4, EP-100 5.3).
- Angehakte Tasks mit Markierung im Text: 14 Zeilen geprüft, alle sind „Linux oder (Lokal: …)"-Alternativen
  oder Verweise, kein angehakter reiner Mensch/Geräte-Task gefunden.
- In Arbeit: EP-107 (#484), EP-112 (#487, Entwurf), EP-115 (#486), EP-108 (#477, gemergt 22:41, Status noch
  `in-progress`). Review: EP-113 (#478, gemergt 22:34), EP-55 (#376, offen seit 05:01), EP-66 (#385, offen seit
  06:02). `blocked`: EP-48 (#371, offen seit 04:41).
- Nur geplant, kein Fortschritt: 9 `ready-after-deps` (194 Szenarien), 11 `blocked-team` (333 Szenarien; EP-06
  und EP-07 haben Entwurfs-PRs #427/#429 mit Code, warten auf Team). Kein Change steht auf `ready`.

### 2 Commit-Qualität: Mangel (Buchhaltung unverändert kleinteilig, Produkt-Commits gut)
- `eng/integration` seit cdaf6eeb: 448 Nicht-Merge-Commits, 222 Merges. Produkt 118 (26 %, Median 279 Zeilen, Summe
  153 217), Tests 93 (21 %, Median 95), Spezifikation 94 (21 %, Median 18), Doku 8, CI 2,
  Buchhaltung 133 = 30 % (Median 3 Zeilen, Summe 2327).
- 132 Commits (29 %) unter 5 Zeilen, davon 100 Buchhaltung. Buchhaltung im Mittel 12 je Stunde, Spitzen 22 (17 Uhr)
  und 20 (20 Uhr) bei 2 bis 3 Sitzungen; Regel: höchstens 4 je Stunde und Sitzung. 2 ohne `[skip ci]`.
  Häufigste Sorte: einzelne `claim … planning`-Commits (Queue-Zeilen).
- Offene `eng/*`-Zweige: 46 Commits, Produkt 25 (54 %, Median 365 Zeilen), Tests 11, Spezifikation 10.
- 10 zufällige Produkt-Commits gelesen: alle sinnvolle Schritte (Beispiele cedf1eca 606 Zeilen Autosave,
  8c1d37b3 102 Zeilen Graph-Härtung). 0 Reverts. 2 Produkt-Commits unter 5 Zeilen, beide begründet.

### 5 GitHub Actions: Mangel
- 2173 Läufe in 11,7 h (Grenze 900 je 12 h), 5327 Laufminuten. Erfolg 1446 (67 %), abgebrochen 651 (30 %, unter
  der Grenze von 40 %), Fehler 62 (2,9 %), 14 laufend. Ereignis: 2173 `pull_request`. Repository öffentlich.
- Nach Workflow (Läufe/Minuten): Backend 332/1174, Docs check 301/201, Extra tests 258/470, iOS Tests 195/1484,
  Benchmark 164/466, Admin E2E 143/297, Swift Linux 140/400, Sim lab 111/334, Positioning Lab 109/190,
  Recording 97/78, Field tools 94/60, Spatial 82/36, Plan evaluation 74/102, Channel model 73/35.
- 980 Läufe über den stehenden PR #284 (70 Köpfe): 728 nach Code-Merges, **224 nach 16 Merges, die nur
  `openspec/**` oder `docs/**` ändern** (Plan-PRs), 28 nach 2 reinen Matrix-Merges. Buchhaltungs-Commits mit
  `[skip ci]`: 0 Läufe. Arbeits-PRs: 1193 Läufe auf 88 Zweigen.
- macOS: 60 Job-Ausführungen (28 Erfolg, 28 abgebrochen, 1 Fehler, 3 laufend), 1197 Minuten = 22 % der Minuten;
  134-mal wegen Entwurf übersprungen.
- Fehler: Backend 44 (41 auf Arbeits-PRs), Positioning Lab 8 (6 auf #284, siehe 3).

### 6 Übergabe: Mangel (3 Fälle)
- 5 `RUN`-Zeilen, 4 `END`; 68 `CLAIM` für 55 Vorgänge. Wiederaufnahmen mit Notiz: EP-26-Nachfolger (12:01 → 14:05),
  EP-101, EP-104, EP-106. Verlorene Arbeit am Sitzungsende: 0 gefunden.
- Fall 1: **Doppel-Claim EP-104** (Sitzung SU26 um ca. 19:30 gegen Qp34, CLAIM 19:13). Ursache laut eigener Notiz:
  `LOG.md` nach der Limit-Pause nicht neu gelesen. Lokale Doppelarbeit verworfen, nichts gepusht.
- Fall 2: **EP-Nummer doppelt vergeben** (EP-106 von Npub 17:40 und von SU26 für #450; umnummeriert auf EP-107).
- Fall 3: Planer pushte 2 Commits auf den bereits gemergten Zweig `eng/plan-split-admin-ui-bundle-by-route`
  (11:42); nicht gemergt, durch die andere Sitzung überholt.
- Zusätzlich: 2 Sitzungen schrieben Log-Zeiten aus dem Kopf (20:02 statt ca. 19:30; 22:20/22:30 statt 21:52).
- `merge-denied`: 3 Sitzungen (Npub 16:47, Qp34 19:13, SWae 22:30); `branch-delete-denied`: 2 (21 + 1 Zweige
  warten in `BRANCH-CLEANUP.md`). Älteste `MERGE-READY`-Zeile: #481 von 22:30 (unter 3 h).
- Seit über 17 h offen: #376 (EP-55), #385 (EP-66), #371 (EP-48); laut `END`-Zeile 21:03 warten sie auf die
  Prüfung der visuellen Baselines durch einen Menschen.

## 2026-12-06 10:40 UTC, Ergebnis: corrected

**Stand.** Erste Kontrolle. Zeitraum: Programmstart 2026-12-05 20:45 UTC bis 2026-12-06 11:15 UTC, `eng/integration` @ cdaf6eeb.
`origin/main` unverändert bei 61a3ab4d (0 Commits seit Start). Repository öffentlich (`private=false`). `mode: full` bleibt.
Zahlen aus eigenen Befehlen auf frischen Worktrees, nicht aus dem Log. Kein Push auf `main`, keine Datensätze oder
Geheimnisse im Diff, in der Stichprobe keine als gemessen ausgegebenen Simulationswerte.

### 1 Echter Fortschritt: ok (mit zwei Einschränkungen)
- 34 Changes `merged`/`merged-open-human-tasks`, jeder mit gemergtem PR gegen `eng/integration`; 110 gemergte PRs
  gesamt (Rest: Planung, Support). Tasks gesamt 939 von 1040 angehakt; 87 offene markierte Mensch/Lokal/Gerät-Tasks.
- Vollständig ohne offene Tasks: EP-02 (#287, 41/41), EP-25 (#377, 40/40), EP-30 (#337, 19/19), EP-68 (#398, 27/27).
- Offene unmarkierte Tasks in gemergten Changes: EP-13 7.1–7.4 (PDF-Stufe, wartet auf Team-Entscheid 0.5),
  EP-10 7.2 (Zenodo vom Proxy gesperrt), EP-17 6.1/6.5 (wartet auf EP-16), EP-50 5.5/5.6 (Archiv-Schritt),
  EP-09 5.3 (Regressionsprobe), EP-03 9.4, EP-12 0.1, EP-15 7.3. Kein Code fehlt, der als erledigt gilt.
- Szenarien: 724 in den Delta-Specs der 34 Changes. Vollabgleich Szenario zu Test: **nicht prüfbar** in 90 Minuten
  (versucht: Stichprobe). Stichprobe EP-20 (#374): 12 Szenarien, 11 mit eigenem Test, „Version without note" nur indirekt.
- **EP-51 wieder geöffnet** (siehe 3). **EP-97**: Tasks 2.1, 2.2, 3.3 trugen `(Lokal: Docker)` und waren angehakt.
- In Arbeit: EP-04 (#387, seit 06:03), EP-11, EP-26, EP-72, EP-92, EP-99 (alle seit ca. 10:00). Review: EP-66 (#385).
- `blocked`: 7 fertige Changes (EP-19, 22, 23, 44, 48, 52, 55; zusammen ca. 12 500 Zeilen) hängen alle am
  Admin-UI-Bundle-Budget 635000 Byte. Nur geplant (kein Fortschritt): 38 Changes, 904 Szenarien.

### 2 Commit-Qualität: Mangel
- `eng/integration`: 576 Nicht-Merge-Commits. Produkt 143 (25 %, Median 352 Zeilen, Summe 125 160), Tests 34
  (Median 155), Spezifikation 201 (Median 16), Doku 22, Buchhaltung 175 = 30 % (Median 3 Zeilen).
- 192 Commits (33 %) unter 5 Zeilen, davon 147 Buchhaltung. Seit der Regel von 06:57 UTC: 26 von 79 Commits
  Buchhaltung (33 %), 26 Buchhaltungs-Commits in 110 Minuten statt höchstens einer je 15 Minuten.
- Offene `eng/*`-Zweige: 70 Commits, 60 % Produkt (Median 515 Zeilen).
- 10 zufällige Produkt-Commits gelesen: alle sinnvolle Schritte, 0 Reverts, 3 Produkt-Commits unter 5 Zeilen.

### 3 Komponenten zusammen: Mangel (1 Fehler)
- **Contract-Parität rot**: `npm run contract:parity` meldet `extra operation: GET /api/test-request-id/mdc` und
  `.../mdc-blocking` (Actions-Lauf 47633609134 auf #284 und Lauf zu PR #409). Ursache:
  `backend/indooro_server/src/test/java/at/htl/resource/RequestIdProbeResource.java` aus EP-51 (#388, cb333c1c).
- Grün auf frischem Checkout: `mvn -B verify` 1305 Tests, 0 Fehler, 4 übersprungen (597 s, OpenSearch + Postgres);
  admin-ui 404/404, typecheck, lint, build; beacon-lab 714 (3 Zeitüberschreitungen unter Last, einzeln 42/42 grün);
  contract lint/test 76/types/mobile; oasdiff gegen `main` ohne Bruch (7 Enum-Werte im Ledger akzeptiert);
  OpenSpec 146/146; Feld-Skripte 490; sim-lab 803 + 1 Skip (150 s); Swift Linux (6.2) 336 Tests, 2 Skips.
- Spatial-Vektoren: Python 46/46, TypeScript 46 + 17, Java in `mvn verify`; kein Swift-Runner vorhanden.
- Aufzeichnungsformat: Python 37 Proben, TypeScript 68 Tests, Swift in IndooroKit grün.
- **Visuelle Tests rot**: 11 von 51 in `admin-ui/tests/browser/visual/screens.spec.ts` (Produkte, Editor) im ersten
  CI-Lauf von `admin-ui-browser` gegen `eng/integration` (PR #409, Lauf 47640482044); 398 Funktionstests grün.
- Kette: `simlab generate` → `validate_recording.py` ok → `indooro-replay` ok → `beacon-lab evaluate` liest die Datei
  (`origin: simulated`), berechnet aber keine Fehlermaße: Wahrheit `kind: continuous` gilt im Lab nicht als Referenz.
- Nicht gelaufen: Playwright-Suiten, macOS-Build, Wurzel-Swift-Paket (nur macOS).

### 4 Regressionen: ok (ein Punkt für Menschen)
- Testzahlen `main` → `eng/integration`: Backend 805 → 1305 (Skips 5 → 4), admin-ui 260 → 404, beacon-lab 530 → 714,
  contract 16 → 76, Feld-Skripte 248 → 490, Swift-Testfunktionen 670 → 768, ops 203 = 203, pilot-showcase 166 = 166.
  Keine Test-Klasse von `main` fehlt im Backend. Keine CI-Schwelle gesenkt, kein CI-Job entfernt.
- Bewusst entfernt: 11 Swift-Tests des Zwei-Wege-Vergleichs (`IndooroPositioningCompareTests`, u. a.
  `testEnginePathMatchesCurrentPathTickForTick`) durch EP-05 (1ede5115), Ausgabeschema jetzt
  `indooro-position-comparison/2`; 4 Browser-Tests des alten CSV-Massenimports durch EP-15 ersetzt (10 neue).
- `beacon-planner`-Tests sind auf `main` rot (10 Fehler, Layout-Datei fehlt), auf `eng/integration` grün (59).

### 5 GitHub Actions: Mangel
- 2085 Läufe in 14,5 h (Grenze: 150 je 12 h), 1934 Laufminuten; 1282 Erfolg, 730 abgebrochen (35 %), 70 Fehler (3 %).
- Nach Workflow: Docs check 320, iOS Tests 300, Extra tests 249, Spatial 213, Swift Linux 207, Backend 189,
  Admin E2E 145, Field tools 127, Positioning Lab 116, Sim lab 89, Recording 72, Rest 58. Ereignis: 2084 `pull_request`.
- 1261 Läufe über den stehenden Draft-PR #284; 852 davon durch reine Buchhaltungs-Commits, alle vor 07:00 UTC.
  Seit `[skip ci]`: 0. Seit 08:00 UTC weiterhin 276 Läufe in 2,7 h (17 Merges, 177 Läufe auf Arbeits-PRs).
- macOS: 16 Job-Ausführungen, 363 Minuten (19 % der Minuten, unter 1 % der Läufe); 88-mal wegen Draft übersprungen.
- **`ci.yaml` lief für keinen PR gegen `eng/integration`** (189 Läufe, alle auf #284, dort `backend-test`
  wegen Draft übersprungen). `mvn verify` lief für die 34 gemergten Changes nie in CI, nur lokal bei den Agenten.

### 6 Übergabe: ok
- 4 Orchestrator-Sitzungen und 1 Planungs-Sitzung. 47 `CLAIM` für 47 Changes, 0 Doppel-Claims, 0 doppelte PRs oder
  Zweige, 0 doppelt beanspruchte Queue-Zeilen. 5 `-wip-`-Zweige, zugehörige Changes alle gemergt. 1 Überschneidung
  (08:51 UTC, pausierte Sitzung kam zurück) mit Übergabe-Notiz sauber gelöst. Verlorene Arbeit: 0 gefunden.

### Getroffene Korrekturen
- `CLOUD-ROUTINE.md` 3c: Buchhaltung strenger gebündelt (höchstens 4 Commits je Stunde, `NOTE` nicht einzeln);
  Merges in Stapeln, danach Checks von #284 lesen; vor Backend-/Contract-Merges `contract:parity` und `mvn verify`.
- `CLOUD-ROUTINE.md` 0: `(Lokal: Docker)` bleibt offen, auch wenn in der Cloud ausgeführt. EP-97 2.1, 2.2, 3.3 enthakt.
- EP-51 `add-backend-observability` auf `in-progress`: Test-Ressource aus dem OpenAPI-Export heraushalten.
- PR #409 (`eng/support-ci-thrift`): `ci.yaml` läuft auch für PRs gegen `eng/integration`. Der Orchestrator mergt
  ihn, sobald EP-51 behoben und der Contract-Job grün ist.

### Entscheidungen für den Menschen
1. Admin-UI-Bundle-Budget (635000 Byte roh) anheben oder Umfang streichen: blockiert 7 fertige Changes.
2. Grenze „150 Läufe je 12 h" ist mit 7 Agenten und 15 Workflows nicht erreichbar (aktuell ca. 100 je Stunde).
   Entweder Grenze anheben oder die Workflows auf Arbeits-PRs erst bei „ready" laufen lassen.
3. EP-05 hat den Tick-für-Tick-Vergleich alter gegen neuer Pfad entfernt: bestätigen, dass das gewollt ist.
4. EP-13 Task 0.5 (PDF-Stufe, `pdfjs-dist`) und EP-97 Task 3.4 (Ledger-Freigabe) entscheiden.
5. Visuelle Baselines der Admin-UI: neue Ansichten (Produkte, Editor) prüfen und Baselines neu erzeugen lassen.
