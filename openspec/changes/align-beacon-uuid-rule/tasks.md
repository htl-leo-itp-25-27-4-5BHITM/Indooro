## 1. Specification

- [x] 1.1 Replace the beacon UUID clause of "Admin forms validate before submitting" by the 32-digit iBeacon rule and add the too-short scenario (delta spec).
- [x] 1.2 Update the status note of the requirement to name this change.

## 2. Proof

- [x] 2.1 `npx -y @fission-ai/openspec@1.3.1 validate --all --strict` passes.
- [ ] 2.2 After merge: archive the change so that `openspec/specs/admin-dashboard/spec.md` carries the new text (`openspec archive align-beacon-uuid-rule`), then drop the status note.
