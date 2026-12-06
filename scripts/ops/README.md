# Betriebsskripte (scripts/ops)

Python-Skripte für Backup, Restore-Probe, Produkt-Export und Smoke-Check des Pilot-Backends
(LeoCloud, Namespace `student-it220209`). Nur Standardbibliothek; `kubectl` und `docker`
werden über `subprocess` aufgerufen. Läuft unter macOS, WSL und Windows-PowerShell
(`python` bzw. `py` statt `python3` verwenden, Pfade mit `\` oder `/`).

Voraussetzungen: Python 3.10+, `kubectl` mit gültiger LeoCloud-Anmeldung, Docker mit Compose v2.

## Skripte

```text
python3 scripts/ops/backup_postgres.py --dry-run     # zeigt nur den kubectl-Befehl
python3 scripts/ops/backup_postgres.py               # -> backups/<UTC-Datum>-indooro.dump
python3 scripts/ops/export_products.py --opensearch-url http://127.0.0.1:9200
                                                     # Vollsicherung -> backups/<UTC-Datum>-products-all.ndjson
python3 scripts/ops/restore_postgres.py backups/2026-10-17-indooro.dump
                                                     # lokaler Postgres auf 127.0.0.1:55432
python3 scripts/ops/restore_postgres.py --down       # Container des Projekts entfernen
python3 scripts/ops/pilot_smoke.py https://it220209.cloud.htl-leonding.ac.at <storeId> apfel
python3 scripts/ops/load_store_catalog.py --store-code SPAR-Leonding-002
                                                     # -> backups/<UTC-Datum>-catalog-<CODE>.csv
```

- `backup_postgres.py`: `pg_dump -Fc` über `kubectl exec deploy/postgres`, Streaming in die Datei,
  danach Prüfung auf Magic `PGDMP` und Mindestgröße. Ausgabe: Pfad, Größe, SHA-256.
- `export_products.py`: `--opensearch-url` (nur Loopback, Port-Forward) liest per Scroll den Index hinter
  `--index` (Standard: Alias `products_live`) und schreibt eine JSON-Zeile pro Dokument, Altdokumente und
  alle Märkte. Nur lesend; Abbruch bei abweichendem `_count`. `--base-url` (`GET /api/products`) ist nur
  ein Teilexport (ohne Markt nur Altdokumente, `size` höchstens 500) und warnt. Wiederholt bei 5xx und
  Netzwerkfehlern (`--retries`).
- `restore_postgres.py`: startet `restore-compose.yml` mit eigenem Projektnamen
  (`-p indooro-restore`), wartet auf Postgres (60 s), spielt den Dump per `pg_restore` ein und
  zählt die Zeilen der Kerntabellen. Das Passwort ist zufällig, wird nur an docker compose
  übergeben und nicht ausgegeben. Setze `RESTORE_PASSWORD` selbst, wenn das Backend lokal
  dagegen laufen soll. Port und Image: `--port`/`RESTORE_PORT`, `--image`/`RESTORE_IMAGE`.
  Der Container bleibt laufen. `--down` entfernt Container und Netzwerk **ohne** Volume-Option;
  die Wegwerf-Datenbank liegt in einem tmpfs und verschwindet mit dem Container.
- `pilot_smoke.py`: prüft Stores, Layout (Regale, Beacons) und Suche mit HTTP 200 und Inhalt;
  `/api/categories` ist nur Information (5xx zählt als Fehler). Exit 0 nur bei OK.
- `load_store_catalog.py`: lädt Produkte ohne Markt in einen Markt, ohne Admin-Token. Prüft den
  Store-Code exakt gegen `/api/mobile/stores` und das aktive Layout, schreibt nur Produkte mit
  passendem Regal als CSV, der Import läuft im Admin (`/admin/next/`, CSV-Import). Danach prüft es,
  dass jede Id live im Markt steht. `--set-default` setzt `CATALOG_DEFAULT_STORE_CODE` erst nach
  exakter Eingabe des Codes und nimmt es zurück, wenn die Suche danach falsch ist.

## Neuen Markt einrichten

Die Reihenfolge der Schritte (Layout, Regale, Beacons, Sortiment, Suche, Bereitschaft) steht in
`docs/pilot-readiness/operations/MARKT_EINRICHTEN.md`. Dieselben Schritte zeigt die Checkliste
„Einrichtung“ auf der Store-Seite im Admin. `load_store_catalog.py` und `pilot_smoke.py` gehören zu
den Schritten 5 und 6.

## Tests

Aus dem Repo-Root, ohne Netzwerk, ohne kubectl, ohne docker:

```text
python3 -I -m unittest discover scripts/ops -v
```

Die Tests laufen auch mit `python3 -I -m unittest discover -s scripts/ops/tests -p 'test_*.py'` (gleiche Anzahl).

## Regeln

- `backups/` ist in `.gitignore` eingetragen. Dumps und NDJSON-Exporte enthalten echte Daten:
  **nie committen**, nicht in Chats oder Tickets einfügen. Kopie auf einen sicheren
  Schul-Datenträger legen.
- Keine Befehle gegen LeoCloud (`backup_postgres.py`, `export_products.py`, `pilot_smoke.py`
  gegen die echte URL) ohne Freigabe ausführen.
- Keine Passwörter oder Tokens in Dateien dieses Ordners ablegen. Die Skripte lesen Secrets
  nur aus der Umgebung.
