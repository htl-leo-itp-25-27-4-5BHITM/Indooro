# Markt einrichten: Anleitung für Betreiber

Stand: 2026-10-21 · Gilt für das Admin unter `/admin/next/`. Die Schritte stehen in derselben Reihenfolge wie die Checkliste **„Einrichtung“** auf der Store-Seite (Admin → Stores → Markt öffnen). Die Checkliste zeigt je Schritt „Erledigt“, „Offen“, „Problem“ oder „Nicht prüfbar“ und verlinkt die Seite, auf der du den Schritt behebst. Arbeite von oben nach unten.

Weiterführend: Maße und Regelwerk in `LAYOUT_CONVENTIONS.md`, Vermessung und Konverter in `STORE_DATA_ENTRY.md`, Termin im Markt in `STORE_ONBOARDING_CHECKLIST.md`.

## Vorbereiten

- **Grundriss:** Maße von Eingang, Gängen, Regalen und Kassen in Meter (1 Zelle = 1 m). Ein Plan als PNG oder JPEG (höchstens 10 MB) lässt sich im Editor als Hintergrund einblenden und über zwei Punkte und eine echte Strecke maßstäblich anpassen. Liegt der Plan als **SVG** vor (zum Beispiel aus einem CAD- oder Zeichenprogramm), liest der Editor Regale und Wände daraus als Vorschläge, siehe Abschnitt „Grundriss aus SVG importieren“.
- **Regalliste:** Pro Regal Gang, Seite (links/rechts), Warengruppe, Kategoriecode und Meterzahl, zum Beispiel `520/1`.
- **Beacon-Werte:** Pro Beacon UUID, Major und Minor. Lies sie mit der App **nRF Connect** (Scanner, Beacon antippen, Abschnitt „Apple iBeacon“). Die Projekt-UUID steht in `../hardware/BEACON_STANDARD.md`; Major ist die Standortnummer (Märkte ab 10), Minor die Nummer auf dem Etikett. UUID aus lauter Nullen ist ungültig.
- **Sortiment als CSV** (UTF-8, Trenner `;`, Kopfzeile): `id;name;kategorie;meter;fach;reihe;preis`. Pflicht sind `name`, `kategorie`, `meter`, `fach`, `reihe`; `id` und `preis` sind optional. Jedes Regal `kategorie/meter` muss im aktiven Layout existieren.

## Zugang für die Marktleitung

Soll die Marktleitung selbst im Admin arbeiten, braucht sie einen Keycloak-Benutzer mit der Realm-Rolle `store-manager` (Keycloak-Konsole, Erik) und einen Zugang für genau diesen Markt. Den Zugang legt ein Administrator unter Admin → **Zugänge** an: Keycloak-ID (`sub`), Rolle „Marktleiter (store-manager)“, Markt wählen. Die Keycloak-ID sieht die Person nach dem ersten Login auf der Seite „Zugriff verweigert“ und kann sie dort kopieren. Kein SQL nötig; Ablauf und Regeln in `../team/ADMIN_LOGIN.md`, Abschnitt „Neuen Zugang vergeben“.

## Schritte

1. **Markt angelegt.** Admin → Stores → „Neuer Store“ (Administrator oder Regionsleitung). Für einen Testraum stellt ein Administrator das Abdeckungsprofil „Testraum“ ein (Store bearbeiten).
2. **Layout aktiv.** Im Editor das Layout zeichnen (genau ein Eingang), speichern und **veröffentlichen**. Solange kein Layout aktiv ist, sehen Kundinnen und Kunden nur das Standard-Layout. Die Checkliste meldet „Problem“, wenn die App trotz aktivem Layout das Standard-Layout liefert.
3. **Regale beschriftet.** Im Editor jedes Regal mit Kategorie, Meter und Bezeichnung `Gang <n> · <links|rechts> · <Warengruppe>` versehen. Ein Regal, das Produkte ansteuern, aber keine Bezeichnung hat, ist ein Problem.
4. **Beacons registriert und platziert.** Seite „Beacons“: Beacons mit UUID, Major und Minor anlegen und dem Markt zuordnen. Dann im Editor jedes Beacon an seiner Montageposition setzen. „Problem“ heißt: UUID/Major/Minor fehlt, ist doppelt oder passt nicht zum Layout. „Offen“ heißt: Beacon fehlt oder ist noch nicht im Layout.
5. **Sortiment importiert.** Admin → Produkte → CSV-Import (Administrator, Regionsleitung und Marktleitung; die Märkte zur Auswahl sind auf die eigenen begrenzt). Nach der lokalen Prüfung „Mit Markt abgleichen“: Der Server zeigt in fünf Tabs, was neu, geändert, unverändert, abgelehnt ist und was im Markt fehlt. Erst nach „Änderungen anwenden“ wird geschrieben; „Rückgängig machen“ nimmt den letzten Import zurück. Erneuter Import und Bedeutung der Tabs: `CATALOG_REIMPORT.md`. Die Checkliste zählt nur Produkte, die diesem Markt gehören.
6. **Suche findet Produkte des Markts.** Die Checkliste sucht nach dem ersten Produkt des Markts. „Problem“ heißt: Das Produkt ist importiert, die Suche findet es nicht. Dann Admin → Suchindex (nur Administrator), Index prüfen und neu aufbauen; Ablauf in `SEARCH_REINDEX.md`.
7. **Bereitschaftsprüfung ohne blockierende Befunde.** Seite „Pilot-Bereitschaft“. Ziel: Ampel nicht rot. Warnungen bleiben erlaubt, gehören aber in die Checkliste des Termins.
8. **Für Kunden freigeben.** Ein neuer Markt ist in der Marktliste der App und der Kundenseite (`/customer/`) erst sichtbar, nachdem ein Administrator ihn freigegeben hat. Store-Seite → „Kundenansicht“ → „Für Kunden freigeben“; „Freigabe zurücknehmen“ blendet ihn wieder aus. Die Freigabe ist manuell und hängt nicht an der Ampel. Der Smoke-Check (`scripts/ops/smoke_check.sh`) meldet gelistete Märkte ohne eigene Produkte als `WARN`.

## Grundriss aus SVG importieren

Editor → **„Grundriss importieren“**. Der Import ist eine Hilfe, kein Automatismus: Er erzeugt Vorschläge, die du prüfst. Nichts wird veröffentlicht.

- **Akzeptiert:** nur SVG (höchstens 5 MiB, UTF-8). Gelesen werden Rechtecke, Polygone, geschlossene Linienzüge und Pfade aus geraden Strecken. Die Datei wird im Browser verarbeitet und nicht hochgeladen. PNG und JPEG bleiben als Hintergrund-Unterlage; DXF, DWG und PDF werden nicht gelesen (PDF: als SVG exportieren).
- **Export mit Ebenen:** Inkscape: Ebenen benennen (zum Beispiel `Regale`, `Wände`, `Kassen`, `Eingang`, `Kühlung`), als „Plain SVG“ oder „Inkscape SVG“ speichern. Illustrator und andere Programme: Ebenen als Gruppen mit `id` exportieren, Text in Pfade umwandeln ist nicht nötig (Text wird ignoriert). Kurven, Symbole (`<use>`) und Bilder werden nicht übernommen; die Liste „Nicht importiert“ im Dialog nennt sie mit Anzahl. Aus CAD-Programmen zuerst Blöcke auflösen.
- **Maßstab:** Steht die Größe in `mm`, `cm`, `m` oder `in` in der Datei, schlägt der Editor sie vor. Bei `px`, `pt` oder ohne Einheit wählst du zwei Punkte im Plan und gibst den echten Abstand ein (0,5 bis 500 m). In beiden Fällen muss die angezeigte Plangröße („Plan misst 32,0 × 25,0 m“) bestätigt werden. Pläne unter 5 m oder über 1000 m je Kante werden abgelehnt.
- **Prüfen:** Jeder Vorschlag zeigt Art, Ebene, Größe und die Regel, die ihn erzeugt hat. Art ändern, einzeln oder je Ebene und Art annehmen oder ablehnen. Vorschläge der Art „Ignorieren“ (zum Beispiel Raumumriss, Säulen) sind abgewählt. Die Einrastung (Standard 1 m; 0,5 m und 0,25 m wählbar) verschiebt Kanten; stark verschobene Formen sind markiert. 1 m kann schmale Gänge schließen.
- **Anwenden:** fügt alle angenommenen Vorschläge in einem Schritt hinzu (ein Rückgängig). Danach ist „Veröffentlichen“ gesperrt, bis der Import als **Entwurf** gespeichert ist; der Server speichert importierte Layouts nie als aktiv.
- **Bleibt Handarbeit:** Kategorie, Meter, Bezeichnung, Zugriffswinkel, Beacons, QR-Anker und Produkte; der Eingang, falls er nicht erkannt wurde (Ebene `Eingang` benennen oder von Hand setzen). Die Prüfung im Editor listet fehlende Angaben.
- **Regalreihe:** „Regal entlang Linie wiederholen“ (linke Spalte) erzeugt Regalmodule entlang einer Strecke zwischen zwei Punkten, zum Beispiel beim Nachzeichnen einer Unterlage; es durchläuft dieselbe Prüfung.

## Mehrfachauswahl und Regalreihen

Im Editor lassen sich mehrere Elemente gemeinsam bearbeiten. Jede Gruppenaktion ist ein einziger Rückgängig-Schritt.

- **Auswählen:** Umschalt, Strg oder ⌘ + Klick schaltet ein Element ein oder aus (auf der Fläche und in der Ebenenliste). Auf leerer Fläche mit dem Werkzeug „Auswählen“ einen Rahmen aufziehen wählt alle Elemente, die den Rahmen berühren; mit Umschalt wird erweitert. Strg/⌘ + A wählt alles, Escape hebt die Auswahl auf. Gesperrte Elemente sind wählbar, werden aber nie verschoben, ausgerichtet oder gelöscht.
- **Gruppe bearbeiten:** Ziehen, Pfeiltasten (1 m, mit Umschalt 10 m) und Entf wirken auf die ganze Auswahl; die Gruppe bleibt am Rasterrand stehen und behält ihre Form. Rechts stehen sechs Ausrichten-Knöpfe (links, horizontal zentriert, rechts, oben, vertikal zentriert, unten).
- **Kopieren und Einfügen:** Strg/⌘ + C und V oder die Knöpfe „Kopieren“ und „Einfügen“ links; Strg/⌘ + D dupliziert eine Auswahl ab zwei Elementen. Jede Kopie liegt 1 m versetzt, bekommt eine neue ID und einen neuen QR-Anker (`A<n>`) und erhält bei Regalen mit Kategorie den nächsten freien Abschnitt. **Produktzuordnung (Layout-Code, Produktpositionen) wird nicht mitkopiert und muss für Kopien neu vergeben werden.** Beacons werden nicht kopiert; der Editor nennt die Anzahl.
- **Regalreihen (Vorlagen):** Linke Spalte, Bereich „Regalreihen“: „Gondel (zweiseitig)“, „Wandregal“ oder „Kühlregal“ mit Anzahl der Module, Modullänge (0,5 bis 10 m), Tiefe (0,5 bis 3 m), Ausrichtung, optionalem Kategorie-Code (1 bis 4 Ziffern, nicht mit 0 beginnend) und optional erster Nummer. Die Reihe wird in der Mitte der Ansicht eingefügt, höchstens 60 Elemente pro Vorgang, und ist danach ausgewählt. Mit Kategorie-Code erhalten die Regale fortlaufende, noch freie Abschnitte (`CODE/ABSCHNITT`); das Kühlregal bekommt keine Adresse. **Die Vorgaben (4 Module, 3 m × 1 m) sind Editor-Standardwerte und keine Messwerte eines Marktes;** Maße am echten Markt prüfen und anpassen.

## Grundriss mit Referenzpunkten ausrichten

Für ein PNG/JPEG-Hintergrundbild: Editor → **„Mit zwei Punkten kalibrieren“** → Auswahl **„Referenzpunkte“**. Die Auswahl „Entfernung“ (nur Maßstab) bleibt die Voreinstellung.

1. Zwei Punkte im Bild wählen (anklicken oder Pixelwerte eintippen), deren Position im Raster du kennst, zum Beispiel zwei Wandecken. Sie sollten weit auseinander liegen, mindestens 1 m.
2. Für jeden Punkt die **Rasterposition X/Y in Metern** eingeben (Ursprung oben links, y nach unten, 1 Zelle = 1 m).
3. Optional einen **Kontrollpunkt** eintragen. Der Dialog zeigt die Abweichung in Metern und warnt ab 0,5 m. Speichern bleibt trotzdem möglich.
4. **„Ausrichtung speichern“** setzt Maßstab, Drehung und Versatz in einem Schritt. Das Layout selbst bleibt unverändert; es wird nur das Hintergrundbild gespeichert.

Die Genauigkeit hängt davon ab, wie genau du die Rasterpositionen kennst. Die Referenzpunkte selbst werden nicht gespeichert; bei einem neuen Bild ist die Ausrichtung zu wiederholen.

## Befunde lesen

Jeder Befund hat einen Code, einen Satz und, wo möglich, einen Link. **Blockierend** (Ampel rot) muss weg, **Warnung** (gelb) darf bleiben.

| Befund | Bedeutung | Was tun |
|---|---|---|
| `NO_ACTIVE_LAYOUT` | Kein Layout veröffentlicht | Schritt 2 |
| `NO_SHELVES` | Das Layout hat keine Regale | Regale im Layout-Editor anlegen und beschriften (Schritt 3) |
| `NO_STORE_PRODUCTS` | Der Markt hat keine eigenen Produkte; Produkte ohne Markt (alter gemeinsamer Katalog) zählen nicht | Sortiment per CSV-Import laden (Schritt 5) |
| `NO_BEACONS` | Im Layout ist kein Beacon mit UUID, Major und Minor platziert | Beacons zuordnen und im Editor platzieren (Schritt 4) |
| `ENTRANCE_COUNT` | Nicht genau ein Eingang | Eingang im Editor korrigieren |
| `PRODUCT_NO_SHELF` | Layout-Code eines Produkts trifft kein Regal | Regal anlegen oder Produkt in der CSV korrigieren |
| `TARGET_SHELF_WITHOUT_LABEL` | Regal mit Produkten ohne Bezeichnung | Schritt 3 |
| `BEACON_UUID_ALL_ZERO`, `BEACON_MAJOR_MINOR_MISSING` | UUID ungültig oder Major/Minor fehlt | Beacon-Werte in „Beacons“ eintragen |
| `BEACON_IDENTITY_DUPLICATE`, `BEACON_IDENTITY_MISMATCH` | Zwei Beacons mit gleichen Werten, oder Layout und Registrierung weichen ab | Werte mit nRF Connect nachmessen, in „Beacons“ und im Editor angleichen |
| `LAYOUT_BEACON_NOT_REGISTERED` | Beacon im Layout ist nicht registriert | In „Beacons“ anlegen und zuordnen |
| `BEACON_ASSIGNED_NOT_PLACED` (Warnung) | Beacon zugeordnet, aber nicht im Layout | Im Editor platzieren |
| `SHELF_WITHOUT_PRODUCTS` (Warnung) | Regal ohne Produkte | Prüfen, ob die CSV das Regal vergessen hat |
| `LOW_BEACON_COVERAGE` (Warnung) | Zu wenige Beacons in Reichweite | Zusätzliche Beacons einplanen |
| `COVERAGE_NOT_COMPUTED` (Warnung) | Abdeckung nicht berechnet (Gittergröße fehlt) | Gittergröße im Editor setzen |
| `SHELF_UNREACHABLE` | Ein Regal ist vom Eingang aus nicht zu Fuß erreichbar (zugestellt von anderen Regalen oder Wänden) | Einen Gang öffnen oder das Regal verschieben; der Befund nennt Regal und Koordinaten, „Im Editor öffnen“ wählt es aus |
| `WALKABLE_DISCONNECTED` | Ein begehbarer Bereich ist vom Eingang abgeschnitten. Blockierend, wenn dort ein Regal liegt, zu dem Produkte führen, sonst Warnung | Wand oder Regal verschieben, damit der Bereich anschließt. Liegt der Bereich außerhalb des Gebäudes (Gitterrand), das Gitter auf das Gebäude zuschneiden (Gittergröße im Editor) |
| `ENTRANCE_NOT_CONNECTED` | Der Eingang ist zugestellt oder führt in einen Bereich ohne Regale | Regal vor dem Eingang entfernen oder den Eingang verschieben |
| `SHELF_ACCESS_BLOCKED` (Warnung) | Die vorgesehene Zugangsseite (`accessAngle`) des Regals ist blockiert; die App routet zu einer anderen Seite | Zugangsseite im Editor ändern oder die Seite freimachen |
| `CHECKOUT_NOT_CONNECTED` (Warnung) | Eine Kasse ist vom Eingang nicht erreichbar | Weg zur Kasse freimachen |
| `AISLE_TOO_NARROW` (Warnung) | Ein Gang ist schmaler als 1 m (vorläufiger Planungswert) | Regale auseinanderschieben oder den Gang bewusst schmal lassen |
| `REACHABILITY_NOT_COMPUTED` (Warnung) | Erreichbarkeit nicht berechnet (Gitter fehlt, kleiner als 1 m oder mehr als 1 000 000 Zellen) | Gittergröße im Editor korrigieren. „Nicht berechnet“ heißt nicht „in Ordnung“ |

Die Erreichbarkeitsbefunde erscheinen auf der Bereitschaftsseite unter „Erreichbarkeit“ und nach dem Speichern oder Aktivieren in der Antwort der Layout-Version. Sie blockieren weder das Speichern noch das Aktivieren. Der Editor zeigt dieselben Befunde live als Überlagerung (Regal gestrichelt umrandet, isolierter Bereich schraffiert, schmaler Gang gepunktet).

### Veröffentlichungen des Layouts

Jedes Veröffentlichen und jede Wiederaktivierung einer älteren Version wird festgehalten: Im Editor zeigt der Bereich „Veröffentlichungen“ (unter „Versionen“) Zeit, Version, „Veröffentlicht“ oder „Zurückgerollt“, die ausführende Person, die ersetzte Version und die Notiz. Im Feld „Notiz zur Veröffentlichung“ (höchstens 500 Zeichen, optional) steht der Grund. Wurde inzwischen von jemand anderem eine neue Version veröffentlicht, lehnt der Server das Veröffentlichen mit dem Hinweis „Bitte neu laden“ ab; die ungespeicherten Änderungen im Editor bleiben erhalten. Die Historie beginnt mit dem Einspielen dieser Änderung; frühere Veröffentlichungen sind nicht nachgetragen. Das Veröffentlichen eines Layouts ist nicht die Freigabe des Marktes für Kundinnen und Kunden (`add-store-release-gate`).

## Wenn du nicht weiterkommst

Schicke den Markt-Code, den Namen des Schritts und den Befund-Code (oder einen Screenshot der Checkliste) an:

- **Admin, Editor, Bereitschaftsseite, Layout-Aktivierung:** Erik.
- **Katalog, CSV-Import, Suche, Suchindex, Server:** die Backend-Zuständigen im Team (Person B laut `../team/README.md`).
- **Beacons, Messung, Montage im Markt:** Feld und Hardware (Person C laut `../team/README.md`).

Passwörter, Tokens und Marktpläne gehören nicht in Chats oder Tickets.
