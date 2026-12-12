## Context

Verified state (worktree of `eng/integration`):

- `LayoutUnderlayDtos.SaveRequest` / `Response` carry `scaleMPerPx`, `offsetXM`, `offsetYM`, `rotationDeg`, `opacity`, `locked`. `LayoutUnderlayService.save` checks ranges (`checked(...)`: scale precision 16/10 and positive, offsets 14/6, rotation 9/4), writes an audit entry, and the table `layout_underlays` (V15) has `scale_m_per_px > 0`. Nothing about calibration points is stored.
- `LayoutEditor.tsx` draws the underlay as `<image x=offsetXM y=offsetYM width=widthPx*scale height=heightPx*scale transform="rotate(rotationDeg cx cy)">` with `cx = offsetXM + width/2`, `cy = offsetYM + height/2`, clipped to the grid. When `scaleMPerPx` is null it falls back to `gridSize.width / widthPx`. SVG rotation is clockwise on screen (y down).
- `UnderlayPanel.tsx` calibration dialog: click or type two pixel points, enter a distance, optional horizontal alignment. `underlay.ts` holds `calibratedScale`, `calibrationRotation`, `prepareUnderlay` (image is down-scaled client side to at most 4000 px; stored `widthPx`/`heightPx` are those of the stored image, and the dialog uses the same pixel space).
- Editor coordinates: 1 unit = 1 m, origin top-left, x right, y down (AD-4, `LAYOUT_CONVENTIONS.md`). Underlay is not part of layout versions and never reaches mobile (existing spec requirement).

## Goals / Non-Goals

**Goals:**
- Place and scale a plan image onto the grid in one operation from two known points.
- Show how well an extra point agrees (residual in metres).
- Keep the stored model unchanged and the maths pure, deterministic and unit-tested.

**Non-Goals:**
- Storing calibration points or a calibration history.
- Non-similarity transforms (mirror, shear, perspective).
- Any layout JSON, API, migration or readiness change.
- Vector plans (EP-13).

## Decisions

### 1. Model: similarity transform expressed in the existing fields

For an image of `W x H` pixels, scale `s` (m/px), rotation `theta` (degrees, clockwise on screen) and offset `o = (offsetXM, offsetYM)`, the grid position of image pixel `p` is

```
c = s * (W/2, H/2)
g(p) = o + c + R(theta) * (s*p - c)       R(theta) = [[cos, -sin], [sin, cos]]
```

This is exactly what the SVG `rotate(theta cx cy)` of the editor renders (y down). Given reference pairs `(p1, g1)`, `(p2, g2)`:

- `s = |g2 - g1| / |p2 - p1|`
- `theta = atan2(g2 - g1) - atan2(p2 - p1)` in degrees, normalised to (-180, 180]
- `o = g1 - c - R(theta) * (s*p1 - c)`

Alternatives: (a) keep distance-only calibration and add "move so that point A lands on grid X,Y" as a second step (two interacting steps, no residual, rejected); (b) least squares over many points (needs more UI, more fields; a third point as check covers the real need); (c) full affine with the third point (distorts rectangles, hides user error, rejected).

### 2. Residual check with an optional third point

With a third pair `(p3, g3)` the predicted `g(p3)` from the fitted transform is compared with `g3`; `residualM = |g(p3) - g3|`. Warning threshold `0.5 m` (matches the +/- 0.5 m survey accuracy in `STORE_DATA_ENTRY`, audit section 6.2 step 2), shown as text with `role="status"`, never blocks saving. The scale error implied by the two main points is also shown: relative difference between `|p2-p1|*s` and the entered grid distance is zero by construction, so no second number is shown for it.

### 3. Validation (all errors German, thrown by the pure function as `Error`)

- Pixel points closer than 1 px: reuse the rule of `calibratedScale`.
- Grid points closer than 1 m: rejected ("Referenzpunkte müssen mindestens 1 m auseinander liegen"), because the angle error grows as the baseline shrinks.
- Any value not finite; grid coordinates outside `[0, 1000]` (grid maximum is 1000 x 1000: `LayoutDocumentValidator.MAX_GRID_DIMENSION = 1_000`, error "gridSize muss groesser als 0 und hoechstens 1000 x 1000 sein."); pixel points outside the image.
- Results are rounded to the backend precision before sending: scale 10 decimals, offsets 6, rotation 4. A rounded scale of 0 is rejected.
- Rotation is normalised into the storable range (|theta| < 10^5 holds trivially).

### 4. UI

Dialog gets a mode switch (radio group, "Entfernung" default, "Referenzpunkte"). In reference mode the existing click and type inputs for points 1 and 2 stay, each point gets two number inputs "Rasterposition X (m)" and "Rasterposition Y (m)"; point 3 is optional ("Kontrollpunkt"). Clicking the preview fills the next free point. Save calls `save({scaleMPerPx, rotationDeg, offsetXM, offsetYM})` once (one PUT, one audit entry). Locked underlay: controls disabled as today. All labels German, keyboard operable, axe clean.

### 5. Data honesty

Values are operator input and image geometry; nothing is labelled `measured`. The dialog states that accuracy depends on how exactly the operator knows the grid coordinates of the reference points.

## Risks / Trade-offs

- Wrong reference coordinates give a confidently wrong plan: mitigated by the optional check point and the residual text, not eliminated.
- Image is down-scaled client side before upload; pixel coordinates refer to the stored image (as today). A re-upload resets scale (service: `scaleMPerPx = null` on new image) and the operator calibrates again.
- Rotation about the image centre stays the stored convention; changing it would break existing underlays.

## Migration

None. Existing underlays keep their values.

## Open Questions (for the team)

1. Should the reference points be stored (new nullable column or JSON) so a later session can re-open and re-check the calibration? This change does not store them; storing needs a Flyway migration and an OpenAPI change (contract lane, one change at a time).
2. Should an uncalibrated underlay (`scaleMPerPx` null) appear as a readiness INFO finding (audit 03 line 152)? Belongs to readiness (EP-16), not here.
3. Is 0.5 m the right warning threshold for the residual?
