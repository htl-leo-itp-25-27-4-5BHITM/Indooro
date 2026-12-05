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
- **Folge:** Ohne ID-Spalte ist ein Produkt mit geändertem Namen oder geändertem Layout-Code ein **neues** Produkt, das alte erscheint unter „Fehlt im Import“. Wer Namen ändert, sollte IDs in der Datei mitführen.

## Fehlende Produkte entfernen

„Fehlende Produkte entfernen“ ist aus. Wer es einschaltet, muss die angezeigte Anzahl eintippen. Würde mehr als die Hälfte des Sortiments entfernt, kommt eine zweite Bestätigung. Entfernte Produkte kommen mit „Rückgängig machen“ zurück.

## Rückgängig machen

- Nur der **zuletzt angewendete** Import ist zurücknehmbar.
- Zurückgesetzt wird jedes Produkt, das noch genau so aussieht, wie der Import es hinterlassen hat. Wurde ein Produkt danach von Hand geändert, bleibt es unverändert und steht in der Liste „bleibt unverändert“ mit Grund.

## Grenzen

- Höchstens 10.000 Zeilen pro Import, Datei höchstens 8 MiB; ein Markt mit mehr als 10.000 eigenen Produkten kann nicht abgeglichen werden.
- Fach und Reihe werden nur auf das Format geprüft (1 bis 99); das Layout kennt keine Fachanzahl pro Regal.
- Pro Markt läuft nur ein Import gleichzeitig. Währenddessen sind andere Schreibzugriffe auf das Sortiment dieses Markts gesperrt (Meldung „Das Sortiment wird gerade geändert“); kurz warten und wiederholen.
- Abgeschlossene Vorschauen werden nach 30 Tagen gelöscht, der zuletzt angewendete Import bleibt, bis ein neuer angewendet wurde.

## Wenn etwas nicht klappt

- **„Der Markt wurde seit der Vorschau geändert“** (veraltet): Jemand hat Produkte oder das Layout geändert. Es wurde nichts geschrieben. Datei erneut abgleichen.
- **„Die Vorschau ist abgelaufen“:** Ebenso neu abgleichen.
- **„Import ist unvollständig“:** Ein Teil wurde geschrieben, der Rest nicht (Verbindungsproblem). Erneut anwenden setzt fort; bereits geschriebene Produkte werden nicht doppelt geschrieben. Wurde ein Produkt in der Zwischenzeit von Hand geändert, bleibt es unangetastet und wird gemeldet.
- **Bestätigung passt nicht:** Seite neu laden und neu abgleichen.

(Mensch: Erster Import mit einer echten Händlerdatei, Dauer und Ablehnungsgründe notieren; offen: Passen die echten Artikelnummern in eine ganze Zahl?)
