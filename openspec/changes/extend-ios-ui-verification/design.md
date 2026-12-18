## Decisions

- Dark audits reuse the existing `audit(_:)` helper and fixtures; appearance is set per test via the launch argument `-AppleInterfaceStyle Dark` (or the app's own appearance override if it has one). Exclusions follow the existing rule: exact test, issue type and element, with run id and screenshot evidence.
- Simulator evidence is captured locally on the iOS 18.6 simulator (`Indooro-A11y`), because the app deployment target is 18.5. The CI audit keeps its pinned iOS 26.2 runtime.
- Screens that need hardware (AR, camera scanner, BLE positioning) stay out of scope.

## File ownership

| Package | Owner | Files |
|---|---|---|
| P1 dark + rename audit | Codex `ios-audit-dark` | `MCindooroAppUITests/AccessibilityAuditUITests.swift`, `UITestSupport*`, view fixes |
| P2 simulator evidence | Claude subagent | `docs/archive/polish/ios-screens/**`, `docs/archive/polish/ios-tokens/**`, `add-ui-quality-gates/tasks.md` 3.7 |
