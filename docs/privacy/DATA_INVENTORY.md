# Dateninventar (Technik)

Stand: 2026-12-06 · Änderung: OpenSpec `add-privacy-and-retention-controls` (EP-47).

Dieses Dokument ist ein technisches Inventar: Es nennt, welche Speicher es gibt, welche Felder sie enthalten, woher die Daten kommen und
wie lange sie technisch aufbewahrt werden. Es ist **keine Rechtsberatung** und enthält keine rechtliche Bewertung. Alles Rechtliche
(Rechtsgrundlage, Datenschutzerklärung, Begründung der Aufbewahrung, Verfahren für Betroffenenanfragen, Verantwortliche und Kontakt) ist
eine Aufgabe des Teams (Entscheidung TD-15 in `docs/engineering/backlog.yaml`). Die beiden Spalten dafür tragen den Marker `TEAM-ENTSCHEIDUNG`,
bis das Team sie ausfüllt. Der Marker ist kein Platzhalter für einen Text, den Technik schreibt.

Spalte „Personenbezug“: `ja` (Feld enthält regelmäßig Angaben zu einer Person), `moeglich` (kann Angaben zu einer Person enthalten, etwa in
Freitext oder Kennungen) oder `nein` (nach der Feldliste keine Angaben zu Personen). Das ist eine Aussage über die Felder, keine rechtliche Einstufung.

Laufende Werte der automatischen Schritte zeigt `GET /api/admin/retention` (Rolle `admin`, nur lesend). Die Werte selbst sind
Konfiguration (`application.properties`, Umgebungsvariablen) und ändern sich nicht zur Laufzeit.

## Neuen Speicher eintragen

Jede neue Tabelle (Flyway-Migration mit `CREATE TABLE`) und jeder neue Schritt in `RetentionPolicy` braucht eine Zeile in diesem Dokument. Der
Test `DataInventoryCoverageTest` prüft das: Tabellennamen müssen als `` `name` `` vorkommen, Konfigurationsschlüssel der Schritte ebenfalls.
Die Rechtsspalten bleiben `TEAM-ENTSCHEIDUNG`, bis das Team entscheidet.

## Automatische Schritte (Register)

Quelle: `backend/indooro_server/src/main/java/at/htl/admin/service/RetentionPolicy.java`. Jeder Wert muss beim Start eine ganze Zahl >= 1 sein,
die beiden Opt-in-Schritte >= 0 (0 = aus). Ein ungültiger Wert stoppt den Start und nennt den Schlüssel.

| Schritt (`id`) | Schlüssel | Standard | Wirkung |
|---|---|---|---|
| `error-logs` | `indooro.error-logs.retention-days` | 30 | `error_logs` älter als N Tage löschen |
| `error-logs` (Obergrenze) | `indooro.error-logs.max-rows` | 50000 | `error_logs` über den N neuesten Zeilen löschen |
| `upsell-cache` | `indooro.retention.upsell-cache-days` | 1 | abgelaufene Cache-Zeilen N Tage nach Ablauf löschen |
| `upsell-events` | `indooro.retention.upsell-events-days` | 180 | `upsell_events` älter als N Tage löschen |
| `upsell-dismissals` | `indooro.retention.upsell-dismissals-days` | 30 | `upsell_dismissals` löschen, deren Unterdrückung vor N Tagen endete |
| `catalog-import-sessions` | `indooro.retention.catalog-import-days` | 30 | abgeschlossene oder überholte `catalog_import_sessions` älter als N Tage löschen (zuletzt angewendete Sitzung je Filiale bleibt) |
| `legacy-layout-versions` | `indooro.retention.legacy-layout-versions` | 50 | Legacy-Layout-Versionen im Suchindex auf die neuesten N kürzen |
| `audit-actors` (Opt-in, aus) | `indooro.retention.audit-actor-days` | 0 | Akteure in `audit_logs` älter als N Tage anonymisieren (Zeilen bleiben) |
| `disabled-access` (Opt-in, aus) | `indooro.retention.disabled-access-days` | 0 | deaktivierte Zugänge N Tage nach der letzten Änderung anonymisieren (Zeilen bleiben) |

Die Opt-in-Schritte bleiben aus, bis das Team die Werte festlegt (TD-15). Reihenfolge der Perioden: `audit-actor-days` >= `disabled-access-days`
lässt Audit-Zeilen höchstens ein Subject nennen, das in der Tabelle schon anonymisiert ist; das ist technisch unkritisch.

## PostgreSQL: Tabellen aus Flyway-Migrationen

| Speicher | Ort | Felder | Personenbezug | Quelle | Aufbewahrung | Löschweg | Zuständig | Rechtsgrundlage | Rechtstext |
|---|---|---|---|---|---|---|---|---|---|
| `audit_logs` | `backend/indooro_server/src/main/resources/db/migration/V1__admin_platform_foundation.sql`, `V16__audit_actor_subject.sql`, `V28__audit_log_scope_and_append_only.sql` | entity_type, entity_id, action, actor_role, actor_label (Benutzername), actor_subject (Keycloak-Subject), store_id, region_id (Geltungsbereich, keine Personendaten), summary, before_json, after_json | ja (Akteur); moeglich (JSON) | Admin-Aktionen über `AuditLogService`; bei `USER_ACCESS` enthalten JSON und Summary Name, E-Mail, Subject | `indooro.retention.audit-actor-days` (Standard 0 = keine); Opt-in-Anonymisierung, nie Löschen | Anonymisierung durch `DataRetentionJob`; sonst nur direkt in der Datenbank | Backend-Team | TEAM-ENTSCHEIDUNG | TEAM-ENTSCHEIDUNG |
| `user_access_assignments` | `backend/indooro_server/src/main/resources/db/migration/V4__user_access_assignments.sql` | keycloak_subject, username, email, role, region_id, store_id, status | ja | Admin legt Zugang an (`AccessAssignmentService`) | `indooro.retention.disabled-access-days` (Standard 0 = keine); Opt-in-Anonymisierung von `DISABLED`-Zeilen | `PATCH .../deactivate` setzt nur `DISABLED`; Anonymisierung durch `DataRetentionJob` | Backend-Team | TEAM-ENTSCHEIDUNG | TEAM-ENTSCHEIDUNG |
| `error_logs` | `backend/indooro_server/src/main/resources/db/migration/V2__error_logs.sql` | status_code, method, path, message, error_type, stack_trace | moeglich (Pfad und Meldung können Kennungen enthalten; keine Benutzer-ID) | Fehlerbehandlung des Backends (`ErrorLogService`) | `indooro.error-logs.retention-days` (30) und `indooro.error-logs.max-rows` (50000) | `ErrorLogRetentionJob` täglich 03:30 | Backend-Team | TEAM-ENTSCHEIDUNG | TEAM-ENTSCHEIDUNG |
| `upsell_events` | `backend/indooro_server/src/main/resources/db/migration/V11__upsell_suggestions.sql` | event_type, suggested_product_id, store_id, store_code, session_hash, source, metadata_json (<= 4000 Zeichen) | moeglich (`session_hash` ist ein ungesalzenes SHA-256 einer Client-`sessionId`; kurze Werte sind durch Raten umkehrbar) | Clients senden Upsell-Ereignisse (`UpsellSuggestionService`); NFR-07 in `docs/specs/TSD.md` nennt `sessionId = null` | `indooro.retention.upsell-events-days` (180) | `DataRetentionJob` täglich 03:15 | Backend-Team | TEAM-ENTSCHEIDUNG | TEAM-ENTSCHEIDUNG |
| `upsell_dismissals` | `backend/indooro_server/src/main/resources/db/migration/V11__upsell_suggestions.sql` | suggested_product_id, store_id, store_code, session_hash, dismissal_count, suppressed_until | moeglich (`session_hash`, siehe oben) | Nutzer lehnt einen Vorschlag ab | `indooro.retention.upsell-dismissals-days` (30, ab Ende der Unterdrückung) | `DataRetentionJob` täglich 03:15 | Backend-Team | TEAM-ENTSCHEIDUNG | TEAM-ENTSCHEIDUNG |
| `upsell_suggestion_cache` | `backend/indooro_server/src/main/resources/db/migration/V11__upsell_suggestions.sql` | store_id, store_code, context_hash, response_json, source, expires_at | nein (Produkt-IDs und Antwort-JSON) | Berechnete Vorschläge | `indooro.retention.upsell-cache-days` (1, ab Ablauf) | `DataRetentionJob` täglich 03:15 | Backend-Team | TEAM-ENTSCHEIDUNG | TEAM-ENTSCHEIDUNG |
| `layout_versions` | `backend/indooro_server/src/main/resources/db/migration/V1__admin_platform_foundation.sql` | store_id, version_no, layout_name, layout_json, status, change_note, created_by_role, created_by_label (Benutzername) | ja (`created_by_label`) | Admin speichert ein Layout; Legacy-Versionen aus der Suchindex-Zeit | `indooro.retention.legacy-layout-versions` (50) für Legacy-Versionen im Suchindex; Tabellenzeilen: `indooro.retention.layout-versions-per-store` (0 = aus, Wert offen, TD-21; behalten werden aktive, veröffentlichte und die neuesten N Versionen) | `LayoutService.pruneLegacyVersions` (Suchindex); `DataRetentionJob` Schritt `layout-versions` (Tabelle) | Backend-Team | TEAM-ENTSCHEIDUNG | TEAM-ENTSCHEIDUNG |
| `layout_publications` | `backend/indooro_server/src/main/resources/db/migration/V25__layout_publications.sql` | store_id, layout_id, version_no, previous_layout_id, previous_version_no, kind, note (Freitext), published_by_role, published_by_label (Benutzername), published_at | ja (`published_by_label`); moeglich (`note` ist Freitext) | Admin veröffentlicht oder reaktiviert eine Layout-Version (`StoreLayoutAdminService`) | keine (nur anhängen; Aufbewahrung offen, Frage 3 in `openspec/changes/archive/2026-12-12-add-layout-publish-workflow/design.md`) | direkt in der Datenbank | Backend-Team | TEAM-ENTSCHEIDUNG | TEAM-ENTSCHEIDUNG |
| `catalog_import_sessions` | `backend/indooro_server/src/main/resources/db/migration/V21__catalog_import_sessions.sql` | store_id, store_code, status, source_file_name, hashes, options, summary, created_by_role, created_by_label (Benutzername), Zeitstempel | ja (`created_by_label`); moeglich (`source_file_name`) | Admin importiert ein Sortiment (`CatalogImportSessionResource`) | `indooro.retention.catalog-import-days` (30; die zuletzt angewendete Sitzung bleibt) | `DataRetentionJob` täglich 03:15 (Schritt `catalog-import-sessions`) | Backend-Team | TEAM-ENTSCHEIDUNG | TEAM-ENTSCHEIDUNG |
| `catalog_import_rows` | `backend/indooro_server/src/main/resources/db/migration/V21__catalog_import_sessions.sql` | session_id, row_no, source_line, product_id, action, payload, before, apply_status | nein (Produktdaten); moeglich (Freitext in `payload`) | Zeilen eines Imports | folgt der Sitzung (Cascade in der Datenbank) | Cascade beim Löschen der Sitzung | Backend-Team | TEAM-ENTSCHEIDUNG | TEAM-ENTSCHEIDUNG |
| `catalog_import_snapshots` | `backend/indooro_server/src/main/resources/db/migration/V21__catalog_import_sessions.sql` | session_id, products, created_at | nein (Produktdaten) | Sicherung vor dem Anwenden eines Imports | folgt der Sitzung (Cascade in der Datenbank) | Cascade beim Löschen der Sitzung | Backend-Team | TEAM-ENTSCHEIDUNG | TEAM-ENTSCHEIDUNG |
| `belegplan_import_reports` | `backend/indooro_server/src/main/resources/db/migration/V22__belegplan_import_reports.sql` | session_id, source_sha256, prices_sha256, report (Zeilenzähler, Kopfzeilen, ignorierte Zeilen aus dem PDF), created_at | moeglich (Freitext aus dem Belegplan-PDF im Bericht) | Bericht eines Belegplan-PDF-Imports (`BelegplanImportResource`) | folgt der Sitzung (Cascade in der Datenbank) | Cascade beim Löschen der Sitzung | Backend-Team | TEAM-ENTSCHEIDUNG | TEAM-ENTSCHEIDUNG |
| `layout_underlays` | `backend/indooro_server/src/main/resources/db/migration/V15__layout_underlay.sql` | store_id, content_type, bytes (Bild), Maße, Kalibrierung, updated_by | moeglich (`updated_by`); Bild ist ein Grundriss | Admin lädt ein Hintergrundbild für ein Layout hoch | keine | `DELETE /api/stores/{id}/layout/underlay` | Backend-Team | TEAM-ENTSCHEIDUNG | TEAM-ENTSCHEIDUNG |
| `store_offers` | `backend/indooro_server/src/main/resources/db/migration/V26__store_offers.sql` | store_id, product_id, product_key, label, offer_price, valid_from, valid_to, placement_layout_code, route_stop, status | nein (Angebotsdaten); moeglich (`label` ist Freitext) | Mitarbeitende legen ein Angebot für einen Markt an | keine | Zurückziehen (`status` WITHDRAWN); sonst direkt in der Datenbank | Backend-Team | TEAM-ENTSCHEIDUNG | TEAM-ENTSCHEIDUNG |
| `stores` | `backend/indooro_server/src/main/resources/db/migration/V1__admin_platform_foundation.sql` | region_id, store_code, name, street, zip_code, city, country, notes, status | nein (Marktdaten); moeglich (`notes` ist Freitext) | Admin legt Märkte an | keine | Archivieren (`archived_at`); sonst direkt in der Datenbank | Backend-Team | TEAM-ENTSCHEIDUNG | TEAM-ENTSCHEIDUNG |
| `regions` | `backend/indooro_server/src/main/resources/db/migration/V1__admin_platform_foundation.sql` | code, name, description, status | nein | Admin legt Regionen an | keine | direkt in der Datenbank | Backend-Team | TEAM-ENTSCHEIDUNG | TEAM-ENTSCHEIDUNG |
| `beacons` | `backend/indooro_server/src/main/resources/db/migration/V1__admin_platform_foundation.sql` | beacon_code, identity_key, uuid, major, minor, notes, status | nein (Hardware-Kennungen); moeglich (`notes` ist Freitext) | Admin erfasst Beacons | keine | direkt in der Datenbank | Backend-Team | TEAM-ENTSCHEIDUNG | TEAM-ENTSCHEIDUNG |
| `beacon_assignments` | `backend/indooro_server/src/main/resources/db/migration/V1__admin_platform_foundation.sql` | beacon_id, store_id, assigned_at, released_at, is_active | nein | Zuordnung Beacon zu Markt | keine | direkt in der Datenbank | Backend-Team | TEAM-ENTSCHEIDUNG | TEAM-ENTSCHEIDUNG |
| `recipes` | `backend/indooro_server/src/main/resources/db/migration/V7__recipe_catalog.sql` | slug, title, summary, description, image_url, Zeiten, status, created_by_role, created_by_label (Benutzername) | ja (`created_by_label`) | Admin pflegt Rezepte | keine | Archivieren (`archived_at`); sonst direkt in der Datenbank | Backend-Team | TEAM-ENTSCHEIDUNG | TEAM-ENTSCHEIDUNG |
| `recipe_ingredients` | `backend/indooro_server/src/main/resources/db/migration/V7__recipe_catalog.sql` | recipe_id, display_name, canonical_name, quantity, unit_code, preparation_note | nein | Rezeptzutaten | folgt dem Rezept | mit dem Rezept | Backend-Team | TEAM-ENTSCHEIDUNG | TEAM-ENTSCHEIDUNG |
| `recipe_steps` | `backend/indooro_server/src/main/resources/db/migration/V7__recipe_catalog.sql` | recipe_id, position, instruction, duration_minutes | nein | Rezeptschritte | folgt dem Rezept | mit dem Rezept | Backend-Team | TEAM-ENTSCHEIDUNG | TEAM-ENTSCHEIDUNG |
| `recipe_tags` | `backend/indooro_server/src/main/resources/db/migration/V7__recipe_catalog.sql` | code, name, kind, status | nein | Admin pflegt Etiketten | keine | direkt in der Datenbank | Backend-Team | TEAM-ENTSCHEIDUNG | TEAM-ENTSCHEIDUNG |
| `recipe_tag_assignments` | `backend/indooro_server/src/main/resources/db/migration/V7__recipe_catalog.sql` | recipe_id, tag_id | nein | Zuordnung Rezept und Etikett | folgt dem Rezept | mit dem Rezept | Backend-Team | TEAM-ENTSCHEIDUNG | TEAM-ENTSCHEIDUNG |
| `ingredient_product_mappings` | `backend/indooro_server/src/main/resources/db/migration/V7__recipe_catalog.sql` | recipe_ingredient_id, canonical_name, store_id, product_id, Schnappschüsse, mapping_type, confidence | nein | Zuordnung Zutat zu Produkt | keine | direkt in der Datenbank | Backend-Team | TEAM-ENTSCHEIDUNG | TEAM-ENTSCHEIDUNG |
| `ingredient_synonyms` | `backend/indooro_server/src/main/resources/db/migration/V7__recipe_catalog.sql` | canonical_name, synonym, locale, status | nein | Admin pflegt Synonyme | keine | direkt in der Datenbank | Backend-Team | TEAM-ENTSCHEIDUNG | TEAM-ENTSCHEIDUNG |
| `units` | `backend/indooro_server/src/main/resources/db/migration/V7__recipe_catalog.sql` | code, display_name, unit_kind, Faktoren, status | nein | Seed der Migration | keine | nicht vorgesehen | Backend-Team | TEAM-ENTSCHEIDUNG | TEAM-ENTSCHEIDUNG |

Hinweis zu Flyway: `flyway_schema_history` wird von Flyway selbst angelegt, nicht durch eine Migration, und enthält nur Migrationsnamen und Prüfsummen.

## Weitere Speicher

| Speicher | Ort | Felder | Personenbezug | Quelle | Aufbewahrung | Löschweg | Zuständig | Rechtsgrundlage | Rechtstext |
|---|---|---|---|---|---|---|---|---|---|
| Produktindex (OpenSearch) | Index hinter `opensearch.index` (Alias `products_live`, Präfix `opensearch.index-prefix`) | Produktdokumente je Markt (Produktdaten, keine Angaben zu Personen nach Feldliste) | nein (nach Feldliste) | Katalogimport und `POST /api/products/bulk` | keine; Legacy-Layout-Versionen siehe `layout_versions` | Admin-API; Export: `scripts/ops/export_products.py` | Backend-Team | TEAM-ENTSCHEIDUNG | TEAM-ENTSCHEIDUNG |
| Aufnahmen auf dem Gerät (iOS) | `NavigationRecordings/` im Documents-Ordner der App (`NavigationRecorder.swift`, `.jsonl`) | Messzeilen (Beacon-RSSI, Schritte), Sitzungsdaten, Stopp-Titel, Marktname, Gerätemodell | moeglich (Stopp-Titel, Marktname, Gerätemodell) | Team startet eine Aufzeichnung in der App | keine auf dem Gerät | App löschen oder Dateien in der Dateien-App entfernen; Änderung in der App wäre `(Lokal: macOS/Xcode)` | Backend-Team | TEAM-ENTSCHEIDUNG | TEAM-ENTSCHEIDUNG |
| Testleitungs-Sitzungen (iOS) | `StudySessions/` im Documents-Ordner der App (`StudySessionStore.swift`) | Test-ID (Format T07), Aufgaben, Zeiten, Zähler | moeglich (Test-ID einer Testperson) | Nur in Builds mit aktivierter Testleitung | keine auf dem Gerät | App löschen oder Dateien entfernen | Backend-Team | TEAM-ENTSCHEIDUNG | TEAM-ENTSCHEIDUNG |
| Feldaufnahmen im Repository-Arbeitsbaum | `NavigationFixtures/incoming/` und `NavigationFixtures/recordings/` (`scripts/field/*`) | Aufnahmen wie oben, vor der Weitergabe anonymisiert (`anonymize_recording.py`, Prüfung mit `check_recording_anonymized.py`) | moeglich (vor der Anonymisierung) | Team kopiert Aufnahmen vom Gerät | keine | Dateien löschen; Weitere Arbeit EP-65 | Backend-Team | TEAM-ENTSCHEIDUNG | TEAM-ENTSCHEIDUNG |
| Labor im Browser | IndexedDB und Website-Daten von `127.0.0.1:4317` (`tools/beacon-lab/README.md`) | importierte Aufnahmen und Messreihen des Teams | moeglich (wie Aufnahmen) | Team importiert Aufnahmen | keine; Daten verlassen den Browser nur durch Export | Browser-Einstellungen, Website-Daten löschen | Backend-Team | TEAM-ENTSCHEIDUNG | TEAM-ENTSCHEIDUNG |
| Sicherungen | `backups/` (nicht im Git, `.gitignore`), erzeugt von `scripts/ops/backup_postgres.py` und `export_products.py` | vollständiger `pg_dump` (alle Tabellen oben), Produktexport | ja (enthält `audit_logs`, `user_access_assignments`) | Team führt Sicherung aus (`docs/pilot-readiness/operations/BACKUP_RESTORE.md`) | keine automatische; die Anonymisierung gilt nicht rückwirkend für bestehende Sicherungen | Dateien löschen | Backend-Team | TEAM-ENTSCHEIDUNG | TEAM-ENTSCHEIDUNG |
| Anwendungslog (stdout) | Container-Log des Backends (Kubernetes) | Logzeilen; Aufrufe mit Pfad und Status | moeglich (Pfade können Kennungen enthalten) | Backend-Prozess | durch die Cluster-Konfiguration bestimmt, im Repository nicht festgelegt | Cluster-Betrieb | Backend-Team | TEAM-ENTSCHEIDUNG | TEAM-ENTSCHEIDUNG |

## Offene Punkte (nicht von Technik zu entscheiden)

1. `TEAM-ENTSCHEIDUNG` in beiden Rechtsspalten: Rechtsgrundlage, Datenschutzerklärung, Begründung der Aufbewahrung je Speicher, Verfahren für Auskunft und Löschung, Verantwortliche und Kontakt (TD-15).
2. Werte der beiden Opt-in-Schritte und ob Audit-Zeilen überhaupt anonymisiert werden dürfen (EP-48 `add-admin-audit-log` will das Protokoll unveränderlich halten).
3. `session_hash` ist ungesalzen; Salzen oder Entfernen würde die Suche in `upsell_dismissals` ändern.
4. Aufbewahrung und Löschung von Aufnahmen auf dem Gerät und von weitergegebenen Feldaufnahmen.
5. Prüfung der Zeilen für Gerät, Feld, Labor und Sicherungen durch Menschen (nicht maschinell geprüft).
