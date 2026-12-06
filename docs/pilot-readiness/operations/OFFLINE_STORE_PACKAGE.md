# Offline-Paket einer Filiale

Stand: Server-Routen vorhanden (Änderung `add-offline-store-package`). Ein Client, der das Paket nutzt, ist noch nicht gebaut.

## Was das Paket enthält

Drei Teile pro Filiale, jeder als kanonisches JSON (Schlüssel sortiert, kompakt, UTF-8):

| Teil | Inhalt |
|---|---|
| `layout` | Dieselben Felder wie `GET /api/mobile/stores/{storeId}/layout/current` (`storeId`, `layoutId`, `source`, `fallback`, `layout`). Eine Filiale ohne aktives Layout liefert das Standard-Layout (`source` `DEFAULT`). |
| `beacons` | Aktive Beacons mit aktiver Zuordnung zur Filiale: `beaconCode`, `uuid` (klein, 32 Zeichen), `major`, `minor` (leer bei reiner UUID-Registrierung). Keine Funkparameter. |
| `catalogue` | Eigene Produkte der Filiale (`storeCode` gleich dem Code der Filiale): `id`, `name`, `price`, `layoutCode`, nach `id` sortiert. Globale Altprodukte ohne Filiale sind nicht enthalten. |

Das Manifest nennt je Teil `version`, `bytes`, `count` und `truncated` sowie eine `packageVersion` über alle drei Teile. Die Version eines Teils ist der SHA-256 der Antwort-Bytes. Das Manifest enthält keinen Zeitstempel: gleiche Daten ergeben gleiche Bytes.

## Wie ein Client auf Änderungen prüft

1. `GET /api/mobile/stores/{storeId}/offline-package/manifest` mit `If-None-Match: "<packageVersion>"`. Antwort `304` ohne Body bedeutet: nichts hat sich geändert.
2. Bei `200`: nur die Teile laden, deren `version` von der gespeicherten abweicht (`GET .../offline-package/parts/{layout|beacons|catalogue}`, ebenfalls mit `If-None-Match`).
3. `sha256(Body)` muss `version` und dem `ETag` entsprechen. Weicht ein Teil vom Manifest ab (Daten änderten sich dazwischen), Manifest neu laden, höchstens dreimal.
4. Den gespeicherten Satz erst ersetzen, wenn alle Teile dieses Manifests vorhanden und geprüft sind. Das Alter des Pakets anzeigen.

Das Layout und die Beacons werden bei jeder Anfrage aus der Datenbank gelesen. Der Katalog-Teil wird kurz zwischengespeichert; nach einer Preis- oder Produktänderung kann das Manifest bis zu dieser Zeit hinterherhinken (`indooro.offline-package.catalogue-cache-seconds`, Standard 30 Sekunden; höchstens `indooro.offline-package.cache-max-stores` Filialen im Speicher, Standard 20).

## Grenzen

- Höchstens 10 000 Produkte im Katalog-Teil. Hat die Filiale mehr, enthält der Teil die 10 000 mit den niedrigsten `id` und `truncated` ist `true`. Ein Client darf einen solchen Katalog nicht als vollständig darstellen. Genau 10 000 Produkte sind vollständig (`truncated` `false`).
- Ist der Suchindex nicht erreichbar, antworten das Manifest und der Katalog-Teil mit `503` und `Retry-After: 30`. Layout und Beacons werden weiter ausgeliefert.
- Unbekannte oder nicht aktive Filialen und unbekannte Teilnamen antworten mit `404`. Die Route prüft `released` nicht (wie die Layout-Route).
- Die Routen sind anonym lesbar, nehmen keinen Body und keine Geräte- oder Nutzerkennung an.

## Version einer Filiale ansehen

```bash
curl -s https://<host>/api/mobile/stores/<storeId>/offline-package/manifest
```

`packageVersion` ändert sich genau dann, wenn sich Layout, Beacons oder Katalog geändert haben. Die einzelnen `version`-Werte zeigen, welcher Teil es war.
