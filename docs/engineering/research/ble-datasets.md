# Oeffentliche BLE-RSSI-Datensaetze (Katalog fuer Indooro)

Stand: 2026-12-05. Lizenzangaben stammen aus Zenodo-/UCI-Metadaten bzw. Readme im Archiv; "unklar" heisst: keine Lizenz gefunden. Daten sind unvertrauter Input, es wurde nichts daraus ausgefuehrt (MATLAB-Skripte nur mit `grep`/`head` gelesen). Lokaler Pfad: `research-data/external/<kurzname>/` (muss gitignored sein; ist es zum Zeitpunkt der Erstellung noch nicht, `git check-ignore` lieferte nichts).

Wichtigste Einschraenkung: Keiner der gefundenen offenen Datensaetze enthaelt iPhone-Empfaenger mit Beacon-Hardware UND Ground Truth, ausser UCI 435 (iPhone 6S, aber nur Gitterzellen-Labels). Ein Supermarkt-Datensatz wurde nicht gefunden.

## 1. Ranking nach Eignung

Verwendungen: (1) RSSI-vs-Distanz/Rauschen, (2) Zeitreihe bei fester Distanz, (3) Positionierung mit Ground-Truth + bekannten Beacon-Koordinaten, (4) Geraeteheterogenitaet, (5) Verdeckung/NLOS/Koerper.

| Rang | Kurzname | Eignung | Lizenz | Heruntergeladen |
|---|---|---|---|---|
| 1 | `uji-ble-db` | (3) mit Regalen/Saeulen-Geometrie (Bibliothek), iBKS105 wie im Projekt, 3 TX-Leistungen, 3 Telefone (4 teilweise) | Zenodo "MIT", Archiv-Readme: Daten CC BY 4.0 | ja |
| 2 | `pascacio-ble-range` | (1), (2), (4): 6 Telefone, 1-11 m, 10 Hz, 90 s je Punkt; Subset B/C (NLOS/Buero) nicht geladen | CC BY 4.0 | teilweise (Subset A + Code, 172 MB von 1.42 GB) |
| 3 | `uci-ibeacon-waldo` | (3) grob, einziger mit iPhone (6S), 13 iBeacons, Bibliothek, Gitterzellen-Labels | CC BY 4.0 | ja |
| 4 | `uex-multislot-ble` | (3) mit Beacon-Koordinaten, 3 Deployments, 3 Telefone je Deployment, Mehrslot-TX-Leistungen (Eddystone/iBeacon) | CC BY 4.0 | ja |
| - | Baronti 2018 (CNR) | (3),(5): Koerper-Orientierung, 3 TX-Leistungen, 8 Anker, 277 Gitterpunkte | unklar | nein (Lizenz unklar) |
| - | Zenodo 13317046 | (3) Raum-Level, iBKS105, ESP32-Empfaenger, 1.3 MB | CC BY 4.0 | nein (nicht passend: ESP32) |
| - | Zenodo 21074423 | (3) 3 Beacons, 3 Routen, Android, CSV mit true distance, 2026 | CC BY 4.0 | nein (zu klein/Prototyp) |
| - | IEEE DataPort "rssdatahumanhuman" | (5) Mensch-Mensch, 0.2-5 m | unklar, wahrscheinlich Login | nein |

## 2. Katalog (Details)

### A. UJI BLE Library/Geotec (`uji-ble-db`)
- Titel: BLE RSS measurements database and supporting materials. Autoren: G. M. Mendoza-Silva, M. Matey-Sanz, J. Torres-Sospedra, J. Huerta. 2018. DOI 10.5281/zenodo.1618692; Paper Data 4(1):12 (2019).
- Download: https://zenodo.org/api/records/1618692/files/UJI_BLE_DB.zip/content (451 KB).
- Lizenz: Zenodo-Metadaten "MIT"; Readme im Archiv: Daten CC BY 4.0, Skripte MIT, Doku CC0. Widerspruch, vorsichtig als CC BY 4.0 behandeln.
- Sender: Accent Systems iBKS105, Bibliothek -12 dBm, Buero -4/-12/-20 dBm; Intervall nicht verifiziert. Empfaenger: bQ Aquaris X5 Plus, Galaxy S6, Galaxy A5 2017 (Bibliothek); nur A5 im Buero. Keine iPhones.
- Umgebung: Bibliothek zwischen Buecherregalen (Hindernisse als Polygone), Geotec-Labor. Ground Truth: Koordinaten (m) je Fingerprint, Beacon-Koordinaten, Regale/Saeulen-Polygone.
- Umfang: lib 2100 Fingerprints x 24 Beacons; geo 2652 x 22. Format: CSV, siehe `SOURCE.md`.
- Hinweis: Fingerprints sind zeitlich gemittelt/einzeln (kein Roh-Zeitstrom); geeignet fuer Detektionswahrscheinlichkeit (50 % / 34 % der Beacon-Zellen sichtbar) und Regal-Dämpfung durch Vergleich Position/Regal-Geometrie. Zusatzauswertung (RSSI vs. Abstand zu Beacon mit Regal-Linienschnitt) ist moeglich und nicht gemacht worden.

### B. Pascacio et al. (`pascacio-ble-range`)
- Titel: Mobile device-based Bluetooth Low Energy Database for range estimation in indoor environments. Autoren: Pascacio, Torres-Sospedra, Jimenez, Casteleyn. Sci. Data 9:281 (2022). DOI 10.1038/s41597-022-01406-2. Daten: https://zenodo.org/records/6463354 (1.42 GB zip; Artikel-PDF in 6779141).
- Download-URL: https://zenodo.org/api/records/6463354/files/collaborative_dataset.zip/content. Nur Subset A geladen (per HTTP-Range-Extraktion).
- Lizenz: CC BY 4.0 (Daten), MIT (Code).
- Sender/Empfaenger: 6 Android-Telefone (S8, Yoga Book, A7 Duos, S6, Honor 20 Lite, A5), iBeacon-Advertising 10 Hz von Telefonen. Keine iPhones, keine Beacon-Hardware.
- Umgebung: Buero 10.76 x 16.71 m, 14 Regale, 7 Saeulen. Subset A: LOS-Korridor 1-11 m. B: NLOS; C: Buero. Ground Truth: Distanz/Position.
- Umfang Subset A: 66 Logs x 90 s, 330 Sender-Empfaenger-Paare; 80 Dateien lokal.

Eigene Auswertung Subset A (Python, nur lesend; Werte pro Empfaenger Dev01..Dev06 mit je 5 Sendern gepoolt):

| Empfaenger | Nachrichten | RSSI(1 m) Fit | n Fit | Std. gepoolt (Median je Distanz) | Median-Std je (Sender, Distanz) |
|---|---|---|---|---|---|
| Dev01 Galaxy S8 | 30541 | -67.6 | 1.07 | 7.5 | 6.1 |
| Dev02 Lenovo Yoga Book | 28648 | -70.1 | 0.95 | 5.3 | 3.6 |
| Dev03 Galaxy A7 Duos | 15277 | -58.8 | 1.52 | 5.6 | 3.4 |
| Dev04 Galaxy S6 | 25394 | -66.8 | 1.32 | 8.2 | 5.7 |
| Dev05 Honor 20 Lite | 22045 | -56.7 | 1.36 | 7.2 | 3.4 |
| Dev06 Galaxy A5 | 9762 | -64.2 | 1.23 | 8.9 | 3.7 |

(Fit = Least Squares der Mittelwerte je Distanz gegen -10 n log10 d; zeigt nur Groessenordnung.) Median ueber alle Empfaenger der Einzel-Sender-Std: 4.1 dB. Der Pfadverlust ist hier flach (n ca. 1 bis 1.5), weil Telefone als Sender und starke Mehrwegeausbreitung; nicht auf iBeacons uebertragen.

### C. UCI BLE RSSI (`uci-ibeacon-waldo`)
- Titel: BLE RSSI Dataset for Indoor localization and Navigation. Autoren: M. Mohammadi, A. Al-Fuqaha. UCI ML Repository, DOI 10.24432/C54G80 (Daten 2016/2017, gespendet 2018-01-24).
- Download: https://archive.ics.uci.edu/static/public/435/ble+rssi+dataset+for+indoor+localization+and+navigation.zip (148 KB). Lizenz CC BY 4.0.
- 13 iBeacons, 1. Etage Waldo Library (Western Michigan Univ.), iPhone 6S. Labeled: 1420 Zeilen, 105 Zellen (z. B. O02); Unlabeled: 5191 Zeilen. Spalten `location,date,b3001..b3013`, -200 = nicht empfangen. Sendeleistung/Intervall unbekannt. Beacon-Koordinaten nur als Bild.
- Einschraenkung: nur 11 % (labeled) bzw. 18 % (unlabeled) der Zellen sind Detektionen; geeignet fuer Detektionsraten und Fingerprint-Experimente, nicht fuer Pfadverlust.

### D. UEx Multi-slot BLE (`uex-multislot-ble`)
- Titel: Multi-slot BLE raw database for accurate positioning in mixed indoor/outdoor environments. Autoren: Aranda, Parralejo, Alvarez, Torres-Sospedra. Data 5(3):67, 2020. DOI 10.5281/zenodo.3927588 (Paper 10.3390/data5030067, nicht geoeffnet).
- Download: https://zenodo.org/api/records/3927588/files/Zenodo%203927588%20-%20UEx%20multi-slotindooroutdoor%20DB.zip/content (7.5 MB, 93 MB entpackt). Lizenz CC BY 4.0.
- 3 Deployments, 3 Smartphones je Deployment (Modelle nicht verifiziert), 29 Beacons mit 4 Eddystone-Slots (4/0/-4/-8 dBm) und 2 iBeacon-Slots (-16/-30 dBm), Ground Truth Koordinaten (x,y,z) und Beacon-Koordinaten. 812k / 962k / 158k Zeilen. Format: eine RSSI je Zeile, Zusatzdateien gleicher Zeilenzahl (siehe `SOURCE.md`; Bedeutung von `*_code.csv` nicht dekodiert).

### E. Nicht geladene Kandidaten
- Baronti et al. 2018 (Sensors 18(12):4462, DOI 10.3390/s18124462): RadBeacon-Dot-Badges (1-10 Hz, -18..+3 dBm), 8 Raspberry-Pi-Anker mit BLED112, Honor-8-Android-Telefone, 185 m2 Indoor, 277 Gitterpunkte (60-cm-Fliesen), Koerper-Orientierung (1-4) in den Annotationen, 18 Kampagnen. Download laut Paper: http://wnlab.isti.cnr.it/localization (nicht abgerufen). Lizenz: "freely accessible for research purposes", keine konkrete Lizenz genannt, daher "unklar". Spalten laut Paper: EpochTime, Receiver ID, Sender ID, RSSI. Sehr geeignet fuer (3) und (5), aber ohne klare Lizenz nicht geladen. Empfehlung: Lizenz bei den Autoren (CNR-ISTI) erfragen.
- Zenodo 13317046: Room-Level, iBKS105, ESP32; CC BY 4.0; 1.3 MB; kein Smartphone.
- Zenodo 21074423: BLE route traces, 3 Beacons, Android-Prototyp; CC BY 4.0; 85 KB.
- Zenodo 1618692 `UJI_BLE_DB` ist oben (A). Weitere Kandidaten ohne weitere Pruefung: Zenodo-Museum-Datensatz (DOI 10.5281/zenodo.15239874, Lizenz nicht gesehen), IEEE DataPort "rssdatahumanhuman", Girolami et al., Data in Brief 32 (2020) 106102 (BLE social interaction, Taschen-/Haltungs-Varianten), "Smart home in a box" Data in Brief 2019 (PMC6356000, Bristol, wearable). Keiner davon geprueft.

## 3. Was fehlt
- Kein oeffentlicher Datensatz mit iPhone-Empfaenger UND Ground-Truth-Trajektorien UND bekannten Beacon-Koordinaten gefunden.
- Keine Supermarkt-/Metallregal-spezifischen Messdaten; UJI-Bibliothek ist der naechste Ersatz (Holz-/Metallregale nicht verifiziert).
- Kein Datensatz fuer iOS-CoreLocation-Ausgabe (`CLBeacon.rssi`/`accuracy`).
