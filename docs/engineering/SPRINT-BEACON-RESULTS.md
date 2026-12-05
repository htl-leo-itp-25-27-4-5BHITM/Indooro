# Sprint-Zwischenbericht Beacon-Signalverhalten

Indooro, Indoor-Navigation im Supermarkt mit BLE-Beacons auf iOS. Stand 2026-12-05. Sprint bis Mittwoch 2026-12-09 (GitHub-Issue #195). Zielgruppe: Projektteam und betreuende Lehrkraft.

> **Wichtiger Hinweis zur Herkunft aller Zahlen.** Dieser Bericht enthält **keine eigene Messung** des Teams. Im Repository liegt (Stand 2026-12-05) keine eigene Aufnahme mit den Beacons im Testraum und keine eigenen iPhone-Daten. Falls inzwischen gemessen wurde, sind diese Daten hier nicht eingeflossen. Alle Zahlen in diesem Bericht stammen aus einer öffentlichen Datenbank, aus Veröffentlichungen, aus Annahmen oder aus einer Simulation. Jede Ergebnistabelle, jede Abbildung und jede Ergebnisüberschrift trägt deshalb eine dieser Marken. Ergebnisse ohne Marke gibt es in diesem Bericht nicht.

| Marke | Bedeutung |
| --- | --- |
| **[EXTERN-REAL]** | Von uns berechnet aus einem öffentlichen, echten Datensatz. Nicht von uns gemessen, andere Hardware und andere Umgebung. |
| **[LITERATUR]** | Aus einer Veröffentlichung oder einem Herstellerdokument übernommen. Gilt für deren Aufbau, nicht automatisch für Indooro. |
| **[ANNAHME]** | Von uns festgelegt, ohne direkten Beleg. Muss später durch eine echte Messung ersetzt werden. |
| **[SIMULIERT]** | Ausgabe eines Rechenmodells. Zeigt, wie Verfahren zueinander stehen. Sagt nicht, wie genau Indooro in einem echten Markt wäre. |

## 1. Kurzfassung

- **Ziel des Sprints:** Das Signalverhalten der Beacons im Testraum messen und eine echte Begehung auswerten.
- **Stattdessen gemacht:** Literaturrecherche, Auswertung eines öffentlichen echten Datensatzes (UJI-Bibliothek), eine Signalsimulation und Positionierungsexperimente. Dazu ein Messprotokoll (Abschnitt 10) für die spätere echte Messung.
- **Befund 1 [EXTERN-REAL]:** Ein RSSI-Wert liefert die Entfernung nur grob. Etwa 6 dB Streuung bedeuten etwa den Faktor 1,8 in der Entfernung.
- **Befund 2 [EXTERN-REAL]:** Der Unterschied zwischen Telefonmodellen (17 bis 19 dB zwischen Android-Telefonen) ist größer als jeder andere Effekt. Der feste Wert −72 dBm der App kann nicht für alle Geräte stimmen.
- **Befund 3 [SIMULIERT]:** Ein Bayes-Gitter-Filter auf der Begehbarkeitskarte hat einen etwa 2,6- bis 3,4-mal kleineren Medianfehler als die nachgebaute Trilateration und eine um 44 bis 70 % kleinere Falsch-Gang-Rate. Er springt aber häufiger. Simulator und Filter nutzen dieselbe Modellfamilie, das bevorzugt den Filter (Abschnitt 9). **[EXTERN-REAL]:** Bei sehr hoher Beacon-Dichte (1 je 7 m²) ist ein einfacher Schwerpunkt fast gleich gut.
- **Befund 4 [SIMULIERT]:** Kalibrieren der Trilateration hilft nicht. Das Regalmodell hilft nur, wenn der angenommene Regalverlust ungefähr stimmt.
- **Befund 5 [SIMULIERT]:** Auch im besten Fall steht die Position 5 bis 15 % der Zeit im falschen Gang. Die Navigation muss Unsicherheit ausdrücklich behandeln.
- **Weiterhin nicht gemessen:** RSSI der 4 Testraum-Beacons bei 1 m, Sendeleistung, Sendeintervall, iPhone-Unterschiede, Dämpfung gefüllter Supermarktregale, jede echte Begehung.

## 2. Ursprüngliches Messziel des Sprints und was davon erreicht wurde

Die ersten drei Zeilen sind die Akzeptanzkriterien aus Issue #195. Die übrigen Zeilen sind die Signalgrößen, die der Sprint klären sollte. Warum keine echte Messung möglich war, ist hier nicht dokumentiert.

| Ziel | Status | Ersetzt durch |
| --- | --- | --- |
| Beacons im Testraum korrekt eingetragen (echte Werte der 4 Beacons ablesen) | offen. `TESTRAUM_BEACON_WERTE.md` ist leer, Sendeleistung und Intervall sind unbekannt | nichts. Vorbereitung und M1 (Abschnitt 10) |
| Mindestens eine echte Begehung aufgenommen und ausgewertet | nicht erreicht | simulierte Touren (6) und statische Punkte aus UJI (5). Beides ist kein Ersatz. M8 |
| Entscheidung, ob die neue Positionsberechnung eingeschaltet wird | auf Datenbasis nicht möglich | vorbereitet: AD-2, neue Strategie hinter Schalter, Trilateration bleibt Standard bis Benchmark und Feldprüfung bestanden |
| RSSI bei 1 m und Abfall mit der Entfernung | nicht erreicht | Literatur (4), UJI (5), Simulation (6.3). M1, M2 |
| Schwankung an festem Punkt und Filterwahl | nicht erreicht | UJI (5), Simulation (6.4). M3 |
| Körper im Signalweg | nicht erreicht | Literatur (4), Simulation (6.3). M4 |
| Dämpfung durch Regale | nicht erreicht | UJI-Bücherregale (5), Annahme (6.2). M5 |
| Unterschiede zwischen iPhone-Modellen | nicht erreicht | UJI mit Android-Telefonen (5). M6 |
| Sendeintervall und Paketrate, wie iOS sie liefert | nicht erreicht | Annahmen (6.2). M7 |
| Trockenlauf des Messprotokolls mit den 4 Beacons | offen (`MEASUREMENT_PROTOCOL.md`, Abschnitt 8) | nichts |

## 3. Technischer Hintergrund

### 3.1 Begriffe

| Begriff | Erklärung |
| --- | --- |
| RSSI, dB, dBm | Received Signal Strength Indicator: Empfangsstärke in dBm (logarithmisch, bezogen auf 1 Milliwatt). Negativ. Näher an 0 ist stärker, −60 ist stark, −90 ist schwach. 10 dB mehr sind die zehnfache Leistung. |
| Pfadverlust-Exponent n | Wie schnell das Signal mit der Entfernung schwächer wird. Freier Raum: 2. In Gebäuden meist 2 bis 3. |
| Abschattung (Shadowing) | Zusätzliche Schwächung durch Hindernisse (Körper, Regale, Wände) und langsame zufällige Abweichung vom Modellwert. Angegeben als Standardabweichung σ in dB. |
| Schnelles Schwanken (Fading) | Jedes Funkpaket kommt wegen Reflexionen anders an. Das ist ein Rauschen von Paket zu Paket. |
| Offset | Konstanter Unterschied zwischen zwei Geräten oder zwei Beacons bei gleicher Lage. |
| Trilateration | Position aus den Entfernungen zu mindestens 3 Beacons, wie ein Kreisschnitt. |
| Kalman-Filter | Glättet Werte, indem er den alten Schätzwert und den neuen Wert gewichtet mischt. |
| Bayes-Filter (Gitter) | Hält für jede Zelle des Raumes eine Wahrscheinlichkeit. Erst Bewegung vorhersagen, dann prüfen, wie gut der gehörte RSSI zu jeder Zelle passt. Keine Entfernungsrechnung. |
| Median, P90 | Median: die Hälfte der Fehler ist kleiner. P90: 90 % der Fehler sind kleiner. P90 zeigt die schlechten Fälle. |
| Gang-Trefferquote | Anteil der Zeit, in der die Position im richtigen Gang liegt (AD-1). Falsch-Gang-Rate: im falschen Gang. |

### 3.2 Das Modell und die Formel

```
RSSI(d) = P1m − 10 · n · log10(d / 1 m) + Zufall
```

`P1m` ist der RSSI bei 1 m. Der Zufall besteht aus Abschattung, schnellem Schwanken und weiteren Effekten. Umgekehrt rechnet die App aus einem RSSI eine Entfernung: `d = 10^((P1m − RSSI) / (10 · n))`.

Warum der RSSI schwankt: Funkwellen laufen auf mehreren Wegen. Das Beacon sendet auf drei Kanälen, die unterschiedlich ankommen ([3], [6]). Körper und Regale schwächen das Signal. Antenne und Telefonmodell verändern den Wert. iOS liefert nur einen über den Zeitraum gemittelten Wert ([13]).

### 3.3 So rechnet die App heute

Nach `ARCHITECTURE-DECISIONS.md` (AD-2) und `BEACON_STANDARD.md`:

1. Feste Konstanten für alle Telefone und Beacons: Referenz −72 dBm bei 1 m, n = 2,8. Genutzter Abstandsbereich 0,35 bis 11 m.
2. Der RSSI wird in eine Entfernung umgerechnet, darauf läuft ein Kalman-Filter (Gain 0,068, mehrere Sekunden Verzögerung).
3. Trilateration (Gauss-Newton) mit mindestens 3 Beacons, danach Glättung (EMA), Sprungfilter und Projektion auf die nächste Kante des Wegegraphen.

**[ANNAHME]** Rechenbeispiel mit den App-Konstanten, keine Messung: RSSI −86 dBm ergibt 10^((−72 + 86) / 28) = 3,2 m. Weicht der RSSI um 6 dB ab, ergibt −80 dBm nur 1,9 m und −92 dBm schon 5,2 m. Ein Gerät, das generell 8 dB schwächer empfängt, verschiebt jede Entfernung stark (Abschnitt 6.5).

## 4. Quellen: Literatur **[LITERATUR]**

Alle Werte gelten für den Aufbau der jeweiligen Quelle. Nummern wie in Abschnitt 13. "nur Abstract" bedeutet: Volltext nicht gelesen.

| Größe | Wertebereich | Quelle und Bedingungen |
| --- | --- | --- |
| RSSI bei 1 m, iBKS 105 bei −12 dBm Sendeleistung | −68 dBm (Herstellertabelle). Bei 0 dBm −59, bei +4 dBm −57. Kurve bei −12 dBm: 1 / 3 / 5 / 10 / 20 m = −68 / −74 / −84 / −89 / −97 dBm | [1] Datenblatt, Messbedingungen nicht beschrieben |
| Pfadverlust-Exponent n, Labor und Korridor | 2,208 (Labor), 2,341 (Korridor) | [2] Gimbal-Beacons, Nexus 5 |
| n, häufig empfohlen | 2,4 bis 2,6. Beispiele 1,8 (Sichtverbindung) und 2,2 (verdeckt) | [3] Zusammenfassung, Primärquellen nicht geprüft |
| Abschattungs-σ | etwa 6 dB (Tampere) bis 9 dB (Bukarest). Kein einheitliches Modell | [3] Raspberry-Pi-Aufbau |
| Streuung an festem Punkt, ein Kanal | etwa 2 dB (90. Perzentil) | [6] iPhone 6, Raum 1 |
| Streuung an festem Punkt, alle 3 Kanäle (wie iOS liefert) | 2 dB (20. Perzentil) bis etwa 6 dB (90. Perzentil) | [6] |
| Kanal-Unterschiede, Kurzzeit-Spitzen | Kanäle mindestens 5 dB, nach anderen Quellen bis 15 dB. Spitzen bis 25 bis 30 dB | [3] |
| Gleiches Gerätemodell, zwei Exemplare | bis 5 dB Unterschied im Median | [3] |
| RSSI bei 1 m je Telefonmodell | −64,3 bis −77,4 dBm, 13 dB Spreizung (6 Android-Modelle, Telefone als Sender) | [4] |
| Hand gegen Hosentasche | über 10 dB Unterschied | [9] iPhones, Kontaktverfolgung |
| Körper im Signalweg | 10 bis 20 dB. Die 20 dB stammen nur aus Suchtreffern und sind nicht geprüft | [9], [3] |
| Antennenmuster des Empfängers | bis 10 bis 14 dB je Ebene | [3] |
| Apple: Bedeutung von `CLBeacon.rssi` | Mittelwert der Samples seit der letzten Meldung | [13] |
| Apple: Entfernung und Meldefrequenz | Apple rät, sich für Entfernungen nicht auf die Signalstärke zu verlassen [16]. Ranging etwa 1 Hz laut Beispielcode von 2014, in der aktuellen Doku nicht zugesichert | [16], [17] |
| Genauigkeit Fingerprinting, dichte Beacons | unter 2,6 m bei 95 % (1 Beacon je 30 m²). Dünn: unter 4,8 m (1 je 100 m²) | [8] nur Abstract |
| Trilateration mit Kanal-Mittelung und Kalman | 1,82 m bei 90 % (roh 3,22 m), mittelschwerer Raum | [7] Tags mit 100 ms Intervall |
| Paketverlust je nach Sendeleistung | 41 % bis 94 % | [12] nur Zusammenfassung |
| **Nicht gefunden** | Regaldämpfung für Supermarkt oder Bibliothek, iPhone-Offsets, Autokorrelation der Abschattung, BLE-Positionsgenauigkeit im Supermarkt mit Dichte und Median | Retail-Werte aus Blogs wurden verworfen, sie nennen keine Messquelle |

## 5. Externer realer Datensatz UJI **[EXTERN-REAL]**

### 5.1 Was es ist und wie vergleichbar es ist

| Punkt | Inhalt |
| --- | --- |
| Quelle | Mendoza-Silva, Matey-Sanz, Torres-Sospedra, Huerta: BLE RSS measurements database and supporting materials, 2018, DOI 10.5281/zenodo.1618692 ([20], [21]) |
| Lizenz | Zenodo-Metadaten nennen "MIT". Die Readme im Archiv nennt für die Daten CC BY 4.0. Wir behandeln sie vorsichtig als CC BY 4.0 und nennen die Quelle |
| Inhalt (Bibliothek) | 2100 Fingerprints, 24 Beacons Accent iBKS 105 mit −12 dBm, Bücherregale, Gänge etwa 0,9 m, drei Android-Telefone, nur stehende Punkte |
| Vergleichbar | gleiche Beacon-Familie (iBKS), Regale und Gänge, bekannte Beacon- und Punktkoordinaten |
| Nicht vergleichbar | Android-Scans statt iOS-Ranging, Bücher statt Lebensmittel, stehend statt gehend, Beacon-Dichte etwa 1 je 7 m² (Indooro plant 6 bis 8 m Abstand), Sendeintervall nicht geprüft |

Das Team hat diese Daten nicht erhoben, sondern ausgewertet: Pfadverlust-Anpassung mit abgeschnittener Regression, Streuung an festen Punkten, Geräte-Offsets, Positionierungsvergleich. Die Rohdaten liegen nur lokal (`research-data/external/`, nicht in Git).

### 5.2 Signal **[EXTERN-REAL]**

| Größe | Wert | Bemerkung |
| --- | --- | --- |
| Pfadverlust-Exponent n | 2,25 bis 2,64 | zwei Kampagnen, abgeschnittene Regression |
| Verlust je durchquertem Bücherregal | 1,1 bis 2,1 dB | Regal etwa 0,9 m tief |
| Restabweichung nach Entfernung und Regalen | 6,2 bis 6,4 dB | |
| Standardabweichung an einem festen Punkt | Median 3,8 dB (P25 2,7; P75 5,4; P90 7,5) | 2390 Gruppen aus Punkt und Beacon |
| Unterschied zwischen Telefonmodellen | 17,2 und 19,0 dB (σ 4,3 und 4,4 dB) | zwei Telefone gegen das dritte |
| Erkennungsrate bei Sichtverbindung unter 3 m | 0,66 | Folge des Android-Scanzeitplans, keine Reichweitengrenze |

Der extrapolierte Wert bei 1 m liegt in diesen Anpassungen bei etwa −43 bis −45 dBm. Dieser Wert gilt für das Bezugstelefon Galaxy A5. Die beiden anderen Telefone zeigen im Mittel 17 bis 19 dB weniger an, also etwa −61 bis −64 dBm bei 1 m. Das passt zum Datenblatt (−66 bis −68 dBm) und zu den −65 dBm der Simulation. Warum das Galaxy A5 so viel höhere Werte anzeigt, ist nicht geklärt. Es zeigt aber direkt, wie groß der Unterschied zwischen Telefonmodellen sein kann.

![UJI: RSSI gegen Entfernung und Streuung](research/beacon-signal/figures/uji_rssi_distance.png)

**Abbildung 1 [EXTERN-REAL]:** UJI-Bibliothek, Galaxy A5. Links: RSSI gegen Entfernung, Farben nach Zahl durchquerter Regale (0: 214 Werte, 1: 1667, 3: 1096) mit angepassten Kurven. Die Punktwolke streut um etwa ±15 dB, die Kurven unterscheiden sich nur um wenige dB. Rechts: Verteilung der Standardabweichung über 12 Wiederholungen am selben Punkt, Median 3,8 dB, langer Ausläufer bis etwa 20 dB.

### 5.3 Positionierung **[EXTERN-REAL]**

Gangkampagne, 24 Punkte, Kalibrierung auf der anderen Kampagne, 5 Scans je Schätzung, 24 Beacons. Bereiche über die drei Telefone. "Richtiger Gang" ist streng, die Gänge sind 0,9 m breit. Die Reste auf 100 % liegen in keinem Gang.

| Verfahren | Medianfehler | Richtiger Gang | Falscher Gang |
| --- | --- | --- | --- |
| Trilateration mit App-Konstanten (−72 dBm, n 2,8) | 1,7 bis 3,5 m | 8 bis 38 % | 24 bis 52 % |
| Gewichteter Schwerpunkt der 4 stärksten Beacons | 1,1 bis 1,2 m | 52 bis 58 % | 8 bis 15 % |
| Bayes-Gitter, mit Regalmodell und Offset-Hypothesen | 1,0 bis 1,4 m | 50 bis 68 % | 2 bis 10 % |
| kNN-Fingerprint (3 Nachbarn, Einmesspunkte nur in Korridoren) | 2,3 bis 2,4 m | 8 bis 16 % | 12 bis 19 % |
| Jedes modellbasierte Verfahren, auf einem Telefon kalibriert, auf einem anderen ohne Offset-Behandlung | 7 bis 14 m | 0 % | keine Angabe |

Mit 8 statt 24 Beacons erreicht der Bayes-Filter 1,6 bis 2,1 m Median und 29 bis 46 % richtigen Gang.

Einzelwerte je Telefon (24 Beacons, 5 Scans; Medianfehler / richtiger Gang / falscher Gang). Das A5 ist das Telefon, auf dem die Modelle kalibriert wurden.

| Verfahren | Galaxy A5 | Galaxy S6 | bQ Aquaris X5 Plus |
| --- | --- | --- | --- |
| Trilateration, App-Konstanten | 3,5 m / 8 % / 52 % | 1,8 m / 38 % / 29 % | 1,8 m / 36 % / 24 % |
| Gewichteter Schwerpunkt | 1,2 m / 52 % / 15 % | 1,1 m / 54 % / 8 % | 1,2 m / 58 % / 14 % |
| Bayes-Gitter, Regalmodell + Offset | 1,4 m / 50 % / 10 % | 1,1 m / 60 % / 2 % | 1,0 m / 68 % / 6 % |
| Bayes-Gitter, Regalmodell, ohne Offset | 1,5 m / 48 % / 10 % | 14,4 m / 0 % / 2 % | 13,6 m / 0 % / 0 % |
| Trilateration, kalibriert | 1,9 m / 29 % / 10 % | 7,9 m / 0 % / 2 % | 7,8 m / 0 % / 0 % |

![UJI: Verteilung des Positionsfehlers](research/beacon-signal/figures/uji_positioning_cdf.png)

**Abbildung 2 [EXTERN-REAL]:** UJI, alle drei Telefone zusammen, statische Punkte. Anteil der Schätzungen unter einem Fehler. Links 24 Beacons (7 m² je Beacon): Schwerpunkt und Bayes mit Offset liegen fast aufeinander, 80 % der Schätzungen unter etwa 2 m. Kalibrierte Trilateration und die Bayes-Varianten ohne Offset bleiben wegen der Telefon-Unterschiede weit zurück. Rechts 8 Beacons (22 m² je Beacon): Bayes mit Offset liegt etwas vor dem Schwerpunkt.

### 5.4 Was davon für Indooro mit vernünftiger Sicherheit gilt

1. Ein RSSI-Wert bestimmt die Entfernung nur grob: 6 dB Streuung sind etwa der Faktor 1,8.
2. Der Geräte-Offset ist größer als alle anderen Effekte. Die App-Konstante −72 dBm für alle Geräte kann nicht funktionieren. Der Schätzer muss den Offset schätzen oder RSSI-Differenzen nutzen. Wie groß er bei iPhones ist, ist unbekannt.
3. Das Regalmodell im Signalmodell verringert Falsch-Gang-Entscheidungen. Beispiel A5: ohne Karte 15 % richtiger Gang, mit Regalmodell 48 %.
4. Bei dieser sehr hohen Dichte ist der Schwerpunkt fast so gut wie der Bayes-Filter. Der Vorteil des Modells muss bei den geringeren Dichten zeigen, die Indooro bezahlen kann. Mit 8 Beacons sind die Daten zu klein für ein Urteil.

## 6. Simulation: Methode und Annahmen **[SIMULIERT]** **[ANNAHME]**

### 6.1 Modell in Worten

Ein simulierter Beacon sendet alle `adv_interval_s` ein Paket. Der Empfang am Punkt x hängt ab von: Pfadverlust nach Entfernung, Dämpfung durch Regale auf der Linie Beacon zu Telefon, Körper des Nutzers, räumlich zusammenhängender Abschattung, schnellem Schwanken je Paket und festen Offsets (Gerät, Beacon). Pakete gehen mit einer Wahrscheinlichkeit verloren und fallen unter der Empfangsgrenze weg. iOS-Ranging wird als ein Wert je Beacon und Sekunde nachgebildet, der Mittelwert der Pakete dieser Sekunde.

```
RSSI = P1m(b) − 10 n log10(max(d, d0) / 1 m)   Pfadverlust
       − L_regal(b, x)                          Regale zwischen Beacon und Telefon
       − L_körper(Blickrichtung, Richtung zum Beacon)
       + S(b, x)                                korrelierte Abschattung
       + F                                      schnelles Schwanken je Paket
       + O_gerät + O_beacon(b)                  feste Offsets
```

Aufbau der Experimente: Demo-Supermarkt aus dem Repository (`default-layout.json`, 40 m × 60 m), Beacon-Raster mit 6, 8 und 10 m Abstand, zufällige Einkaufstouren, je Fall 10 Läufe, Ranging mit 1 Hz, feste Startwerte (Seeds). Die Schätzer verwenden absichtlich andere Parameter als die simulierte Welt (anderes Regalmodell und anderer Wert), damit sie das Ergebnis nicht einfach zurückrechnen (AD-6).

### 6.2 Parameter und ihre Herkunft **[ANNAHME]**

Quelle: `PARAMETERS.md`. LIT = **[LITERATUR]**, EXT = **[EXTERN-REAL]**, ASM = **[ANNAHME]**.

| Parameter | Wert | Klasse | Grundlage |
| --- | --- | --- | --- |
| RSSI bei 1 m | −65 dBm | LIT | iBKS-105-Datenblatt −66 bis −68 dBm bei −12 dBm. Sendeleistung der Indooro-Beacons unbekannt |
| Pfadverlust-Exponent n, Nahfeld-Grenze d0 | 2,3 und 0,3 m | LIT + EXT, d0: ASM | n: Literatur 2,0 bis 2,6, UJI 2,25 bis 2,64. d0 vermeidet Division durch 0 |
| Abschattung σ | 5 dB | LIT + EXT | Literatur 6 bis 9 dB gesamt, UJI-Rest 6,2 bis 6,4 dB. Aufteilung in 5 dB langsam und 3,5 dB schnell ist angenommen |
| Dekorrelationsdistanz | 3 m | ASM | typische Innenraumwerte 1 bis 5 m, kein BLE-Supermarktwert gefunden |
| Schnelles Schwanken σ | 3,5 dB | EXT | UJI: Median 3,8 dB am festen Punkt |
| Regalmodell und Regalverlust | Verlust je Meter im Regal, 2,0 dB/m | ASM | **kein Wert für gefüllte Supermarktregale gefunden**. UJI-Bücherregale: 1,1 bis 2,1 dB je Regal |
| Zufall je Regalelement, Obergrenze | 1,5 dB (andere Waren), Obergrenze 24 dB | ASM | Beugung um Regale begrenzt den Verlust |
| Körperverlust | 10 dB | LIT | Literatur 10 bis 20 dB, untere Grenze genommen |
| Beacon-Offset σ | 1,5 dB | ASM | Streuung der Geräte und der Montage |
| Geräte-Offset | 0 dB, variiert um ±8 dB | LIT + EXT | Literatur etwa 13 dB, UJI 17 bis 19 dB. iPhone-Spreizung unbekannt |
| Sendeintervall | 0,5 s | ASM | Intervall der Beacons nicht dokumentiert |
| Paketverlust | 0,1 | ASM | UJI-Erkennungsrate 0,66 ist ein Android-Effekt |
| Empfangsgrenze, Ranging-Takt | −95 dBm, 1 s | LIT | typische BLE-Empfindlichkeit. Apple liefert etwa einen gemittelten Wert je Sekunde ([17]) |

**Was entscheidet über die Gang-Genauigkeit und ist nur Annahme:** Regalverlust, Dekorrelationsdistanz, Sendeintervall, Sendeleistung und der Offset der iPhones. Die absoluten Zahlen der Simulation sind deshalb keine Prognose für einen echten Markt. Die Simulation dient dem Vergleich der Verfahren unter gleichen Bedingungen und der Frage, wie empfindlich sie auf jede Unbekannte reagieren.

### 6.3 RSSI gegen Entfernung, Hindernisse und Körper **[SIMULIERT]**

Median RSSI in dBm, Standardabweichung σ in dB, Anteil empfangener Pakete (Grundverlust 10 %, Empfangsgrenze −95 dBm).

| Umgebung | 1 m | 2 m | 4 m | 10 m |
| --- | --- | --- | --- | --- |
| Freie Sicht, Gang | −64,9 dBm, σ 6,4, 90 % | −72,7, σ 5,4, 89 % | −78,0, σ 5,7, 90 % | −86,5, σ 5,3, 72 % |
| Körper im Weg | −75,3, σ 6,4, 89 % | −82,0, σ 5,8, 88 % | −87,6, σ 4,9, 79 % | −91,9, σ 2,9, 26 % |
| 1 Regal dazwischen (1 m) | −67,3, σ 5,7, 90 % | −72,9, σ 6,9, 88 % | −83,0, σ 6,4, 87 % | −88,5, σ 4,4, 74 % |
| 3 Regale dazwischen (3 m) | −71,5, σ 5,9, 89 % | −77,0, σ 5,7, 89 % | −83,2, σ 5,4, 87 % | −90,1, σ 4,5, 46 % |

Der Körper im Weg kostet etwa 10 dB (z. B. −64,9 auf −75,3 bei 1 m), das ist die Annahme des Modells. Bei 10 m fällt der Paketempfang hinter dem Körper von 72 % auf 26 %. Drei Regale in 4 m Abstand kosten etwa 5 dB. Die kleinere Streuung bei großer Entfernung entsteht, weil schwache Pakete unter −95 dBm wegfallen. Auffällig: Bei 4 m liegt die Kurve für 1 Regal fast gleich wie die für 3 Regale (−83,0 und −83,2 dBm). Das ist Stichprobenrauschen: Jeder Punkt der Kurve ist ein Mittel über wenige simulierte Aufstellungen, und jede Aufstellung hat eine eigene zufällige Abschattung (σ 5 dB). Einzelne Punkte der Kurven sind deshalb nur auf einige dB genau. Aussagekräftig ist der Verlauf über alle Entfernungen.

![Simulierter RSSI und Paketempfang](research/beacon-signal/figures/sim_rssi_distance.png)

**Abbildung 3 [SIMULIERT]:** Links: Median und Quartile des RSSI gegen die Entfernung (logarithmische Achse) für vier Umgebungen, gepunktet die Empfangsgrenze −95 dBm. Die Kurven fallen mit der Entfernung, die Quartile liegen etwa 3 bis 5 dB um den Median. Rechts: Anteil empfangener Pakete. Bei freier Sicht fällt er von etwa 90 % auf 62 % bei 15 m, hinter dem Körper deutlich früher.

### 6.4 Filter auf einem RSSI-Strom (1 Hz) **[SIMULIERT]**

Ein Empfänger steht bei 4 m. Einzelne Pakete haben σ 3,5 dB, der 1-Hz-Wert σ 2,8 dB.

| Filter | Restschwankung im Stand (dB) | Sekunden bis 90 % nach Sprung 2 m auf 8 m |
| --- | --- | --- |
| keiner (roh) | 2,7 | 1 |
| gleitender Mittelwert (5) | 1,1 | 5 |
| Median (5) | 1,3 | 4 |
| EMA (α 0,3) | 1,0 | 7 |
| Kalman (Q 1, R 12) | 0,9 | 8 |

Glätten kauft Ruhe mit Verzögerung. Bei Gehtempo 1 m/s sind 5 bis 8 s Verzögerung 5 bis 8 m, mehr als eine Gangbreite. Stärker filtern löst das Gangproblem nicht.

![Filter: Glättung gegen Verzögerung](research/beacon-signal/figures/sim_time_and_filters.png)

**Abbildung 4 [SIMULIERT]:** Links: RSSI bei konstant 4 m über 120 s. Graue Punkte sind Einzelpakete, die blaue Linie der rohe 1-Hz-Wert, Orange und Grün gleitender Mittelwert und Kalman, gestrichelt der Modellmittelwert. Rechts: Restschwankung gegen Verzögerung. Je ruhiger der Filter, desto später folgt er dem Sprung.

### 6.5 Entfernungsschätzung aus einem RSSI **[SIMULIERT]**

Median der geschätzten Entfernung in m bei wahrer Entfernung (Abbildungstitel: 5-Sekunden-Mittel).

| Modell | 1 m | 2 m | 4 m | 6 m | 8 m | 10 m |
| --- | --- | --- | --- | --- | --- | --- |
| Modell passt (kalibriert) | 1,0 | 2,1 | 4,1 | 6,0 | 7,7 | 9,4 |
| App-Konstanten (−72 dBm, n 2,8) | 0,6 | 1,1 | 1,8 | 2,4 | 3,1 | 3,7 |
| kalibriert, Gerät 8 dB schwächer | 2,1 | 4,4 | 9,0 | 14,3 | 16,5 | 20,6 |
| kalibriert, Gerät 8 dB stärker | 0,4 | 0,9 | 1,8 | 2,7 | 3,4 | 4,1 |

Der mediane Betragsfehler des passenden Modells wächst von 0,3 m bei 1 m über 1,4 m bei 4 m auf 3,0 m bei 10 m. Dabei liegt bei 10 m die mittlere Hälfte der Schätzungen zwischen 6,9 und 13,0 m. Mit den App-Konstanten beträgt der Fehler bei 10 m 6,3 m (Schätzung 3,7 m). Mit einem 8 dB schwächeren Gerät wird aus 10 m eine Schätzung von 20,6 m.

![Entfernungsschätzung](research/beacon-signal/figures/sim_distance_estimation.png)

**Abbildung 5 [SIMULIERT]:** Links: Boxplots der geschätzten gegen die wahre Entfernung bei passendem Modell. Die Boxen werden mit der Entfernung breit, bei 10 m reichen die Whisker von etwa 2 bis 19 m. Rechts (logarithmisch): Median der Schätzung bei falschen Konstanten gegen die gestrichelte wahre Entfernung. Mit App-Konstanten und mit +8 dB liegen die Schätzungen unter der Wahrheit, bei 10 m um mehr als die Hälfte. Mit −8 dB liegen sie weit darüber.

### 6.6 Positionierung im Vergleich, 8 m Beacon-Abstand **[SIMULIERT]**

Standardwelt, 41 Beacons (1 je 58 m²), Mittel aus 10 Läufen. Sprungrate: Anteil der Schritte über 2 m/s.

| Schätzer | Medianfehler ± σ (m) | P90 (m) | Richtiger Gang | Falscher Gang | Sprungrate |
| --- | --- | --- | --- | --- | --- |
| Trilateration, App-Konstanten | 4,8 ± 0,8 | 8,5 | 38 % | 37 % | 8 % |
| Trilateration, kalibriert | 5,4 ± 0,8 | 9,2 | 30 % | 41 % | 7 % |
| Bayes-Gitter, ohne Karte im Signalmodell | 1,8 ± 0,5 | 3,9 | 67 % | 15 % | 12 % |
| Bayes-Gitter, Regalmodell + Offset | 1,4 ± 0,2 | 3,2 | 74 % | 13 % | 13 % |

![Simulierte Positionierung](research/beacon-signal/figures/sim_positioning.png)

**Abbildung 6 [SIMULIERT]:** Links: Verteilung des Positionsfehlers bei 8 m Abstand (Standardwelt). Etwa 80 % der Schätzungen der Bayes-Verfahren liegen unter etwa 2 bis 3 m, bei der Trilateration erst unter etwa 7 bis 8 m (aus dem Bild abgelesen). Rechts: Gang-Trefferquote in sieben Welten (Blau: Trilateration App, Orange: Trilateration kalibriert, Grün: Bayes ohne Karte, Rot: Bayes mit Regalmodell und Offset), siehe 6.8.

![Weg im Demo-Supermarkt](research/beacon-signal/figures/sim_walk_map.png)

**Abbildung 7 [SIMULIERT]:** Ein Beispielweg im Demo-Supermarkt (40 m × 60 m). Grau: Regale, blaue Dreiecke: 41 Beacons, grün: wahrer Weg, rot: Schätzung. Links Trilateration mit App-Konstanten, rechts Bayes-Gitter. Beide folgen dem Weg grob und weichen an einzelnen Stellen ab. Die rote Linie rechts enthält einzelne kurze Sprünge.

### 6.7 Beacon-Dichte **[SIMULIERT]**

Standardwelt, Bayes-Gitter mit Regalmodell + Offset (Trilateration mit App-Konstanten in Klammern). Keine eigene Abbildung.

| Abstand | Beacons | m² je Beacon | Medianfehler | Richtiger Gang | Falscher Gang |
| --- | --- | --- | --- | --- | --- |
| 6 m | 72 | 33 | 1,0 m (3,9 m) | 80 % (44 %) | 5 % (26 %) |
| 8 m | 41 | 58 | 1,4 m (4,8 m) | 74 % (38 %) | 13 % (37 %) |
| 10 m | 25 | 96 | 1,8 m (6,0 m) | 69 % (26 %) | 14 % (43 %) |

### 6.8 Robustheitsfälle, 8 m Abstand **[SIMULIERT]**

Die Schätzer kennen die Parameter der Welt nicht. Zelle: Medianfehler in m / richtiger Gang / falscher Gang. T = Trilateration, B = Bayes-Gitter.

| Welt | T, App-Konstanten | T, kalibriert | B, ohne Karte | B, Regalmodell + Offset |
| --- | --- | --- | --- | --- |
| Standard | 4,8 / 38 % / 37 % | 5,4 / 30 % / 41 % | 1,8 / 67 % / 15 % | 1,4 / 74 % / 13 % |
| anderes Gerät −8 dB | 4,5 / 39 % / 37 % | 8,9 / 13 % / 57 % | 2,1 / 57 % / 19 % | 1,7 / 70 % / 15 % |
| stärkere Abschattung (σ 7 dB) | 5,7 / 31 % / 40 % | 5,4 / 31 % / 40 % | 2,1 / 63 % / 17 % | 1,7 / 69 % / 16 % |
| Regale dämpfen wenig (0,5 dB/m) | 5,5 / 30 % / 47 % | 4,5 / 36 % / 42 % | 1,6 / 68 % / 16 % | 2,0 / 60 % / 26 % |
| Regale dämpfen stark (4 dB/m) | 5,5 / 32 % / 40 % | 6,3 / 18 % / 50 % | 2,1 / 65 % / 14 % | 1,7 / 72 % / 12 % |
| n = 2,8 statt 2,3 | 4,5 / 40 % / 34 % | 7,5 / 16 % / 51 % | 1,6 / 71 % / 13 % | 1,4 / 73 % / 16 % |
| Intervall 1 s, 30 % Verlust | 5,2 / 33 % / 42 % | 6,1 / 24 % / 44 % | 2,2 / 63 % / 14 % | 1,9 / 65 % / 15 % |

Weitere Beobachtungen aus denselben Läufen: Die Ausfallrate (Epochen ohne Ergebnis) der Trilateration steigt im −8-dB-Fall auf 14 bis 15 %, bei starken Regalen auf 6 %, bei n = 2,8 auf 4 %. Beim Bayes-Filter ist sie überall 0 %. Die Sprungrate des Bayes-Filters ist in der Welt mit wenig dämpfenden Regalen 21 % (Regalmodell) und in der Welt "Intervall 1 s, 30 % Verlust" 24 % (im Standardfall 13 %).

## 7. Interpretation (bezieht sich auf **[SIMULIERT]** und **[EXTERN-REAL]**)

1. **Rangfolge [SIMULIERT]:** In allen sieben Welten liegt der Bayes-Filter vor der Trilateration. Der Medianfehler ist etwa 2,6- bis 3,4-mal kleiner, die Falsch-Gang-Rate sinkt beim besseren Bayes-Verfahren auf etwa die Hälfte oder weniger. Das ist die Grundlage von AD-2.
2. **Kalibrieren der Trilateration hilft nicht [SIMULIERT]:** Sie ist in 5 von 7 Welten schlechter als mit den App-Konstanten, nur in 2 Welten besser (bei σ 7 dB nur knapp). Das kalibrierte Modell kennt weder Regale noch Geräte-Offsets. Richtige Konstanten für freie Sicht ergeben hinter Regalen zu lange Entfernungen. Bei n = 2,8 in der Welt liegen die App-Konstanten deutlich vor der Kalibrierung (4,5 gegen 7,5 m Median). Warum, wurde nicht untersucht.
3. **Das Regalmodell kann schaden [SIMULIERT]:** Sind die Regale in Wirklichkeit fast durchsichtig (0,5 dB/m), ist es schlechter als das Modell ohne Karte (26 % gegen 16 % Falsch-Gang bei 0,5 dB/m). Der Regalverlust muss je Markt bestimmt werden (AD-9).
4. **Der Bayes-Prototyp springt häufiger [SIMULIERT]:** Anteil der Schritte über 2 m/s meist 10 bis 13 %, bei fast durchsichtigen Regalen 21 % und bei langsamem Sendeintervall 24 %, gegen 4 bis 9 % bei der Trilateration. Die Ausgabe braucht eine bewegungskonsistente Auslese (Anforderung an die Swift-Umsetzung). Auch der beste Fall bleibt unscharf: 5 bis 15 % Falsch-Gang-Zeit. Die Navigation muss mit Unsicherheit umgehen (AD-3).
6. **Schwerpunkt fast so gut bei sehr hoher Dichte [EXTERN-REAL]:** Mit 24 Beacons und etwa 1 Beacon je 7 m² (UJI) liegen Schwerpunkt und Bayes-Filter nahe beieinander. Die Simulation hat kein Schwerpunkt-Verfahren gerechnet und kann das bei 6 bis 10 m Abstand nicht bestätigen oder widerlegen.
7. **Rangfolge plausibel, nicht unabhängig bestätigt [EXTERN-REAL]:** In UJI (statisch, Android) schlägt der Bayes-Filter die Trilateration mit App-Konstanten ebenfalls. Der Filter wurde aber an derselben Simulatorfamilie entwickelt, ein Teil des Vorteils kann ein Artefakt sein.
8. **Telefon-Unterschiede dominieren [EXTERN-REAL, SIMULIERT]:** In UJI sind Verfahren ohne Offset-Behandlung auf fremden Telefonen unbrauchbar (7 bis 14 m). In der Simulation folgt dasselbe aus 8 dB Unterschied.

## 8. Auswirkungen auf Indooro

| Thema | Folgerung | Entscheidung |
| --- | --- | --- |
| Zielgröße | Gang-Trefferquote, Falsch-Gang-Rate, Sprungrate, Ausfallrate und Zeit bis zur ersten Position vor dem Mittelwert in Metern. Median und P90 bleiben zweitrangig. Zielwerte erst nach dem ersten Benchmark und ersten echten Aufnahmen | AD-1 |
| Verfahren | Neuer Schätzer `GridBayesEstimator` hinter einer Strategie-Schnittstelle (`PositionEstimating`). Die heutige Pipeline heißt `trilateration` und bleibt Standard, bis Benchmark und Feldprüfung bestanden sind | AD-2 |
| Unsicherheit | Die Navigation bekommt Punktschätzung, Streuradius und Gang-Wahrscheinlichkeit. Bei geringer Sicherheit zeigt die App den Text "Gang X, Regal Y" | AD-3 |
| Einmessgang je Markt | Nach der Montage ein aufgezeichneter Gang mit Markern: Referenz-RSSI, Exponent, Regalverlust je Markt anpassen, tote oder vertauschte Beacons finden. Der Wert für gefüllte Regale fehlt (M5) | AD-9 |
| Beacon-Dichte | **[SIMULIERT]** Der Standard 6 bis 8 m Abstand liegt in dem Bereich, in dem der Bayes-Filter vorne liegt (1,0 bis 1,4 m, 74 bis 80 % richtiger Gang). Das gilt nur im Modell. Die Dichte wird erst nach M7 und M8 festgelegt | `BEACON_STANDARD.md` |
| Geräte-Offset | Kein fester −72-dBm-Wert für alle. Der Schätzer lernt einen gemeinsamen Offset online (AD-2). Die Referenzleistung je Beacon (aus M1) gehört in die Beacon-Registry (AD-8). iPhone-Offsets sind unbekannt, M6 | AD-2, AD-8 |

Hinweis: Wie gut der Bayes-Filter mit nur 1 oder 2 hörbaren Beacons arbeitet, wurde hier nicht gesondert untersucht. AD-2 nennt das als Eigenschaft, `BEACON_STANDARD.md` verlangt für die Trilateration mindestens 3 hörbare Beacons.

## 9. Grenzen

- Die Simulation zeigt die Reihenfolge der Verfahren unter den genannten Annahmen. Sie sagt nicht voraus, wie genau Indooro in einem echten Markt ist. Regalverlust, Dekorrelationsdistanz, Sendeleistung, Sendeintervall und iPhone-Offsets sind Annahmen.
- Der Trilaterations-Schätzer der Simulation ist eine Python-Näherung der App-Pipeline, nicht der App-Code. Der Benchmark mit dem echten Swift-Code folgt (`add-positioning-benchmark-harness`).
- Der Bayes-Filter wurde an derselben Simulatorfamilie entwickelt. Ein Teil des Vorteils kann ein Artefakt sein. UJI ist die einzige unabhängige Prüfung, und sie ist statisch und Android.
- UJI: drei Android-Telefone, ein Gebäude, stehende Punkte, Bücher statt Waren. Keine Aussage zu Akku, Rechenlast und Verhalten bei vielen Menschen im Markt.
- Literatur: mehrere Quellen wurden nur als Abstract oder Zusammenfassung gelesen (Spalten in Abschnitt 4). Werte gelten für fremde Hardware.
- Die Sendeleistung und das Intervall der Testraum-Beacons und deren genaue Modellvariante sind unbekannt. Die Datenblattwerte gelten für das Modell iBKS 105.
- **Eine Simulation kann eine echte Messung nicht ersetzen.** Sie ordnet Verfahren ein und zeigt, welche Unbekannte wichtig ist. Genauigkeitsaussagen für einen Markt brauchen echte Aufnahmen.
- Die App nutzt bevorzugt nicht den RSSI, sondern den Wert `accuracy` aus dem iOS-Ranging. Apple berechnet ihn aus RSSI und der vom Beacon gesendeten Referenzleistung nach einem nicht veröffentlichten Verfahren. Die Formel mit −72 dBm und n = 2,8 ist nur der Ersatzweg. Die simulierte „Trilateration mit App-Konstanten“ bildet den Ersatzweg ab. Wie sich der Ranging-Weg verhält, lässt sich nur mit echten iPhone-Aufnahmen klären.
- „Richtiger Gang“ wird nur über Zeitpunkte mit Schätzung gerechnet. Zeitpunkte ohne Schätzung zählen als Ausfall. Das bevorzugt die Trilateration leicht (bis 15 % Ausfall), nicht den Bayes-Filter (0 %).
- **Unabhängige Prüfung (Codex, 2026-12-05):** Die Simulation bevorzugt den Bayes-Filter. Simulator und Filter teilen Modellfamilie und mehrere Konstanten, der simulierte Kunde geht auf denselben Zellen, die der Filter kennt, und es gibt nur ein Layout. Die nachgebaute Trilateration weicht in Filterung, Gewichtung und Sprungfilter von der echten App ab. Die Ergebnisse begründen deshalb nur, den Filter als Kandidaten zu bauen und mit dem echten App-Code und echten Aufnahmen zu prüfen. Sie begründen keine Umstellung.
- In der UJI-Auswertung wurde die Empfangsrate über beide Kampagnen geschätzt. Das ist ein kleines Leck in die Testdaten. Simulation und UJI zählen Ausfälle unterschiedlich, die Prozentwerte sind nicht direkt vergleichbar.

## 10. Messprotokoll für die spätere physische Validierung

Dieses Protokoll erweitert `docs/pilot-readiness/hardware/MEASUREMENT_PROTOCOL.md`. Dort stehen Marker, Szenarien S1 bis S4, Aufnahmeformat, Checklisten und die Mac-Pipeline. Das wird nicht wiederholt. Dieses Protokoll ergänzt Versuche, die einzelne Signalgrößen isolieren und je eine Annahme aus `PARAMETERS.md` ersetzen. Wiederholungen und Dauern sind Vorschläge, das Team prüft sie im Trockenlauf. Aufwände sind Schätzungen. Alle Felder sind leer und werden vor Ort ausgefüllt.

**Voraussetzungen.** Trockenlauf nach `MEASUREMENT_PROTOCOL.md` Abschnitt 8 gemacht. `TESTRAUM_BEACON_WERTE.md` ausgefüllt (UUID, Major, Minor, Sendeleistung, Intervall aus der Herstellerapp). Welche RSSI-Felder die Debug-Aufnahme je Beacon enthält, ist vorher im Trockenlauf zu prüfen. Alle Versuche: Telefon wie im Protokoll in der Hand, Bildschirm sichtbar, Bluetooth an, keine anderen Personen im Signalweg, Beacon-Höhe mit Maßband notieren.

**Kopf jedes Versuchs (ausfüllen):** Datum: ____ · Ort: ____ · Beacon (Etikett): ____ · Sendeleistung laut App: ____ · Intervall: ____ · Beacon-Höhe: ____ · Gerät (Modell): ____ · iOS: ____ · App-Version: ____ · Hülle ja/nein: ____ · Akku: ____ · Durchführung (Kürzel): ____ · Aufnahme-Datei: ____

### M1: RSSI bei 1 m und Referenzleistung je Beacon

| Feld | Inhalt |
| --- | --- |
| Frage | Wie stark empfängt das Telefon jedes Beacon bei 1 m? Unterscheiden sich die Beacons? |
| Ersetzt | `p1m_dbm` (−65, LIT), `sigma_beacon_offset_db` (1,5, ASM), die App-Konstante −72 dBm |
| Aufbau | Beacon auf Montagehöhe, Telefon in gleicher Höhe, Abstand 1,00 m (Maßband), freie Sicht, mindestens 2 m zu Wänden und Metall |
| Ablauf | Je Beacon 60 s stehen, RSSI bei 1 Hz aufnehmen. Beacon danach neu aufstellen |
| Wiederholungen | 3 je Beacon und Telefon |
| Aufnahme | Beacon-Etikett, Median und Standardabweichung des RSSI, Zahl der Sekunden mit Wert, Sendeleistung laut App |
| Auswertung | Median je Beacon, Spannweite zwischen den Beacons (neuer Wert für Beacon-Offset), Vergleich mit −72 dBm und mit −68 dBm aus [1] |
| Aufwand | etwa 1 h für 4 Beacons und 1 Telefon |
| Ausfüllen | Beacon ____ Median ____ dBm · σ ____ dB · Sekunden ____ |

### M2: RSSI gegen Entfernung bei freier Sicht (0,5 bis 15 m)

| Feld | Inhalt |
| --- | --- |
| Frage | Wie fällt der RSSI mit der Entfernung? Welche Werte haben n, P1m und die Restabweichung? |
| Ersetzt | `path_loss_n` (2,3, LIT + EXT), `sigma_shadow_db` (5, LIT + EXT), `sensitivity_dbm`, Reichweite |
| Aufbau | Gang oder Halle mit mindestens 15 m freier Sicht. Marken bei 0,5 / 1 / 2 / 3 / 4 / 6 / 8 / 10 / 12 / 15 m. Telefon zeigt zum Beacon, Körper hinter dem Telefon |
| Ablauf | An jeder Marke 60 s stehen, RSSI bei 1 Hz aufnehmen |
| Wiederholungen | 3 Durchgänge, an verschiedenen Tagen oder nach Neuaufbau, mindestens 2 Beacons |
| Aufnahme | Entfernung, RSSI je Sekunde, Sekunden ohne Wert (Paketrate) |
| Auswertung | Kleinste Quadrate von RSSI gegen log10(d): n, P1m und Restabweichung mit 95-%-Bereich (Bootstrap). Vergleich mit Tabelle 6.3 und Abschnitt 4 |
| Aufwand | etwa 25 min je Durchgang, insgesamt etwa 1,5 h |
| Ausfüllen | n ____ · P1m ____ dBm · Rest-σ ____ dB · Ort: ____ |

### M3: Stabilität über die Zeit und Filterwahl

| Feld | Inhalt |
| --- | --- |
| Frage | Wie stark schwankt der RSSI an einem festen Punkt, wie schnell ändert er sich nach einem Schritt, welcher Filter passt? |
| Ersetzt | `sigma_fast_db` (3,5, EXT), `d_corr_m` (3 m, ASM), Filterparameter (Abschnitt 6.4) |
| Aufbau | Punkte bei 2, 4 und 8 m vom Beacon. Variante A: Telefon auf Stativ. Variante B: Telefon in der Hand |
| Ablauf | 10 min je Punkt und Variante. Danach Sprungtest: 60 s bei 2 m, zügig zu 8 m, 60 s dort. Zusatz für `d_corr_m`: Linie quer zum Beacon, Punkte im Abstand 0,5 m über 6 m, je 30 s |
| Wiederholungen | Sprungtest 5-mal. Übrige Punkte 1-mal, an einem zweiten Tag wiederholen |
| Aufnahme | RSSI-Strom bei 1 Hz, Zeitpunkt des Sprungs (Stoppuhr oder Sync-Marke) |
| Auswertung | Standardabweichung je Punkt, Autokorrelation, Vergleich keiner, MA5, Median5, EMA 0,3, Kalman (Q 1, R 12): Ruhe gegen Sekunden bis 90 %. Korrelation gegen Abstand der Punkte |
| Aufwand | etwa 2,5 h |
| Ausfüllen | σ Stativ ____ dB · σ Hand ____ dB · Sekunden bis 90 % je Filter ____ |

### M4: Körperabschattung (4 Orientierungen)

| Feld | Inhalt |
| --- | --- |
| Frage | Wie viel dB kostet der eigene Körper im Signalweg und wie ändert sich die Paketrate? |
| Ersetzt | `body_loss_db` (10, LIT) |
| Aufbau | Person steht bei 2 m und bei 4 m vom Beacon. Telefon in der Hand vor dem Körper |
| Ablauf | 60 s je Orientierung zum Beacon: 0° (zugewandt), 90° (links), 180° (Rücken zum Beacon), 270° (rechts). Zusatz: Hosentasche |
| Wiederholungen | 3 je Orientierung und Abstand, möglichst mit 2 verschiedenen Personen |
| Aufnahme | Orientierung, Abstand, RSSI bei 1 Hz, Sekunden ohne Wert, Person (Kürzel) |
| Auswertung | Differenz des Medians je Orientierung gegen 0°. Paketrate je Orientierung. Vergleich mit Tabelle 6.3 |
| Aufwand | etwa 45 min |
| Ausfüllen | Verlust bei 90° ____ dB · bei 180° ____ dB · bei 270° ____ dB · Paketrate 180° ____ % |

### M5: Regaldämpfung (durch 1, 2, 3 Regale, gefüllt)

| Feld | Inhalt |
| --- | --- |
| Frage | Wie viel dB oder wie viel dB je Meter verlieren Signale durch gefüllte Regale? |
| Ersetzt | `shelf_loss_db_per_m` (2,0, ASM), `shelf_loss_var_db` (1,5, ASM), `max_obstacle_loss_db` (24, ASM) |
| Aufbau | Reihe echter, gefüllter Regale (Ort: ____). Notieren: Höhe, Tiefe, Material, Warenart (____), Beacon-Höhe, Telefon-Höhe. Beacon auf einer Seite, Telefon dahinter |
| Ablauf | Je 5 Punkte mit 1, 2 und 3 Regalen dazwischen, 60 s je Punkt. Als Referenz je Punkt gleiche Entfernung bei freier Sicht (aus M2). Optional: dieselben Punkte mit leerem Regal |
| Wiederholungen | 2 Durchgänge |
| Aufnahme | Punkt, Zahl der Regale, Weglänge im Regal, RSSI bei 1 Hz, Paketrate |
| Auswertung | Verlust = Referenz minus Wert. Je Regal und je Meter im Regal, mit Streuung. Vergleich mit 2 dB/m (Annahme) und 1,1 bis 2,1 dB je Regal (UJI) |
| Aufwand | etwa 3 h plus Abstimmung mit dem Markt |
| Ausfüllen | Verlust 1 Regal ____ dB · 2 Regale ____ dB · 3 Regale ____ dB · Warenart ____ |

### M6: Gerätevergleich (mindestens 2 iPhone-Modelle)

| Feld | Inhalt |
| --- | --- |
| Frage | Wie groß ist der Offset zwischen iPhone-Modellen und ist er über die Entfernung konstant? |
| Ersetzt | Geräte-Offset (0, variiert ±8 dB, LIT + EXT). Für iPhones gibt es keine Zahl |
| Aufbau | Zwei oder mehr Telefone nebeneinander (etwa 10 cm) in der Hand, gleiche Höhe, gleiche Ausrichtung |
| Ablauf | Bei 1, 4 und 8 m je 60 s gleichzeitig aufnehmen. Danach Telefone tauschen (andere Hand), nochmals aufnehmen |
| Wiederholungen | 3 je Entfernung |
| Aufnahme | Modell, iOS-Version, Hülle, RSSI bei 1 Hz, Paketrate |
| Auswertung | Differenz der Mediane je Entfernung. Prüfen, ob sie konstant ist. Vergleich mit 8 dB (Simulation) und 17 bis 19 dB (UJI Android) |
| Aufwand | etwa 1 h je Gerätepaar |
| Ausfüllen | Modell A ____ · Modell B ____ · Offset ____ dB · Hülle A/B ____ / ____ |

### M7: Sendeintervall und Paketrate, wie iOS sie liefert

| Feld | Inhalt |
| --- | --- |
| Frage | Wie viele Werte je Sekunde und je Beacon liefert iOS? Wie oft fehlt ein Beacon? |
| Ersetzt | `adv_interval_s` (0,5, ASM), `packet_loss` (0,1, ASM), `ranging_interval_s` (1, LIT) |
| Aufbau | Ein Beacon bei 2 m und bei 8 m, freie Sicht, Telefon in der Hand |
| Ablauf | Je Intervall (Intervall A: ____ ms, B: ____ ms, C: ____ ms, in der Herstellerapp einstellen) 5 min je Entfernung aufnehmen |
| Wiederholungen | 2 je Intervall und Entfernung |
| Aufnahme | Zeitstempel jeder Ranging-Meldung, RSSI, Sekunden ohne Meldung |
| Auswertung | Meldungen je Sekunde, Anteil Sekunden ohne Wert, Vergleich mit dem Simulationsfall "Intervall 1 s, 30 % Verlust". Optional: prüfen, ob CoreBluetooth Beacon-Frames liefert (offener Punkt in AD-2) |
| Aufwand | etwa 1,5 h plus Umkonfigurieren |
| Ausfüllen | Meldungen je s ____ · Sekunden ohne Wert ____ % · Intervall ____ ms |

### M8: Gehtest mit Boden-Markern und Gang-Treffern

| Feld | Inhalt |
| --- | --- |
| Frage | Wie hoch ist die Gang-Trefferquote im echten Betrieb und stimmt die Rangfolge der Simulation? |
| Ersetzt | Alle Modellannahmen gemeinsam. Prüft die Rangfolge aus 6.6 und 6.8 |
| Aufbau | Szenarien S1 bis S4 aus `MEASUREMENT_PROTOCOL.md`. Erweiterung: In der Marker-Tabelle je Marker den wahren Gang eintragen (Gang-Kennung aus dem Layout, AD-1) |
| Ablauf | Wie in `MEASUREMENT_PROTOCOL.md`, Abschnitt 4. Zusätzlich dieselben Aufnahmen mit der Strategie `trilateration` und dem Bayes-Prototyp nachrechnen (Replay) |
| Wiederholungen | mindestens 3 Gehschleifen je Gerät und Session, mindestens 2 Sessions (ruhig und belebt), mindestens 2 iPhone-Modelle |
| Aufnahme | Dateiname je Szenario, Zeiten, Marker, Kundenandrang (leer / mittel / belebt: ____), Gerät |
| Auswertung | Gang-Trefferquote, Falsch-Gang-Rate, Sprungrate (Schritte über 2 m/s), Ausfallrate, Median und P90 an den Markern, je Strategie. Vergleich mit Abschnitt 6.6 |
| Aufwand | etwa 3 bis 4 h je Session, nach dem Trockenlauf korrigieren, plus Auswertung |
| Ausfüllen | Strategie ____ · Gang-Treffer ____ % · Falsch-Gang ____ % · Sprungrate ____ % · Session ____ |

## 11. Nächste Schritte

1. Trockenlauf mit den 4 Beacons, `TESTRAUM_BEACON_WERTE.md` ausfüllen (Sendeleistung, Intervall, Modellvariante). Danach M1, M2 und M7 (klein, klären die Grundwerte). M5 und M6 vorbereiten (gefüllte Regale, zwei iPhone-Modelle).
2. M8 mit den bestehenden Szenarien S1 bis S4 durchführen und Simulationswerte durch echte Werte ersetzen.
3. Die Umsetzung der Änderungen steht in `docs/engineering/CHANGE-BACKLOG.md`.

## 12. Reproduzierbarkeit

Aus `tools/sim-lab`, Python-Umgebung mit numpy, scipy und matplotlib:

```
python experiments/uji_library.py --data <Pfad zu den UJI-Daten> --out ../../docs/engineering/research/beacon-signal
python experiments/sprint_beacon_signal.py --out ../../docs/engineering/research/beacon-signal
```

- Seeds: UJI-Auswertung 20261205, Simulation 20261209. Laut Skriptkopf liefert der Sprint-Lauf bei gleichen Seeds identische Ausgabe.
- Rohzahlen: `research/beacon-signal/uji_library_results.json`, `sprint_simulation_results.json`. Zahlen und Parameter: `RESULTS.md`, `PARAMETERS.md` im selben Ordner. Abbildungen: `figures/`.
- Code: `tools/sim-lab/indooro_sim/` und `tools/sim-lab/experiments/`. Weitere Dokumente: `research/ble-signal-literature.md`, `research/positioning-methods.md`, `ARCHITECTURE-DECISIONS.md`.
- UJI-Daten: lokal in `research-data/external/` (nicht in Git). Download und Lizenz: `research/ble-datasets.md`. Daten CC BY 4.0 (Hinweis zum Lizenzwiderspruch in 5.1). Quellenangabe in jeder Veröffentlichung nötig.

## 13. Quellenverzeichnis

Nummern wie in `research/ble-signal-literature.md`. Nur die in diesem Bericht genutzten Quellen.

1. Accent Systems: iBKS105 datasheet, rev. 3, Jan 2017. https://accent-systems.com/wp-content/uploads/datasheets/iBKS105_datasheet_rev3.pdf
2. P. Spachos, K. N. Plataniotis: BLE Beacons for Indoor Positioning at an Interactive IoT-Based Smart Museum. IEEE Internet of Things Journal (Preprint arXiv 2001.07686, 2020). https://arxiv.org/abs/2001.07686
3. L. Flueratoru, V. Shubina, D. Niculescu, E. S. Lohan: On the High Fluctuations of Received Signal Strength Measurements With BLE Signals for Contact Tracing and Proximity Detection. IEEE Sensors Journal 22(6), 5086-5100, 2022. https://wi-fi.cs.pub.ro/~dniculescu/cercetare/upb/SENSORS22-_High_Fluctuations.pdf
4. P. Pascacio, J. Torres-Sospedra, A. R. Jimenez, S. Casteleyn: Mobile device-based Bluetooth Low Energy Database for range estimation in indoor environments. Scientific Data 9, 281, 2022. https://pmc.ncbi.nlm.nih.gov/articles/PMC9177598/
6. J. Powar, C. Gao, R. Harle: Assessing the Impact of Multi-Channel BLE Beacons on Fingerprint-based Positioning. Univ. Cambridge. https://www.repository.cam.ac.uk/bitstream/1810/297672/3/multichannelbeacon.pdf
7. V. Canton Paterna et al.: A Bluetooth Low Energy Indoor Positioning System with Channel Diversity, Weighted Trilateration and Kalman Filtering. Sensors 17(12), 2927, 2017. https://pmc.ncbi.nlm.nih.gov/articles/PMC5750706/
8. R. Faragher, R. Harle: Location Fingerprinting With Bluetooth Low Energy Beacons. IEEE JSAC 33(11), 2418-2428, 2015. https://www.cl.cam.ac.uk/~rkh23/site/publication/pub42
9. G. F. Hatke et al.: Using Bluetooth Low Energy (BLE) Signal Strength Estimation to Facilitate Contact Tracing for COVID-19. MIT Lincoln Laboratory, arXiv 2006.15711. https://arxiv.org/abs/2006.15711
12. P. Baronti et al.: Indoor Bluetooth Low Energy Dataset for Localization, Tracking, Occupancy, and Social Interaction. Sensors 18(12), 4462, 2018. https://pmc.ncbi.nlm.nih.gov/articles/PMC6308497/
13. Apple: CLBeacon.rssi. https://developer.apple.com/documentation/corelocation/clbeacon/rssi
16. Apple: Determining the proximity to an iBeacon device. https://developer.apple.com/documentation/corelocation/determining-the-proximity-to-an-ibeacon-device
17. Apple: Beispielcode AirLocate, APLRangingViewController.m, 2014. https://developer.apple.com/library/archive/samplecode/AirLocate/Listings/AirLocate_APLRangingViewController_m.html
20. G. M. Mendoza-Silva, M. Matey-Sanz, J. Torres-Sospedra, J. Huerta: BLE RSS measurements database and supporting materials (UJI_BLE_DB), 2018, DOI 10.5281/zenodo.1618692. Lizenz siehe 5.1
21. Mendoza-Silva et al.: BLE RSS measurements dataset for research on accurate indoor positioning. Data 4(1):12, 2019. Volltext vom Verlag nicht abrufbar (HTTP 403), nicht gelesen

Interne Dokumente: `docs/pilot-readiness/hardware/MEASUREMENT_PROTOCOL.md`, `TESTRAUM_BEACON_WERTE.md`, `BEACON_STANDARD.md`; `docs/engineering/ARCHITECTURE-DECISIONS.md`; GitHub-Issue #195.
