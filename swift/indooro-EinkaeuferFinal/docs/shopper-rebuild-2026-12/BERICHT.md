# Abschlussbericht: Einkaufserlebnis der iOS-App

Stand 23. Dezember 2026, Branch `feat/ios-shopper-experience`, OpenSpec-Change `rebuild-ios-shopper-experience`.

Der ganze Einkauf funktioniert im Simulator gegen das lokale Backend: Markt wählen, Produkte suchen, Liste füllen, Stopp für Stopp durch den Markt gehen, abschließen. Auf einem echten iPhone mit Beacons wurde nichts getestet.

## Ansichten

| Marktauswahl | Einkaufsliste | Suche | Produktziel |
|---|---|---|---|
| ![Marktauswahl](01-marktauswahl.jpg) | ![Einkaufsliste](02-einkaufsliste.jpg) | ![Suche](03-suche.jpg) | ![Produktziel](04-produktziel.jpg) |

| Tour | Simulierter Standort | Abschluss |
|---|---|---|
| ![Tour](05-tour.jpg) | ![Simulierter Standort](06-simulierter-standort.jpg) | ![Abschluss](07-geschafft.jpg) |

| iPhone SE | iPhone SE, große Schrift | Vorher: alte Startseite |
|---|---|---|
| ![Tour auf dem iPhone SE](08-tour-iphone-se.jpg) | ![Tour auf dem iPhone SE mit großer Schrift](09-tour-iphone-se-grosse-schrift.jpg) | ![Alte Startseite](00-vorher-start.jpg) |

## Was besser ist

- **Ein Ablauf statt vier Einstiege.** Die Marktauswahl ist der erste Bildschirm. Drei Tabs (Einkauf, Suchen, Karte) ersetzen Start, Planung, Einkaufen und Karte.
- **Karte.** Der ganze Markt ist sichtbar, mit beschrifteten Bereichen, nummerierten Stopps und dem Weg zum nächsten Regal.
- **Tour.** Artikel lassen sich einzeln abhaken, als nicht gefunden melden oder überspringen. „Rückgängig“ stellt Reihenfolge und Startpunkt wieder her. Ein Doppeltipp erledigt nur einen Stopp.
- **Richtige Regale je Markt.** Ein Artikel merkt sich, in welchem Markt sein Regal gilt. Beim Marktwechsel fragt die App das Backend nach den Plätzen im neuen Markt (`GET /products/by-ids`). Was es dort nicht gibt, steht als „ohne Standort im Markt“ in der Liste.
- **Standort mit Herkunft.** Beacon, eigene Eingabe, QR-Code und Simulation werden verschieden gezeichnet. Die Simulation heißt überall „Simulierter Standort, keine Messung“ und fehlt im Release-Build.

## Architektur: eine Quelle je Information

Die App wurde kontrolliert umgebaut, nicht neu geschrieben. Positionierung, Routenberechnung, Netzwerkcode und Listenspeicher blieben erhalten; gespeicherte Artikel haben ein zusätzliches Feld für den Markt.

| Information | Einziger Besitzer |
|---|---|
| Marktliste, aktiver Markt, Marktplan | `StoreContext` |
| Position mit Herkunft | `BeaconManager` |
| Tourplan, aktiver Stopp, Route | `NavigationSession` |
| Einkaufslisten | `ShoppingListManager` |
| Laufende Tour, Rückgängig | `ShoppingSessionManager` |
| Tab, Marktauswahl, gezeigtes Produkt | `AppRouter` |
| Farben, Schriften, Abstände | `Theme` |
| Aktionen über mehrere Besitzer | `AppModel` |

## Testbelege

| Prüfung | Ergebnis |
|---|---|
| Unit-Tests der App | 159 von 159 grün |
| Navigationstests in `IndooroKit` | 616 ausgeführt, 0 Fehler, 2 übersprungen |
| UI-Tests ohne Barrierefreiheits-Audits | 24 von 24 grün (iPhone 17 Pro) |
| Barrierefreiheits-Audits | 5 von 20 grün, siehe unten |
| Release-Build für den Simulator | gebaut, enthält keine Simulation |
| OpenSpec `validate --all --strict` | 127 von 127 |
| Unabhängige Prüfung, drei Runden | Runde 1 und 2 nicht bestanden, Runde 3 bestanden |

In den drei Runden spielte jeweils ein anderer Agent, der den Code nicht geschrieben hat, den Einkauf auf iPhone 17 Pro Max und iPhone SE durch. Runde 1 fand fünf schwere Fehler, Runde 2 zwei. Alle sieben sind behoben. In Runde 3 blieb kein schwerer Fehler: vier Stopps erreicht, Zahlen im Abschluss richtig, Marktwechsel, eigener Standort, Simulation, große Schrift und Start ohne Netz geprüft.

## Offene Schwächen

- **Barrierefreiheits-Audits:** 15 von 20 sind rot, vor dem Umbau waren es 15 von 19. Die Audits melden abgeschnittenen Text, Kontrast und begrenzte Schriftgröße. Die Begrenzung bei Karte und Tourknöpfen ist Absicht, damit auf kleinen Geräten Karte übrig bleibt. Die übrigen Meldungen sind nicht einzeln bewertet. Bei der größten Schrift wird ein Artikel in der Ansicht „Liste teilen“ so hoch, dass er nicht ganz auf den Bildschirm passt.
- Ein selbst gesetzter Standort ist am schwarzen Punkt erkennbar, aber nicht in Worten beschriftet.
- „Erledigtes entfernen“ zählt auch übersprungene und nicht gefundene Artikel mit.
- Ohne Standort beginnt die Route nach einem übersprungenen Stopp an diesem Stopp.
- Auf kleinen Geräten fehlen einzelne Bereichsnamen auf der Karte. Bei großer Schrift verdeckt die Rückgängig-Leiste fünf Sekunden lang den nächsten Stopp.
- Artikel aus alten oder importierten Listen kennen ihren Markt erst nach der ersten Antwort des Backends.
- Offene Artikel lassen sich nicht umsortieren, Notizen nicht bearbeiten.

Die Punkte stehen auch in `docs/agents/KNOWN-ISSUES.md` (KI-27, KI-29, KI-30, KI-33).

## Notwendige Gerätetests

Diese Punkte kann der Simulator nicht belegen:

1. Ortung mit echten Beacons im Markt. Dieser Umbau ändert die Schätzverfahren nicht und verbessert keine Genauigkeit; es gibt weiterhin keine reale Messung.
2. Ankunftsvorschlag „Bist du bei …?“ und Neuplanung nach falschem Abbiegen beim Gehen.
3. QR-Code mit der Kamera scannen.
4. Berechtigungen für Bluetooth und Standort beim ersten Start.
5. Bedienung mit VoiceOver.
6. Einkauf mit Einkaufswagen: Einhandbedienung, Lesbarkeit im Marktlicht, Akku über eine ganze Tour.
