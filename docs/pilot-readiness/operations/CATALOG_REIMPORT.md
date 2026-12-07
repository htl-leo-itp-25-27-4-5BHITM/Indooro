# Sortiment erneut importieren (Abgleich mit dem Markt)

Stand: 2026-12-05 · Grundlage: OpenSpec `add-catalog-import-sessions`.

Diese Anleitung gilt für den CSV-Import im Admin unter **Produkte**. Der Import schreibt nie sofort: Zuerst gleicht der Server die Datei mit dem aktuellen Sortiment des Markts und dem aktiven Layout ab und zeigt das Ergebnis als Vorschau. Geschrieben wird erst nach deiner Bestätigung.

## Wann neu importieren

- Preise oder Namen haben sich geändert.
- Produkte kommen hinzu oder fallen weg.
- Ein Produkt steht im Regal an einem anderen Platz (anderer Layout-Code).

Dieselbe Datei zweimal zu importieren ist ungefährlich: Alles ist dann „Unverändert“ und es wird nichts geschrieben.

## Ablauf

1. Admin → Produkte → Markt wählen → **CSV-Datei wählen**. Die Datei wird zuerst im Browser geprüft (Spalten, Regal im Layout). Fehler stehen mit Zeilennummer in der Tabelle. Mit Fehlern bleibt „Mit Markt abgleichen“ gesperrt.
2. **Mit Markt abgleichen.** Der Server legt eine Vorschau an. Es wird nichts geschrieben. Die Vorschau bleibt 24 Stunden offen.
3. Die fünf Tabs lesen (siehe unten).
4. Optionen wählen und **Änderungen anwenden**. Der Import läuft im Hintergrund, ein Balken zeigt den Fortschritt.
5. Danach steht das Ergebnis da. Mit **Rückgängig machen** lässt sich der zuletzt angewendete Import zurücknehmen.

Voraussetzung: Der Markt hat ein **aktives Layout**. Ohne Layout meldet der Abgleich „Der Markt hat kein aktives Layout“.

## Die fünf Tabs

| Tab | Bedeutung | Was du tun musst |
|---|---|---|
| Neu | Produkt ist im Markt noch nicht vorhanden | Stichprobe lesen |
| Geändert | Produkt ist vorhanden, Name, Preis oder Layout-Code unterscheiden sich. Die Tabelle zeigt „Vorher“ und „Nachher“ | Prüfen, ob die Änderung gewollt ist. Beim Anwenden bestätigt die Oberfläche automatisch genau diese Anzahl |
| Unverändert | Identisch, wird nicht geschrieben | nichts |
| Fehlt im Import | Das Produkt ist im Markt, aber nicht in der Datei | Entscheiden: behalten (Standard) oder entfernen |
| Abgelehnt | Die Zeile ist ungültig, mit Grund (zum Beispiel `SHELF_NOT_FOUND`: kein Regal dieser Kategorie und dieses Meters im Layout) | Datei korrigieren oder „Abgelehnte überspringen“ wählen |

Abgelehnte Zeilen werden nie geschrieben. Ein Produkt, dessen Zeile abgelehnt wurde, wird auch nie als „fehlt“ entfernt.

## Wann ist ein Produkt „dasselbe“? (Identitätsregel)

- **Mit ID in der Datei:** Die ID ist die Artikelnummer (ganze Zahl ab 1). Gleiche ID heißt gleiches Produkt. Dieselbe ID zweimal in der Datei: beide Zeilen werden abgelehnt.
- **Ohne ID:** Der Server sucht ein Produkt mit genau gleichem Namen und gleichem Layout-Code. Genau ein Treffer: Das Produkt wird wiederverwendet. Mehrere Treffer: Zeile abgelehnt (mehrdeutig). Kein Treffer: neues Produkt mit einer neuen ID.
- **Mit Produktschlüssel:** Der Schlüssel wird vor ID und Name geprüft, siehe Abschnitt „Produktschlüssel“.
- **Folge:** Ohne ID-Spalte ist ein Produkt mit geändertem Namen oder geändertem Layout-Code ein **neues** Produkt, das alte erscheint unter „Fehlt im Import“. Wer Namen ändert, sollte IDs in der Datei mitführen.

## Produktschlüssel

Grundlage: OpenSpec `add-catalog-stable-product-key`. Die optionale Spalte `produktschluessel` (auch `EAN`, `GTIN`, `Artikelnummer`, `Artikel-Nr`) ordnet ein Produkt über einen stabilen Schlüssel zu, auch wenn Name oder Regal in der Datei abweichen. Die Artikelnummer (ID) bleibt dabei unverändert; Rezeptzuordnungen und andere Verweise auf die ID bleiben gültig.

- **Formate:** GTIN/EAN mit 8, 12, 13 oder 14 Ziffern und richtiger Prüfziffer (gespeichert wird einheitlich 14-stellig mit führenden Nullen, `4006381333931` und `04006381333931` sind derselbe Schlüssel). Alternativ eine Händler-Artikelnummer mit 1 bis 40 Zeichen aus Buchstaben, Ziffern und `. _ / -` (gespeichert in Großschreibung, führende Nullen bleiben erhalten).
- **Eindeutig pro Markt:** Ein Schlüssel gehört höchstens einem Produkt eines Markts. In zwei Märkten darf derselbe Schlüssel vorkommen.
- **Übernahme (Tab „Geändert“, „Schlüssel übernommen“):** Hat ein Produkt noch keinen Schlüssel und die Zeile nennt dessen ID, oder passen Name und Layout-Code genau zu genau einem Produkt ohne Schlüssel, erhält dieses Produkt den Schlüssel. Es entsteht kein neues Produkt.
- **Regal geändert:** Passt der Schlüssel zu einem vorhandenen Produkt, aber der Layout-Code ist ein anderer, ist das eine Änderung („Regal geändert“). Das Produkt behält seine ID.
- **Fehlt der Schlüssel in der Datei,** bleibt ein gespeicherter Schlüssel erhalten; er wird nie gelöscht. Ein Produkt, dessen Schlüssel in der Datei steht, gilt nicht als „Fehlt im Import“.
- **Ablehnungsgründe:** `KEY_INVALID` (Zeichen oder Form), `KEY_CHECKDIGIT` (Prüfziffer falsch), `KEY_TOO_LONG` (über 40 Zeichen), `KEY_DUPLICATE_IN_FILE` (derselbe Schlüssel in mehreren Zeilen, alle abgelehnt), `KEY_CONFLICT` (Schlüssel gehört mehreren Produkten des Markts, oder beim Direktspeichern einem anderen Produkt), `KEY_ID_MISMATCH` (der Schlüssel gehört zu Produkt A, die Zeile nennt ID B, oder Produkt B hat schon einen anderen Schlüssel). Bei `KEY_ID_MISMATCH` wird nie umnummeriert: In der Datei die ID oder den Schlüssel korrigieren. Mehrdeutige Übernahme meldet `ID_AMBIGUOUS`; dann die ID in die Datei schreiben.
- **Einzelne Produkte und Bulk-Schnittstelle:** Dieselben Regeln gelten. Ein Konflikt beim Speichern eines einzelnen Produkts antwortet 409 `KEY_CONFLICT` mit der ID des Besitzers; im Bulk wird nur die betroffene Zeile abgelehnt. Zwei gleichzeitige Einzelspeicherungen mit demselben neuen Schlüssel können beide durchkommen; der nächste Import meldet dann `KEY_CONFLICT` und das Duplikat wird von Hand bereinigt.
- **Rückgängig machen** stellt auch den vorherigen Schlüssel des Produkts wieder her.
- **Mapping-Konflikt nach dem Update:** Beim Start ergänzt das Backend das Feld `productKey` (keyword) im bestehenden Produktindex ohne Reindex. Ist das Feld dort bereits mit einem anderen Typ angelegt, meldet das Backend „nicht bereit“ und nennt das Feld im Log. Behebung: Reindex mit der aktuellen Indexdefinition (`SEARCH_REINDEX.md`).

## Fehlende Produkte entfernen

„Fehlende Produkte entfernen“ ist aus. Wer es einschaltet, muss die angezeigte Anzahl eintippen. Würde mehr als die Hälfte des Sortiments entfernt, kommt eine zweite Bestätigung. Entfernte Produkte kommen mit „Rückgängig machen“ zurück.

## Belegplan-PDF importieren

Ein Belegplan-PDF kann statt einer CSV-Datei in denselben Abgleich geführt werden: Seite „Produkte“, Reiter **Belegplan (PDF)**. Das PDF wird nicht gespeichert, nur sein SHA-256 und der Bericht. Zuerst entsteht eine Vorschau; geschrieben wird erst nach der Bestätigung, genau wie beim CSV-Import (gleiche Tabs, gleiches Anwenden und Rückgängigmachen).

**Was das PDF enthalten muss.** Ein PDF mit Textebene im Aufbau des Belegplan-Exports: je Kategorie und Meter eine Kopfzeile `BELEGPLAN: KATEGORIE n - METER m`, darunter Artikelzeilen `B<Fach>-P<Reihe> <Artikelnummer> <Name> <Layout-Code>`. Ein Scan ohne Textebene wird abgelehnt (`PDF_NO_TEXT_LAYER`); OCR gibt es nicht. Dann den Belegplan als PDF mit Text beim Händler anfordern oder die Daten als CSV importieren. Ein Dokument mit anderem Aufbau (zum Beispiel eine Liste ALT/NEU) liefert `BELEGPLAN_NO_ITEMS`; der Bericht zeigt die gesehenen Zeilen. Eine Datei, die kein PDF ist oder verschlüsselt ist, meldet `PDF_UNREADABLE`. Grenzen: 10 MB, 50 Seiten, 10.000 Artikel.

**Preise.** Das PDF enthält keine Preise und es wird nie ein Preis erfunden. Der Preis einer Zeile kommt (1) aus der optionalen Preisliste, (2) sonst vom vorhandenen Produkt des Markts mit derselben Artikelnummer, (3) sonst wird die Zeile mit `PRICE_MISSING` abgelehnt. Neue Produkte brauchen also eine Preisliste. Format: eine Zeile je Produkt `id;preis` (Semikolon oder Komma als Trenner, Dezimalkomma erlaubt, Kopfzeile optional, höchstens 256 KiB und 10.000 Zeilen). Ungültige Zeilen werden im Bericht aufgeführt und ignoriert; bei doppelter Artikelnummer gilt die erste Zeile.

**Bericht lesen.** Nach „PDF prüfen“ zeigt der Bericht Seiten, erkannte Artikelzeilen, die gefundenen Kopfzeilen (Kategorie, Meter, Seite, Artikel), die ignorierten Zeilen und Warnungen.
- *Ignoriert:* Zeilen, die mit `B<Zahl>-P<Zahl>` beginnen, aber nicht als Artikel lesbar sind (zum Beispiel ein abgeschnittener Layout-Code). Sie fehlen im Abgleich. Gelistet werden die ersten 200, je höchstens 80 Zeichen.
- *Uneinheitlich:* Der Layout-Code passt nicht zur Kopfzeile (`BELEGPLAN_HEADER_MISMATCH`) oder nicht zur Marke `B<Fach>-P<Reihe>` (`BELEGPLAN_POS_MISMATCH`). Solche Artikel erscheinen im Tab „Abgelehnt“ mit beiden verglichenen Werten und werden nicht geschrieben, damit kein Produkt im falschen Regal landet.
- *Ohne Kopfzeile:* Artikel vor der ersten Kopfzeile werden mit `BELEGPLAN_NO_HEADER` abgelehnt.
- *Mehrfache Layout-Codes:* Zwei Produkte auf demselben Layout-Code bleiben beide erhalten und werden hier genannt; ob das gewollt ist, entscheidest du in der Vorschau.

**Warum „Fehlende Produkte entfernen“ gesperrt sein kann.** Ein Belegplan deckt oft nur einzelne Kategorien und Meter ab. Als „Fehlt im Import“ zählen deshalb nur Produkte in den Kategorie/Meter-Blöcken, die im PDF vorkommen; der Rest des Markts bleibt unberührt. Gab es ignorierte Zeilen oder Artikel ohne Kopfzeile, ist das Entfernen ganz gesperrt (`BELEGPLAN_UNPARSED_LINES`), weil ein nicht gelesenes Produkt sonst fälschlich als fehlend gälte. Anwenden ohne Entfernen bleibt möglich; oder das PDF korrigieren und neu hochladen.

**Derselbe Upload zweimal.** Dasselbe PDF mit derselben Preisliste, solange eine offene Vorschau existiert, liefert diese Vorschau erneut. Der Eintrag im Änderungsprotokoll enthält Datei-Hash, Seitenzahl und Zählwerte, keine Produktnamen oder Preise. Der Bericht einer Sitzung bleibt abrufbar (`GET .../import-sessions/{id}/belegplan-report`).

(Mensch: Erstes echtes Händler-PDF erst nach Klärung von Herkunft und Erlaubnis durch die Route schicken; nicht gelesene Zeilen und Ablehnungsgründe notieren.)

## Rückgängig machen

- Nur der **zuletzt angewendete** Import ist zurücknehmbar.
- Zurückgesetzt wird jedes Produkt, das noch genau so aussieht, wie der Import es hinterlassen hat. Wurde ein Produkt danach von Hand geändert, bleibt es unverändert und steht in der Liste „bleibt unverändert“ mit Grund.

## Grenzen

- Höchstens 10.000 Zeilen pro Import, Datei höchstens 8 MiB; ein Markt mit mehr als 10.000 eigenen Produkten kann nicht abgeglichen werden.
- Fach und Reihe werden nur auf das Format geprüft (1 bis 99); das Layout kennt keine Fachanzahl pro Regal.
- Pro Markt läuft nur ein Import gleichzeitig. Währenddessen sind andere Schreibzugriffe auf das Sortiment dieses Markts gesperrt (Meldung „Das Sortiment wird gerade geändert“); kurz warten und wiederholen.
- Abgeschlossene Vorschauen werden nach 30 Tagen gelöscht, der zuletzt angewendete Import bleibt, bis ein neuer angewendet wurde.

## Verfügbarkeit und Verlegung

Ein Produkt kann „nicht verfügbar“ (ausverkauft oder ausgelistet) oder „verlegt“ (vorübergehend an einem anderen Regal) sein, ohne dass es gelöscht wird. Das Stammregal (`layoutCode`) bleibt dabei erhalten.

- **Setzen:** `POST /api/admin/products/availability` (Markt per `storeId` oder `storeCode`, 1 bis 500 Einträge, je Produkt `id` oder `productKey`). Status `UNAVAILABLE` braucht den Grund `OUT_OF_STOCK` oder `DISCONTINUED`, `RELOCATED` braucht das Zielregal `relocatedLayoutCode` (muss im aktiven Layout vorkommen und vom Stammregal abweichen). Jede Zeile wird einzeln gemeldet; ein Fehler stoppt die anderen nicht.
- **Zurücksetzen:** Status `AVAILABLE` löscht alle vier Felder; Kundinnen und Kunden sehen wieder das Stammregal.
- **Import und Rückgängig machen ändern die Verfügbarkeit nicht.** Eine Tabelle, ein erneuter Import oder ein Rollback übernimmt Name, Preis und Stammregal, aber nie „nicht verfügbar“ oder „verlegt“; Angaben dazu in der Datei oder im Produkt-Body werden ignoriert. Ein Rollback stellt die Verfügbarkeit bewusst nicht wieder her, und eine Änderung der Verfügbarkeit nach der Vorschau macht die Sitzung nicht „veraltet“.
- **Was Kundinnen und Kunden sehen:** Ein verlegtes Produkt erscheint mit dem Zielregal als Regalposition (der Zusatz `availability: RELOCATED` steht dabei). Ein nicht verfügbares Produkt bleibt auffindbar (mit `availability` und `availabilityReason`) und behält sein Stammregal; es wird nicht als Zusatzvorschlag angeboten, und eine Rezeptzutat, die nur dieses Produkt als Zuordnung hat, zeigt „Produkt ist derzeit nicht verfügbar.“.
- **Installierte App:** Eine bereits angelegte Einkaufsliste behält die alte Regalposition, bis eine spätere App-Änderung die Liste mit `GET /api/products/by-ids` auffrischt. Neu geladene Produkte zeigen das Zielregal sofort.
- **Admin-Liste:** Spalte „Verfügbarkeit“ und Filter „Verfügbarkeit“ (Alle, Verfügbar, Nicht verfügbar, Verlegt). Die Verfügbarkeit wird derzeit nur über die API gesetzt; eine Schaltfläche in der Oberfläche folgt, sobald das Bundle-Budget der Admin-Oberfläche es zulässt.
- Es gibt kein Ablaufdatum: Eine Verlegung oder Nichtverfügbarkeit gilt, bis sie zurückgesetzt wird.

## Wenn etwas nicht klappt

- **„Der Markt wurde seit der Vorschau geändert“** (veraltet): Jemand hat Produkte oder das Layout geändert. Es wurde nichts geschrieben. Datei erneut abgleichen.
- **„Die Vorschau ist abgelaufen“:** Ebenso neu abgleichen.
- **„Import ist unvollständig“:** Ein Teil wurde geschrieben, der Rest nicht (Verbindungsproblem). Erneut anwenden setzt fort; bereits geschriebene Produkte werden nicht doppelt geschrieben. Wurde ein Produkt in der Zwischenzeit von Hand geändert, bleibt es unangetastet und wird gemeldet.
- **Bestätigung passt nicht:** Seite neu laden und neu abgleichen.

(Mensch: Erster Import mit einer echten Händlerdatei, Dauer und Ablehnungsgründe notieren; offen: Passen die echten Artikelnummern in eine ganze Zahl?)

## PDF zu aufwendig (Belegplan-Import)

Meldet der Belegplan-Import `422 PDF_TOO_COMPLEX`, hat das PDF eine Verarbeitungsgrenze überschritten, obwohl es unter 10 MB und 50 Seiten liegt: mehr als 20 Sekunden Verarbeitungszeit, mehr als 200000 Zeichen Text auf einer Seite oder 2000000 Zeichen insgesamt, die Speichergrenzen des PDF-Parsers (entpackter Seiteninhalt höchstens 32 MiB je Seite und 128 MiB je PDF; eingebettete Schriftprogramme und Type-3-Glyphenprozeduren zählen zu denselben Grenzen, ein Schriftprogramm einmal je PDF, mehr als 256 verschachtelte Grafikzustände, Scratch-Datei höchstens 256 MiB im Temp-Verzeichnis `java.io.tmpdir`, nach dem Parsen entfernt) oder beide Parser-Threads sind belegt (kurz später erneut versuchen). Die Meldung nennt die Grenze bewusst nicht. Ein echter Belegplan liegt weit darunter; ein kleineres oder neu exportiertes PDF verwenden. Der Server braucht für den Parser bis zu 256 MiB freien Platz pro laufendem Parse im Temp-Verzeichnis. Dasselbe gilt für `POST /api/convert/pdf-to-json`. Wichtig: Die Scratch-Grenze schützt den Heap nicht, denn PDFBox 3.0.1 hält den entpackten Seiteninhalt komplett im Heap; dafür gibt es die Prüfung der entpackten Größe vor der Textextraktion. Das ist keine Garantie gegen `OutOfMemoryError` (andere PDFBox-Strukturen werden nur durch 10 MB, 50 Seiten und die Zeitgrenze begrenzt); der Backend-Pod braucht dafür mindestens die konfigurierten 512 MiB (Heap etwa 128 MiB).

Der Server veröffentlicht unter `/q/metrics` die Zähler `indooro.pdf.parse.abandoned` und `indooro.pdf.parse.rejected` sowie den Gauge `indooro.pdf.parse.abandoned.running`; steht der Gauge länger als ein normaler Import über 0, läuft ein Parser-Thread nach dem Ende seiner Anfrage weiter (WARN-Zeilen `pdf parse abandoned` und `pdf parse pool saturated` im Log).
