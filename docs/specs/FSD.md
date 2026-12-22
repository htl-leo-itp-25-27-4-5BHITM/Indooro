# Indooro – Functional Specification Document (FSD)

| Feld | Wert |
| --- | --- |
| Version | 3.0 (Gesamtsystem inkl. iOS-App, mit Ist-Stand je Anforderung) |
| Stand | 2026-12-12, geprüft gegen Commit `57ba5533`; 40 `Stand`-Werte nach Prüfung am Code korrigiert (siehe `openspec/CONSOLIDATION-2026-12-12.md`). Die iOS-Abläufe (Abschnitt 4, FR-003 bis FR-037) wurden am 2026-12-22 per Code-Lektüre an den Umbau `rebuild-ios-shopper-experience` (Commit `0c309146`) angepasst; dabei liefen keine Tests |
| Normative Quelle | `openspec/specs/**` (Single Source of Truth). Dieses FSD erklärt das fachliche Bild; bei Widerspruch gilt OpenSpec. |
| Verwandte Dokumente | [AUDIT](AUDIT.md) · [TSD](TSD.md) · [Architecture Blueprint](ARCHITECTURE_BLUEPRINT.md) · [ROADMAP](ROADMAP.md) (Stand 2026-09, teils überholt) |

**Lesehinweis.** Das FSD beschreibt das SOLL des Produkts. Die Spalte `Stand` zeigt daneben den IST-Zustand. Eine Anforderung bleibt stehen, auch wenn sie nicht umgesetzt ist. Normative Quelle ist `openspec/specs/`. Einstieg für Agenten sind `AGENTS.md` und `docs/agents/`. Die Spalte `Stand` ist eine Momentaufnahme. Sie wird durch Review gegen den Code geprüft und nicht generiert. Ein Test- oder Gerätenachweis steht nur dort, wo er in `Nachweis / Anmerkung` genannt ist.

**Stand-Werte (Spalte `Stand`)**

| Wert | Bedeutung |
| --- | --- |
| `erfüllt` | Code und automatischer Test vorhanden |
| `umgesetzt, ungeprüft` | Code verdrahtet, kein belastbarer Nachweis (z. B. nur am Gerät prüfbar) |
| `teilweise` | nur ein Teil der Anforderung umgesetzt |
| `nicht verdrahtet` | Code vorhanden, kein Aufruf aus der App/UI |
| `nur Profil full` | im ausgelieferten Profil `pilot` ausgeblendet |
| `offen` | nicht umgesetzt |
| `überholt` | Anforderung gilt nicht mehr; Ersatz-FR genannt |

Pfadkürzel in Nachweisen: `B/` = `backend/indooro_server/src/main/java/at/htl/`, `A/` = `swift/indooro-EinkaeuferFinal/indooroApp/`, `K/` = `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/`, `U/` = `admin-ui/src/`.

---

## 1. Zweck und Scope

Indooro hilft anonymen Supermarkt-Kundinnen und -Kunden, Produkte in einer bestimmten Filiale zu finden und den Einkauf als Route zu erledigen. Autorisiertes Personal pflegt Regionen, Filialen, Beacons, Layouts, Produkte, Rezepte und Angebote, gibt Filialen frei, prüft die Einrichtung und vergibt Zugänge über die Admin-Plattform.

**Systembestandteile**

| Bestandteil | Technologie | Ort |
| --- | --- | --- |
| iOS-Kunden-App „Indooro“ | Swift/SwiftUI, iOS 18.5, Paket `IndooroKit` | `swift/indooro-EinkaeuferFinal` |
| Backend-API | Quarkus 3.6, Java 17 (Release-Ziel), Laufzeit/CI JDK 21 | `backend/indooro_server` |
| Admin-Plattform + Layout-Editor | React/Vite-SPA unter `/admin/next/`; alle Routen umgestellt. Altes statisches Admin nur mit `?legacy=1`. Maven baut die SPA nicht, CI schon. | `admin-ui/`, `…/META-INF/resources/admin` (Legacy) |
| Kunden-Web (Kompatibilität) und Pilot-Showcase `/showcase/` | statisches HTML/JS | `…/META-INF/resources/customer` |
| Datenhaltung | PostgreSQL (operativ, Layouts in `layout_versions`/`layout_publications`), OpenSearch (Katalog). Flyway V1–V11, V15–V22, V25–V28; nächste freie V29. | `k8s/`, `docker-compose.yml` |
| Identität | Keycloak (nur Admin); Manifest 26.0.8, live LeoCloud noch 24.0.5 `start-dev` | `keycloak/`, `k8s/keycloak.yaml` |
| KI-Ranking | OpenAI Responses API, nur serverseitig, Default aus (`openai.upsell.enabled=false`) | `UpsellSuggestionService` |

**Feature-Profil der App.** Die ausgelieferte App läuft im Profil `pilot` (`A/Info.plist`, Schlüssel `IndooroFeatureProfile`). Das Profil `full` schaltet zusätzliche Funktionen frei (`AppEnvironment.allowsExtendedFeatures`).

| Funktion | `pilot` (ausgeliefert) | `full` |
| --- | --- | --- |
| Tabs | Einkauf, Suchen, Karte | zusätzlich Rezepte |
| Upsell-Vorschläge | aus | an |
| AR-Routenvorschau | kein Einstieg | an |
| Beacon erkennt Filiale | Hinweis „Filiale erkannt – öffnen?“, Nutzer bestätigt | Layout lädt automatisch |
| Studienmodus | an | an |

**Glossar**

| Begriff | Bedeutung |
| --- | --- |
| Layout | JSON-Grundriss einer Filiale (`shopName`, `gridSize` in Metern, `elements`) |
| Layout-Code | `Kategorie/Meter/Fach/Reihe`, z. B. `310/1/1/1`; die ersten zwei Teile adressieren ein Regal-Element |
| Entwurf / Veröffentlichung | Layout-Version im Status DRAFT bzw. aktive Version mit Eintrag in `layout_publications` |
| Freigabe (`released`) | Admin gibt eine Filiale für die Kunden-App frei; widerrufbar |
| Stopp | Gruppe offener Listeneinträge, die auf dasselbe Regal-Element auflösen |
| Tour / Einkaufssession | Aktiver Durchlauf einer Liste Stopp für Stopp auf der Karte |
| Blue Dot | Angezeigte Kundenposition auf der Indoor-Karte |
| Opportunity | Upsell-Gelegenheit (`station:<stopId>` oder `item:<itemId>`) |
| Fallback-Layout | Layout, das nicht das aktive Layout der Filiale ist (Server-Default, Offline-Kopie, Bundle) |

---

## 2. Personas

| ID | Persona | Ziele | Kanal | Authentifizierung |
| --- | --- | --- | --- | --- |
| P1 | **Kundin „Anna“**, 34, kauft wöchentlich in einer fremden EUROSPAR-Filiale ein | Einkauf planen, Produkte schnell finden, keine Umwege, keine Registrierung | iOS-App | keine |
| P2 | **Kunde „Herbert“**, 71, unsicher im Umgang mit Apps | einzelnes Produkt finden, große Schrift, klare Hinweise wenn Ortung unsicher | iOS-App | keine |
| P3 | **Rezept-Planerin „Lena“**, 26 | Rezept auswählen, Zutaten zur Liste, Liste teilen. Im Profil `pilot` ohne Rezepte-Tab. | iOS-App (`full`), AirDrop | keine |
| P4 | **Filialleitung (`store-manager`)** | Layout der eigenen Filiale pflegen, Beacons zuordnen, Angebote pflegen, Änderungsprotokoll der Filiale lesen | Admin-Plattform | Keycloak, Scope Filiale |
| P5 | **Regionalleitung (`region-manager`)** | Filialen einer Region verwalten (Regionen selbst nur lesen), Protokoll der Region lesen | Admin-Plattform | Keycloak, Scope Region |
| P6 | **Indooro-Admin** | Katalog, Rezepte, Mappings, Regionen, Filial-Freigabe, Zugänge, Logs, Aufbewahrung | Admin-Plattform, Ops-Routen | Keycloak, Rolle `admin` |
| P7 | **Entwickler/Operator** | lokal entwickeln, LeoCloud deployen, Beacons kalibrieren | Xcode, kubectl, httpYac | Keycloak-Admin |
| P8 | **Präsentator (Schulprojekt-Demo)** | App ohne Beacon-Hardware vorführen | iOS-App, Modus „Ohne Ortung“ | keine |
| P9 | **Filial-Redakteur (`store-editor`)** | Layout einer Filiale bearbeiten (schreibend in einer Filiale) | Admin-Plattform | Keycloak, Scope Filiale |
| P10 | **Filial-Leser (`store-viewer`)** | Daten einer Filiale nur ansehen | Admin-Plattform | Keycloak, Scope Filiale |
| P11 | **Testleitung (Pilotstudie)** | Studiensitzungen fahren, anonymen Export ziehen | iOS-App, Studienmodus | keine |

---

## 3. Systemkontext

```mermaid
flowchart LR
    subgraph Device["iPhone / iPad"]
        App["Indooro iOS-App\n(SwiftUI, Profil pilot)"]
        Local[("Application Support\nlists.json, LayoutCache je Filiale")]
        Radio["CoreBluetooth / CoreLocation\n(iBeacon-Ranging, Kompass)"]
        Motion["CoreMotion"]
        AR["ARKit / RealityKit\n(nur Profil full)"]
        App --- Local
        App --- Radio
        App --- Motion
        App --- AR
    end
    Beacons(("iBKS USB\niBeacons")) -. BLE .-> Radio
    subgraph LeoCloud["LeoCloud – student-it220209"]
        Ingress["Ingress\nit220209.cloud.htl-leonding.ac.at"]
        Backend["Quarkus Backend\nindooro-backend-v2"]
        PG[("PostgreSQL")]
        OS[("OpenSearch")]
        KC["Keycloak /keycloak"]
    end
    OpenAI["OpenAI API\n(Default aus)"]
    Staff["Admin-Browser\n/admin/next/"]
    App -- "HTTPS, anonym\n/api/mobile/*, /api/products*, /api/layout*" --> Ingress
    Staff -- "OIDC Code Flow\n/admin/next/*, /api/stores/*" --> Ingress
    Ingress --> Backend
    Ingress --> KC
    Backend --> PG
    Backend --> OS
    Backend -- "Upsell-Ranking\n(Server-Key)" --> OpenAI
    Backend -- OIDC --> KC
```

Die App ruft zusätzlich `/api/mobile/stores/{id}/offers`, `…/offline-package`, `…/route-order` und `/api/products/by-ids` nicht auf (siehe FR-123, FR-125, FR-129, FR-130).

---

## 4. iOS-App – Workflows und UI-Zustände

### 4.1 App-Shell

Drei Tabs im Profil `pilot`: **Einkauf** · **Suchen** · **Karte**. Im Profil `full` kommt **Rezepte** (vor Karte) dazu. Beim ersten Start wählt die Kundin zuerst eine Filiale; später öffnet der Filialname im Kopf jedes Tabs dieselbe Auswahl. Während einer Tour ist die Tab-Leiste auf der Karte ausgeblendet. Die Specs stehen als Deltas im offenen Change `rebuild-ios-shopper-experience`. Stand: umgesetzt, ungeprüft. Querschnittsaktionen:

| Aktion | Auslöser | Wirkung |
| --- | --- | --- |
| Produkt auf Karte zeigen | Tipp auf ein Suchergebnis | aktive Tour stoppen → Ziel setzen → Tab Karte |
| Produkt einplanen | „+“ in der Suche / „Zur Liste“ im Zielblatt | Produkt zur ausgewählten Liste (Menge +1 bei offenem Duplikat) |
| Einkauf starten | „Einkauf starten“ / „Einkauf fortsetzen“ | Liste wählen → Upsell-Session reset → Tab Karte mit Tourblatt |
| Einkauf beenden | „Beenden“ (mit Rückfrage), „Einkauf abschließen“, Listenmenü, Listenlöschung | Snapshot + Routenziel löschen |
| Datei öffnen | `.indoorolist` via Dateien/AirDrop | Import-Vorschau im Tab Einkauf |
| Filiale erkannt | Beacon-Treffer im Profil `pilot` | Alert „Filiale erkannt – öffnen?“; Layout lädt erst nach Bestätigung |
| QR-Anker scannen | Karte: Positions-Menü | Position setzen (FR-131) |
| Ankunftsvorschlag | Tour: nahe am Stopp | „Bist du bei …?“ mit „Ja, erledigt“ |
| Upsell-Vorschlag annehmen | Sheet „Hinzufügen“ (nur `full`) | Produkt mit `addedFromUpsell` zur Tour-Liste, Event `accepted` |

```mermaid
stateDiagram-v2
    [*] --> Filialauswahl: kein gespeicherter Markt
    [*] --> Einkauf: gespeicherter Markt
    Filialauswahl --> Einkauf: Markt geladen
    Einkauf --> Suchen: "Artikel hinzufügen" / "Artikel suchen"
    Einkauf --> Karte: "Einkauf starten"
    Suchen --> Karte: Ergebnis antippen
    Rezepte --> Einkauf: Rezept hinzugefügt (Änderungen > 0, nur full)
    Karte --> Einkauf: "Liste" / "Einkauf abschließen"
    state "Beliebiger Tab" as Any
    Any --> Einkauf: onOpenURL(.indoorolist)
    Any --> Filialauswahl: Filialname antippen
```

### 4.2 Filialauswahl und Karte

Die Filialauswahl ist eine Liste ohne Landkarte (Suche ab sechs Filialen). Der Tab Karte zeigt nur den Marktplan: ganzer Markt sichtbar, Bereichsbeschriftungen, schwebende Bedienelemente oben, Zielblatt oder Tourblatt unten. Stand: umgesetzt, ungeprüft.

```mermaid
stateDiagram-v2
    [*] --> Auswahl: kein aktiver Markt
    Auswahl --> Laden: Filiale angetippt
    Laden --> Auswahl: Laden fehlgeschlagen (Grund + Wiederholen)
    Laden --> Karte: Plan geladen (Server oder Offline-Kopie)
    Karte --> Auswahl: Filialname antippen (Einzelziel wird verworfen)
    state Karte {
        [*] --> Idle
        Idle --> Suche: "Produkt suchen"
        Suche --> Ziel: Ergebnis gewählt
        Ziel --> Route: "Weg zeigen"
        Route --> Ziel: "Weg ausblenden"
        Ziel --> Idle: "Ziel entfernen"
        Idle --> Tour: "Einkauf starten"
        Tour --> Geschafft: kein Stopp mehr
        Geschafft --> Idle: "Einkauf abschließen"
        Tour --> Idle: "Beenden"
    }
```

### 4.3 Layout-Lade-Kaskade

```mermaid
flowchart TD
    A[App-Start] --> B[Bundle layout.json anwenden]
    B --> C{Gespeicherter Markt?}
    C -- ja --> S[GET /mobile/stores/id/layout/current, ETag]
    C -- nein --> G[GET /layout/current, Filialauswahl offen]
    G -- Fehler --> GC{default.json im Cache?}
    GC -- ja --> GCA[Offline-Kopie anwenden]
    GC -- nein --> H[GET /layout/history?limit=1 → Version laden]
    H -- Fehler --> B2[Bundle-Layout bleibt]
    S -- ok --> SF{fallback == true?}
    SF -- ja --> SW[Hinweis Ersatzplan]
    SF -- nein --> OK[Filial-Layout aktiv, Cache je Filiale schreiben]
    S -- Fehler --> SC{Cache für Filiale?}
    SC -- ja --> SCA[Offline-Kopie mit Datum]
    SC -- nein --> SE[bisheriger Markt bleibt, Fehler mit Wiederholen]
```

Jede Ladeoperation erhöht eine **Generation**; veraltete Antworten werden verworfen. Die Kaskade ist in `StoreContext` umgesetzt. Eine Versionsauswahl gibt es nicht mehr. Bekannte Lücke: beim ersten Start ohne Netz verdeckt die Filialauswahl den Bundle-Plan (KI-27). `K/IndooroPositioning/LayoutRepository.swift` wird von der App nicht aufgerufen.

### 4.4 Ortung und Navigation

Beim App-Start ist die Ortung aus (`BeaconManager.trackingMode = .debugNoBeacons`, Titel „Ohne Ortung“). Der Nutzer wählt „Mit Ortung“. In Release-Builds ist nur die Strategie `trilateration` erreichbar; `gridBayes` gibt es nur in DEBUG-Builds.

```mermaid
stateDiagram-v2
    [*] --> OhneOrtung: App-Start (Default)
    OhneOrtung --> WarmUp: Nutzer wählt "Mit Ortung", Standort erlaubt
    WarmUp --> Tracking: 1,2 s vergangen
    Tracking --> LowConfidence: Konfidenz < 0,35
    LowConfidence --> Tracking: Konfidenz ≥ 0,55
    Tracking --> ReRouting: > 4,0 m neben Route für 2,5 s
    ReRouting --> Tracking: Route ersetzt / zurück auf Route
    Tracking --> ManualCalibration: Karte getippt / QR-Anker gescannt
    LowConfidence --> ManualCalibration: Karte getippt / QR-Anker gescannt
    ManualCalibration --> Tracking: Kalibrierung angewendet
    Tracking --> OhneOrtung: Nutzer wählt "Ohne Ortung"
    note right of LowConfidence
        Route eingefroren
        Positionsmarke grau mit gestricheltem Ring
        Hinweis "Standort ungenau" / "Festlegen"
    end note
```

**Verarbeitungskette:** BLE/iBeacon-Sample → RSSI-Fenster (max. 12, Min/Max-Trim) → Distanz (Pfadverlust 2,8, TX −72 dBm) → Kalman → Qualität → Strategie (Registry; Release: `trilateration`, ≥ 3 Beacons, Gauss-Newton) → Konfidenz → Pose-Fusion → Map-Matching auf Rastergraph (`WalkableProjector`, `AisleTracker`) → Route-Update → Anzeige-Filter (Sprung-Bestätigung ×3, ≤ 1 Hz ungeprüft). Parameter in `K/IndooroNavigation/StabilizedNavigationConfig.swift`, viele als `provisional` markiert. Kein Code existiert für Partikelfilter, Fingerprint-Verfahren, PDR-Fusion, Ausreißer-/Stale-Beacon-Behandlung und Reroute-bei-Abweichung als eigene Änderungen (aktive Changes `add-particle-filter-position-estimator`, `add-fingerprint-radio-map-estimator`, `add-pdr-fusion-strategy`, `add-positioning-outlier-and-stale-beacon-handling`, `add-reroute-on-deviation`).

### 4.5 Einkaufstour

Reihenfolge: `TourPlanner` (nächster Nachbar + 2-opt, `PlanningConfig`). Die Backend-Reihenfolge `route-order` nutzt die App nicht. „Nicht gefunden“ nimmt einen Artikel aus der Tour (Status `missing`). Die Tour zählt nur Artikel, die beim Start offen waren. Am Ende zeigt das Tourblatt „Geschafft“ mit der Zahl der Einträge je Ergebnis. Stand: umgesetzt, ungeprüft.

```mermaid
stateDiagram-v2
    [*] --> NoTour
    NoTour --> Active: Einkauf starten (≥ 1 offener Artikel)
    Active --> Active: Alles gefunden / Stopp überspringen → nächster Stopp
    Active --> Active: Rückgängig (5 s) → vorheriger Stopp
    Active --> Active: Modus Optimiert ↔ Listenreihenfolge
    Active --> Completed: kein Stopp mehr
    Completed --> Active: neue offene Artikel
    Active --> NoTour: Beenden / Liste gelöscht / Produkt auf Karte zeigen
    Completed --> NoTour: Einkauf abschließen
```

### 4.6 Upsell-Prompt (nur Profil `full`)

```mermaid
stateDiagram-v2
    [*] --> Unauthorized
    Unauthorized --> Authorized: Filiale in der Auswahl gewählt
    Authorized --> Loading: preloadPlan (Tour aktiv, uncached Opportunities)
    Loading --> Cached: 2xx + decodierbar
    Loading --> Authorized: Fehler (Event "failed")
    Cached --> Prompt: Stopp erledigt, Cache-Treffer mit Vorschlägen ≥ 0,45
    Loading --> Pending: Stopp erledigt während Laden
    Pending --> Prompt: Plan angekommen (≤ 30 s)
    Pending --> Authorized: leer / abgelaufen
    Prompt --> Authorized: Hinzufügen / Nein danke / Nicht mehr für dieses Produkt
    Authorized --> Unauthorized: Session-Reset (Tour-Start)
```

Grenzen: max. 3 Vorschläge je Prompt, max. 10 Prompts je Session, 8 s Abstand außerhalb der Tour, nie für `addedFromUpsell`-Artikel, nie für bereits gelistete Produkte. Im Profil `pilot` zeigt die App keine Vorschläge.

### 4.7 Offline-First und lokale Speicherung

| Daten | Speicherort | Offline-Verhalten |
| --- | --- | --- |
| Einkaufslisten, Tour-Zustand | `Application Support/ShoppingLists/lists.json` (Schema v2, `ShoppingPersistence`; Migration aus altem UserDefaults-Schlüssel) | vollständig offline nutzbar |
| Letzter Markt | `UserDefaults["lastSelectedStoreID"/"lastSelectedStoreSummary"]` | wird beim Start wieder geöffnet |
| Indoor-Layout | `Application Support/LayoutCache` je Filiale + `default.json`, dazu Bundle-Layout | Offline → Cache, sonst Bundle-Layout |
| Filialliste | nur im Speicher | Offline → Fehlerpanel mit Retry |
| Produktsuche | – | Offline → Fehlerzustand mit Retry; keine Offline-Suche |
| Rezepte (nur `full`) | nur im Speicher | Offline → „Rezepte nicht erreichbar“ |
| Upsell-Cache (nur `full`) | im Speicher, bis `expiresAt` (Default 60 s) | Offline → keine Prompts, Tour läuft weiter |
| Offline-Paket je Filiale | Client `K/IndooroOfflinePackage` ist nicht in die App gelinkt | keine Wirkung (FR-125) |
| Studien-Aufzeichnung | lokale Dateien (`NavigationRecorder`, `StudySessionStore`) | Export nur auf Nutzeraktion |
| Export-Dateien | `tmp/ShoppingTransfers/*.indoorolist` | offline erzeugbar, nach Teilen gelöscht |

---

## 5. Feature Requirements

Format: **ID · Titel** — Beschreibung · Priorität (MUST/SHOULD/COULD) · Stand · Nachweis. OpenSpec-Capability je Zeile in der Spalte `OpenSpec`. Alle `erfüllt`-Werte folgen dem Code-Review zu Commit `57ba5533`; die Testläufe wurden dabei nicht wiederholt. Der Test `swift test` für `IndooroKit` schlägt lokal unter Xcode 27.2 mit 40 Fixture-Pfad-Fehlern fehl; CI (macos-latest) war grün.

### 5.1 iOS-App (FR-001 – FR-060)

| ID | Titel | Beschreibung | Prio | Stand | OpenSpec | Nachweis / Anmerkung |
| --- | --- | --- | --- | --- | --- | --- |
| FR-001 | Kanonisches Projekt | Nur `swift/indooro-EinkaeuferFinal` ist Produkt-App | MUST | `erfüllt` | ios-client-architecture | `MCindooroApp.xcodeproj`; alte Ordner `swift/indooro-`, `swift/indooroApp` liegen noch im Repo |
| FR-002 | Build-Baseline | iOS 18.5, iPhone+iPad, SwiftUI | MUST | `erfüllt` | ios-client-architecture | `IPHONEOS_DEPLOYMENT_TARGET = 18.5` im pbxproj |
| FR-003 | Tab-Shell | Einkauf/Suchen/(Rezepte)/Karte, Light Mode, Tint | MUST | `umgesetzt, ungeprüft` | ios-client-architecture | `A/Views/Main/ContentView.swift`, `A/App/AppRouter.swift`. Rezepte-Tab nur im Profil `full`. Ersetzt die frühere Fünf-Tab-Shell. |
| FR-004 | Start-Dashboard | Liste mit Offen/Erledigt, aktive Tour, Einstiege, Tutorial | SHOULD | `überholt` | ios-client-architecture | Bewusst entfernt. Ersatz: Tab „Einkauf“ (FR-056, FR-057), Hilfe im Menü „Mehr“. |
| FR-005 | Zentrale Store-Instanzen | genau eine Instanz je Manager, zwei Suchstores, `AppModel` als Besitzer | MUST | `teilweise` | ios-client-architecture | `A/App/AppModel.swift`. `AppModel`, `AppRouter`, `UpsellModel` sind `@Observable`; die übrigen Stores bleiben `ObservableObject`. |
| FR-006 | Querschnittsaktionen | Produkt zeigen, Tour starten/stoppen, Vorschlag übernehmen | MUST | `teilweise` | ios-client-architecture | `A/App/AppModel.swift` (`AppModelTests`, `AppRouterTests`). „Vorschlag übernehmen“ ist im Profil `pilot` ohne Wirkung. |
| FR-007 | Berechtigungen | Bluetooth, Standort (When In Use), Kamera, Bewegung mit deutschen Texten | MUST | `umgesetzt, ungeprüft` | ios-client-architecture | `INFOPLIST_KEY_NS…UsageDescription` im pbxproj; kein Test und keine CI-Prüfung der Texte |
| FR-008 | Dokumenttyp `.indoorolist` | UTI-Export, Öffnen aus Dateien/AirDrop | MUST | `umgesetzt, ungeprüft` | ios-client-architecture | `A/Info.plist`, `A/Utilities/ShoppingTransferService.swift`; Tests nur für den Paket-Roundtrip (`TransferPackageTests`), nicht für UTI und Öffnen aus Dateien |
| FR-009 | Bundle-Layout | erste Karte immer verfügbar | MUST | `teilweise` | ios-client-architecture | `A/Managers/StoreContext.swift`. Beim ersten Start ohne Netz verdeckt die Filialauswahl den Plan (KI-27). |
| FR-010 | Debug-Log | ≤ 80 Zeilen, rate-limitiert, nur DEBUG | COULD | `umgesetzt, ungeprüft` | ios-client-architecture | `BeaconManager.appendDebugLog` |
| FR-011 | API-Basis-URL | LeoCloud HTTPS, konfigurierbar, keine Identitäten | MUST | `umgesetzt, ungeprüft` | ios-backend-integration | `A/Info.plist` ← `swift/indooro-EinkaeuferFinal/Config/*.xcconfig`; Debug-Local erlaubt HTTP nur zu localhost. `AppEnvironmentTests` prüft URL und HTTPS; „keine Identitäten“ ist ungeprüft (OD-7). |
| FR-012 | Routenkatalog | feste Liste anonymer Routen | MUST | `erfüllt` | ios-backend-integration | `K/IndooroNetworking/*Endpoints.swift`; enthält auch Offers, `/products/by-ids`, `/layout/versions/{id}` |
| FR-013 | Tolerantes Decoding | Envelopes, Koordinaten-Aliase, numerische IDs, Beacon-Aliase | MUST | `erfüllt` | ios-backend-integration | `K/IndooroModels/NumericConversion.swift`, `BeaconUUIDNormalizer.swift`; Alias-Abdeckung nicht vollständig geprüft |
| FR-014 | Stale-Response-Schutz | Request-ID/Generation je Anfrageart | MUST | `umgesetzt, ungeprüft` | ios-backend-integration | Generationszähler in `BeaconManager`, `requestID` in `RecipeStore`, `ProductSearchStore`; je Anfrageart nicht geprüft |
| FR-015 | HTTP-Statusprüfung | alle UI-relevanten Requests | MUST | `erfüllt` | ios-backend-integration | `K/IndooroNetworking/APIClient.swift`; früher 🟡, behoben |
| FR-016 | Upsell-Timeouts | Plan 25 s, Events/Dismiss 3 s fire-and-forget | MUST | `nur Profil full` | ios-backend-integration | `K/IndooroNetworking/UpsellEndpoints.swift`; alle Aufrufer sind durch `AppEnvironment.allowsExtendedFeatures` gesperrt |
| FR-017 | Datenschutz Upsell-Payload | nur lokale Listen-IDs, keine Position/Identität | MUST | `nur Profil full` | ios-backend-integration | `UpsellModels.swift`; Payload entsteht nur in `UpsellModel` hinter `allowsExtendedFeatures`; Inhalt ungeprüft |
| FR-018 | Upsell-Events | shown/accepted/dismissed/suppressed/failed | SHOULD | `nur Profil full` | ios-backend-integration | `MobileUpsellResource` `/events`; `UpsellModel` |
| FR-019 | Dismissal 24 h | „Nicht mehr für dieses Produkt“ wird serverseitig gespeichert | MUST | `nur Profil full` | ios-backend-integration | `/dismiss` → 202; früherer HTTP 400 im Code behoben; `UpsellModel.dismissCurrentPrompt` hinter `allowsExtendedFeatures`; kein Test |
| FR-020 | Store-gefilterte Suche | `storeId`/`storeCode` mitsenden | MUST | `erfüllt` | product-catalog-search | `ProductEndpoints.swift`, `ProductSearchStore` |
| FR-021 | Freitextsuche | Tab „Suchen“, ab 3 Zeichen, `size=80`, sortiert | MUST | `erfüllt` | ios-product-planning | `A/Views/Search/SearchPage.swift`, `ProductSearchStoreTests` |
| FR-022 | Kategorie-Browse | Kategorien aus den Regalen des aktiven Marktplans | SHOULD | `erfüllt` | ios-product-planning | `A/Views/Search/SearchCategory.swift`, `SearchCategoryTests`. Keine feste Kategorienliste mehr. |
| FR-023 | Kennzeichnungsfilter | Alle (Standard)/Bio/Demeter im Kategorie-Modus | COULD | `umgesetzt, ungeprüft` | ios-product-planning | `A/Views/Search/SearchPage.swift` |
| FR-024 | Schnellsuche-Chips | kategorieabhängig, ohne Kaufdaten | COULD | `überholt` | ios-product-planning | Bewusst entfernt. Ersatz: Suche und Kategorien (FR-021, FR-022). |
| FR-025 | Geplante Artikel | Vorschau der geplanten Artikel in der Suche | SHOULD | `überholt` | ios-product-planning | Bewusst entfernt. Ersatz: Tab „Einkauf“ (FR-056); die Suche zeigt die geplante Menge je Produkt. |
| FR-026 | Duplikat-Merge | gleicher Artikel+Code offen → Menge +1 | MUST | `erfüllt` | ios-product-planning | `A/Managers/ShoppingListManager.swift` `addProduct` |
| FR-027 | Filialauswahl | Liste ohne Landkarte, erster Bildschirm, von jedem Tab erreichbar | MUST | `umgesetzt, ungeprüft` | mobile-store-detection, ios-store-map-experience | `A/Views/Main/StorePickerView.swift`, `StorePickerTests`. Ersetzt die MapKit-Übersicht. |
| FR-028 | Manuelle Filialwahl | Tipp lädt den Plan; Tipp auf eine andere Filiale ersetzt die laufende Ladung | MUST | `erfüllt` | ios-store-map-experience | `A/Managers/StoreContext.swift`, `StoreContextTests` |
| FR-029 | Indoor-Karte maßstäblich | ganzer Markt sichtbar, Zoom bis 2,5, Z-Order, Bereichsbeschriftung | MUST | `teilweise` | ios-store-map-experience | `A/Views/Main/MapView.swift`, `A/Views/Map/StoreFloorView.swift`, `MapZoneLabels.swift`. Nightly „iOS Accessibility Audit“ war zuletzt rot; nach dem Umbau nicht erneut geprüft. |
| FR-030 | Rotierte Elemente | Darstellung und Routing berücksichtigen Rotation | MUST | `erfüllt` | ios-store-map-experience | `K/IndooroNavigation/IndoorGraph.swift` (`footprintCells`); Routing-Lücke geschlossen |
| FR-031 | Positionsmarke mit Blickrichtung | Pfeil nur an vertrauter Beacon-Position mit zuverlässigem Kompass; Aussehen je Quelle | MUST | `umgesetzt, ungeprüft` | ios-store-map-experience | `A/Views/Components/UserLocationMarker.swift`; Kompass nur am Gerät prüfbar |
| FR-032 | Unsichere Position kennzeichnen | < 3 Beacons / Low Confidence sichtbar (grauer Punkt, Ring, Hinweis) | MUST | `umgesetzt, ungeprüft` | mobile-positioning-navigation | `A/Views/Map/MapChrome.swift` (`MapPositionChip`), `UserLocationMarker.swift`. Statustext „Position unbekannt“ wird nicht gezeigt (KI-30). |
| FR-033 | Routenlinie + Restdistanz | „noch ca. n m“, „ab Eingang ca. n m“, „ab <Stopp> …“, „(simuliert)“ | MUST | `erfüllt` | ios-store-map-experience | `A/Views/Map/MapTexts.swift` (`RouteDistanceText`, `RouteDistanceTextTests`) |
| FR-034 | Zielblatt | Bereich/Gang/Preis, „Weg zeigen“, „Zur Liste“ | SHOULD | `umgesetzt, ungeprüft` | ios-store-map-experience | `A/Views/Map/TargetSheet.swift` |
| FR-035 | Tourblatt | Alles gefunden, Nicht gefunden, Überspringen, Rückgängig, Modus, Ankunftsvorschlag, Abschluss | MUST | `umgesetzt, ungeprüft` | ios-store-map-experience | `A/Views/Tour/TourSheet.swift`, `AppModelTests`, `TourFlowUITests` (Lauf nach dem Umbau nicht belegt) |
| FR-036 | Einstellungen | Ortungsmodus, Kartengröße, „Tippen setzt Ziel“ (DEBUG), AR-Start | SHOULD | `umgesetzt, ungeprüft` | ios-store-map-experience | `A/Views/Main/SettingsSheet.swift`; AR-Start nur `full`; Modus „Simulation“ nur DEBUG |
| FR-037 | Karten-Tap | Ziel oder Position setzen (nur wenn freigeschaltet) | SHOULD | `teilweise` | ios-store-map-experience | `A/Views/Main/MapView.swift`. Beim App-Start setzt ein Tap trotz „Ohne Ortung“ ein Ziel (KI-28). |
| FR-038 | Rezeptliste + Suche | Seite 0/20, Suche ab 2 Zeichen, Pull-to-Refresh | MUST | `nur Profil full` | ios-recipe-experience | `A/Managers/RecipeStore.swift`; ganzer Tab im Profil `pilot` ausgeblendet |
| FR-039 | Umlaut-Normalisierung | Transliterationen → Umlaute | SHOULD | `nur Profil full` | ios-recipe-experience | `K/IndooroModels/RecipeModels.swift` (Test `RecipeDecodingTests`); erreichbar nur über den Rezepte-Tab |
| FR-040 | Rezeptdetail + Mapping | store-bezogener Mapping-Status je Zutat | MUST | `nur Profil full` | ios-recipe-experience | `RecipeEndpoints.swift`; `MobileRecipeResource` |
| FR-041 | Rezept zur Liste | Liste wählen, Zutaten wählen, freie Einträge optional | MUST | `nur Profil full` | ios-recipe-experience, recipe-catalog-shopping | `ShoppingListManager.addRecipeIngredients` |
| FR-042 | Beacon-Identitäten laden | Start + alle 60 s, nur bei Änderung neu ranging | MUST | `teilweise` | mobile-store-detection | `MobileStoreEndpoints.swift`; Laden beim Start. Der 60-s-Refresh läuft nur im Tracking-Takt, also nur mit „Mit Ortung“ (Standard aus). |
| FR-043 | Ranging-Constraints | Layout-UUID/Major + Erkennungs-UUIDs | MUST | `umgesetzt, ungeprüft` | mobile-store-detection | `BeaconManager.swift` |
| FR-044 | Store-Lookup gedrosselt | RSSI ≥ −95, Dedup, 15 s Cooldown | MUST | `umgesetzt, ungeprüft` | mobile-store-detection | `BeaconManager.swift` (eigene Logik); der getestete `StoreDetectionService` aus `IndooroKit` wird von der App nicht genutzt |
| FR-045 | Filialwechsel per Beacon | Layout der erkannten Filiale automatisch laden | MUST | `nur Profil full` | mobile-store-detection | Im Profil `pilot` nur Hinweis mit Bestätigung; Ersatz dort: FR-139 |
| FR-046 | Layout-Fehler sichtbar | „erkannt • Layout nicht geladen“ | MUST | `umgesetzt, ungeprüft` | mobile-store-detection | `BeaconManager`-Statustext; Wortlaut ungeprüft |
| FR-047 | Offline-Layout-Cache | letzte Filial-/Default-Layouts | SHOULD | `erfüllt` | mobile-positioning-navigation | `K/IndooroPersistence/LayoutCacheStore.swift` |
| FR-048 | Server-Fallback-Kennzeichnung | `fallback: true` sichtbar | SHOULD | `erfüllt` | mobile-positioning-navigation | `StoreContext.layoutNotice`, `StoreContextTests` |
| FR-049 | Positionierungs-Pipeline | dokumentierte Parameter, RSSI-Filter, Ranging-Glättung | MUST | `erfüllt` | mobile-positioning-navigation | `K/IndooroNavigation/PositioningPipeline.swift`, `StabilizedNavigationConfig.swift` |
| FR-050 | Zustandsmaschine | Low Confidence friert Route ein | MUST | `erfüllt` | mobile-positioning-navigation | `NavigationSessionCore.isLowConfidence`; Schwellen 0,35 / 0,55 |
| FR-051 | Sprungunterdrückung | 3 Bestätigungen, ≤ 1 Hz | MUST | `erfüllt` | mobile-positioning-navigation | `StabilizedNavigationConfig.swift`; Werte `provisional`; ≤ 1 Hz nicht einzeln geprüft |
| FR-052 | Manuelle Kalibrierung | Snap auf Graph, Route neu | MUST | `erfüllt` | mobile-positioning-navigation | `StoreMapPage.swift`; QR-Anker siehe FR-131 |
| FR-053 | Debug-Tracking | Demo ohne Hardware | SHOULD | `erfüllt` | mobile-positioning-navigation | `SettingsSheet.swift` Modus „Ohne Ortung“ (Standard); UI-Tests laufen darin (`PositionUITests`: Tippen setzt Position) |
| FR-054 | Rastergraph + A* | 1-m-Raster, 4-Nachbarschaft, Rotation, Heap | MUST | `erfüllt` | mobile-positioning-navigation | `IndoorGraph.swift` (`BinaryHeap`). `poi` blockiert dort, anders als in der Spec (OP-10). |
| FR-055 | Reroute-Regeln | Abweichung > 4,0 m für 2,5 s löst neue Route aus | MUST | `erfüllt` | mobile-positioning-navigation | `StabilizedNavigationConfig.swift`. Geändert 2026-12: früher 8 m / 6 s / 20 s Cooldown; Cooldown im Code nicht gefunden. Offen: `add-reroute-on-deviation`. |
| FR-056 | Listenverwaltung | ≥ 1 Liste, Anlegen/Umbenennen/Löschen | MUST | `erfüllt` | mobile-shopping-lists | `ShoppingListManager`, `ShoppingPersistence` |
| FR-057 | Tour-Lebenszyklus & Fortschritt | mengenbasiert; Planung nächster Nachbar + 2-opt | MUST | `erfüllt` | mobile-shopping-lists | `ShoppingSessionManager`, `K/IndooroNavigation/TourPlanner.swift` |
| FR-058 | Teilen mit Mengen | Kopie / Aus Liste senden | SHOULD | `erfüllt` | mobile-shopping-lists | `ShoppingListManager.swift` |
| FR-059 | Import & Merge | neue Liste oder Zusammenführen, Versionsprüfung | SHOULD | `erfüllt` | mobile-shopping-lists | `ShoppingTransferService.swift` |
| FR-060 | AR-Routenvorschau | begrenzte Marker, Tracking-Hinweise, Neu ausrichten | COULD | `nur Profil full` | mobile-ar-navigation | `A/AR/*`, `SettingsSheet.swift`; ARKit-Verhalten nur am Gerät prüfbar |

### 5.2 Upsell (FR-061 – FR-070)

Backend-KI ist standardmäßig aus (`openai.upsell.enabled=false`). Die App zeigt Vorschläge nur im Profil `full`.

| ID | Titel | Beschreibung | Prio | Stand | OpenSpec | Nachweis / Anmerkung |
| --- | --- | --- | --- | --- | --- | --- |
| FR-061 | Plan pro Station | Opportunities je Stopp bzw. ungelöstem Artikel | SHOULD | `nur Profil full` | mobile-upsell-suggestions | `MobileUpsellResource` `/plan`; `UpsellModel` |
| FR-062 | Nur Katalogprodukte | KI rankt nur Backend-Kandidaten, IDs validiert | MUST | `erfüllt` | mobile-upsell-suggestions, mobile-upsell-quality-gates | `UpsellSuggestionService` (`upsell.max-candidates=150`); Test `validatedSuggestionsDiscardUnknownAiProductIds` |
| FR-063 | AI-first, leerer Fallback | keine deterministischen Rateversuche | MUST | `teilweise` | mobile-upsell-quality-gates | Code liefert bei nicht erreichbarer OpenAI deterministische `fallback`-Vorschläge; die Spec verlangt leere Liste. Siehe OP-08. |
| FR-064 | Keine Varianten-Vorschläge | gleiche Produktklasse wird verworfen | MUST | `erfüllt` | mobile-upsell-quality-control | `UpsellSuggestionService` (`ProductClassification`) |
| FR-065 | Idempotente Opportunities | behandelte Gelegenheiten nicht erneut planen | MUST | `nur Profil full` | mobile-upsell-quality-control | `UpsellModel`; Verhalten ungeprüft |
| FR-066 | Throttling | 3/Prompt, 10/Session, 8 s Abstand | MUST | `nur Profil full` | mobile-upsell-suggestions | `max-suggestions=3` im Backend; 10/Session und 8 s im Client ungeprüft |
| FR-067 | Telemetrie ohne Tracking | Events ohne Kunden-Identität | MUST | `erfüllt` | mobile-upsell-suggestions | `UpsellEventEntity`, V11. Gespeichert wird ein gehashter `session_hash`; „ohne jede Kennung“ gilt nicht. |
| FR-068 | Store-Tap-Gating | Plan-Preload erst nach manueller Filialwahl | SHOULD | `nur Profil full` | ios-store-map-experience | `UpsellModel.authorizePlanPreloading`; ungeprüft |
| FR-069 | Rate Limit | 429 bei Missbrauch (20 Anfragen / 600 s) | SHOULD | `teilweise` | mobile-upsell-suggestions | `B/config/MobileRateLimitFilter.java`. Schlüssel ist der erste `X-Forwarded-For`-Wert und vom Client steuerbar; der Limiter ist umgehbar (OP-11). |
| FR-070 | Schlüssel nur serverseitig | OpenAI-Key nie im Client | MUST | `erfüllt` | mobile-upsell-suggestions | `application.properties` (Umgebungsvariable); kein Schlüssel in `A/` |

### 5.3 Backend, Katalog, Layout (FR-071 – FR-090)

| ID | Titel | Beschreibung | Prio | Stand | OpenSpec | Nachweis / Anmerkung |
| --- | --- | --- | --- | --- | --- | --- |
| FR-071 | Mobile Store-Liste | aktive, freigegebene Filialen mit Adresse/Koordinaten | MUST | `erfüllt` | mobile-store-detection | `B/admin/service/MobileStoreService.java` (filtert `released = true`) |
| FR-072 | Beacon-Identitäten | normalisiert, dedupliziert, nur aktive | MUST | `erfüllt` | mobile-store-detection | `B/resource/mobile/MobileStoreResource.java` |
| FR-073 | Store per Beacon | UUID (+Major/Minor), nur aktive Zuordnung | MUST | `erfüllt` | mobile-store-detection | `MobileStoreService.findStoreByBeacon`; prüft `released` nicht, siehe FR-112 |
| FR-074 | Aktuelles Filial-Layout | anonym, mit `fallback`-Flag und ETag | MUST | `erfüllt` | store-layout-management | `MobileStoreService.getCurrentLayoutWithEtag`, `LayoutEtag`; prüft `released` nicht, siehe FR-112 |
| FR-075 | Produktsuche | OpenSearch, fuzzy, begrenzt, store-aware | MUST | `erfüllt` | product-catalog-search | `ProductResource` `/search`, `OpenSearchService` |
| FR-076 | Kategorien | Liste, Lookup per Code | SHOULD | `erfüllt` | product-catalog-search | `CategoryResource` |
| FR-077 | Rezept-API mobil | Liste, Suche, Detail, Mapping | MUST | `erfüllt` | recipe-catalog-shopping | `B/resource/mobile/MobileRecipeResource.java` |
| FR-078 | Upsell-API | plan, suggestions, events, dismiss | SHOULD | `erfüllt` | mobile-upsell-suggestions | `MobileUpsellResource` |
| FR-079 | Layout-Versionierung | Draft/Active/Archived, ein aktives je Filiale | MUST | `erfüllt` | store-layout-management | `StoreLayoutAdminService`; explizites `activate:false` erzeugt DRAFT, auch für die erste Version. Veröffentlichung siehe FR-115. |
| FR-080 | Legacy-Global-Layout | GET anonym, POST nur Admin | MUST | `erfüllt` | store-layout-management | `LayoutResource` (`@RolesAllowed("admin")`); früher 🟡, behoben |
| FR-081 | Katalogpflege | Produkt-/Kategorie-Upsert, Bulk | MUST | `erfüllt` | catalog-maintenance-operations | `ProductResource` `/bulk`, `AdminProductResource` |
| FR-082 | Index-Verwaltung | Anlegen/Löschen nur Admin | MUST | `erfüllt` | catalog-maintenance-operations | `AdminResource` (`@RolesAllowed("admin")`); `AdminIndexResourceTest` prüft 401/403/200 |
| FR-083 | PDF-Konvertierung/Export | nur Admin, 10 MB | SHOULD | `nicht verdrahtet` | pdf-catalog-import | `ImportResource`, `ExportResource` (admin, `LegacyWriteSecurityMatrixTest`), 10-MB-Konstante in `PdfImportService`; weder Admin-UI noch App rufen die Endpunkte auf |
| FR-084 | Produktiver PDF-Import | validiert, auditierbar, atomar | COULD | `erfüllt` | pdf-catalog-import | `BelegplanImportResource`, V22, `U/BelegplanImportPanel.tsx`; atomar über Import-Sitzung (FR-126) |
| FR-085 | OpenAPI-Vertrag | exportiert, versioniert, CI-geprüft | SHOULD | `erfüllt` | shared-api | `api/openapi/indooro-mobile.yaml`, `.github/workflows/ci.yaml` (oasdiff) |

### 5.4 Admin-Plattform und Betrieb (FR-091 – FR-110)

FR-109 und FR-110 sind nicht vergeben. Neue Anforderungen beginnen bei FR-111.

| ID | Titel | Beschreibung | Prio | Stand | OpenSpec | Nachweis / Anmerkung |
| --- | --- | --- | --- | --- | --- | --- |
| FR-091 | Login/Logout | Keycloak OIDC, `/admin/*` geschützt | MUST | `umgesetzt, ungeprüft` | admin-authentication | `application.properties`; Tests laufen mit `%test.quarkus.oidc.enabled=false`, echter Keycloak-Login nicht geprüft |
| FR-092 | Rollen & Scopes | `admin`, `region-manager`, `store-manager`, `store-editor`, `store-viewer` über `sub` | MUST | `umgesetzt, ungeprüft` | admin-role-access-control | `B/admin/service/AdminRole.java`; Rollenprüfung in Tests mit Test-Identität, nicht gegen echten Keycloak. Geändert 2026-12: fünf statt drei Rollen (siehe FR-119). |
| FR-093 | Regionen | anlegen, bearbeiten, archivieren | MUST | `umgesetzt, ungeprüft` | admin-platform-management | `RegionAdminResource`; Schreiben nur `admin`, `region-manager` liest. Anlegen läuft in `StoreOnboardingFullRunIT` (nicht in CI); Bearbeiten und Archivieren nur gemockt getestet. |
| FR-094 | Filialen | CRUD, Koordinaten, Detail mit Audit/Beacons/Layouts, Freigabe | MUST | `erfüllt` | admin-platform-management | `StoreAdminResource` |
| FR-095 | Beacons | CRUD, Bulk, frei/zugeordnet, Assign/Release | MUST | `erfüllt` | admin-platform-management | `BeaconAdminResource`, `U/BeaconInventoryImport.tsx` |
| FR-096 | Layout-Editor | Werkzeuge, Canvas, Inspector, Versionen, Veröffentlichen | MUST | `erfüllt` | store-layout-management | `U/editor/LayoutEditor.tsx`. React-Editor nur mit `?storeId=`, sonst `LegacyEditorRoute`. Geändert 2026-12: „Aktivieren“ heißt „Veröffentlichen“ (FR-115). |
| FR-097 | Produkte (Admin) | Liste, Upsert, Löschen | MUST | `erfüllt` | admin-platform-management | `AdminProductResource`, `U/ProductsPage.tsx` |
| FR-098 | Rezepte (Admin) | CRUD, Zutaten, Schritte, Tags, Publish/Archive | MUST | `erfüllt` | admin-platform-management | `AdminRecipeResource`, `U/RecipesPage.tsx` |
| FR-099 | Produkt-Mapping-Auswahl | Combobox mit echter `productId` | MUST | `erfüllt` | admin-recipe-product-mapping-selection | `U/RecipesPage.tsx` sendet `productId` (Suche plus Auswahlliste, keine ARIA-Combobox); `RecipesPage.test.ts`, `tests/browser/recipes.spec.ts` |
| FR-100 | Änderungsprotokoll und Fehler-Logs | Änderungsprotokoll: `admin` alles, `region-manager`/`store-manager` ihren Scope; Fehler-Logs nur `admin` | MUST | `erfüllt` | admin-platform-management | `AuditEventResource`, `ErrorLogResource`. Geändert 2026-12: früher „nur Admin“. Details FR-121. |
| FR-101 | Mehrseitige Admin-UI | echte Unterseiten, rollenabhängige Navigation, React-SPA unter `/admin/next/` | SHOULD | `erfüllt` | admin-dashboard, admin-ui-bundle-gate | `U/main.tsx`, `U/routes.ts`. Geändert 2026-12: statt statischem HTML/JS; Legacy nur mit `?legacy=1`. |
| FR-102 | accessAngle-Semantik | Zugangsseite im Editor definieren und im Routing nutzen | SHOULD | `erfüllt` | store-layout-management | Editor-Feld `U/editor/LayoutEditor.tsx` (Default 90, Validierung in `editor.test.ts`). iOS wertet es aus: `K/IndooroNavigation/AccessCells.swift` (`sideCells`), Tests `AccessCellRouteTests`, `SpatialAccessVectorTests`. Offen ist nur die dokumentierte Bedeutung von 0° (OP-01). |
| FR-103 | Lokaler Stack | Keycloak + OpenSearch via Compose, Postgres lokal | MUST | `umgesetzt, ungeprüft` | local-dev-stack | `docker-compose.yml`; Lauf nicht geprüft |
| FR-104 | LeoCloud-Deployment | Namespace, Manifeste, Rollout | MUST | `teilweise` | deployment-operations | `k8s/backend.yaml` (Image `340d234`), Rollout manuell nach `docs/engineering/ABSCHLUSS.md`; kein Namespace-Manifest, kein automatischer Test. Live-Keycloak weicht vom Manifest ab. |
| FR-105 | Coverage-Report | JaCoCo HTML/XML | SHOULD | `erfüllt` | backend-test-coverage-reporting | `backend/indooro_server/pom.xml` |
| FR-106 | iOS-CI | Build + Tests | SHOULD | `erfüllt` | ios-client-architecture | `.github/workflows/ios.yaml` (Build, Swift-Suites, UI-Tests bei Pull Requests), `swift-linux.yaml` (portabler `IndooroKit`-Kern auch bei Push auf `main`) |
| FR-107 | Sichere Prod-Defaults | kein Default-Secret, CORS-Liste | MUST | `erfüllt` | backend-core | `application.properties`: CORS-Liste per Umgebung; OIDC-Secret nur im Profil `%dev` mit Default |
| FR-108 | Kunden-Web | Kompatibilitätsoberfläche, anonym | COULD | `umgesetzt, ungeprüft` | customer-web-experience | `…/META-INF/resources/customer/`; nur mit gemockten APIs getestet |

### 5.5 Nicht-Ziele

| ID | Nicht-Ziel | Quelle | Stand | Nachweis / Anmerkung |
| --- | --- | --- | --- | --- |
| NG-01 | Serverseitige Speicherung von Kundenpositionen / Live-Tracking | project-overview, mobile-store-detection | `erfüllt` | Server speichert keine Positionen. Die App ortet fortlaufend auf dem Gerät, siehe 5.6. |
| NG-02 | Kundenkonten, Login in der App, Listen-Sync über Geräte | mobile-shopping-lists | `erfüllt` | kein Code. Geparkte Changes `add-shopping-list-sync-api`, `add-ios-shopping-list-sync-client` würden das verletzen. |
| NG-03 | Android-App | mobile-positioning-navigation | `erfüllt` | `android/` enthält nur Dokumente |
| NG-04 | Mehrstöckige Filialen | store-layout-management | `erfüllt` | Spec schließt es aus |
| NG-05 | Turn-by-Turn-Sprachansagen | mobile-positioning-navigation | `erfüllt` | Guidance-Modell und Scheduler in `K/IndooroNavigation` sind nicht in die App verdrahtet; keine Sprachausgabe in `A/` |
| NG-06 | Marketing-/Kaufanalysen, personalisierte Werbung | project-overview | `teilweise` | Angebote (FR-122) und Upsell-Events (FR-067) existieren; Pfadanalyse ist nur geplant. Siehe 5.6. |
| NG-07 | Live-Bestand aus ERP/Kasse | project-overview | `erfüllt` | Verfügbarkeit wird manuell gepflegt (FR-127) |
| NG-08 | Push-Benachrichtigungen, Hintergrund-BLE | Blueprint ADR-008 | `erfüllt` | kein `UNNotification`, kein `UIBackgroundModes` in `A/` |

### 5.6 Abweichungen vom Projektauftrag

Nicht-Ziele im Projektauftrag (`README.md`): (1) Live-Tracking der Nutzerbewegungen, nur Startpunkt + Zielroute; (2) komplexe Kundenprofile oder Benutzerkonten; (3) Marketing- oder Verkaufsdatenanalyse; (4) App zum bloßen Bummeln ohne Ziel. Die folgende Tabelle zeigt, wo das Produkt darüber hinausgeht. Das Team entscheidet; dieses FSD legt nichts fest.

| Nr. | Auftrag | Heutiges Produkt | Offene Entscheidung |
| --- | --- | --- | --- |
| A1 | „Kein Live-Tracking, nur Startpunkt + Zielroute“ | Die App ortet fortlaufend auf dem Gerät (`PositioningPipeline`), plant bei Abweichung neu und führt eine Mehrstopp-Tour. Nichts geht an den Server (NG-01 gilt). Ortung ist beim Start aus. | README-Wortlaut anpassen oder Funktion zurückbauen |
| A2 | „Keine Marketing-/Verkaufsdatenanalyse“ | Angebote mit Platzierungen (FR-122) und Upsell-Events `shown/accepted/dismissed` mit gehashter Session (FR-067). | Umfang als zulässig erklären oder begrenzen |
| A3 | wie A2 | Geparkte Changes `add-anonymous-path-analytics`, `add-app-path-analytics-collector`, `add-admin-path-heatmap-page`: Pfadanalyse mit Heatmap. Kein Code. Klarster Bruch mit dem Auftrag, falls gebaut. | bauen oder streichen |
| A4 | „Keine Benutzerkonten“ | Geparkte Changes `add-shopping-list-sync-api`, `add-ios-shopping-list-sync-client`: Serverkopie von Listen. Kein Code. | bauen oder streichen |
| A5 | „Kein Bummeln ohne Ziel“ | Filial-Übersicht, Kategorie-Browse (FR-022) und Rezepte (`full`) sind explorativ. Schwache Abweichung. | hinnehmen |
| A6 | „Einfaches Backend / einfacher Editor“ | Freigabe, Readiness, Änderungsprotokoll, fünf Rollen, Aufbewahrung, Importe. Kein Nicht-Ziel, aber Umfang weit über „einfach“. | Umfang bestätigen |

### 5.7 Filial-Freigabe und Readiness (FR-111 – FR-114)

| ID | Titel | Beschreibung | Prio | Stand | OpenSpec | Nachweis / Anmerkung |
| --- | --- | --- | --- | --- | --- | --- |
| FR-111 | Filial-Freigabe und Widerruf | Ein Admin gibt eine Filiale frei und kann die Freigabe widerrufen. `StoreEntity.released` steht standardmäßig auf `true`. | MUST | `erfüllt` | keine Capability (aktiver Change `add-store-release-gate`, 9/10 Aufgaben) | `B/resource/admin/StoreAdminResource.java` (`/release`, `/withdraw`), V20; `StoreReleaseGateTest`, `tests/browser/store-detail.spec.ts` |
| FR-112 | Freigabe in allen Mobile-Endpunkten | Eine nicht freigegebene Filiale ist für die Kunden-App unerreichbar: Liste, Beacon-Suche, Layout, Angebote, Offline-Paket, Routenreihenfolge. | MUST | `teilweise` | keine Capability | Nur Store-Liste (`MobileStoreService`) und Angebote filtern `released`. Beacon-Suche, Layout, Offline-Paket und `route-order` prüfen es nicht. Siehe OP-06. |
| FR-113 | Freigabe nur bei grüner Readiness | Eine Filiale SOLL nur freigegeben werden, wenn die Readiness-Prüfung bestanden ist. | SHOULD | `offen` | keine Capability (Changes `add-staged-store-readiness`) | Freigabe verlangt kein Readiness-Ergebnis. Siehe OP-06. |
| FR-114 | Einrichtungs-Checkliste | Je Filiale zeigt die Admin-UI Grundriss, Eingang, Beacons und Produkte mit Regal; eine Übersicht listet alle Filialen. | SHOULD | `teilweise` | keine Capability (Changes `add-store-setup-checklist`, `add-store-list-readiness-overview`) | `StoreReadinessResource`, `U/ReadinessPage.tsx`, `U/StoreSetupSection.tsx`, V19; Checkliste je Filiale getestet. Die Übersicht über alle Filialen fehlt (`add-store-list-readiness-overview`, 0 Aufgaben erledigt). |

### 5.8 Layout-Veröffentlichung und Editor (FR-115 – FR-118)

| ID | Titel | Beschreibung | Prio | Stand | OpenSpec | Nachweis / Anmerkung |
| --- | --- | --- | --- | --- | --- | --- |
| FR-115 | Entwurf, Veröffentlichung, Rollback | Layout-Änderungen werden als Entwurf gespeichert und getrennt veröffentlicht. Veröffentlichungen sind nachvollziehbar und zurückrollbar. | MUST | `erfüllt` | store-layout-management | `StoreLayoutAdminResource` (`GET /publications`, `POST /versions/{id}/restore`), V25 `layout_publications`. Zusätzlich muss die Filiale freigegeben sein (FR-111). Tests `StoreLayoutDraftLifecycleTest`, `StoreLayoutAdminResourceRoleTest`. |
| FR-116 | Editor-Werkzeuge | Mehrfachauswahl, Vorlagen, Undo/Redo, Autosave, Routenvorschau, Erreichbarkeitsprüfung | SHOULD | `erfüllt` | store-layout-management, beacon-placement-planning | `U/editor/` (`TemplatePanel`, `RoutePreviewPanel`, `ReachabilityPanel`, `LocalDraftController`); Frontend-Tests in `U/`. Browser-Tests `editor-multiselect`, `editor-autosave`, `editor-route-preview`, `editor-reachability` (`admin-e2e.yaml`). |
| FR-117 | Grundriss als Unterlage | Bild/PDF/Vektor als kalibrierter Hintergrund; Vektorplan importierbar | SHOULD | `teilweise` | editor-floorplan-underlay | `StoreLayoutUnderlayResource`, V15, `U/editor/FloorplanImportPanel.tsx`, `PlanReviewPanel.tsx`. Vektorimport hat keine eigene Capability. Bild (PNG/JPEG) und SVG getestet; PDF wird abgelehnt (`U/editor/underlay.ts`). |
| FR-118 | Beacon-Inventar und Platzierungsplanung | Beacon-Inventar per CSV importieren; Platzierung planen und prüfen (Abdeckung) | SHOULD | `erfüllt` | beacon-placement-planning | `B/admin/service/BeaconInventoryPlanner.java`, `U/BeaconInventoryImport.tsx`, `U/editor/CoveragePanel.tsx`. Tests `BeaconInventoryPlannerTest`, `beaconInventoryCsv.test.ts`, `tests/browser/beacons.spec.ts`, `editor-coverage.spec.ts`. |

### 5.9 Rollen und Zugriffszuweisungen (FR-119 – FR-120)

| ID | Titel | Beschreibung | Prio | Stand | OpenSpec | Nachweis / Anmerkung |
| --- | --- | --- | --- | --- | --- | --- |
| FR-119 | Rollen `store-editor` und `store-viewer` | `store-editor` schreibt in einer Filiale, `store-viewer` liest nur. Beides wird serverseitig durchgesetzt. | MUST | `erfüllt` | admin-role-access-control | `AdminRole.java`, V27, `U/routes.ts`; UI-Schreibknöpfe je Rolle in `canManageBeacon`, `canArchiveBeacon` (`BeaconsPage.tsx`) und `productControls` (`ProductsPage.tsx`); der Change `hide-write-controls-for-store-viewer-on-beacons-and-products-pages` ist noch nicht archiviert. Serverseitige Durchsetzung getestet in `StoreStaffRoleMatrixTest`, `StoreStaffRoleResourceTest`. |
| FR-120 | Zugriffszuweisungen | Admins verwalten Zugänge (Subject → Rolle/Scope) und deaktivieren sie. | SHOULD | `erfüllt` | admin-role-access-control | `AccessAssignmentResource`, `U/AccessAssignmentsPage.tsx`. Tests `AccessAssignmentResourceTest`, `tests/browser/access-assignments.spec.ts`. |

### 5.10 Änderungsprotokoll (FR-121)

| ID | Titel | Beschreibung | Prio | Stand | OpenSpec | Nachweis / Anmerkung |
| --- | --- | --- | --- | --- | --- | --- |
| FR-121 | Unveränderliches Änderungsprotokoll | Admin-Änderungen stehen in einem unveränderlichen, nach Scope filterbaren Protokoll. Ein Eintrag lässt sich nicht ändern oder löschen. | MUST | `erfüllt` | admin-platform-management | `AuditEventResource`, V28 (append-only), `U/AuditLogPage.tsx`; aktiver Change `audit-beacon-moves-between-stores`. `AuditLogGuardPostgresIT` (Ändern und Löschen abgelehnt), `tests/browser/audit-log.spec.ts`. |

### 5.11 Angebote (FR-122 – FR-123)

| ID | Titel | Beschreibung | Prio | Stand | OpenSpec | Nachweis / Anmerkung |
| --- | --- | --- | --- | --- | --- | --- |
| FR-122 | Angebote pflegen | Marktleitung pflegt Angebote und Platzierungen; die Mobile-API liefert nur Angebote freigegebener Filialen. | SHOULD | `erfüllt` | store-offers | `StoreOfferAdminResource`, `MobileOfferResource`, V26, `U/OffersPage.tsx`. Tests `MobileOfferResourceTest` (nicht freigegebene Filiale 404), `StoreOfferAdminResourceTest`, `tests/browser/offers.spec.ts`. |
| FR-123 | Angebot als Zwischenstopp | Die App bietet ein Angebot als Zwischenstopp in der Route an. | COULD | `nicht verdrahtet` | store-offers | `K/IndooroNetworking/StoreOffersEndpoint.swift`, `K/IndooroModels/OfferStopRules.swift`; kein Aufruf aus `A/`. Aktiver Change `add-ios-offer-stop-in-route`. |

### 5.12 Offline-Paket (FR-124 – FR-125)

| ID | Titel | Beschreibung | Prio | Stand | OpenSpec | Nachweis / Anmerkung |
| --- | --- | --- | --- | --- | --- | --- |
| FR-124 | Offline-Paket im Backend | Das Backend liefert je Filiale ein Paket (Manifest + Teile). | SHOULD | `erfüllt` | mobile-offline-store-package | `MobileOfflinePackageResource`; prüft `released` nicht (FR-112). Test `MobileOfflinePackageResourceTest` (Manifest, Teile, ETag). |
| FR-125 | Offline-Paket in der App | Die App lädt das Paket und erkennt Filialen offline. | SHOULD | `nicht verdrahtet` | mobile-offline-store-package | `K/IndooroOfflinePackage` ist nicht in die App gelinkt. Aktive Changes `add-ios-offline-store-package-client`, `add-ios-offline-store-detection-from-stored-packages`. |

### 5.13 Katalog, Verfügbarkeit, Route (FR-126 – FR-130)

| ID | Titel | Beschreibung | Prio | Stand | OpenSpec | Nachweis / Anmerkung |
| --- | --- | --- | --- | --- | --- | --- |
| FR-126 | Katalog-Import als Sitzung | Import läuft als Sitzung mit Vorschau, Anwenden und Rollback. | MUST | `erfüllt` | catalog-maintenance-operations | `CatalogImportSessionResource`, V21, `U/CatalogImportSessionPanel.tsx`. Tests `CatalogImportSessionResourceTest`, `CatalogImportRollbackTest`, `tests/browser/catalog-import-session.spec.ts`. |
| FR-127 | Verfügbarkeit und Umlagerung | Produkte bilden Verfügbarkeit und Umlagerung ab. Nicht verfügbare Produkte werden nicht geroutet. | SHOULD | `teilweise` | catalog-maintenance-operations | `AdminProductAvailabilityResource`, `B/service/ProductAvailability.java`, `U/ProductAvailabilityDialog.tsx`. Admin-Seite getestet (`AdminProductAvailabilityResourceTest`); die App setzt die Verfügbarkeit nie, der Filter in `ShoppingStopResolver` greift daher nicht. |
| FR-128 | Suche mit Komposita und Produktschlüsseln | Die Suche versteht zusammengesetzte Wörter; Produkte haben stabile Schlüssel. | SHOULD | `erfüllt` | product-catalog-search | `CompoundQuerySplitter`, `ProductKeys`, `ProductKeyIndex`. Tests `CompoundQuerySplitterTest`, `ProductKeysTest`, `ProductKeyIndexTest`, `OpenSearchSearchQueryTest`. |
| FR-129 | Serverseitige Stoppreihenfolge | Das Backend bietet eine optimierte Reihenfolge der Stopps. | COULD | `nicht verdrahtet` | shopping-route-order | `MobileRouteResource` (`/route-order`); die App plant selbst mit `TourPlanner` und ruft den Endpunkt nicht auf |
| FR-130 | Listen-Aktualisierung per IDs | Die App aktualisiert Produktdaten einer Liste per `/api/products/by-ids`. | COULD | `nicht verdrahtet` | store-offers, shared-api | `ProductsByIdsEndpoint`, `ShoppingListRefreshCoordinator` (Tests vorhanden), kein Aufruf aus `A/`. Aktiver Change `add-shopper-list-refresh-by-ids`. |

### 5.14 QR-Anker (FR-131 – FR-132)

| ID | Titel | Beschreibung | Prio | Stand | OpenSpec | Nachweis / Anmerkung |
| --- | --- | --- | --- | --- | --- | --- |
| FR-131 | QR-Anker setzt Position | Ein gescannter QR-Anker setzt die Position und kalibriert. | SHOULD | `umgesetzt, ungeprüft` | qr-anchor-positioning | `A/Views/Scan/AnchorScannerView.swift`, `A/Views/Main/StoreMapPage.swift`; Kamera nur am Gerät prüfbar |
| FR-132 | Anker im Admin druckbar | Anker lassen sich im Admin drucken. | COULD | `erfüllt` | qr-anchor-positioning | `U/AnchorPrintPage.tsx`, `U/anchors.ts` (Tests `U/anchors.test.ts`). Browser-Test `tests/browser/anchor-print.spec.ts`. |

### 5.15 Ortungsstrategien und Guidance (FR-133 – FR-137)

| ID | Titel | Beschreibung | Prio | Stand | OpenSpec | Nachweis / Anmerkung |
| --- | --- | --- | --- | --- | --- | --- |
| FR-133 | Austauschbare Positionierungsverfahren | Verfahren sind über eine Registry austauschbar. In Release-Builds ist nur `trilateration` erreichbar; `gridBayes` nur in DEBUG. | MUST | `erfüllt` | positioning-strategy, mobile-positioning-navigation | `K/IndooroNavigation/PositioningStrategyRegistry.swift`, `GridBayes/`, Tests `GridBayes*Tests`; weitere Verfahren siehe 4.4 (kein Code) |
| FR-134 | Ortung beim Start aus | Beim Start ist die Ortung aus („Ohne Ortung“). Der Nutzer schaltet „Mit Ortung“ ein. | MUST | `umgesetzt, ungeprüft` | mobile-positioning-navigation | `BeaconManager.trackingMode = .debugNoBeacons`, `SettingsSheet.swift`; UI-Test nicht benannt |
| FR-135 | Richtungsanweisungen mit Banner | Die App zeigt Richtungsanweisungen (Guidance) als Banner. | COULD | `nicht verdrahtet` | keine Capability | `K/IndooroNavigation/GuidanceInstructions.swift` (Tests vorhanden); `GuidanceBannerView` nur in der eigenen Preview. Aktive Changes `add-guidance-instructions-model`, `add-ios-guidance-banner-ui`. |
| FR-136 | Positionsqualität und Halo | Die App zeigt Qualität der Position als Halo/Anzeige. | COULD | `nicht verdrahtet` | mobile-positioning-navigation | Zustand wird veröffentlicht, keine View liest ihn. Aktiver Change `add-positioning-quality-indicator`. |
| FR-137 | Geräte-RSSI-Offsets und Filial-Eintritt | Geräteabhängige RSSI-Offsets und `StoreEntryTracker` verbessern Ortung und Eintrittserkennung. | COULD | `nicht verdrahtet` | positioning-strategy | `DeviceRSSIOffsetEstimator` (nur CLI), `StoreEntryTracker`; kein Aufruf aus der App. Aktive Changes `add-device-rssi-offset-calibration`, `add-store-entrance-detection`. |

### 5.16 Feature-Profil (FR-138 – FR-139)

| ID | Titel | Beschreibung | Prio | Stand | OpenSpec | Nachweis / Anmerkung |
| --- | --- | --- | --- | --- | --- | --- |
| FR-138 | Feature-Profil `pilot`/`full` | Die App kennt ein Profil, das Rezepte, Upsell, AR und automatischen Filialwechsel schaltet. Ausgeliefert wird `pilot`. | MUST | `erfüllt` | ios-client-architecture | `A/App/AppEnvironment.swift` (`allowsExtendedFeatures`), `A/Info.plist` (`IndooroFeatureProfile`); Profil-Parsing wird in `MCindooroAppTests` getestet. Offene Produktfrage: OP-07. |
| FR-139 | Pilot: Filiale nur vorschlagen | Im Profil `pilot` schlägt ein Beacon-Treffer die Filiale nur vor („Filiale erkannt – öffnen?“). Das Layout lädt erst nach Bestätigung. | MUST | `umgesetzt, ungeprüft` | mobile-store-detection | `BeaconManager.swift`, Alert in `ContentView.swift`. Ersetzt FR-045 im Profil `pilot`. |

### 5.17 Studienmodus (FR-140)

| ID | Titel | Beschreibung | Prio | Stand | OpenSpec | Nachweis / Anmerkung |
| --- | --- | --- | --- | --- | --- | --- |
| FR-140 | Studiensitzungen mit anonymem Export | Die Testleitung fährt Studiensitzungen; Aufzeichnungen sind anonym und als CSV/JSONL exportierbar. Aufzeichnung und Export bleiben lokal. | SHOULD | `umgesetzt, ungeprüft` | pilot-study-mode, pilot-evaluation, recording-anonymisation | `A/Managers/StudySessionStore.swift`, `A/Views/Study/StudySessionView.swift`, `A/Utilities/NavigationRecorder.swift`; Format-Tests in `MCindooroAppTests` (Spec `ios-client-architecture`) |

### 5.18 Datenaufbewahrung (FR-141)

| ID | Titel | Beschreibung | Prio | Stand | OpenSpec | Nachweis / Anmerkung |
| --- | --- | --- | --- | --- | --- | --- |
| FR-141 | Aufbewahrung und Löschfristen | Der Betrieb steuert Aufbewahrung und Löschfristen für Protokolle, Events und alte Layout-Versionen. | SHOULD | `erfüllt` | data-retention | `B/admin/service/DataRetentionJob.java`, `RetentionPolicy.java`, `RetentionResource`; aktiver Change `bound-retention-lock-wait-per-store`. Tests `DataRetentionJobTest`, `DataRetentionServiceTest`, `RetentionResourceTest`. |

### 5.19 Admin-Werkzeuge und Labor (FR-142 – FR-143)

| ID | Titel | Beschreibung | Prio | Stand | OpenSpec | Nachweis / Anmerkung |
| --- | --- | --- | --- | --- | --- | --- |
| FR-142 | Theme-Umschalter, Diagnose, Suchindex | Die Admin-UI bietet Theme-Umschalter sowie Diagnose- und Suchindex-Seiten. | COULD | `erfüllt` | admin-dashboard, admin-ui-bundle-gate | `U/ThemeControl.tsx`, `U/DiagnosticsPage.tsx`, `U/SearchIndexPage.tsx`. Browser-Tests `theme.spec.ts`, `diagnostics.spec.ts`, `search-index.spec.ts`. |
| FR-143 | Labor-Werkzeuge | Beacon-Lab, Sim-Lab, Positioning-Lab und Replay bewerten Positionierung reproduzierbar. Entwicklungswerkzeug, kein Produktumfang. | COULD | `erfüllt` | positioning-lab, simulation-sensitivity-studies, synthetic-store-generation, ble-channel-model, spatial-store-model | `tools/beacon-lab`, `tools/sim-lab`. Alle Zahlen sind simuliert oder aus einem externen Datensatz; keine eigene Beacon-Messung im Repo. Tests in `sim-lab.yaml`, `beacon-lab.yaml`, `benchmark.yaml`. |

---

## 6. Sequenzdiagramme (UI → Netzwerk → Backend → Datenbank)

### 6.1 Filialerkennung per Beacon

```mermaid
sequenceDiagram
    autonumber
    participant CL as CoreLocation
    participant BM as BeaconManager
    participant API as Quarkus /api/mobile/stores
    participant SVC as MobileStoreService
    participant PG as PostgreSQL
    participant UI as ContentView / StoreContext
    BM->>API: GET /beacon-identities (Start, alle 60 s)
    API->>SVC: listBeaconIdentities()
    SVC->>PG: aktive Beacons mit aktiver Zuordnung
    PG-->>SVC: UUIDs
    SVC-->>BM: {"uuids":[…]}
    BM->>CL: startRangingBeacons(satisfying: constraints)
    CL-->>BM: didRange([CLBeacon])
    BM->>BM: RSSI ≥ −95? nicht pending/aktiv/Cooldown?
    BM->>API: GET /by-beacon?uuid=…&major=…&minor=…
    API->>SVC: findStoreByBeacon()
    SVC->>PG: Beacon per identityKey, sonst per UUID; aktive Zuordnung; aktive Filiale (released wird nicht geprüft)
    alt Treffer
        SVC-->>BM: 200 {store, matchedBeacon}
        alt Profil full
            BM->>API: GET /{storeId}/layout/current
        else Profil pilot
            BM-->>UI: Alert "Filiale erkannt – öffnen?"
            UI->>BM: Nutzer bestätigt
            BM->>API: GET /{storeId}/layout/current
        end
        API->>SVC: getCurrentLayoutWithEtag(storeId)
        SVC->>PG: aktive Layout-Version der Filiale, sonst default-layout.json (fallback=true); released wird nicht geprüft
        SVC-->>BM: 200 {storeId, layoutId, source, fallback, layout} + ETag
        BM->>BM: applyLayout → Graph, Constraints, Cache schreiben
        BM-->>UI: Indoor-Ansicht
    else Kein Treffer
        SVC-->>BM: 404
        BM->>BM: Cooldown 15 s, detectedStore=nil
    end
```

### 6.2 Manuelle Filialwahl und Produktroute

```mermaid
sequenceDiagram
    autonumber
    actor K as Kundin
    participant UI as Filialauswahl / Suchen / Karte
    participant AM as AppModel
    participant SC as StoreContext
    participant PS as ProductSearchStore
    participant API as Quarkus
    participant OS as OpenSearch
    participant NS as NavigationSession
    K->>UI: tippt Filiale an
    UI->>AM: selectStore(store)
    AM->>SC: select(store)
    SC->>API: GET /mobile/stores/{id}/layout/current
    API-->>SC: Layout
    SC-->>AM: layoutChanges
    AM->>UI: Auswahl schließen (im Profil full: Upsell-Preload freigeben)
    K->>UI: sucht "butter"
    UI->>PS: searchProducts("butter", size 80)
    PS->>API: GET /products/search?q=butter&size=80&storeId/storeCode
    API->>OS: multi_match fuzzy + Kompositazerlegung + term storeId
    OS-->>API: Treffer
    API-->>PS: [Product]
    K->>UI: tippt Ergebnis an
    UI->>AM: show(product)
    AM->>NS: setSingleTarget(Regal-Mittelpunkt)
    NS-->>UI: Zielblatt + Distanz
    K->>UI: "Weg zeigen"
    UI->>K: Routenlinie
```

### 6.3 Tour-Stopp erledigt → Upsell (nur Profil full, Backend-KI standardmäßig aus)

```mermaid
sequenceDiagram
    autonumber
    actor K as Kundin
    participant Map as Tourblatt
    participant SM as ShoppingSessionManager
    participant LM as ShoppingListManager
    participant Up as UpsellModel
    participant API as /api/mobile/upsell
    participant US as UpsellSuggestionService
    participant PG as PostgreSQL
    participant OS as OpenSearch
    participant AI as OpenAI
    Note over Map,Up: Vorab: preloadPlan bei Tour-Start / Stoppwechsel
    Up->>API: POST /plan {storeId, listId, current/completed IDs, opportunities}
    API->>US: plan()
    US->>PG: Cache nach contextHash
    alt Cache-Miss
        US->>OS: findUpsellCandidates(store, ≤150)
        alt OpenAI aktiv und erreichbar
            US->>AI: Ranking (nur Kandidaten-IDs)
            AI-->>US: {opportunities:[{id, suggestions}]}
        else OpenAI aus oder nicht erreichbar
            US->>US: deterministische fallback-Vorschläge (Spec verlangt leer, OP-08)
        end
        US->>US: IDs validieren, Duplikate/gelistete verwerfen
        US->>PG: upsell_suggestion_cache speichern
    end
    US-->>Up: {opportunities, source, expiresAt, debug}
    Up->>Up: cachedOpportunities[key]
    K->>Map: "Alles gefunden"
    Map->>SM: AppModel.completeCurrentStop → markCurrentStopDone
    SM->>LM: markItems(stop.items, .done)
    SM->>SM: sync → nächster Stopp als Routenziel
    Map->>Up: showOpportunity("station:shelf-…")
    alt Cache mit Vorschlägen ≥ 0,45
        Up-->>K: UpsellPromptSheet (≤ 3)
        Up->>API: POST /events {shown} (session_hash gespeichert)
        K->>Up: "Hinzufügen"
        Up->>LM: addProduct(addedFromUpsell=true)
        Up->>API: POST /events {accepted}
    else Plan noch unterwegs
        Up->>Up: PendingOpportunity (≤ 30 s)
    end
```

### 6.4 Rezept → Mapping → Liste (nur Profil full)

```mermaid
sequenceDiagram
    autonumber
    actor L as Lena
    participant RV as RecipeDetailView
    participant RS as RecipeStore
    participant API as /api/mobile/recipes
    participant Svc as RecipeService
    participant PG as PostgreSQL
    participant OS as OpenSearch
    participant LM as ShoppingListManager
    L->>RV: öffnet Rezept
    par Detail
        RS->>API: GET /{id}
        API->>Svc: detail (nur PUBLISHED)
        Svc->>PG: recipes, ingredients, steps, tags
        API-->>RS: RecipeDetail
    and Mapping
        RS->>API: GET /{id}/product-mapping?storeId&storeCode
        API->>Svc: mapping(store)
        Svc->>PG: ingredient_product_mappings (ACTIVE, Store oder global)
        Svc->>OS: Produktdaten/Layout-Code prüfen
        API-->>RS: {ingredients:[{status, product, candidates}]}
    end
    L->>RV: "Zur Einkaufsliste" → Sheet
    L->>RV: Liste + Zutaten wählen, "Hinzufügen"
    RV->>LM: addRecipeIngredients(recipe, mapping, includeFree, selected, listId)
    LM->>LM: gemappte → Produkt (Merge +1), sonst freier Eintrag
    LM->>LM: persist (lists.json)
    RV->>RV: Tab "Einkauf" (wenn Änderungen)
```

### 6.5 Liste teilen und importieren

```mermaid
sequenceDiagram
    autonumber
    actor A as Anna (Sender)
    participant SL as ShoppingListsPage
    participant LM as ShoppingListManager
    participant TS as ShoppingTransferService
    participant iOS as UIActivityViewController / AirDrop
    actor B as Mitbewohner (Empfänger)
    participant App2 as Indooro (Empfänger)
    A->>SL: "Artikel teilen" → Auswahl + Mengen → "Aus Liste senden"
    SL->>LM: makeTransferPackage(selections, .itemSelection)
    SL->>TS: writePackageToTemporaryFile → tmp/ShoppingTransfers/…indoorolist
    SL->>iOS: Share Sheet
    iOS-->>B: Datei
    iOS-->>SL: completed = true
    SL->>LM: removeSharedSelections (Mengen abziehen)
    SL->>SL: temporäre Datei löschen
    B->>App2: öffnet Datei
    App2->>TS: loadPackage (Security-Scope, Version 1, ≥ 1 Artikel)
    App2->>B: Import-Vorschau
    B->>App2: "In gewählte Liste zusammenführen"
    App2->>App2: mergePackage (offene Duplikate addieren)
```

### 6.6 Admin: Entwurf → Veröffentlichen → Freigabe → App

```mermaid
sequenceDiagram
    autonumber
    actor FL as Filialleitung / Redakteur
    actor AD as Admin
    participant Ed as Layout-Editor (/admin/next/editor/?storeId=)
    participant KC as Keycloak
    participant API as /api/stores/{id}/layout
    participant Svc as StoreLayoutAdminService
    participant ST as /api/stores (StoreAdminResource)
    participant PG as PostgreSQL
    participant App as iOS-App
    FL->>Ed: öffnet Editor
    Ed->>KC: OIDC Code Flow (Session-Cookie)
    Ed->>API: GET /editor-context
    API->>Svc: Scope-Prüfung (Rolle store-manager/store-editor → eigene Filiale)
    FL->>Ed: Regale, Beacons platzieren; Erreichbarkeit prüfen; Entwurf speichern (Autosave lokal)
    Ed->>API: POST /versions {layout, changeNote, activate:false}
    Svc->>PG: INSERT layout_versions (DRAFT, version_no+1) + Änderungsprotokoll
    FL->>Ed: "Veröffentlichen" (Validierung + Bestätigung)
    Ed->>API: POST /versions/{layoutId}/activate
    Svc->>PG: alte ACTIVE → ARCHIVED, neue → ACTIVE, INSERT layout_publications + Änderungsprotokoll
    opt Rollback
        FL->>Ed: Veröffentlichung wählen
        Ed->>API: POST /versions/{layoutId}/restore
    end
    AD->>ST: POST /api/stores/{id}/release
    ST->>PG: released = true (Readiness wird nicht verlangt)
    App->>API: GET /api/mobile/stores (nur released = true)
    App->>API: GET /api/mobile/stores/{id}/layout/current
    API-->>App: veröffentlichtes Layout (fallback=false), ETag
```

Die Layout-Routen liegen unter `/api/stores/{storeId}/layout` (`StoreLayoutAdminResource`), Freigabe und Widerruf unter `/api/stores/{storeId}/release|withdraw` (`StoreAdminResource`).

---

## 7. Nicht-funktionale Anforderungen

Es gibt keine eigene Beacon-Messung im Repo. Alle Genauigkeitszahlen stammen aus Simulation oder einem externen Datensatz. Keine Genauigkeit gilt als erreicht.

| ID | Kategorie | Anforderung | Quelle | Stand | Nachweis / Anmerkung |
| --- | --- | --- | --- | --- | --- |
| NFR-01 | Genauigkeit | ca. 1 m praktische Positionsgenauigkeit bei ≥ 3 Beacons | mobile-positioning-navigation | `offen` | nur simuliert; Messtag steht aus (`docs/engineering/ABSCHLUSS.md`); aktiver Change `establish-pilot-field-measurement` |
| NFR-02 | Stabilität | Blue Dot springt im Stand ≤ 2 m | mobile-positioning-navigation | `umgesetzt, ungeprüft` | Replay-/Labortests (`K/IndooroNavigation/NavigationReplay.swift`), kein Gerätenachweis |
| NFR-03 | Aktualität | Anzeige-Update ≤ 1 Hz, Tick 0,35 s | Pipeline-Parameter | `umgesetzt, ungeprüft` | `StabilizedNavigationConfig.swift`, viele Werte `provisional`; 0,35 s nicht belegt |
| NFR-04 | Suchlatenz | dokumentiertes Latenzziel der Produktsuche | product-catalog-search | `offen` | Spec nennt keine Zahl; Ziel nicht definiert; Benchmarks im Change `add-routing-and-search-performance-benchmarks` |
| NFR-05 | Performance | Tour-Snapshot ≤ 16 ms (25 Stopps, 40×30 m) | Change C | `umgesetzt, ungeprüft` | Test `LayoutGraphSnapshotTests.swift` vorhanden; Schwelle nicht geprüft |
| NFR-06 | Upsell-Latenz | Plan ≤ 25 s Client-Timeout, OpenAI ≤ 12 s | application.properties | `erfüllt` | `UpsellEndpoints.swift`, `application.properties` |
| NFR-07 | Datenschutz | keine Kunden-ID, keine Positionen, keine Geräte-ID im Backend | mehrere Specs | `teilweise` | Keine Positionen serverseitig. Upsell-Events tragen einen gehashten `session_hash`; der Rate-Limiter hält IPs im Speicher. Aufbewahrung siehe FR-141. |
| NFR-08 | Sicherheit | ATS, keine Secrets im Client, Admin-Routen rollenbasiert | Changes C/D | `teilweise` | `@RolesAllowed` an Admin-Ressourcen; Rate-Limit-Schlüssel spoofbar (FR-069); ATS-Ausnahme für localhost nur Debug-Local, ungeprüft |
| NFR-09 | Verfügbarkeit | Karte bleibt bei Netzverlust nutzbar | mobile-positioning-navigation | `erfüllt` | `LayoutCacheStore` + Bundle-Layout; Offline-Paket nicht verdrahtet (FR-125); Produktsuche offline nicht möglich |
| NFR-10 | Barrierefreiheit | VoiceOver-Labels, Dynamic Type bis AX-XL | Change C | `teilweise` | Accessibility-Modifier in `A/`; Nightly-Audit `.github/workflows/ios-a11y-audit.yaml` rot seit 2026-12-05 (gated nichts); AX-XL ungeprüft |
| NFR-11 | Sprache | Deutsch mit korrekten Umlauten | ios-recipe-experience | `teilweise` | Umlaut-Map in `RecipeModels.swift`; einzelne sichtbare Texte ohne Umlaute (z. B. „nicht mehr verfuegbar“ in `BeaconManager.swift`) |
| NFR-12 | Wartbarkeit | Swift 6 strict concurrency, modulare Pakete, Tests in CI | Change C | `teilweise` | `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Package.swift` Tools 6.0, CI-Tests; App-Target mischt Swift 6.0 und 5.0; `BeaconManager.swift` hat 2517 Zeilen |
| NFR-13 | Kosten | Upsell-Rate-Limit, Cache, Token-Debug | Upsell-Changes | `erfüllt` | Cache-TTL 60 min, Rate-Limit, KI standardmäßig aus |

---

## 8. Offene fachliche Punkte

| ID | Frage | Verantwortlich | Bezug | Stand |
| --- | --- | --- | --- | --- |
| OP-01 | Welche Richtung beschreibt `accessAngle` (0° = Norden/oben?)? Der Editor hat das Feld; die iOS-App wertet es in `AccessCells.sideCells` aus. Offen ist nur, ob die Richtung von 0° festgelegt und dokumentiert ist. | Team Admin/Editor, iOS | FR-102 | offen |
| OP-02 | Sind Layouts nordausgerichtet? Die App nimmt „−y = Norden“ an; sonst ist ein Filial-Nordwinkel nötig. | Team iOS | mobile-positioning-navigation | offen, ungeprüft |
| OP-03 | Soll die Marke „SPAR“ im UI erscheinen dürfen? | Auftraggeber | FR-027 | offen, ungeprüft |
| OP-04 | Soll die Layout-Versionswahl (`/layout/versions/{id}`) für Kund:innen sichtbar sein oder nur im Debug-Menü? | Team iOS | AUD-18 | offen, UI-Zugang ungeprüft |
| OP-05 | Welche manuellen Abnahmetests der Rezept-/Upsell-Changes gelten als bestanden? | Team | AUD-04 | erledigt: Team bestätigte die manuellen Tests am 2026-09-21 (`docs/RUNBOOK.md`) |
| OP-06 | Soll die Freigabe überall erzwungen werden (Beacon-Suche, Layout, Offline-Paket, Routenreihenfolge) und eine grüne Readiness verlangen? Heute filtern nur Store-Liste und Angebote. | Team Backend/Admin | FR-112, FR-113 | offen |
| OP-07 | Ist `pilot` gegenüber `full` ein Produktzuschnitt (Rezepte, Upsell, AR dauerhaft getrennt) oder ein Übergang? | Team, Auftraggeber | FR-138 | offen |
| OP-08 | Upsell ohne OpenAI: Code liefert deterministische `fallback`-Vorschläge, die Spec `mobile-upsell-quality-gates` verlangt eine leere Liste. Welche Seite ändert sich? | Team Backend | FR-063 | offen |
| OP-09 | Abweichungen vom Projektauftrag (Abschnitt 5.6): Live-Ortung und Neuberechnung, Angebote und Upsell-Events, geparkte Pfadanalyse und Listen-Sync. | Team, Auftraggeber | 5.6 | offen |
| OP-10 | `poi`-Elemente blockieren im iOS-Rastergraph (`IndoorGraph.footprintCells`), laut Spec `spatial-store-model` nicht. Welche Seite ändert sich? Registrierte Divergenz in `SpatialGridVectorTests.swift`. | Team iOS | FR-054 | offen |
| OP-11 | Rate-Limit-Schlüssel nutzt den vom Client steuerbaren ersten `X-Forwarded-For`-Wert. Welche vertrauenswürdige Quelle gilt? | Team Backend | FR-069 | offen |
| OP-12 | Mehrere Bibliotheken sind in `IndooroKit` gemerged, aber nicht in die App verdrahtet (Angebote, Offline-Paket, Listen-Refresh, Guidance-Banner, Qualität/Halo). Verdrahten oder zurückstellen? | Team iOS | FR-123, FR-125, FR-130, FR-135, FR-136 | offen |

## 9. Abdeckung FSD ↔ OpenSpec

Stand 2026-12-12: OpenSpec hat 77 Capabilities mit 1008 Anforderungen. Die 136 funktionalen Anforderungen dieses FSD verweisen auf 45 davon. Das FSD beschreibt fachliches Verhalten; es fasst zusammen und ersetzt die Einzelanforderungen in `openspec/specs/` nicht.

Die übrigen 32 Capabilities sind technische Anforderungen (Tests, CI, Simulation, Werkzeuge, Verträge, Dokumentation) und bewusst nicht Teil des FSD:

`admin-ui-e2e`, `backend-integration-testing`, `backend-observability`, `backend-performance-benchmarks`, `backend-property-testing`, `backend-test-port-safety`, `beacon-placement-optimization`, `beacon-plan-evaluation`, `benchmark-documentation-claims`, `benchmark-html-report`, `benchmark-store-families`, `ci-test-gates`, `contract-compatibility`, `demo-store-seed`, `documentation-integrity`, `domain-model`, `external-ble-datasets`, `field-recording-validation`, `keycloak-deployment`, `ops-script-tests`, `positioning-benchmark`, `project-overview`, `recording-format`, `replay-binary-provenance`, `simulation-crowd`, `simulation-lab`, `simulation-motion`, `swift-client`, `swift-core-property-testing`, `swift-navigation-core-portability`, `swift-spatial-conformance`, `ui-quality`.

Einstieg dafür: `docs/agents/SPECS.md` (Capability-Übersicht) und `docs/agents/generated/spec-status.md` (Statusnotizen).

