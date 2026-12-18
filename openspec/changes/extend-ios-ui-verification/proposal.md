## Why

The redesign quality gates (`add-ui-quality-gates`) audit the main iOS screens, but only in the default (light) appearance and without the native list rename alert. Several iOS screens from the polish work were never checked in a simulator: the upsell sheet, the permission banner, study mode, the list transfer sheets and the store map after the final grid clip. The T3 device hub and the local iOS 18.6 simulator now make that evidence possible on the dev Mac.

## What Changes

- Extend `AccessibilityAuditUITests` so the main screens are also audited in dark appearance, and audit the list rename alert.
- Capture simulator evidence (light and dark, default and large Dynamic Type) for the screens the polish work never verified, using the `-uiTesting` fixtures, and fix real layout or copy defects found.
- Record the evidence under `docs/archive/polish/ios-screens/`.

## Impact

- Affected code: `swift/indooro-EinkaeuferFinal/MCindooroAppUITests/**`, SwiftUI views only where a real defect is found.
- Affected workflow: none; the nightly `ios-a11y-audit.yaml` picks up new tests automatically.
- Not covered: AR navigation and the camera scanner need a physical device.
