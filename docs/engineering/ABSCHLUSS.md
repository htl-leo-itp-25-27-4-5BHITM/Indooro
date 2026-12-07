# Indooro: Abschlussbericht des Engineering-Programms

Stand: 7. Dezember 2026. Für Erik und das Team, ohne Vorwissen über die letzten Tage.

Dieser Bericht erklärt, was in den letzten Tagen an Indooro gebaut wurde, wozu es dient, wie man es benutzt und was noch fehlt. Alle Bilder stammen aus echten Läufen des Stands, der auf `main` geht (Pull Request #611, bereits auf `main`; die Bilder von Karte, Suche, Route, Tour, Layout-Editor und Produkten zeigen schon den Stand von #614 mit den Fehlerbehebungen), mit dem ausgedachten Beispielmarkt **DEMO-MITTE**. Es sind keine echten Kundendaten und keine Zugangsdaten zu sehen. Wo etwas nur simuliert oder noch nicht geprüft ist, steht das ausdrücklich dabei.

## 0. LeoCloud ausrollen (Erik, etwa 15 Minuten)

Das ist der erste Schritt nach der Rückkehr. Der neue Stand liegt auf `main`, läuft aber noch **nicht** auf LeoCloud: Dort läuft das Image `308cd08` vom 18. November. Ein Merge auf `main` baut nur ein neues Image (Tags `<commit>` und `latest`); der Cluster nutzt einen festen Tag und zieht nichts selbst nach. Erst der Befehl in Schritt 6 schaltet um.

> **Vorher nötig (Stand 7. Dezember, 19:30):** Auf `main` liegt mit #611 (`7ac5320`) der neue Stand, aber **ohne Image**: Die automatische Squash-Nachricht enthielt alte „[skip ci]“-Zeilen, deshalb lief auf `main` keine CI. Das Image entsteht erst mit dem Merge von #614 (Aufgabe 0 in Abschnitt 7). `TAG` ist dann der kurze Hash dieses Merge-Commits (`git rev-parse --short=7 origin/main`). Ausführen im Repo-Ordner auf dem Mac mit LeoCloud-Zugang (`kubectl config current-context` zeigt `leocloud`). In keinem Schritt werden Passwörter eingegeben oder angezeigt.

```bash
NS=student-it220209
IMG=ghcr.io/htl-leo-itp-25-27-4-5bhitm/indooro-backend-v2
BASE=https://it220209.cloud.htl-leonding.ac.at
TAG=<TAG>
```

1. **Tag prüfen.** `git fetch origin && git rev-parse --short=7 origin/main` muss `<TAG>` ausgeben, und `docker manifest inspect $IMG:$TAG >/dev/null && echo "Image vorhanden"` muss „Image vorhanden“ zeigen. Fehlt das Image, ist die CI auf `main` noch nicht fertig: warten.
2. **Datenbank-Stand lesen.**
   `kubectl -n $NS exec deploy/postgres -- sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -At -c "select max(version) from flyway_schema_history where success"'`
   Erwartet: `20`. Zeigt es eine höhere Zahl, war schon jemand anderes am Werk: stoppen und klären.
3. **Datenmenge notieren.** Derselbe Befehl mit `-c "select count(*) from stores" -c "select count(*) from beacons" -c "select count(*) from layout_versions" -c "select count(*) from audit_logs"`. Die Zahlen nach dem Rollout müssen gleich oder größer sein.
4. **Backup.** `python3 scripts/ops/backup_postgres.py --namespace $NS` schreibt `backups/<Zeit>.dump` (Custom-Format von `pg_dump`) und prüft die Dateikennung selbst. Dazu `python3 scripts/ops/export_products.py --base-url $BASE` (Produkte liegen im Suchindex OpenSearch, nicht in Postgres; diese Datei sichert sie). Erfolg: Exit-Code 0, Datei größer als 0 Byte.
5. **Backup prüfen.** `docker run --rm -v "$PWD/backups:/b" postgres:16-alpine pg_restore --list /b/<Datei>.dump | grep -c TABLE` muss eine Zahl über 20 ausgeben (die Tabellen der Datenbank). Danach die Datei zusätzlich außerhalb des Laptops ablegen.
6. **Rollback-Punkt notieren und umschalten.**
   `kubectl -n $NS get deployment indooro-backend -o jsonpath='{.spec.template.spec.containers[0].image}{"\n"}'` (zeigt `…:308cd08`), dann
   `kubectl -n $NS set image deployment/indooro-backend indooro-backend=$IMG:$TAG` und
   `kubectl -n $NS rollout status deployment/indooro-backend --timeout=300s`. Erfolg: „successfully rolled out“. Der Pod braucht etwa eine Minute.
7. **Migrationen beobachten.** `kubectl -n $NS logs deployment/indooro-backend --tail=300 | grep -i -E "flyway|migrat|error"`. Erwartet: „Successfully applied 6 migrations … now at version v28“ (V21, V22, V25, V26, V27, V28) und kein ERROR. Schritt 2 noch einmal: jetzt `28`.
8. **Smoke-Check.**
   `curl -s -o /dev/null -w "%{http_code}\n" $BASE/q/health/live` → `200`;
   `curl -s -o /dev/null -w "%{http_code}\n" $BASE/admin/next/` → `302` (Weiterleitung zum Login);
   `python3 scripts/ops/pilot_smoke.py $BASE <storeId> milch` → Exit 0 (die `storeId` steht in der Admin-Seite „Pilot-Bereitschaft“).
   Im Browser: Admin anmelden, Stores öffnen (ein Markt ist sichtbar), Abmelden. `$BASE/showcase/` öffnen: das „g“ in „Auf direktem Weg.“ ist ganz zu sehen.
9. **Keycloak-Rollen.** In der Keycloak-Verwaltung, Realm `indooro`, die Realm-Rollen `store-editor` und `store-viewer` anlegen (neu in diesem Stand, ein bestehender Realm übernimmt sie nicht von selbst).
10. **Protokoll.** Tag in `k8s/backend.yaml` auf `$TAG` setzen (kleiner PR) und eine Zeile in `docs/pilot-readiness/operations/RELEASES.md` (Datum, Tag, Backup-Datei, Smoke-Ergebnis).

**Wenn etwas schiefgeht (Schritt 6 bis 8 rot):** Zuerst Logs sichern (`kubectl -n $NS logs deployment/indooro-backend --tail=500 > backups/incident.log`), dann zurück:
`kubectl -n $NS set image deployment/indooro-backend indooro-backend=$IMG:308cd08` und `kubectl -n $NS rollout status deployment/indooro-backend --timeout=300s`. Die neuen Migrationen fügen nur Tabellen, Spalten und Prüfregeln hinzu; das alte Image läuft darauf weiter. Nur wenn Daten beschädigt sind: Backup aus Schritt 4 nach `docs/pilot-readiness/operations/BACKUP_RESTORE.md` zurückspielen.

Warum das nicht schon passiert ist: Die Sicherheitsprüfung des ausführenden KI-Agenten hat jeden Zugriff auf die Produktiv-Datenbank abgelehnt, auch Schritt 2 und das Backup. Das ist so gewollt; ohne Backup wird nicht ausgerollt.

## Begriffe, die immer wieder vorkommen

- **Admin-UI**: die Webseite für Marktleitung und Team. Damit pflegt man Märkte, Grundrisse, Produkte und Beacons.
- **App**: die iPhone-App für Kundinnen und Kunden. Sie sucht Produkte und führt zum Regal.
- **Backend**: der Server. Er speichert alle Daten und versorgt Admin-UI und App.
- **Beacon**: ein kleiner Bluetooth-Sender, der im Markt hängt. Die App hört die Beacons und schätzt daraus, wo sie ist.
- **Positionierung**: die Rechnung „wo bin ich im Markt?“ aus den Beacon-Signalen.
- **Freigabe**: Ein Markt erscheint erst in der App, wenn jemand ihn in der Admin-UI „für Kunden freigibt“.
- **`main`**: der Hauptstand des Codes. Aus `main` baut die CI (die automatische Prüf- und Bauanlage auf GitHub) das Server-Abbild für LeoCloud.
- **`eng/integration`**: der Sammelstand, auf dem in den letzten Tagen alle Änderungen zusammengeführt und geprüft wurden.
- **LeoCloud**: der Kubernetes-Server der Schule, auf dem Backend und Admin-UI für alle erreichbar laufen.
- **OpenSpec-Change**: eine kleine, schriftliche Planung einer Änderung (Warum, Was, Aufgabenliste). Jede Arbeit der letzten Tage hatte so eine Planung.
- **Simulation**: eine Rechnung am Computer, die echte Signale nachahmt. Sie zeigt, welches Verfahren besser ist, aber nicht, wie genau Indooro im echten Markt ist.

## 1. Was Indooro jetzt kann, was vorher nicht ging

Vorher (Stand `main` bis Ende November) gab es eine App mit Karte und Suche und eine Admin-Seite, mit der man Märkte und Grundrisse anlegen konnte. Vieles musste man von Hand in der Datenbank richten, und niemand konnte prüfen, ob ein Markt wirklich „fertig“ für Kunden ist.

Jetzt geht Folgendes, und es wurde heute auf diesem Mac durchgespielt (Admin im Browser, App im iPhone-Simulator, beide gegen dasselbe lokale Backend):

1. **Ein Markt geht kontrolliert online.** Eine Checkliste im Admin zeigt, was fehlt (Grundriss, Eingang, Beacons, Produkte mit Regal). Erst wenn jemand „Für Kunden freigeben“ drückt, sieht die App den Markt. Vorher sah die App jeden Markt, auch halbfertige.
2. **Grundrisse lassen sich ordentlich bearbeiten.** Mehrfachauswahl, Vorlagen, Rückgängig/Wiederholen, automatisches Zwischenspeichern, Hintergrundbild (z. B. ein eingescannter Plan) zum Nachzeichnen, und eine **Routenvorschau**, die schon im Editor zeigt, ob jedes Regal vom Eingang aus erreichbar ist.
3. **Entwürfe und Veröffentlichung sind getrennt.** Man arbeitet an einem Entwurf; die App sieht erst die veröffentlichte Version. Ältere Versionen bleiben nachvollziehbar.
4. **Produkte kommen per Import.** CSV-Import und Import aus dem Belegplan-PDF, mit Bericht „was wurde gelesen, was ignoriert“. Produkte haben eine stabile Nummer, Verfügbarkeit und können umgezogen werden.
5. **Beacons per Liste importieren** und ihre Platzierung im Plan prüfen lassen.
6. **Rollen.** Neben Admin, Regionalleitung und Marktleitung gibt es „Markt bearbeiten“ und „Markt nur ansehen“. Der Server prüft die Rechte; die Admin-UI zeigt nur, was die Rolle darf.
7. **Änderungsprotokoll.** Jede Änderung im Admin wird festgehalten (wer, wann, was). Das Protokoll kann nicht nachträglich geändert werden.
8. **Angebote.** Marktleitung kann Angebote pflegen; die App kann ein Angebot als Zwischenstopp in die Route nehmen.
9. **Die App führt zum Produkt.** Suche (auch zusammengesetzte Wörter wie „Erdbeerjoghurt“), Produktkarte mit Regal, Boden und Preis, Route ab Eingang, „Route starten“ mit Richtungspfeil und Restweg, Einkaufsliste und Einkaufstour mit mehreren Stopps.
10. **Positionierung vorbereitet, aber nicht umgeschaltet.** Die App hat jetzt eine Schnittstelle, über die verschiedene Rechenverfahren austauschbar sind. Das bisherige Verfahren (Trilateration) bleibt eingeschaltet. Ein neues Verfahren (Bayes-Gitter) ist in Debug-Builds wählbar, damit man am Messtag vergleichen kann (Abschnitt 8).
11. **Werkzeuge für das Team.** Ein lokaler Entwicklungs-Stack mit einem Befehl, Beispieldaten auf Knopfdruck, ein Simulationslabor für Beacon-Signale, ein Positionierungs-Labor zum Auswerten von Aufnahmen, und viele automatische Tests.

## 2. Rundgang in der Reihenfolge der Benutzung

Die Admin-Bilder zeigen die Admin-UI des Release-Stands im Browser, angemeldet über den Test-Login der Projekt-Testumgebung (keine echten Zugangsdaten). Die App-Bilder zeigen die App im iPhone-Simulator gegen das lokale Backend.

### 2.1 Admin: Überblick und Märkte

<figure><img src="abschluss-bilder/admin-01-dashboard.png" alt="Dashboard"><figcaption>Dashboard</figcaption></figure>

**Was man sieht:** Kennzahlen (Regionen, Märkte, freie Beacons, offene Layouts), die nächsten Einrichtungsschritte und die letzten Änderungen.

**Wozu:** Auf einen Blick sehen, wo Arbeit offen ist.

**So geht's:** Nach der Anmeldung erscheint das Dashboard. Links die Arbeitsbereiche.

<figure><img src="abschluss-bilder/admin-02-stores.png" alt="Liste der Märkte"><figcaption>Liste der Märkte</figcaption></figure>

### 2.2 Admin: Markt einrichten und freigeben

<figure><img src="abschluss-bilder/admin-03-store-detail.png" alt="Markt-Detail mit Checkliste, Freigabe, Beacons, Versionen und Verlauf"><figcaption>Markt-Detail mit Checkliste, Freigabe, Beacons, Versionen und Verlauf</figcaption></figure>

**Was man sieht:** Die Einrichtungs-Checkliste (hier 6 von 7 erledigt), den Bereich „Kundenansicht“ mit Freigabe (hier „Freigegeben“ und „Freigabe zurücknehmen“), Stammdaten, zugeordnete Beacons, Layout-Versionen und den Änderungsverlauf.

**Wozu:** Ein Markt ist erst für Kunden sichtbar, wenn ihn jemand bewusst freigibt. Die Checkliste sagt, was dafür noch fehlt.

**So geht's:** Stores → Markt anklicken → Punkte der Checkliste abarbeiten → „Für Kunden freigeben“ (nur Admin) → bestätigen.

**Rollen:** Eine Marktleitung sieht denselben Bildschirm mit dem Hinweis „Nur ein Administrator kann einen Markt freigeben“; die Rolle „nur ansehen“ sieht keine Bearbeiten-Knöpfe.

<div class="shots"><figure><img src="abschluss-bilder/admin-13-store-detail-store-manager.png" alt="Ansicht als Marktleitung"><figcaption>Ansicht als Marktleitung</figcaption></figure><figure><img src="abschluss-bilder/admin-14-store-detail-store-viewer.png" alt="Ansicht als „nur ansehen“"><figcaption>Ansicht als „nur ansehen“</figcaption></figure></div>

### 2.3 Admin: Grundriss zeichnen und Route prüfen

<figure><img src="abschluss-bilder/admin-04-layout-editor.png" alt="Layout-Editor mit Regalen, Eingang und Beacons"><figcaption>Layout-Editor mit Regalen, Eingang und Beacons</figcaption></figure>

**Was man sieht:** Den Plan des Markts im Raster: Regale (blau), Beacons (rote Punkte), Eingang (links). Links Werkzeuge, Vorlagen (kleiner, mittlerer, großer Laden) und Regalreihen; rechts Eigenschaften und die Prüfung.

**Wozu:** Der Plan ist die Grundlage für Karte und Route in der App. Mehrfachauswahl, Vorlagen, Rückgängig (⌘Z) und automatisches Speichern sparen Zeit; ein eingescannter Grundriss kann als Hintergrund dienen („Grundriss importieren“).

**So geht's:** Element aus den Werkzeugen ziehen oder Vorlage wählen, Eigenschaften rechts setzen, „Entwurf speichern“, dann „Veröffentlichen“. Erst die veröffentlichte Version sieht die App.

**Bekannter Fehler:** Im Editor werden lange Regalnamen auf der Zeichenfläche weiter gekürzt („Joghurt und Dess…“), ein Beacon-Punkt liegt auf „Tiefkuehl“. Die Prüfung im Editor prüft den Plan, nicht die Produkte; Produkte ohne Regal zeigt die Bereitschaft.

<figure><img src="abschluss-bilder/admin-05-layout-editor-route-preview.png" alt="Vorschau, Versionen und Veröffentlichungen"><figcaption>Vorschau, Versionen und Veröffentlichungen</figcaption></figure>

**Routenvorschau:** Unter „Vorschau & Versionen“ zeigt der Editor die öffentliche Version, alle Versionen und Veröffentlichungen. Die Routenvorschau im Editor berechnet Wege vom Eingang zu jedem Regal und meldet unerreichbare Regale.

### 2.4 Admin: Produkte

<figure><img src="abschluss-bilder/admin-06-products.png" alt="Produkte eines Markts mit Regalposition"><figcaption>Produkte eines Markts mit Regalposition</figcaption></figure>

**Was man sieht:** Die Produkte des gewählten Markts mit Regalposition (z. B. 520/2/2/1 = Regal, Boden, Position) und Routing-Status.

**Wozu:** Die App kann nur zu Produkten führen, die ein Regal haben.

**So geht's:** Produkte → Markt wählen → einzeln bearbeiten oder importieren.

Produkte, deren Layout-Code kein Regal im aktiven Layout trifft, stehen als „Nicht routbar“ (hier Roggenbrot und Rotwein), seit #609.

**Bekannter Fehler:** Die Preisspalte ist schmal, das „€“ rutscht in eine zweite Zeile; die Aktionsknöpfe stehen untereinander.

<figure><img src="abschluss-bilder/admin-07-product-import-panel.png" alt="Produktimport aus Belegplan-PDF oder CSV"><figcaption>Produktimport aus Belegplan-PDF oder CSV</figcaption></figure>

**Import:** Belegplan-PDF und Preisliste hochladen; der Bericht zeigt, was gelesen und was ignoriert wurde, bevor etwas gespeichert wird.

### 2.5 Admin: Beacons

<figure><img src="abschluss-bilder/admin-08-beacons.png" alt="Beacon-Inventar"><figcaption>Beacon-Inventar</figcaption></figure>

**Was man sieht:** Alle Beacons mit Kennung, Zuordnung zum Markt, Filter und Sammelzuweisung.

**Wozu:** Die App kennt nur Beacons, die hier eingetragen und einem Markt zugeordnet sind.

**So geht's:** Beacons → „Importieren“ (CSV mit Code, UUID, Major, Minor) oder einzeln anlegen → Markt zuweisen → im Layout-Editor platzieren.

<figure><img src="abschluss-bilder/admin-09-beacon-import-panel.png" alt="Beacon-Import per CSV"><figcaption>Beacon-Import per CSV</figcaption></figure>

### 2.6 Admin: Bereitschaft, Änderungsprotokoll, Angebote

<figure><img src="abschluss-bilder/admin-10-readiness.png" alt="Pilot-Bereitschaft mit Befunden"><figcaption>Pilot-Bereitschaft mit Befunden</figcaption></figure>

**Was man sieht:** „Nicht bereit“ mit 2 blockierenden Befunden (hier: zwei Produkte ohne Regal) und 2 Warnungen.

**Wozu:** Eine ehrliche Liste, was vor dem Einsatz im Markt noch fehlt.

<figure><img src="abschluss-bilder/admin-11-audit-log.png" alt="Änderungsprotokoll"><figcaption>Änderungsprotokoll</figcaption></figure>

**Änderungsprotokoll:** Jede Änderung (wer, wann, was, vorher/nachher), filterbar. Einträge können nicht verändert oder gelöscht werden.

<figure><img src="abschluss-bilder/admin-12-offers.png" alt="Angebote eines Markts (noch leer)"><figcaption>Angebote eines Markts (noch leer)</figcaption></figure>

**Angebote:** Marktleitung legt Angebote mit Zeitraum an; die App kann sie als Zwischenstopp anzeigen. In den Demodaten gibt es noch keine Angebote.


### 2.7 App: Start und Markt wählen

<div class="shots"><img src="abschluss-bilder/app-01-start.png" alt="Startseite"><img src="abschluss-bilder/app-02-filialen.png" alt="Filialliste"></div>

**Was man sieht:** Links die Startseite mit Einkaufsliste und Zugang zur Karte. Rechts die Filialliste auf einer Straßenkarte; hier gibt es genau einen freigegebenen Markt, „Demo Markt Mitte“.

**Wozu:** Die Kundin wählt ihren Markt. Nur freigegebene Märkte erscheinen; halbfertige bleiben unsichtbar.

**So geht's:** Unten „Karte“ antippen, dann die Karte des Markts unten antippen.

### 2.8 App: Marktkarte

<div class="shots"><img src="abschluss-bilder/app-03-filialkarte.png" alt="Marktkarte"></div>

**Was man sieht:** Den Grundriss aus dem Admin: Regale mit vollem Namen, Eingang (links, „Eingang“) und Beacons (kleine graue Funksymbole unter den Regalen). Oben „Position ungenau“: Im Simulator gibt es keine Beacons, daher keine automatische Position.

**Wozu:** Orientierung im Markt; Grundlage für Suche und Route.

**So geht's:** „Produkt suchen“ antippen, oder auf die Karte tippen, um ein Ziel zu setzen. „Ich bin hier“ und „QR-Code scannen“ setzen die eigene Position, wenn die Beacons nicht reichen.

Früher verdeckten Beacon-Beschriftungen die Regalnamen; das ist seit #613 behoben.

### 2.9 App: Produkt suchen und Route

<div class="shots"><img src="abschluss-bilder/app-04-suche.png" alt="Suche"><img src="abschluss-bilder/app-05-produkt-route.png" alt="Produktkarte mit Route"></div>

**Was man sieht:** Links die Suche nach „Vanillepudding“ mit Treffer, Regalname und Preis. Rechts die Produktkarte: Regal „Joghurt und Desserts“, „2. Boden von unten · Position 1“, Preis € 0,79, und auf der Karte die blaue Route vom Eingang zum Regal.

**Wozu:** Das Kernversprechen von Indooro: finden, wo ein Produkt liegt, und hinkommen.

**So geht's:** Begriff eintippen, Treffer antippen. „Einplanen“ legt das Produkt auf die Einkaufsliste.

### 2.10 App: Route starten

<div class="shots"><img src="abschluss-bilder/app-06-route-gestartet.png" alt="Route gestartet"></div>

**Was man sieht:** Nach „Route starten“: Pfeil, „Weg zu Joghurt und Desserts“, „Noch ca. 12 m“; der Knopf heißt jetzt „Route beenden“.

**Wozu:** Sichtbare Führung statt nur einer Linie auf der Karte. (Vor heute hatte der Knopf keine sichtbare Wirkung; behoben in #603.)

**So geht's:** „Route starten“ antippen, gehen, am Ziel „Route beenden“.

Die Karte bleibt dabei groß; bis #613 schrumpfte sie während der Führung.

### 2.11 App: Einkaufsliste und Tour

<div class="shots"><img src="abschluss-bilder/app-07-einkaufsliste.png" alt="Einkaufsliste"><img src="abschluss-bilder/app-08-tour.png" alt="Einkaufstour"></div>

**Was man sieht:** Links die Einkaufsliste mit Vanillepudding, Kategorie und Preis. Rechts die Tour: Stopp 1 auf der Karte, „Joghurt und Desserts · Vanillepudding“, Knöpfe „Erledigt“ und „Überspringen“, „1 Stopp · 1 offen“.

**Wozu:** Mehrere Produkte in einer sinnvollen Reihenfolge abholen.

**So geht's:** Im Tab „Einkaufen“ „Tour starten“; die App öffnet direkt die Marktkarte mit Stopp 1. Dann Stopp für Stopp „Erledigt“.

## 3. Was im Hintergrund neu ist

Diese Teile sieht man nicht direkt, sie machen das System aber verlässlicher.

| Bereich | Was | Wozu |
|---|---|---|
| Backend | Einheitliche Fehlermeldungen (ein festes Format für alle Fehler) | Admin-UI und App können Fehler verständlich anzeigen statt „Fehler 500“. |
| Backend | Datenbank-Migrationen V21 bis V28 (neue Tabellen für Importe, Veröffentlichungen, Angebote, Rollen, Änderungsprotokoll) | Die Datenbank wächst kontrolliert mit; bestehende Daten bleiben erhalten. |
| Backend | Suche über OpenSearch mit Wortzerlegung und Satzzeichen-Bereinigung | „Erdbeerjoghurt,“ findet auch „Erdbeer Joghurt“. Ein Fehler, bei dem die App wegen Großbuchstaben in der Markt-ID gar nichts fand, ist behoben. |
| Backend | Datenschutz: Aufbewahrungsfristen, Anonymisierung im Änderungsprotokoll | Personenbezogene Daten werden nicht ewig gespeichert. |
| Backend | Messwerte und Anfrage-IDs im Log | Fehler auf LeoCloud lassen sich einer Anfrage zuordnen. |
| App-Kern | Navigationskern als eigenes Swift-Paket, auch unter Linux testbar | Die Navigationslogik läuft in der CI bei jedem Pull Request durch über tausend Tests. |
| App-Kern | Positionierungs-Schnittstelle, „Golden Traces“ (fest gespeicherte Referenzläufe) | Jede Änderung muss beweisen, dass das bisherige Verhalten Bit für Bit gleich bleibt. |
| Labore | Simulationslabor (`tools/sim-lab`), Positionierungs-Labor (`tools/beacon-lab`), Aufnahmeformat mit Herkunftsangabe | Verfahren vergleichen, bevor man misst; echte Aufnahmen auswerten. Jede Zahl trägt ihre Herkunft (gemessen oder simuliert). |
| Qualität | CI-Prüfungen für Admin-UI (Browser-Tests, Barrierefreiheit, Bildvergleiche), Backend (mit echter Postgres-Datenbank), App-Kern, API-Vertrag | Fehler fallen vor dem Zusammenführen auf, nicht beim Kunden. |
| Entwicklung | `scripts/dev/stack.sh` startet Datenbank, Anmeldedienst und Suche lokal; Beispielmarkt per `seed` | Neue Teammitglieder haben in Minuten eine lauffähige Umgebung. |

## 4. Was man heute schon verwenden kann und was nicht

**Heute verwendbar (geprüft):**

- Markt anlegen, Grundriss zeichnen, Eingang und Regale setzen, Routenvorschau, veröffentlichen.
- Produkte importieren oder einzeln anlegen, Regal zuordnen, Verfügbarkeit setzen.
- Beacons anlegen oder per Liste importieren, im Plan platzieren.
- Bereitschafts-Checkliste lesen und Markt für Kunden freigeben.
- In der App: Markt wählen, Produkt suchen, Route sehen, „Route starten“, Einkaufsliste, Einkaufstour.
- Rollen und Änderungsprotokoll im Admin.

**Noch nicht verwendbar oder nur eingeschränkt:**

- **Automatische Ortung im Markt** ist nicht mit echten Beacons geprüft. Im Simulator wurde die Position von Hand gesetzt. Ob die App im echten Markt den richtigen Gang trifft, zeigt erst der Messtag.
- Das neue Positionierungsverfahren ist **nicht eingeschaltet** (nur im Debug-Menü wählbar).
- Offline-Nutzung (Marktpaket auf dem Telefon) ist im Code vorhanden, die automatische Erkennung „ich bin offline in Markt X“ wurde aber nicht fertig verdrahtet und ist deshalb nicht dabei.
- Einige Darstellungsfehler in der App, siehe Abschnitt 6.

## 5. Was nur simuliert oder ungeprüft ist

| Aussage | Herkunft | Was fehlt |
|---|---|---|
| Das Bayes-Gitter-Verfahren hat einen etwa 2,6- bis 3,4-mal kleineren Medianfehler als die bisherige Trilateration und 44 bis 70 % weniger „falscher Gang“. | **Simulation** (`docs/engineering/SPRINT-BEACON-RESULTS.md`, Befund 3) | Echte Begehung im Testraum. |
| Auch im besten Fall steht die Position 5 bis 15 % der Zeit im falschen Gang. | **Simulation** | Echte Begehung. |
| RSSI (Signalstärke) schwankt stark; Telefonmodelle unterscheiden sich um bis zu 19 dB. | Öffentlicher Datensatz (UJI), andere Hardware | Messung mit unseren Beacons und iPhones. |
| Die Auswertekette Aufnahme → Labor funktioniert. | Heute mit einer **synthetischen Beispielaufnahme** durchgespielt (Median 2,41 m in dieser Beispieldatei, **keine Messung**) | Echte Aufnahme vom Messtag. |
| App-Tests unter iOS (`xcodebuild test`) | Laufen in der CI auf GitHub-macOS-Rechnern grün. Auf diesem Mac startet `xcodebuild test` keinen einzigen Test (Fehler „DTServiceHubClient failed to bless service hub“). Bauen (`xcodebuild build`) geht. | Ursache liegt im Xcode/macOS dieses Rechners, nicht im Projekt. |
| Zwei weitere Positionierungs-Verbesserungen (Ausreißer-Filter, Kartenabgleich) | Eigene Tests erfüllen ihr Abnahmekriterium nicht | Pull Requests #497 und #512 wurden deshalb geschlossen, nicht gemergt. |

## 6. Bekannte Fehler und offene Punkte im Bild

Gefunden beim Rundgang heute. Diese Mängel sind am selben Tag behoben worden (#609 Admin, #613 App) und im Simulator bzw. Browser nachgeprüft; die Bilder in Abschnitt 2 zeigen schon den behobenen Stand:

- App: Beacon-Beschriftungen überdeckten Regalnamen, Regalschrift sehr klein.
- App: Die Trefferkarte der Suche war unten abgeschnitten.
- App: Nach „Route starten“ wurde die Karte sehr klein.
- App: „Tour starten“ führte zuerst in die Filialliste statt direkt in den Markt.
- App: Im Tab „Planung“ war oben eine große leere Fläche.
- Admin: Bedienelemente der Routenvorschau und das Feld „Notiz zur Veröffentlichung“ waren ungestylt; Produkte ohne Regal standen als „Routbar“; die Produkttabelle war bei 1512 px zu breit.

Noch offen:

- App: Der Stopp-Marker der Tour liegt auf dem Regalnamen „Joghurt und Desserts“ (nur optisch).
- Admin: Im Layout-Editor werden lange Regalnamen auf der Zeichenfläche gekürzt, ein Beacon-Punkt liegt auf einem Regalnamen.
- Admin: In der Produkttabelle rutscht das „€“ in eine zweite Zeile, die Aktionsknöpfe stehen untereinander.
- Admin: Der Filter „Routing-Status“ prüft weiter nur das Zahlenformat des Layout-Codes; die Spalte selbst zeigt das richtige Ergebnis.
- Admin: Der Browsertest `page-states.spec.ts` galt als instabil; in 1036 lokalen Wiederholungen und 120 CI-Läufen trat kein Fehler auf. Keine Änderung, weil keine Ursache gefunden wurde.

## 7. Was Erik und das Team noch selbst tun müssen

Nach Wichtigkeit. Zeiten sind Schätzungen.

| # | Aufgabe | Wer | Zeit | Warum nur ihr |
|---|---|---|---|---|
| 0 | **#614 nach `main` bringen.** Der Check `test-inventory` scheitert: Ein Test verlangt mindestens 6 eigene Commits der Positionierungs-Studie, auf `main` sind sie seit dem Squash-Merge #611 in einem Commit zusammengefasst. Vorschlag liegt fertig im Worktree `.claude/worktrees/wrelease2` als Commit `bb22bbe3` (Test überspringt bei zusammengefasster Historie, auf `eng/integration` prüft er weiter). Entscheiden, dann `git -C .claude/worktrees/wrelease2 push`, CI abwarten, mit eigener Nachricht mergen: `gh pr merge 614 --squash --subject "Engineering Program: release 2 to main (#614)" --body "Admin and app walk fixes, positioning options."`. Danach prüfen, dass auf `main` ein Lauf „CI“ startet und das Image baut. | Erik | 15 min | Die Sicherheitsprüfung dieses Agenten hat den Push abgelehnt, weil er eine CI-Prüfung abschwächt. Das ist eine Entscheidung für Menschen. |
| 1 | **LeoCloud ausrollen** nach Abschnitt 9.3 (Backup, Image setzen, Smoke-Check). | Erik | 30 min | Die Sicherheitsprüfung dieses Agenten hat jeden Zugriff auf die Produktiv-Datenbank abgelehnt (auch nur lesend). Das ist richtig so; es braucht einen Menschen mit LeoCloud-Zugang. |
| 2 | **Keycloak auf LeoCloud: Rollen `store-editor` und `store-viewer` anlegen** (Realm `indooro`, Realm-Rollen). Steht in `k8s/keycloak-realm-prod.json`, ein bestehender Realm übernimmt neue Rollen aber nicht von selbst. | Erik | 5 min | Admin-Zugang zu Keycloak. |
| 3 | **Messtag am Mittwoch** nach Abschnitt 8. | Team | 2–3 h | Echte Beacons, echtes iPhone. |
| 4 | Debug-App für den Messtag auf das Mess-iPhone installieren (Xcode, Debug-Build). | Erik | 20 min | Gerät und Signatur. |
| 5 | Nach dem Messtag: Auswertung laufen lassen (Abschnitt 8, Schritt 5) und entscheiden, ob das neue Verfahren Standard wird. Regel: nur bei Ergebnis „BESSER“. | Team | 1 h | Entscheidung auf echter Messung. |
| 6 | Gerätevergleich alt/neu für die Positionierungs-Schnittstelle (offene Aufgabe aus #599) | Team | im Messtag enthalten | Echtes Gerät. |
| 7 | Offene Menschen-Aufgaben in `docs/engineering/routine/HUMAN-TODO.md` nach und nach abarbeiten (244 Einträge, davon 97 macOS/Xcode-Läufe, 11 Geräteläufe, 15 Docker-Läufe, 121 Team-Entscheidungen oder Sichtprüfungen). Viele sind klein. | Team | laufend | Gerät, Messung oder Urteil eines Menschen. |
| 8 | Passwörter rotieren, wie in `docs/RUNBOOK.md` 1.1 beschrieben (alte Demo-Zugangsdaten liegen in der Git-Historie). | Erik | 30 min | Zugang zu Keycloak und Kubernetes-Secrets. |

## 8. So messt ihr am Mittwoch

Stand 2026-12-07. Ziel: mit einem iPhone feste Wege im Testraum gehen, die App schreibt Messdaten auf, danach vergleicht ein Programm alte und neue Positionsberechnung. Ausführlich (Raum, Beacons ablesen, Marker-Blätter): `docs/pilot-readiness/hardware/MESSTAG.md` und `MESSTAG_CHECKLISTE.md`. Diese beiden Dateien liegen **noch nicht** auf `main`, sondern nur im Branch `docs/messtag` (PR #223).

**Wichtig vorab: welche App?** Aufnehmen kann nur eine **Debug-App** (Xcode-Build auf das iPhone). Die normale App und TestFlight haben keinen Recorder. Auf `main` gibt es den Recorder schon (Einstellungen, Abschnitt „Debug“). Folgendes gibt es **nur im Build von PR #226** (`feat/messtag-debug-build`, noch nicht gemerged): Rolle „Exploration“, Schnellwahl-Knöpfe M1 bis M8 in den Einstellungen, Schattenmodus (alt und neu parallel aufnehmen), Liste „Beacons live“ (alle gehörten Beacons mit Major/Minor/RSSI), Export-Hinweis in der App. Ohne #226 gilt alles unten, nur ohne diese vier Dinge. Ob der Vergleich alt gegen neu ohne Schattenmodus aussagekräftig ist, wurde hier nicht geprüft; `evaluate_field_day.sh` spielt die Aufnahme nachträglich durch die Strategien.

### 1. Mitbringen

- iPhone mit Debug-App (Erik installiert sie vorher), Reserve-iPhone, Powerbank, Kabel
- 4 Beacons hängen im Raum, dazu Ersatzbatterien
- Marker-Blätter gedruckt (`marker/MARKER_SPAR-Leonding-002.html`, nur im Branch #223), Malerkrepp, Schere
- Maßband (mindestens 10 m), Laufblatt, 2 Stifte, Stoppuhr (zweites Handy)
- Laptop mit Eriks Repo (für Abschnitt 5 nach dem Messen; im Raum nicht nötig)

### 2. Am Tag vorher

- Raum und Klebeband-Erlaubnis bei der Lehrkraft klären.
- Beacon-Werte im Backend prüfen (Erik): `scripts/field/check_testroom_beacons.sh`, Exit 0 heißt keine Blocker.
- Debug-App installiert und einmal gestartet; iPhone zu mindestens 90 % laden.
- iPhone einstellen: Bluetooth an, Ortungsdienste für Indooro „Beim Verwenden“, Bewegung und Fitness erlaubt, Automatische Sperre „Nie“, Nicht stören an, Flugmodus aus.
- Probeaufnahme zu Hause (Abschnitt 3, wird nicht ausgewertet).

### 3. Aufnehmen in der App

Menüpfad: Zahnrad (Einstellungen) → Abschnitt **Debug**. Fehlt der Abschnitt, ist es keine Debug-App: stoppen.

Im selben Abschnitt gibt es seit #610 die Auswahl **„Positionierung“** (Standard/Trilateration oder Gitter-Bayes) und den Schalter **„Gangvertrauen (Test)“**. Für die Aufnahmen beides auf Standard lassen: Die Aufnahme speichert die rohen Signale, der Vergleich der Verfahren läuft danach am Laptop über dieselbe Datei. Wer vor Ort zusätzlich Gitter-Bayes live ansehen will, schaltet es nur auf dem Reserve-iPhone um und notiert das.

1. **Szenario**: `S2` (hin und zurück gehen). **Rolle**: `Evaluation` (zählt für die Entscheidung). Beides lässt sich nach dem Start nicht mehr ändern. **Marker**: „keiner“ lassen.
2. Schalter **Messungen aufzeichnen** an, Einstellungen schließen. Oben links auf der Karte steht jetzt das rote **REC · 0 Marker**.
3. iPhone wie beim Einkaufen halten (vor dem Körper, App vorn, nicht in der Tasche).
4. Am Marker M1 stehen und **0,6 Sekunden lang auf die Karte drücken** (langer Druck, an der Stelle des Markers auf der Karte). Es vibriert kurz, der Zähler springt auf 1. Das ist die **Wahrheit** („hier war ich wirklich“). Dasselbe an jedem Marker: M1 bis M8 hin, M8 bis M1 zurück, 15 Drücke. M8 nur einmal.
5. Am Ende letzter Druck an M1, dann **Messungen aufzeichnen** ausschalten. Erst dann wird die Datei sauber geschlossen.
6. Optional während der Aufnahme: **Sync-Marke setzen** (nur für Zeitabgleich, kein Messwert).
7. Nur mit #226-Build: statt Kartendruck die Knöpfe **M1 bis M8** im Abschnitt Debug tippen (schreibt Marker und Wahrheit an die Zellmitte, einmal bei Ankunft und einmal vor dem Weitergehen).

Drei Läufe E1 bis E3 sind Pflicht, E4 nur als Reserve. Marker-Koordinaten, Route und Gehzeit (70 bis 100 s) stehen in `MESSTAG.md` Abschnitt 4 und 5.

### 4. Wahrheit und Datei sichern

- Die Wahrheit sind die langen Drücke. Zwei gleiche Drücke am selben Marker (Ankunft und Abgang) ergeben eine Standzeit.
- Marker vorher mit Maßband einmessen; die Ecke von Beacon `Indooro3` ist (0, 0). Zweite Person misst nach (höchstens 0,3 m Abweichung).
- Die Datei heißt wie der Zeitstempel (`<Zeit>.jsonl`) und liegt auf dem iPhone unter **Dateien → Auf meinem iPhone → Indooro → NavigationRecordings**. Im selben Debug-Abschnitt steht unter dem Schalter eine Liste aller Aufnahmen: Name antippen → Teilen-Blatt → **AirDrop** an den Mac oder „In Dateien sichern“. Alternativ Finder → iPhone → Dateien → Indooro.
- Nur gültige Läufe schicken, dazu Foto vom Laufblatt. Nichts löschen. Ungültig sind zum Beispiel: Absturz, gesperrtes iPhone, weniger als 15 Drücke, Stoppuhr unter 60 s oder über 4 Minuten, Datei mit 0 Byte, Rolle nicht „Evaluation“.

### 5. Am Mac in den Lab laden (Erik oder Team mit Laptop)

Alle Befehle im Repo-Ordner. Dateien in einen Ordner **außerhalb** von Git legen, zum Beispiel `swift/indooro-EinkaeuferFinal/NavigationFixtures/incoming/messtag-2026-12-09/` (von Git ignoriert).

```text
# 1. Layout des Testraums lesend holen
python3 -I scripts/field/fetch_layout.py --store SPAR-Leonding-002 --out layout.json
# 2. Prüfen und anonymisieren (entfernt Marktname und Stopp-Titel)
python3 -I scripts/field/check_recording_anonymized.py lauf1.jsonl
python3 -I scripts/field/anonymize_recording.py lauf1.jsonl lauf1.anon.jsonl
# 3a. Alles in einem Befehl für den ganzen Ordner (braucht Xcode/swift, Bericht auf Deutsch)
scripts/field/evaluate_field_day.sh <ordner-mit-läufen> --store SPAR-Leonding-002
# 3b. Einzelner Lauf, alte Pipeline (indooro-replay, baut beim ersten Mal einige Minuten)
swift run --package-path swift/indooro-EinkaeuferFinal/Packages/IndooroKit indooro-replay lauf1.anon.jsonl --layout layout.json --out out --name lauf1
# 4. Lab ohne Browser (Näherung, nur zum Gegenlesen)
cd tools/beacon-lab && npm ci
npm run cli -- evaluate --recording ../../lauf1.anon.jsonl --layout ../../layout.json --meters-per-unit 1 --confirm-scale "<wie vor Ort mit Maßband geprüft>" --out ergebnis.json
# 5. Lab mit Oberfläche: npm run dev, dann http://127.0.0.1:4317 (Kampagne, Grundriss, Messreihe importieren)
```

Im Lab-Browser: Neue Kampagne → Grundriss aus Indooro-Layout importieren → **Grundriss → Maßstab** bestätigen → Messreihe `.jsonl` importieren (Art Gehversuch, Rolle Evaluation) → Datenqualität prüfen → Vergleichen. **Ohne bestätigten Maßstab zeigt der Lab keine Meter.**

### 6. Was herauskommt und wie man es liest

Kennzahlen je Lauf (Definitionen in `tools/beacon-lab/docs/METRICS.md`), Fehler = Abstand geschätzte Position zu Wahrheit in Metern:

| Zahl | Bedeutung |
| --- | --- |
| Median, P90, P95 | Hälfte / 90 % / 95 % der Schätzungen sind besser als dieser Fehler. P95 braucht mindestens 100 Schätzungen. |
| Anteil ≤ 2 / 3 / 5 m | Wie oft die Schätzung höchstens so weit daneben liegt. |
| Ausfallrate | Anteil ohne Position. Zählt immer mit, wird nie weggelassen. |
| Sprungrate | Wie oft die Position unrealistisch springt. Glättung senkt sie, aber Glättung ist nicht Genauigkeit. |

`evaluate_field_day.sh` schreibt zusätzlich `BERICHT.md` und `KOMMENTAR_195.md` mit dem Ergebnis **BESSER, GLEICHWERTIG, SCHLECHTER, GEMISCHT** oder **EXPLORATIV** (weniger als 3 gültige Läufe). Nur BESSER erlaubt den Vorschlag, die neue Berechnung einzuschalten. Regel: `POSITIONING_DECISION.md`. Echte Messwerte sind nur Aufnahmen mit Herkunft `measured` vom Team-iPhone; die Lab-Kommandozeile ist nur eine Näherung der App-Verfahren, die Entscheidung stützt sich auf `indooro-replay`.

### Beispielaufzeichnung, keine Messung (Probelauf 2026-12-07)

Synthetische Datei `rehearsal-eval-1.jsonl` aus `make_synthetic_recordings.py` (Herkunft `simulated`). Ergebnisse von `indooro-replay`, Strategie `trilateration`: 178 Epochen, 177 mit Referenz, Median 2,41 m, P90 3,18 m, P95 3,43 m, ≤ 3 m 80,2 %, Ausfallrate 0,0 %, Sprungrate 14,1 %. Lab-Kommandozeile (`weighted-centroid`, Näherung): 29 Epochen, Median 0,22 LE, P90 1,44 LE, Ausfallrate 0. Diese Zahlen zeigen nur, dass die Kette läuft.

### 7. Typische Stolpersteine

- Aufnahme nicht ausgeschaltet: Datei unvollständig oder 0 Byte.
- Zu wenige oder keine langen Drücke: „keine Epoche mit Referenz“ (Exit 3), Lauf wiederholen.
- Nicht alle 4 Beacons gehört (Hinweis „Ohne Layout-Treffer: Major-Minor“): nicht messen, Erik anrufen.
- iPhone sperrt sich, App im Hintergrund, Tasche statt Hand: Lauf ungültig.
- Maßstab nicht geprüft: Fehler erscheinen in Layout-Einheiten, nicht Metern.
- Marker „nach Gefühl“ geklebt: Wahrheit falsch, alle Fehler verfälscht.
- Rohdateien nie einchecken; nur anonymisierte weitergeben.
- Unklar: aufschreiben, weitermachen, nichts löschen, Erik fragen.

### 8. Nachweis Importweg (Probelauf, Befehle wirklich ausgeführt)

Scratch-Ordner `/private/tmp/claude-501/s/436764140284/scratchpad/messtag/`:

```text
python3 -I scripts/field/make_synthetic_recordings.py --out-dir <scratch>/probe --layout-out <scratch>/probe/layout.json
python3 -I scripts/field/check_recording_anonymized.py <scratch>/probe/rehearsal-eval-1.jsonl      # Exit 0, 258 Zeilen in Ordnung
python3 -I scripts/field/validate_recording.py <scratch>/probe/rehearsal-eval-1.jsonl              # in Ordnung, 63 s, 240 Messungen
python3 -I scripts/field/anonymize_recording.py <scratch>/probe/rehearsal-eval-1.jsonl <scratch>/out/eval-1.anon.jsonl   # Exit 0
indooro-replay <scratch>/out/eval-1.anon.jsonl --layout <scratch>/probe/layout.json --out <scratch>/out --name eval-1     # Exit 0, 4 Dateien
tsx tools/beacon-lab/src/cli/main.ts evaluate --recording <scratch>/out/eval-1.anon.jsonl --layout <scratch>/probe/layout.json --now 2026-12-07T00:00:00.000Z --out <scratch>/out/lab-eval-1.json   # Exit 0
```

Hinweise: `indooro-replay` lief als bereits gebautes Debug-Binary eines anderen Worktrees (ep05-wiring), nicht über `swift run`, damit im Repo nichts gebaut wird; `tsx` wurde allein im Scratch-Ordner installiert (11 MB) statt `npm ci`. `evaluate_field_day.sh` und der Lab-Browser wurden **nicht** gelaufen (Swift-Build ins Repo bzw. `npm ci` zu groß bei 11 GB freiem Platz).

## 9. Wie man Indooro startet

### 9.1 Lokal auf einem Mac (für Entwicklung und als Ausweich-Demo)

Voraussetzungen: Docker Desktop, JDK 21, Node 20+, Python 3, Xcode (für die App).

```bash
scripts/dev/stack.sh init      # legt .env mit Zufallspasswörtern an (einmalig, nie einchecken)
scripts/dev/stack.sh up        # PostgreSQL, Keycloak, OpenSearch starten
cd admin-ui && npm ci && npm run package:candidate && cd ..   # Admin-UI ins Backend packen
scripts/dev/stack.sh backend   # Backend starten (eigenes Terminal, bleibt offen)
scripts/dev/stack.sh seed      # Beispielmarkt DEMO-MITTE mit Plan, Beacons und Produkten anlegen
```

Adressen:

- Admin-UI: `http://localhost:8080/admin/next/` (unbedingt `localhost`, nicht `127.0.0.1`, sonst lehnt der Anmeldedienst ab). Anmelden mit dem Demo-Admin `indooro-admin`; das Passwort steht in der lokalen `.env` (`KC_DEMO_ADMIN_PASSWORD`).
- Keycloak (Anmeldedienst): `http://127.0.0.1:8180`
- App im Simulator: in Xcode das Schema `MCindooroApp` starten, oder:

```bash
SIMCTL_CHILD_INDOORO_API_BASE_URL=http://localhost:8080/api xcrun simctl launch <Simulator-ID> at.ac.htl.leonding.indooroswift2
```

Nach dem Seed ist DEMO-MITTE noch **nicht freigegeben**. Im Admin: Stores → Demo Markt Mitte → „Für Kunden freigeben“. Erst dann erscheint der Markt in der App.

### 9.2 Auf LeoCloud

- Admin-UI: `https://it220209.cloud.htl-leonding.ac.at/admin/next/`
- Kundenseite: `https://it220209.cloud.htl-leonding.ac.at/customer/`
- Projekt-Schaufenster: `https://it220209.cloud.htl-leonding.ac.at/showcase/`
- Gesundheitsprüfung: `https://it220209.cloud.htl-leonding.ac.at/q/health/live`

Die App spricht in Release-Builds mit LeoCloud; in Debug-Builds mit der Adresse aus `INDOORO_API_BASE_URL`.

### 9.3 Ausrollen auf LeoCloud

Siehe Abschnitt 0 am Anfang dieses Berichts. Ausführlich: `docs/pilot-readiness/operations/RELEASE_RUNBOOK.md`.

## 10. Sprint Review: so zeigt man es

### 10.1 Vorbereitung am Vortag

- **Hauptweg: lokal auf dem Demo-Mac.** Genau so wurde das Drehbuch heute durchgespielt. Am Vortag auf dem Demo-Mac Abschnitt 9.1 komplett durchlaufen (`up`, Admin packen, `backend`, `seed`), DEMO-MITTE freigeben, App einmal im Simulator starten. Am Demotag nur `scripts/dev/stack.sh up` und `scripts/dev/stack.sh backend` starten; die Daten bleiben erhalten.
- **Nach dem Rollout zusätzlich: LeoCloud.** Wenn Abschnitt 0 erledigt ist, denselben Ablauf mit `https://it220209.cloud.htl-leonding.ac.at/admin/next/` zeigen. Dort muss ein Markt mit Plan, Produkten und Beacons angelegt und freigegeben sein (von Hand im Admin; das Seed-Skript ist nur für lokal gedacht). Die App braucht dafür einen Release-Build oder `INDOORO_API_BASE_URL` auf LeoCloud.
- Browser: ein Fenster mit `…/admin/next/` angemeldet als Admin, zweites Fenster ist der Simulator (iPhone 17 Pro o. ä.). Bildschirm auf 1440×900 oder größer, Darstellung hell.
- Test-Produkt für die Suche: **Vanillepudding** (liegt im Regal „Joghurt und Desserts“).
- Einkaufsliste in der App vorher leeren (Einkaufen → „…“), damit der Ablauf sauber beginnt.
- Für Frage 1 (Genauigkeit) diesen Bericht, Abschnitt 5, offen haben.

### 10.2 Ablauf in 10 Minuten

Jeder Schritt wurde heute so durchgespielt; die Bilder stammen aus diesem Durchlauf.

| Min | Was zeigen | Sprechtext (Stichworte) | Bild |
|---|---|---|---|
| 0–1 | Admin: Dashboard | „Indooro hat zwei Seiten: Admin für den Markt, App für Kunden. Hier der Überblick über alle Märkte.“ | admin-01-dashboard.png |
| 1–2 | Admin: Stores → Demo Markt Mitte | „Ein Markt hat eine Checkliste. Erst wenn alles grün ist, geben wir ihn frei. Vorher sieht ihn kein Kunde.“ | admin-03-store-detail.png |
| 2–4 | Admin: Layout-Editor, Regal anklicken, Routenvorschau | „Hier zeichnet die Marktleitung den Plan. Die Routenvorschau zeigt sofort, ob jedes Regal vom Eingang erreichbar ist.“ | admin-04-layout-editor.png admin-05-layout-editor-route-preview.png |
| 4–5 | Admin: Produkte | „Produkte kommen per CSV oder Belegplan-PDF. Jedes Produkt hat ein Regal; das braucht die App für die Route.“ | admin-06-products.png |
| 5–6 | Admin: Pilot-Bereitschaft, dann zurück zum Store: „Für Kunden freigeben“ zeigen | „Die Bereitschaft listet, was noch fehlt. Ein Klick gibt den Markt frei. Jede Änderung landet im Änderungsprotokoll.“ | admin-10-readiness.png admin-11-audit-log.png |
| 6–7 | App: Start → Karte → Filiale | „In der App erscheint jetzt der freigegebene Markt.“ | app-02-filialen.png, app-03-filialkarte.png |
| 7–8 | App: „Vanillepudding“ suchen, Treffer antippen | „Suche findet das Produkt mit Regal, Boden und Preis; die Route ab Eingang ist schon eingezeichnet.“ | app-04-suche.png, app-05-produkt-route.png |
| 8–9 | „Route starten“ | „Jetzt führt die App: Richtung und Restweg, hier ca. 12 Meter.“ | app-06-route-gestartet.png |
| 9–10 | „Einplanen“ → Einkaufen → Tour | „Mehrere Produkte werden zu einer Tour mit Stopps. Ehrlich: Die Position setzen wir im Simulator von Hand. Wie gut die Beacons im echten Markt orten, messen wir am Mittwoch.“ | app-07-einkaufsliste.png, app-08-tour.png |

Hinweis zum Ablauf: „Tour starten“ öffnet direkt die Marktkarte mit Stopp 1 (seit #613).

### 10.3 Ausweichplan

- **Netz fällt aus:** Der lokale Hauptweg läuft ohne Internet; nur die Straßenkarte in der Filialliste bleibt grau.
- **Admin-Login klappt nicht:** Bilder aus diesem Bericht zeigen und direkt zur App wechseln.
- **Simulator hängt:** App neu starten (`xcrun simctl terminate …` und `launch …`), Daten bleiben.

### 10.4 Drei Fragen, die kommen werden

1. **„Wie genau ist die Position?“** Ehrlich: noch nicht gemessen. Die Simulation sagt, das neue Bayes-Gitter-Verfahren hat einen etwa 3-mal kleineren Medianfehler als das alte, und auch im besten Fall steht die Position 5 bis 15 % der Zeit im falschen Gang. Das sind Rechnungen, keine Messung. Am Mittwoch messen wir im Testraum mit unseren Beacons und dem Team-iPhone; danach wissen wir es.
2. **„Was passiert, wenn die Position falsch ist?“** Die App zeigt dann „Position ungenau“ und bietet „QR-Code scannen“ oder „Position setzen“ an. Die Route stimmt ab dem bestätigten Punkt wieder.
3. **„Kann ein Markt das selbst pflegen?“** Ja: Plan zeichnen, Produkte importieren, Beacons importieren, Bereitschaft prüfen, freigeben. Rollen sorgen dafür, dass eine Marktleitung nur ihren Markt sieht. Offen ist die echte Erprobung mit einem Markt.


## 11. Stand der Arbeiten (Anhang)

### 11.1 Planungen (OpenSpec) und ihr Endzustand

| Endzustand | Anzahl | Bedeutung |
|---|---|---|
| archiviert | 19 | Fertig umgesetzt, alle Aufgaben erledigt; die Beschreibung ist in die dauerhafte Spezifikation übernommen. |
| gemergt, mit offenen Aufgaben für Menschen | 91 | Code ist auf `main`; offen sind nur Geräte-, Mess- oder Entscheidungsaufgaben (`HUMAN-TODO.md`). |
| geparkt | 26 | Nie begonnen oder abgebrochen. Grund je Zeile in `docs/engineering/backlog.yaml`. Die Ordner liegen nur auf `eng/integration`, damit `main` nur offene Arbeit zeigt. Nicht begonnen werden ausdrücklich: Fingerprinting, Partikelfilter, Schrittzähler-Fusion. |
| wartet auf Gerät oder Team, Pull Request offen | siehe 11.2 | |

### 11.2 Pull Requests

| PR | Inhalt | Stand |
|---|---|---|
| #600 | Produktsuche fand nichts, weil die App die Markt-ID in Großbuchstaben schickte | gemergt |
| #601 | Lokaler Entwicklungs-Stack: Beispieldaten-Skript funktioniert wieder | gemergt |
| #602 | Admin zeigt „Sitzung abgelaufen“ mit „Neu anmelden“ statt eines Netzwerkfehlers | gemergt |
| #603 | „Route starten“ zeigt jetzt sichtbar Richtung und Restweg | gemergt |
| #551 | Einheitliche Fehlermeldung beim Verfügbarkeits-Massenupdate | gemergt |
| #573 | CI-Prüfungen für simulierte Ergebnisse (Herkunft und Vollständigkeit) | gemergt |
| #589 | Suche: Satzzeichen am Wortrand stören die Wortzerlegung nicht mehr | gemergt |
| #598 | Layout-Prüfung: derselbe Beacon darf nicht zweimal unter verschiedenen IDs platziert werden | gemergt |
| #371 | Änderungsprotokoll im Admin (unveränderbar) | gemergt |
| #376 | Barrierefreiheit der Admin-UI | gemergt |
| #385 | Beacon-Inventar per Liste importieren | gemergt |
| #605 | Instabiler Layout-Editor-Browsertest einmal richtig repariert | gemergt |
| #606 | Doppelte, nie erreichte Zugriffsprüfung entfernt | gemergt |
| #607 | Lokale Docker-Aufgaben ausgeführt und abgehakt (12) | gemergt |
| #608 | Abschluss aller Planungen (archiviert, geparkt, Menschen-Aufgaben) | gemergt |
| #612 | Migration V23 in V28 umbenannt (Startfehler bei vorhandenen Datenbanken) | gemergt |
| #609 | Admin-Mängel aus dem Rundgang: Routenvorschau und Notizfeld im Editor-Stil, „Nicht routbar“ für Produkte ohne Regal, Produkttabelle ohne Überlauf | in integration gemergt |
| #613 | App-Mängel aus dem Rundgang: Regalnamen voll lesbar, Beacons unter den Regalen, Ergebniskarte nicht abgeschnitten, „Tour fortsetzen“ öffnet die Marktkarte, Planung ohne großen Titelbalken | in integration gemergt |
| #614 | Zweiter Release nach `main` (#609, #610, #613) | offen: `test-inventory` rot, siehe Abschnitt 7, Aufgabe 0 |
| #610 | Positionierungs-Schnittstelle in der App verdrahtet (#599), Bayes-Gitter (#427) und Gangvertrauen (#429) im Debug-Menü wählbar, Standard bleibt alt | in integration gemergt; #599, #427, #429 geschlossen |
| #611 | Alles nach `main` | gemergt (7ac53207) |
| #588 | Offline-Markterkennung | geschlossen: nicht end-to-end verdrahtet |
| #597 | Protokoll der macOS-Baseline-Läufe | geschlossen: nur Protokoll |
| #497 | Ausreißer- und Altdaten-Filter für Beacons | geschlossen: eigenes Abnahmekriterium nicht erfüllt |
| #512 | Kartenabgleich auf begehbare Wege | geschlossen: eigenes Abnahmekriterium nicht erfüllt |
| #284 | Dauer-Entwurf eng/integration → main | offen als Ansicht, nicht zum Mergen (Kommentar im PR) |

### 11.3 Entscheidungen, die ich als Orchestrator getroffen habe

Erik hat Entscheidungen am 6. Dezember delegiert. Jede mit einem Satz Begründung:

- **Ein Pull Request nach `main` statt mehrerer je Bereich (#611):** Die Bereiche hängen voneinander ab; nur so prüft die CI genau den Stand, der auf `main` landet.
- **Simulationsergebnisse `tools/sim-lab/studies/results` bleiben auf `main`:** Es sind dokumentierte Ergebnisse, deren Herkunft eine CI-Prüfung kontrolliert, keine losen Rohdaten (824 KB).
- **Migration V23 heißt jetzt V28:** V25 bis V27 waren früher auf `eng/integration`; eine Datenbank, die diese schon hatte, startete mit V23 nicht mehr. LeoCloud (V20) ist davon nicht betroffen.
- **Geparkte Planungen nicht auf `main`:** `openspec list` soll dort nur echte offene Arbeit zeigen.
- **#497 und #512 geschlossen:** Ihre eigenen Abnahmetests schlagen fehl; Kriterien wurden nicht aufgeweicht.
- **#588 geschlossen:** Offline-Erkennung war nicht end-to-end verdrahtet.
- **Neues Positionierungsverfahren nur im Debug-Menü, Standard bleibt alt:** Ohne echte Messung darf es nicht Standard werden.
- **Simulierte Begehung im Simulator nicht gebaut:** Es gibt keinen vorhandenen Weg, simulierte Beacon-Daten in die laufende App zu speisen; das wäre ein neues Teilsystem gewesen.
- **PR #223 (Messtag-Doku) und #226 (Messtag-Debug-Build) nicht angefasst:** Es sind Pull Requests des Teams; sie bleiben eure Entscheidung. Der Messtag geht auch ohne sie (Abschnitt 8).

### 11.4 Wo was liegt

- Diese Datei: `docs/engineering/ABSCHLUSS.md`, Bilder in `docs/engineering/abschluss-bilder/`.
- Offene Menschen-Aufgaben: `docs/engineering/routine/HUMAN-TODO.md`.
- Status jeder Planung: `docs/engineering/backlog.yaml`.
- Rollout und Rollback: `docs/pilot-readiness/operations/RELEASE_RUNBOOK.md`.
- Lokaler Stack: `docs/dev/LOCAL_STACK.md`, `scripts/dev/stack.sh`.



