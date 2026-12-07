# BLE-Signal: Literatur- und Datensatzwerte fuer die Indooro-Simulation

Stand: 2026-12-05. Zweck: belegbare Parameter fuer eine Signalsimulation (RSSI-basierte Positionierung im Supermarkt, iBeacons + iPhone), weil eigene Messungen in diesem Sprint nicht moeglich waren.

Regeln dieses Dokuments:
- Spalte "gelesen?": `yes` = Volltext oder Datenblatt von mir geoeffnet und Zahl dort gefunden; `abstract` = nur Abstract/Zusammenfassung gelesen; `secondary` = nur aus Suchergebnis/Dritttext, NICHT verifiziert; `own` = von mir aus oeffentlichen Rohdaten berechnet (siehe `ble-datasets.md`).
- Nichts hier ist eine Messung des Indooro-Teams. Werte aus Literatur sind an deren Hardware/Umgebung gebunden (Spalte "Bedingungen").
- Nicht gefundene Werte sind als "nicht gefunden" markiert, nicht geschaetzt. Eigene Annahmen stehen nur in Abschnitt 3.
- Mehrere MDPI-Seiten (Sensors 18/12/4462 Volltext, Data 4/1/12, Remote Sensing 14/9/1992) lieferten HTTP 403; siehe Abschnitt 4.

## 1. Parametertabelle

### 1.1 Pfadverlust (log-distance), RSSI bei 1 m, Shadowing

| Parameter | Wert / Bereich | Bedingungen | Quelle | gelesen? |
|---|---|---|---|---|
| Herstellerkurve RX-Leistung vs. Distanz, iBKS 105 | 1 m / 3 m / 5 m / 10 m / 20 m: TX -12 dBm: -68 / -74 / -84 / -89 / -97 dBm; TX 0 dBm: -59 / -67 / -71 / -79 / -87 dBm; TX +4 dBm: -57 / -62 / -67 / -75 / -85 dBm; TX -30 dBm: -92 / -99 / -101 (dann nicht mehr empfangen) | Herstellertabelle, Messbedingungen nicht beschrieben, Empfaenger nicht genannt; Werte bei 0 m (-23 bis -63 dBm) = Naechstbereich | [1] Accent Systems iBKS105 datasheet rev3, Jan 2017, Abschnitt 4 | yes |
| Aus [1] abgeleitet (eigene Regression, 1/3/5/10/20... m) | n ca. 2.1 bis 2.6 (TX -16 bis +4 dBm; TX -30/-20 dBm: 1.3/1.8, wegen Empfindlichkeitsgrenze abgeschnitten); RSSI(1 m) ca. -53 (+4 dBm), -56 (0), -57 (-4), -66 (-8 und -12), -71 (-16), -78 (-20) | eigene Anpassung an Herstellertabelle, nur 3-9 Punkte | own aus [1] | own |
| Pfadverlustexponent n, Labor | 2.208 (A = -68.99 dBm) | Gimbal Series 21, 100 ms, Nexus 5, Labor | [2] Spachos & Plataniotis, IEEE IoT J. 2020 (arXiv 2001.07686) | yes |
| n, Korridor | 2.341 (A = -62.94 dBm); Autoren: Korridor "schwieriger", Fit schlechter | wie oben | [2] | yes |
| n, haeufig empfohlen | 2.4 - 2.6; Gegenbeispiele 1.8 (LOS) / 2.2 (NLOS); Literaturspanne in einem Survey 0.63 - 2.32 | Zusammenfassung in Flueratoru et al. | [3] Flueratoru, Shubina, Niculescu, Lohan, IEEE Sensors J. 22(6), 2022, S. 5086 ff. | yes (Zitatstelle, Primaerquellen dort nicht geprueft) |
| Shadowing-Sigma aus Fit, 4 Szenarien (2 LOS, 2 NLOS-Wand) | ca. 6 dB (Tampere), ca. 9 dB (Bukarest); kein einheitliches n; Autoren: "kein one-size-fits-all-Modell" | Raspberry Pi 4 TX/RX, 3 Kanaele aggregiert, 5-min-Aufnahmen | [3] | yes |
| n und RSSI(1 m), Smartphone-zu-Smartphone, Buero, LOS-Korridor 0-11 m | n = 0.60 bis 1.37 (je Empfaenger, Moving-Average-Filter); RSS(1 m) = -77.4, -68.0, -75.4, -64.3, -65.9 dBm (Geraete 01, 03, 04, 05, 06) | iBeacon-Advertising von Smartphones (nicht Beacon-Hardware), 10 Hz, Android | [4] Pascacio et al., Sci. Data 9:281, 2022, Tab. 5 | yes (via PMC-Volltext) |
| n und RSSI(1 m) aus Roh-Subset-A | n = 0.95 - 1.52 (Mittelwerte je Distanz gefittet); RSSI(1 m) = -56.7 bis -70.1 dBm je Empfaenger (13 dB Spreizung) | dasselbe Datenset [4], Distanzen 1-11 m, 5 gleichzeitige Sender gepoolt | own | own |
| Freiraum | n = 2, FSPL (2.4 GHz) = 40 dB bei 1 m (Standardphysik, nicht aus BLE-Studie) | - | allgemeines Lehrbuchwissen, nicht zitiert | secondary |
| Retail-Regal/Lager-Exponenten | Taschenrechner-Seiten nennen 2.9-3.6 (Retail) bzw. 3.0-3.8 (Lager); andere 3.0-4.0 (Retail) und 10-25 dB je Metallregal | nur Blog/Rechner-Seiten, ohne Messquelle, widersprechen sich | Suchergebnis (thehomeserverblog.com, tecksay.com) | secondary / NICHT verwenden als Beleg |
| BLE-Pfadverlust speziell Supermarkt / Bibliotheksregale | nicht gefunden (keine peer-reviewte Studie mit n oder dB/Regal gefunden) | - | - | - |
| Lager: Signal faellt hinter Regalen ab, Paketverlust haeufig | qualitativ, keine dB-Zahl im Snippet | Solar-BLE-Beacons im Lager | [5] Springer-Kapitel "Smartphone Localization with Solar-Powered BLE Beacons in Warehouse" (10.1007/978-3-031-05463-1_21) | secondary (nur Suchsnippet) |

### 1.2 Kurzzeit-Schwankung, schnelles Fading, Kanaele 37/38/39, zeitliche Korrelation

| Parameter | Wert / Bereich | Bedingungen | Quelle | gelesen? |
|---|---|---|---|---|
| Std. an statischem Punkt, einzelner Kanal | ca. 2 dB beim 90. Perzentil (Raum 1) | iPhone 6 (iOS 10) als Empfaenger, Raspberry-Pi-Beacons 31.25 Hz, 43 s je Punkt, 93 Punkte Raum 1 | [6] Powar, Gao, Harle, "Assessing the Impact of Multi-Channel BLE Beacons on Fingerprint-based Positioning" (Cambridge Repository, Venue/Jahr im PDF-Text nicht gesichert, vermutlich IPIN 2017) | yes |
| Std. an statischem Punkt, Komposit (alle 3 Kanaele, wie iOS liefert) | 2 dB = 20. Perzentil, ca. 6 dB beim 90. Perzentil; nur 10 % der Komposit-Varianzen liegen innerhalb 1 dB der Einzelkanal-Varianz, 40 % sind >= 4 dB groesser | wie oben | [6] | yes |
| Kanalabhaengiger Mittelwert-Offset | 80 % der Komposit-Mittelwerte weichen >= 1 dB von Einzelkanal-Mittelwerten ab; 90 % der Differenzen bis 6 dB | wie oben | [6] | yes |
| Kanal-Offsets Tampere/Bukarest | mindestens 5 dB zwischen Kanaelen; andere Quellen bis 15 dB | LOS, 2 m, RPi | [3] (verweist auf [54] dort) | yes |
| Std. je Kanal und Distanz (0.5 - 5 m) | Kanal 37: 4.3-7.1 dB; Kanal 38: 2.9-6.4 dB; Kanal 39: ca. 3.4-4.8 dB (Zeile unvollstaendig gelesen) | TI-SensorTag-aehnliche Tags, 100 ms Intervall, Szenario 2 | [7] Canton Paterna et al., Sensors 17(12):2927, 2017 (PMC5750706), Tab. 6 | yes (Zahlen aus Europe-PMC-Volltext, Kanal 39 nur teilweise) |
| Fading-Spitzen | Fluktuationen bis 25-30 dB ueber kurze Zeit, Median zwischen Aufnahmen am selben Ort bis 40 dB verschieden ("snapshot"), 15 dB Mittelwertunterschied zwischen Aufnahmen | RPi-Paare 1 m LOS, 15 Aufnahmen, Kanal 37 | [3] | yes |
| Ungleiche Geraete gleichen Modells | Median-RSS variiert bis 5 dB zwischen Geraetepaaren desselben Modells | RPi 4, 2 m | [3] | yes |
| Pooled Roh-Std (Smartphones als Sender, gepoolt ueber 5 Sender) | je Empfaenger 5.4 - 8.9 dB; je (Empfaenger, Sender, Distanz) Median 3.4 - 6.1 dB, P10 1.4-2.9 dB, P90 6.3-7.9 dB | Pascacio Subset A (Roh-Auswertung, ca. 10 Hz, 90 s, Android) | own | own |
| Zeitliche Korrelation / Autokorrelation | NICHT als Zahl gefunden. Qualitativ: Faragher & Harle: BLE "hochgradig anfaellig" fuer Fast Fading; Mittelung ueber mehrere Sekunden und Kanaele hilft | - | [8] Faragher & Harle, IEEE JSAC 33(11), 2015, DOI 10.1109/JSAC.2015.2430281 | abstract |
| Kanalwechsel-Zeit Beacon-seitig | mittlere Moduswechselzeit 0.29 s, 7-9 Samples je Kanal bei 31.25 Hz; iPhone 6/iPad Pro wechseln pro Kanal nur wenige ms; iOS scannt 60 s mit 100 % Duty Cycle, danach gedrosselt | | [6] | yes |

### 1.3 Koerper, Handhaltung, Orientierung

| Parameter | Wert / Bereich | Bedingungen | Quelle | gelesen? |
|---|---|---|---|---|
| Unterschied Hand vs. Hosentasche | > 10 dB Pfadverlust-Unterschied bei gleicher Distanz | iPhones, 2 Phones, Kontaktverfolgung | [9] Hatke et al., MIT Lincoln Lab, PACT Technical Report #1 (arXiv 2006.15711) | yes |
| Hand vs. Tasche (Suchsnippet) | bei 1.5 m ca. -61 bis -66 dBm (Hand) vs. -81 bis -89 dBm (Tasche), Differenz ca. 20 dB | Kontaktverfolgungs-Studie, nicht identifiziert | Suchergebnis | secondary |
| Brust vs. Ruecken (Koerper dazwischen) | 19.2 dB (Suchsnippet, Quelle dort zitiert) | | Suchergebnis zu arXiv 2006.09099/2006.06822 | secondary |
| Rotation der Person (Koerper im Pfad) | RSS variiert ca. 20 dB (Suchsnippet) | | Suchergebnis | secondary |
| Koerperabschattung wirkt gleichzeitig auf alle drei Kanaele; Multipath dagegen je Kanal verschieden | qualitativ, mit Beispielplot | | [10] Naghdi & O'Keefe, Sensors 20(5):1350, 2020 (PMC7085643) | yes (Text, ohne dB-Zahl gefunden) |
| Empfaenger-Rotation, Antenne | Antennendiagramm Kanal 37: 2.7 dB Std. ueber alle Winkel, max. Unterschied je Ebene 10.1 / 13 / 14.1 dB; "Back"-Pose (Metallports im Pfad) bis 20 dB tiefer, uebrige Posen ca. 5 dB Spanne | RPi 3B+/4, Kanal 37, Stativ | [3] | yes |
| iPhone-Haltung (Hand, Tasche, Tasche hinten, Tasche Hemd, Bag) einzeln als dB | Studie [9] untersucht Positionen (Hosen-/Hemd-/Hosentasche hinten, Hand, Bag, stehend/sitzend); dB je Position nicht extrahiert | | [9] | teilweise |

### 1.4 Geraeteheterogenitaet, iPhone

| Parameter | Wert / Bereich | Bedingungen | Quelle | gelesen? |
|---|---|---|---|---|
| RSSI(1 m) je Empfaenger, 6 Android-Modelle | -64.3 bis -77.4 dBm (13 dB Spreizung) | Sci. Data Datensatz, Smartphone-TX | [4] Tab. 5 | yes |
| Empfangene Nachrichten/s je Modell | Galaxy A5 ca. 2/s je Sender, Galaxy S8 ca. 6/s (ca. 3x), 10 Hz Sendung | | [4] Tab. 4 | yes |
| 15 Smartphone-Modelle, 47 Beacons (u. a. iPhone XR, iPhone 7/8, Samsung, Xiaomi, Huawei) | "grosse Varianz" insbesondere ueber Marken hinweg; konkrete dB-Offset-Tabelle in diesem Paper nicht gefunden; Beacon dort -12 dBm, 100 ms | | [11] DeepBLE (arXiv 2103.00252), Text gelesen, keine dB-Zahl extrahiert | yes (qualitativ) |
| Patent-Beispiel iPhone 6 (Referenz 0) vs. Galaxy S7 ca. +8 dB | Beispielzahl in Patent, keine Messung | | USPTO-Patent (Suchsnippet) | secondary / nicht verwenden |
| iOS vs. Android | iOS faellt nach ca. 10 m abrupt ab, Android gleichmaessiger, mehr zeitliche Variation (Beschreibung in BeaconZone-Blog) | | beaconzone.co.uk/blog/?p=7777 (Zusammenfassung einer Chung-Ang-Studie) | secondary |
| Gleiche Geraeteklasse, gleicher Typ | bis 5 dB Median-Unterschied | | [3] | yes |
| iPhone-spezifische dB-Offsets (z. B. iPhone 12-16 vs. Android) | NICHT gefunden | | | - |

### 1.5 Beacon-Hardware, TX-Leistung, Intervall, Batterie

| Parameter | Wert / Bereich | Bedingungen | Quelle | gelesen? |
|---|---|---|---|---|
| iBKS 105: einstellbare TX-Leistung | -30, -20, -16, -12, -8, -4, 0, +4 dBm | nRF51822 | [1] | yes |
| iBKS 105: Reichweite laut Hersteller | bis 50 m (Tabelle: bei +4 dBm Empfang bis -99 dBm in 50 m) | | [1] | yes |
| iBKS 105: Akku | CR2477, 1000 mAh; Lebensdauer geschaetzt 16 bis 48 Monate je nach Slots/TX (0 dBm: ca. 20-38 Monate, +4 dBm: ca. 16-31 Monate, -12 dBm: ca. 23-44 Monate), Annahme Advertising-Periode 950 ms, nicht verbindbar; Zuordnung Zeile <-> Slot-Konfiguration im extrahierten Text nicht eindeutig | | [1] Abschnitt 3 | yes (Zeilenzuordnung unsicher) |
| iBKS 105: gemessene Leistung bei 1 m | Tabelle [1] ergibt -57 (+4 dBm) bis -92 dBm (-30 dBm). Ein "Calibrated/Measured Power"-Standardwert wird im Datenblatt-Text nicht genannt. | | [1] | yes |
| Kontakt.io Standard-Intervall | Default-Preset 350 ms; bei -12 dBm (Smart Beacon SB18-3): ca. 50 Monate bei 350 ms, ca. 19 Monate bei 100 ms; Intervalle > 700 ms verursachen "major issues" in Signalstabilitaet | Herstellersupport | Kontakt.io support (support.kontakt.io, Advertising Interval best practices), nur Suchergebnis | secondary |
| Kontakt.io Beam Mini 2 | Werksintervall 1000 ms, 0 dBm, bis 5 Jahre | | kontakt.io Datenblatt (Suchergebnis) | secondary |
| Estimote | SDK erlaubt 100-10000 ms und -30 bis +4 dBm; Werksdefaults/Batterie nicht gefunden | | github.com/iotmember/Android-SDK Docs (Dritt-Mirror) | secondary |
| Gimbal Series 21 | Intervall 100 ms - 10 s, Leistung -23 bis 0 dBm, bis 50 m, bis 18 Monate (4 AA) | | [2] Tabelle | yes |
| Minew | NICHT gefunden | | | - |
| 100 ms und +5 dBm (CC2650-Tag, 3 Kanaele) | Lebensdauer ca. 4.2 Monate, laut Autoren Einstellung fuer genaue Ortung bei Verdeckung durch Personen | | [7] | yes |
| Beacon-Antennenmuster | Raspberry-Pi-Antenne (kein iBeacon): max. Winkelunterschied 10-14 dB je Ebene, 2.7 dB Std. | | [3] | yes. iBeacon-spezifische Muster: nicht gefunden |

### 1.6 Paketempfangsrate, iOS-Randbedingungen

| Parameter | Wert / Bereich | Bedingungen | Quelle | gelesen? |
|---|---|---|---|---|
| Paketverlust (Anker empfangen von Badges) | 41 % bis 94 % je nach TX-Leistung (-18/-6/+3 dBm), hoehere Leistung weniger Verlust; Tabellenwert 36 % ausserhalb der genannten Spanne | 10 Hz, 8 Anker, 185 m2 Indoor | [12] Baronti et al., Sensors 18(12):4462, 2018, Zusammenfassung ueber PMC | yes (nur die abgerufene Zusammenfassung, Primaertext nicht) |
| iOS scannt: 100 % Duty Cycle fuer 60 s, danach gedrosselt | | iOS 10, iPhone 6 | [6] | yes |
| `CLBeacon.rssi` | "durchschnittliche Signalstaerke der Samples seit dem letzten Report an die App" | Apple-Doku | [13] developer.apple.com/documentation/corelocation/clbeacon/rssi | yes |
| `CLBeacon.accuracy` | Meter, "nicht verwenden, um Position praezise zu bestimmen", "kann durch RF-Interferenz schwanken", negativ = unbekannt | | [14] .../clbeacon/accuracy | yes |
| `CLBeacon.proximity` | "grobes relatives Distanzgefuehl" | | [15] .../clbeacon/proximity | yes |
| Ranging-Guidance | "Ranging liefert keine genaue Distanz; sich nicht auf Signalstaerke zur Distanzberechnung verlassen"; Callback "wenn es etwas zu berichten gibt" | | [16] Apple, "Determining the proximity to an iBeacon device" | yes |
| Ranging-Rate | 1 Hz laut Kommentar im Apple-Beispielcode AirLocate (2014): "CoreLocation will call this delegate method at 1 Hz". In der aktuellen Doku nicht ausdruecklich garantiert. | | [17] Apple AirLocate APLRangingViewController.m | yes (Legacy-Beispielcode) |
| Region-Monitoring vor Ranging, Hintergrund-Start | Monitoring ist stromsparend, App wird bei Erkennen gestartet; braucht Autorisierung und Background-Mode "Location updates" | | [16] | yes |
| CoreBluetooth blendet iBeacons aus | "CoreBluetooth intentionally filters out iBeacon devices" (Apple-Mitarbeiter, Aug 2025, visionOS-Thread) | visionOS-Forum, aeussert sich zu CoreBluetooth allgemein | [18] developer.apple.com/forums/thread/797505 | yes (Forumsbeitrag, keine offizielle Doku) |
| CoreBluetooth im Hintergrund: nur eine Advertisement-Meldung je Peripherie | Forum-Aussage, Apple-Doku nicht selbst geprueft | | Suchsnippet Apple Forums | secondary |

### 1.7 Positionierungsgenauigkeit

| System | Ergebnis | Dichte / Setup | Quelle | gelesen? |
|---|---|---|---|---|
| BLE-Fingerprinting, one-shot, dicht | < 2.6 m bei 95 % | 19 Beacons auf ca. 600 m2 (ca. 1 Beacon / 30 m2) | [8] Faragher & Harle 2015 | abstract |
| Fingerprinting, duenn | < 4.8 m bei 95 % | ca. 1 Beacon / 100 m2 | [8] | abstract |
| WiFi-Fingerprinting gleiche Flaeche | < 8.5 m bei 95 % | | [8] | abstract |
| Faragher & Harle, weitere Befunde | BLE stark von Fast Fading betroffen, Gegenmassnahmen, Scan-Leistungsmessung, Wirkung von Dichte, TX-Leistung, Sendefrequenz untersucht. Zahlen zu Intervall/WiFi-Interferenz: nicht gelesen (Volltext nicht abrufbar, IEEE Xplore) | | [8] | abstract |
| Fingerprinting, Raum 1, composite vs. Kanal-Maps | Median 8.1 m -> 3.8 m, 95 %: 15.1 -> 13.2 m, Mittel 8.0 -> 5.2 m (iPhone 6, RPi-Beacons) | schlechte Bedingungen (Raum 1 ca. 6 x 12 m, 0.6 m Fliesen) | [6] Tab. II | yes |
| Trilateration + Kanal-Diversity + Kalman + gewichtet | Szenario 2 (mittlerer Raum): 1.82 m @ 90 %, 2.0 m @ 95 %; roh 3.22 / 3.8 m. Szenario 3 (schwieriger): 4.6 / 5.06 m, roh 7.46 / 8.84 m | CC2650-Tags, 100 ms, 5 dBm | [7] Tab. 7 | yes |
| Kollaborative Trilateration, Buero | Mittel 0.6-4.08 m, Median 0.61-3.77 m je Konfiguration | Smartphones als Anker | [4] Tab. 6 | yes |
| BLE + PDR + Partikelfilter + Grundriss (FP-BP) | Mittel 1.14 m, >= 29 % besser als Floor-Plan-Baselines | Beacons an der Decke, Smartphone in Hand; Dichte nicht extrahiert | [19] Pan et al., arXiv 2504.09905 (2025) | abstract + Teile |
| Dichte-Abhaengigkeit (Literaturzitate in [7]) | 2.56 m @ 90 % bei 1 Beacon je 9 m (Fingerprinting); 4.12 m @ 90 %; 1.5 m / 2.3 m ohne/mit Hindernissen (Cafeteria) | Zitate aus Related Work von [7] | [7] (Sekundaerzitat) | secondary |
| BLE-Positionierung in Retail/Supermarkt mit Dichte und Median | NICHT gefunden | | | - |

## 2. Beobachtungen, die Simulation und Erwartungen beeinflussen

- Zwei verschiedene "Rauschen": (a) Kurzzeit-Fading bei fester Position, einzelner Kanal ca. 2 dB (90. Perzentil), Komposit 3 Kanaele bis ca. 6 dB; (b) Zwischen-Aufnahmen-Offset am selben Ort (Median-Spruenge bis mehrere 10 dB laut [3]). Ein reines IID-Rauschen unterschaetzt (b).
- iOS liefert nur Komposit und glaettet zusaetzlich (siehe [13]); der in der App sichtbare RSSI ist daher geglaettet und ca. 1 Hz [17].
- Hersteller-Kurven [1] haben n ca. 2.1-2.6 (offener Raum, wahrscheinlich Idealbedingung); Smartphone-Sender-Daten [4] zeigen n ca. 0.6-1.5 (Aufbau mit Telefonen, nicht auf Beacon-Hardware uebertragbar).

## 3. Empfohlene Parameterbereiche fuer eine Indooro-Supermarkt-Simulation

### 3a. Aus Literatur/Daten abgeleitet (mit Quelle)

| Parameter | Bereich | Basis |
|---|---|---|
| RSSI(1 m), Beacon iBKS 105 -12 dBm | ca. -66 bis -68 dBm (Hersteller [1], eigene Anpassung -66.1) | [1] |
| RSSI(1 m), 0 dBm | ca. -56 bis -59 dBm | [1] |
| n, offene Gaenge (LOS) | 2.0 bis 2.4 | [1], [2] |
| n, Korridor/Labor (Bereichsrand) | 2.2 bis 2.6 | [2], [3] |
| Shadowing sigma (statisch, aggregiert) | 6 bis 9 dB | [3] |
| Kurzzeit-Std. je Kanal | 2 dB (P90); Komposit 3 bis 6 dB | [6] |
| Kanal-Offsets | zufaellig je Beacon/Kanal, Spanne >= 5 dB (bis 15 dB) | [3], [6] |
| Geraete-Offset (Empfaenger) | +/- 6.5 dB um das Mittel (13 dB Spreizung Android-Modelle); fuer iPhone nur ein Geraet pro Lauf: Konstante pro Simulationslauf | [4] |
| Koerper/Tasche | 10 dB bis 20 dB (Hand -> Tasche; Koerper im Pfad) | [9], [3], secondary Snippets |
| Meldefrequenz App | 1 Hz mit Mittelung der Samples seit letztem Report | [13], [17] |
| Genauigkeit zur Plausibilisierung (nicht als Ziel) | dichte BLE-Fingerprints 95 % < 2.6 m bei 1 Beacon / 30 m2; duenn < 4.8 m bei 1 / 100 m2 | [8] |

### 3b. Eigene Annahmen (NICHT belegt, hier klar getrennt)

- Supermarkt-Regale: Zusatzdaempfung 5 bis 15 dB je Regalwand zwischen Beacon und Telefon und n = 2.5 bis 3.5 in Querrichtung (Szenario-Parameter, keine Literaturzahl; Retail-Zahlen aus Blogs wurden verworfen). Waveguide-Effekt in Gaengen (n < 2.0 entlang des Gangs) als optionale Variante, ebenfalls Annahme (nur qualitativ in [10] erwaehnt: "can be less than 2 in wave-guides").
- Fehlende Pakete: Verlustrate 0 bis 60 % als Parameter (Bereich fuer den Hintergrund in [12], Hardware abweichend).
- Autokorrelation: AR(1) der Schattierung mit Zeitkonstante 5 bis 30 s als Annahme (keine Zahl gefunden).
- Sensitivitaetsstudie statt Punktwerte: jeweils unteres/mittleres/oberes Ende der Bereiche durchsimulieren.

## 4. Nicht verifiziert / nicht lesbar

- Sensors 18(12):4462 (Baronti 2018) Volltext: nur eine Zusammenfassung ueber PMC erhalten. Remote Sensing 14(9):1992 und Data 4(1):12 (Mendoza-Silva et al., UJI-Bibliotheksdatensatz): HTTP 403 vom Verlag, nicht gelesen; Inhalt der Zenodo-Daten selbst geprueft (siehe `ble-datasets.md`).
- Faragher & Harle 2015: nur Abstract (Cambridge-Seite); IEEE-Volltext nicht abgerufen.
- Estimote- und Minew-Datenblaetter: nicht gefunden. Kontakt.io-Zahlen nur aus Suchergebnissen.
- Springer-Lagerkapitel [5]: nur Snippet.
- Appleseitig keine offizielle Zusage der 1-Hz-Rate in der aktuellen Doku.

## 5. Referenzen

1. Accent Systems, "iBKS105 datasheet", rev. 3, Jan 2017. https://accent-systems.com/wp-content/uploads/datasheets/iBKS105_datasheet_rev3.pdf
2. P. Spachos, K. N. Plataniotis, "BLE Beacons for Indoor Positioning at an Interactive IoT-Based Smart Museum", IEEE Internet of Things Journal (preprint arXiv 2001.07686). https://arxiv.org/abs/2001.07686
3. L. Flueratoru, V. Shubina, D. Niculescu, E. S. Lohan, "On the High Fluctuations of Received Signal Strength Measurements With BLE Signals for Contact Tracing and Proximity Detection", IEEE Sensors Journal 22(6), 5086-5100, 2022. https://wi-fi.cs.pub.ro/~dniculescu/cercetare/upb/SENSORS22-_High_Fluctuations.pdf
4. P. Pascacio, J. Torres-Sospedra, A. R. Jimenez, S. Casteleyn, "Mobile device-based Bluetooth Low Energy Database for range estimation in indoor environments", Scientific Data 9, 281, 2022. DOI 10.1038/s41597-022-01406-2, https://pmc.ncbi.nlm.nih.gov/articles/PMC9177598/
5. "Smartphone Localization with Solar-Powered BLE Beacons in Warehouse", Springer, DOI 10.1007/978-3-031-05463-1_21 (nur Snippet gesehen).
6. J. Powar, C. Gao, R. Harle, "Assessing the Impact of Multi-Channel BLE Beacons on Fingerprint-based Positioning", Univ. Cambridge. https://www.repository.cam.ac.uk/bitstream/1810/297672/3/multichannelbeacon.pdf
7. V. Canton Paterna, A. Calveras Auge, J. Paradells Aspas, M. A. Perez Bullones, "A Bluetooth Low Energy Indoor Positioning System with Channel Diversity, Weighted Trilateration and Kalman Filtering", Sensors 17(12), 2927, 2017. DOI 10.3390/s17122927, https://pmc.ncbi.nlm.nih.gov/articles/PMC5750706/
8. R. Faragher, R. Harle, "Location Fingerprinting With Bluetooth Low Energy Beacons", IEEE JSAC 33(11), 2418-2428, 2015. DOI 10.1109/JSAC.2015.2430281, https://www.cl.cam.ac.uk/~rkh23/site/publication/pub42
9. G. F. Hatke et al., "Using Bluetooth Low Energy (BLE) Signal Strength Estimation to Facilitate Contact Tracing for COVID-19", MIT Lincoln Laboratory, PACT Technical Report #1, arXiv 2006.15711. https://arxiv.org/abs/2006.15711
10. S. Naghdi, K. O'Keefe, "Detecting and Correcting for Human Obstacles in BLE Trilateration Using Artificial Intelligence", Sensors 20(5), 1350, 2020. DOI 10.3390/s20051350, https://pmc.ncbi.nlm.nih.gov/articles/PMC7085643/
11. DeepBLE: "Generalizing RSSI-based Localization Across Different Devices", arXiv 2103.00252. https://arxiv.org/abs/2103.00252
12. P. Baronti, P. Barsocchi, S. Chessa, F. Mavilia, F. Palumbo, "Indoor Bluetooth Low Energy Dataset for Localization, Tracking, Occupancy, and Social Interaction", Sensors 18(12), 4462, 2018. DOI 10.3390/s18124462, https://pmc.ncbi.nlm.nih.gov/articles/PMC6308497/
13. Apple, CLBeacon.rssi. https://developer.apple.com/documentation/corelocation/clbeacon/rssi
14. Apple, CLBeacon.accuracy. https://developer.apple.com/documentation/corelocation/clbeacon/accuracy
15. Apple, CLBeacon.proximity. https://developer.apple.com/documentation/corelocation/clbeacon/proximity
16. Apple, "Determining the proximity to an iBeacon device". https://developer.apple.com/documentation/corelocation/determining-the-proximity-to-an-ibeacon-device
17. Apple, sample code AirLocate, APLRangingViewController.m (2014). https://developer.apple.com/library/archive/samplecode/AirLocate/Listings/AirLocate_APLRangingViewController_m.html
18. Apple Developer Forums, "Scan IBeacons on VisionPro", Aug 2025. https://developer.apple.com/forums/thread/797505
19. W. Pan et al., "Fusing Bluetooth With Pedestrian Dead Reckoning: A Floor Plan-Assisted Positioning Approach", arXiv 2504.09905. https://arxiv.org/abs/2504.09905
