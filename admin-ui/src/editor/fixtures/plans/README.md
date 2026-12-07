# Floor-plan fixtures (vector import)

Generated round-trip plans (do not edit by hand; regenerate from `admin-ui/`):

```
node scripts/generate-plan-fixtures.mjs ../docs/pilot-readiness/kit/spar-markt/spar-markt-layout.json src/editor/fixtures/plans/spar-markt.svg
node scripts/generate-plan-fixtures.mjs ../backend/indooro_server/src/main/resources/default-layout.json src/editor/fixtures/plans/default-layout.svg
node scripts/generate-plan-fixtures.mjs ../docs/pilot-readiness/kit/demo/demo-layout.json src/editor/fixtures/plans/demo.svg
```

Hand-written fixtures: `unitless`, `with-curves`, `with-use`, `rotated-30`, `hidden-layer` and the hostile
`hostile-doctype`, `hostile-external-entity`, `hostile-script`, `hostile-use-href`, `hostile-nan`. The
deeply nested, oversized and 60 000-element hostile files are generated in the tests (too large to commit).
All files are synthetic; none is a real store plan.
