# Entscheidungsregel: Ersetzt eine Kandidaten-Strategie die Basislinie?

Status: **Vorschlag, bis das Team bestätigt.** Geschrieben am 2026-11-18 (Sprint-Story #195), **bevor eine echte Aufnahme verglichen wurde**, und am 2026-12-06 auf Strategien umgestellt (Änderungsprotokoll). Die einzigen Daten, die es heute gibt, sind die synthetische Fixture `NavigationFixtures/synthetic/`; sie zählt nie.

| Bestätigung durch das Team | |
| --- | --- |
| Bestätigt von / am | (Mensch: Name, Datum eintragen oder Änderungen unten im Änderungsprotokoll festhalten) |

Gehört zu `openspec/changes/archive/2026-11-27-compare-positioning-pipelines/`. Gehört außerdem zu `openspec/changes/archive/2026-12-12-add-positioning-strategy-interface/`. Werkzeuge: `indooro-replay` (Swift-Paket `IndooroKit`), `scripts/field/compare_positioning.sh` (Replay je Aufnahme) und `scripts/field/positioning_verdict.py` (wendet diese Regel mechanisch an).

## 1. Frage und Umfang

**Frage:** Soll eine **Kandidaten-Strategie** (zum Beispiel die Gitter-Bayes-Strategie `gridBayes`) die **Basislinie** ersetzen? Die Basislinie ist standardmäßig die Strategie `trilateration`, die bisherige Ortung der App (`PositioningPipeline`, Standardwert von `IndooroPositioningStrategy`).

Diese Regel beantwortet nur den **Genauigkeits- und Stabilitätsteil** aus dem Replay von Aufnahmen. Sie schaltet nichts ein. Ein „Ja“ heißt: Das Team darf in einem **eigenen Change** vorschlagen, den Kandidaten hinter seiner Konfiguration einzuschalten. Kein Build, kein Release und keine Konfiguration (der Standard bleibt `trilateration`) ändert sich durch diese Regel oder durch den Vergleich.

## 2. Was verglichen wird

`indooro-replay` lässt dieselbe Aufnahme, dasselbe Layout, dieselben Beobachtungen, dieselbe Uhr und dieselbe Aufwärmphase durch alle gewählten Strategien laufen (Ausgabe `indooro-position-comparison/2`; ältere Dateien `/1` bleiben lesbar). Verglichen werden zwei Rollen:

| Rolle | Was es ist |
| --- | --- |
| Basislinie (`baseline`) | Standard: `trilateration`, die aktuelle App-Pipeline (`PositioningPipeline.tick` alle 0,35 s, angezeigt wird die projizierte Position). Bei `/1`-Dateien: `current` |
| Kandidat (`candidate`) | Standard: die erste andere Strategie der Datei, oder `--candidate`. Bei `/1`-Dateien: `engine` |

Enthält eine Datei nur eine Strategie, gibt es keinen Kandidaten: `positioning_verdict.py` zeigt die Kennzahlen und „no candidate strategy: no decision applicable“. Die frühere Gegenüberstellung `current` gegen `engine` ist entfallen (siehe Abschnitt 5).

Kennzahlen je Strategie (Definitionen wie im Positioning Lab, `tools/beacon-lab/docs/METRICS.md`; Einheit Meter, 1 Rasterzelle = 1 m):

| Kennzahl | Definition |
| --- | --- |
| Median, P90, P95 | Positionsfehler über Epochen mit Referenz und Position (Perzentile nach Typ 7) |
| Anteil ≤ 2 / 3 / 5 m | Anteil **aller** Epochen mit Referenz; ein Ausfall zählt als „nicht innerhalb“ |
| Ausfallrate | Epochen mit Referenz, in denen nichts angezeigt wird, geteilt durch Epochen mit Referenz |
| Sprungrate | Anteil aufeinanderfolgender Positionspaare (Abstand ≤ 2 s), deren Geschwindigkeit über 2 m/s liegt. 2 m/s ist eine Annahme für „unplausibel“, kein Messwert |

Die Referenz ist die getippte Wahrheitsmarke (Ziel ≤ 0,3 m genau), zwischen zwei Marken linear interpoliert, bei zwei gleichen Marken in Folge ein Haltepunkt. Die Referenz ist selbst unsicher.

## 3. Welche Läufe zählen (Mindestdaten)

Ein Lauf zählt nur, wenn **alle** Punkte gelten. `positioning_verdict.py` prüft die ersten vier selbst; die übrigen prüft der Mensch mit dem Report von `analyze_walk.sh` (`TESTRAUM_TAG.md`, Abschnitt 5).

1. Ausdrücklich gemessene Feldaufnahme: `origin: measured` in der `session`-Zeile eines Recordings ab Format `/3` (nur die ausdrückliche Angabe der App zählt). `simulated`, `external` und `unknown` (alle `/2`-Aufnahmen, fehlende Angabe) zählen nie zum Minimum; der Dateiname hat keine Wirkung auf die Herkunft, eine Datei `synthetic-…` zählt nie.
2. `session`-Zeile mit `role: evaluation`. Aufnahmen mit `calibration` oder ohne `session` zählen nie (Datenleck zwischen Kalibrierung und Bewertung).
3. Mindestens 100 Epochen mit Referenz (sonst ist P95 nicht aussagekräftig, `METRICS.md`).
4. Jede Aufnahme zählt einmal (gleiche Datei zweimal = Datenleck).
5. Alle Beacons des Layouts wurden gehört, alle Wahrheitsmarken sind da, der Report läuft ohne Fehler (Mensch).
6. Die Aufnahme wurde nicht nachträglich geändert (Mensch).

**Mindestens 3 Bewertungsläufe.** Mit weniger ist das Ergebnis **explorativ** und die Entscheidung lautet **„noch nicht“**, auch wenn alle Zahlen für den Kandidaten sprechen. Empfehlung, nicht Pflicht: die Läufe aus zwei Sessions zu verschiedenen Tageszeiten und von mehr als einem Gerätemodell (`MEASUREMENT_PROTOCOL.md`, Abschnitt 3). Die Aussage gilt immer nur für die Bedingungen der Läufe.

## 4. Die Regel

Je Bewertungslauf wird die Differenz **Kandidat minus Basislinie** gebildet (negativ bei Median und P90 = Kandidat besser). Maßgebend ist der **Mittelwert der Differenzen über die Läufe**; jeder Lauf zählt gleich. Epochen werden nicht über Läufe gepoolt, weil benachbarte Epochen fast dieselbe Messung sind (`METRICS.md`, Abschnitt Unsicherheit).

Toleranzen (Unterschiede darunter gelten als gleich):

| Größe | Toleranz | Begründung |
| --- | --- | --- |
| Median, P90 | 0,3 m | Genauigkeit der Referenz (Tipp auf die Karte) |
| Ausfallrate, Sprungrate | 1 Prozentpunkt | Vorschlag; bei 300 Epochen sind 3 Epochen ein Prozentpunkt |

**Der Kandidat wird zum Einschalten vorgeschlagen (Ergebnis BESSER), nur wenn alles gilt:**

1. Mindestens 3 Bewertungsläufe (Abschnitt 3).
2. Median: Mittel der Differenzen ≤ −0,3 m, und in keinem Lauf ist die Differenz ≥ +0,3 m.
3. P90: dasselbe.
4. Ausfallrate: Mittel der Differenzen ≤ +1 Prozentpunkt (nicht höher).
5. Sprungrate: Mittel der Differenzen ≤ +1 Prozentpunkt (nicht höher).

**Ergebnisse und Folgen:**

| Ergebnis | Bedeutung | Entscheidung |
| --- | --- | --- |
| EXPLORATIV | weniger als 3 Bewertungsläufe | „noch nicht“, Flag bleibt aus, weitere Läufe aufnehmen |
| KEIN KANDIDAT | die Dateien enthalten nur eine Strategie | keine Entscheidung anwendbar (`no candidate strategy: no decision applicable`) |
| BESSER | alle fünf Bedingungen erfüllt | Das Team darf in einem eigenen Change vorschlagen, den Kandidaten hinter seiner Konfiguration einzuschalten. Vorher Funkschicht im Feld prüfen (Abschnitt 6) |
| GLEICHWERTIG | keine Kennzahl weicht über die Toleranz ab | Kein Genauigkeitsgewinn belegt, Flag bleibt aus. Ein Einschalten wäre eine Architekturentscheidung und braucht eine eigene Begründung, nicht diese Regel |
| SCHLECHTER | mindestens eine Kennzahl über die Toleranz schlechter, keine besser | Flag bleibt aus, Ursache untersuchen |
| GEMISCHT | sonst (zum Beispiel nur der Median besser, oder besser und schlechter zugleich) | Flag bleibt aus |

Die Regel kennt kein „fast“. P95, Anteil ≤ 2/3/5 m und die Verzögerung werden berichtet, entscheiden aber nicht: Sie sind die Kennzahlen, die bei wenigen Läufen am stärksten streuen.

## 5. Historische Anmerkung: warum der Vergleich `current` gegen `engine` entfallen ist

Die frühere Fassung dieser Regel verglich die aktuelle Pipeline mit `PositioningEngine` und erwartete GLEICHWERTIG: Beide Wege nutzen `PositioningPipeline` (Messspeicher, Solver, Schätzer, Projektion), die Engine ruft sie nur anders auf; auf der synthetischen Fixture lieferten beide in 588 von 588 Epochen dieselbe Position. Ein Replay konnte deshalb nur zeigen, dass die Engine die Pipeline nicht verschlechtert, nie ein BESSER. Die Gegenüberstellung wurde mit `add-positioning-strategy-interface` entfernt. Die Regel gilt jetzt für zwei **verschiedene** Schätzer. Wer ein BESSER erhält, muss es erklären (Funkschicht, Layout, Zuordnung der Beobachtungen). Der Nachweis, dass sich die App durch das Strategie-Interface nicht verändert hat, sind die Golden Traces (`TESTING.md`), nicht diese Regel.

## 6. Grenzen des Vergleichs

- **Funkschicht nicht gemessen.** Der Replay gibt allen Strategien dieselben Beobachtungen. Wie die Funkschicht im Feld Beobachtungen liefert (Identität, Advertisements, Ranging-Takt), zeigt nur ein Lauf auf dem Gerät (Schattenbetrieb, `ShadowPositioning`). Er ist eine eigene, spätere Stufe vor dem Entfernen von `BeaconManager`.
- **Eine Aufnahme ist ein Lauf**, ein Raum (Schulraum, Markt `SPAR-Leonding-002`, 4 iBeacons), ein Gerät pro Lauf. Der Befund gilt nicht für einen Markt.
- **Bewegungsmodell** (`motionAided`) ist aus, wie in der App.
- **Mehrere Kriterien, wenige Läufe:** Die Regel ist ein Sieb, kein Beweis. Sie wird nicht nachträglich angepasst, bis ein Ergebnis passt.
- **Synthetische Daten** zeigen nur, dass die Kette läuft. Diese Zahlen werden nie zitiert.

## 7. Anwendung

```text
# je Aufnahme (Repo-Wurzel); schreibt NavigationFixtures/exports/<name>-comparison.json (Schema /2)
scripts/field/compare_positioning.sh swift/indooro-EinkaeuferFinal/NavigationFixtures/incoming/<datei>.jsonl --store SPAR-Leonding-002 [--strategies trilateration,<kandidat>]

# alle Bewertungsläufe zusammen
python -I scripts/field/positioning_verdict.py swift/indooro-EinkaeuferFinal/NavigationFixtures/exports/*-comparison.json [--baseline trilateration] [--candidate <kandidat>]
```

Das Ergebnis (Tabelle und Zeile `ERGEBNIS`) wird unverändert in den Report übernommen. Die Schwellen im Skript (`positioning_verdict.py`, Konstanten oben) und in diesem Dokument müssen übereinstimmen; ein Test prüft die Skriptlogik.

## 8. Änderungsprotokoll

Änderungen an Abschnitt 3 und 4 nach dem ersten echten Vergleich sind nur mit Eintrag hier erlaubt (Datum, Änderung, Grund, Wer). Der erste echte Vergleich wird nach der Regel bewertet, die vor ihm galt.

| Datum | Änderung | Grund | Wer |
| --- | --- | --- | --- |
| 2026-11-18 | Erste Fassung als Vorschlag | Story #195, vor jeder echten Aufnahme | Claude Code im Auftrag des Teams |
| 2026-12-06 | Rollen `current`/`engine` durch `baseline`/`candidate` ersetzt, Status „Vorschlag, bis das Team bestätigt“, Abschnitt 5 wird historische Anmerkung, Abschnitt 3 Punkt 1: Herkunft nur durch ausdrückliches `origin: measured`. **Keine Schwelle und keine Ergebnistabelle geändert** (0,3 m, 1 Prozentpunkt, 3 Läufe, 100 Epochen, fünf Bedingungen), nur die neue Zeile KEIN KANDIDAT bei einer einzigen Strategie | `add-positioning-strategy-interface`: Der Engine-Vergleich war kein echter Vergleich (gleiche Mathematik) | Claude Code im Auftrag des Teams, vom Team zu bestätigen |
