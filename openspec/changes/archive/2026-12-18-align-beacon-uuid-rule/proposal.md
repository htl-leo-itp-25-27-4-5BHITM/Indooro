## Why

The requirement "Admin forms validate before submitting" in `openspec/specs/admin-dashboard/spec.md` says a beacon UUID is "8 to 40 hexadecimal or hyphen characters". The code does not do that, and should not: `normalizeBeaconUuid` in `admin-ui/src/BeaconsPage.tsx` accepts exactly 32 hexadecimal digits (hyphens allowed and ignored, at most 40 characters before stripping), and the backend refuses everything else (`BeaconIdentityUtil`: "Beacon UUID must contain exactly 32 hexadecimal characters."; `BeaconAdminService`: "Beacon UUID muss 32 hexadezimale Zeichen enthalten."). The 32-digit rule is the iBeacon rule: the UUID is 128 bit. A shorter value can never match a beacon advertisement, so a beacon registered with it could never be detected.

Decision of the owner, 2026-12-18: make the requirement precise to the 32-digit iBeacon rule. The code stays as it is.

## What Changes

- MODIFIED requirement "Admin forms validate before submitting": the beacon clause says the UUID consists of exactly 32 hexadecimal digits, hyphens allowed and ignored, at most 40 characters including hyphens, with the reason (iBeacon UUID is 128 bit). Everything else in the requirement is unchanged. One scenario is added: a beacon UUID that is too short.
- Status note of the requirement in `openspec/specs/admin-dashboard/spec.md` updated to point at this change.

## Capabilities

### Modified Capabilities

- `admin-dashboard`: requirement "Admin forms validate before submitting" (beacon UUID rule made precise; no behaviour change, the UI and backend already enforce it).

## Impact

- Spec text only. No code, API, migration or dependency change.
- Tests that already pin the rule: `admin-ui/src/BeaconsPage.test.ts`, backend beacon tests.
