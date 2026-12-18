# Lokaler Entwicklungs-Stack

Ein Befehl startet PostgreSQL, Keycloak und OpenSearch auf dem Entwicklerrechner. Nur fuer lokale Entwicklung:
keine Produktionsziele, keine echten Zugangsdaten, keine kostenpflichtigen Dienste.

## Voraussetzungen

- Docker mit `docker compose` (Daemon laeuft), `curl`, Python 3 (nur Standardbibliothek), JDK 21 (`backend/indooro_server/mvnw` laedt Maven selbst).
- Freie Ports auf `127.0.0.1`: 5432, 8180, 9200, 9600, 5601, 8080.
- Linux: fuer OpenSearch kann `vm.max_map_count` mindestens 262144 sein muessen (siehe Fehlersuche).
- Windows nur ueber WSL.

## Die drei Befehle

```bash
scripts/dev/stack.sh up        # 1. Abhaengigkeiten starten (legt .env an, wenn sie fehlt)
scripts/dev/stack.sh backend   # 2. in einem zweiten Terminal: Quarkus im Dev-Modus
scripts/dev/stack.sh seed      # 3. Demodaten anlegen (Backend muss laufen)
```

Weitere Befehle:

| Befehl | Wirkung |
|---|---|
| `init` | Legt `.env` aus `.env.example` mit Zufallswerten an (Modus 600). Eine vorhandene `.env` wird nie veraendert. Ausgegeben werden nur Variablennamen. `OIDC_CLIENT_SECRET` und `KC_ADMIN_WEB_CLIENT_SECRET` sind gleich. |
| `up` | Startet `postgres`, `keycloak`, `opensearch` im Compose-Projekt `indooro-dev` und wartet auf Bereitschaft (`STACK_WAIT_SECONDS`, Standard 180). Bei Zeitueberschreitung nennt es den Dienst und den Log-Befehl, Exit 1. |
| `status` | Eine Zeile je Dienst (Name, URL, up/down). Exit 0 nur, wenn alle laufen. |
| `down` | Stoppt die Container. Die Daten (Volumes) bleiben erhalten. |
| `reset --yes` | Loescht Container und Volumes nur des Projekts `indooro-dev`. Ohne `--yes` passiert nichts (Exit 2). |

Ein unbekannter Befehl gibt die Hilfe aus und endet mit Exit 2.

## Ports und URLs

| Dienst | URL oder Port | Quelle |
|---|---|---|
| PostgreSQL | `127.0.0.1:5432` (anderer Port: `STACK_PG_PORT`) | `docker-compose.dev.yml` |
| Keycloak | `http://127.0.0.1:8180` (Realm `indooro`) | `docker-compose.yml` |
| OpenSearch | `http://127.0.0.1:9200`, Management 9600 | `docker-compose.yml` |
| OpenSearch Dashboards | `http://127.0.0.1:5601` (nur mit `docker compose -p indooro-dev -f docker-compose.yml -f docker-compose.dev.yml --env-file .env up -d dashboards`) | `docker-compose.yml` |
| Backend (Quarkus) | `http://127.0.0.1:8080` | `backend/indooro_server` |

Die Admin-Oberflaeche wird wie in `docs/admin-rebuild/LIVE_STACK.md` gestartet.

## Konfiguration ohne Geheimnisse

`docker-compose.dev.yml` und `scripts/dev/stack.sh` enthalten keine Passwoerter; alle Werte stehen in der
ignorierten Datei `.env` (Vorlage `.env.example`). Wer lieber von Hand arbeitet, kopiert die Vorlage und ersetzt die
`change-me-`-Platzhalter selbst. Geht `.env` verloren, hilft nur `reset --yes` (neuer Realm-Import mit neuen
Demo-Passwoertern).

## Demo-Konten

Der Realm-Import aus `keycloak/realm/indooro-realm.json` legt diese Benutzer an: `indooro-admin`,
`indooro-region`, `indooro-store`, `indooro-viewer` (Rolle `store-viewer`, nur lesen, `seed` ordnet ihn DEMO-MITTE zu).
Die Passwoerter stehen in deiner `.env` (`KC_DEMO_ADMIN_PASSWORD`, `KC_DEMO_REGION_PASSWORD`,
`KC_DEMO_STORE_PASSWORD`, `KC_DEMO_VIEWER_PASSWORD`) und nirgends im Repository.

## Was `seed` anlegt

`seed` fuehrt `scripts/dev/seed_readiness_demo.py` aus (ueber `STACK_SEED_SCRIPT` austauschbar). Die Daten sind
synthetische Demodaten, keine Messwerte und keine echten Filialen:

- Region `DEMO-REGION`, Store `DEMO-MITTE` mit aktivem Layout, Regalen, Beacons und 12 Produkten, Store `DEMO-LEER` ohne Layout.
- Zweimaliges Ausfuehren aendert nichts (das Skript ist idempotent).
- Nicht angelegt: ein groesserer, realistischerer Demo-Laden. Das folgt in EP-72 (`add-demo-store-seed`).

## Fehlersuche

- Port belegt: den anderen Dienst stoppen. Nur PostgreSQL hat eine Port-Variable (`STACK_PG_PORT`).
- OpenSearch startet nicht (Speichersperre, `vm.max_map_count`): `sudo sysctl -w vm.max_map_count=262144`. Das Skript aendert nie Systemeinstellungen.
- Keycloak braucht beim ersten Start lange (Realm-Import): `STACK_WAIT_SECONDS=300 scripts/dev/stack.sh up`.
- Flyway meldet ein Schema einer anderen Branch: `scripts/dev/stack.sh reset --yes`, dann `up`.
- Logs: `docker compose -p indooro-dev logs <dienst>`.

## Abgrenzung

- `scripts/ops/full_run/`: einmaliger Durchlauf mit Wegwerf-Containern, bleibt unveraendert.
- `docs/admin-rebuild/LIVE_STACK.md`: ausfuehrliches Abnahmeprotokoll der Admin-Oberflaeche mit eigenem Projekt `indooro-admin-rebuild`. Beide Stacks nutzen die Ports 8180 und 9200; immer nur einen starten.
- `scripts/dev/mock_mobile_api.py`: Mock-API fuer iOS-UI-Tests ganz ohne Backend.
