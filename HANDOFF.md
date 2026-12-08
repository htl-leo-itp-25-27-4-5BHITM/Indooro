# HANDOFF: iOS map shows the whole store
Goal: the iOS map opens with the complete store visible (Spar layout 32x25) and shows one clean label per zone.
OpenSpec: show-whole-store-on-ios-map-start. Integration branch: claude/ios-map-overview-fix (from origin/main 0580d625).
Packages:
- A camera: MapView.swift, StoreMapPage.swift. Branch claude/ios-map-overview-camera.
- B labels: ShelfView.swift, new Views/Components/MapZoneLabels.swift, unit tests. Branch claude/ios-map-zone-labels.
- Integration (orchestrator): wire `MapZoneLabelLayer(elements:pixelsPerMeter:zoomScale:)` into MapView, simulator check.
Contract: `ShelfView(element:pixelsPerMeter:showsTitle: Bool = true)`; label layer is floor-sized, floor coordinates, no hit testing, accessibility hidden.
Decisions: no rotation of the floor (32x25 fits portrait width); whole store beats "fill the height".
Status: packages delegated.
