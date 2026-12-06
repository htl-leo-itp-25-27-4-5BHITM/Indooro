# Kurskontrolle

Neuester Eintrag oben. Regeln: `../CLOUD-ROUTINE.md` Abschnitt 8.

## 2026-12-06 10:40 UTC (unvollständig, Prüfung läuft)

Zwischenstand, damit bei Abbruch nichts verloren geht. Zeitraum: Programmstart 2026-12-05 20:45 UTC bis jetzt (erste Kontrolle).

### 1 Echter Fortschritt: vorläufig ok
- 34 Changes `merged`/`merged-open-human-tasks`, jeder mit gemergtem PR gegen `eng/integration` (REST-Abfrage, 110 gemergte PRs inkl. Planungs-PRs).
- 6 in Arbeit, 1 Review, 7 `blocked` (alle am Admin-UI-Bundle-Budget 635000 Byte), 38 nur geplant (kein Fortschritt).
- Szenario-zu-Test-Abgleich und Testläufe: noch offen.

### 2 Commit-Qualität: Mangel
- 576 Nicht-Merge-Commits auf `eng/integration`: Produkt 143 (Median 352 Zeilen), Tests 34 (155), Spezifikation 201 (16), Doku 22, Buchhaltung 175 = 30 % (Median 3 Zeilen). 192 Commits (33 %) unter 5 Zeilen, fast alle Buchhaltung.
- 10 zufällige Produkt-Commits: alle sinnvolle Schritte, 0 Reverts.

### 5 GitHub Actions: Mangel
- 2085 Läufe in 14 h, 1934 Laufminuten; Repository öffentlich (`private=false`).
- 1261 Läufe über den stehenden Draft-PR #284, davon 852 durch reine Buchhaltungs-Commits (alle vor 07:00 UTC; seit der `[skip ci]`-Regel 0).
- `ci.yaml` (Backend `mvn verify`, Contract-Parität) läuft nicht für PRs gegen `eng/integration`; auf #284 ist `backend-test` wegen Draft übersprungen und der Job `contract` rot.

### 6 Übergabe: ok
- 4 Orchestrator-Sitzungen, 47 CLAIM für 47 Changes, 0 Doppel-Claims, 0 doppelte PRs, 5 `-wip-`-Zweige (zugehörige Changes gemergt).

### 3, 4: Testläufe auf frischem Checkout laufen noch.
