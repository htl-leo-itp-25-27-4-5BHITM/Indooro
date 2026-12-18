## ADDED Requirements

### Requirement: Underlay can be aligned to the grid by two reference points
The layout editor SHALL let a user with layout rights for a store align an uploaded floor plan underlay by giving two reference points, each as an image position in pixels and a known grid position in meters (origin top-left, x right, y down, 1 unit = 1 m). The editor SHALL compute uniform scale, rotation and offset so that both image points land on their grid positions, SHALL write the result into the existing underlay fields `scaleMPerPx`, `rotationDeg`, `offsetXM` and `offsetYM` with one save, and SHALL NOT add scale, calibration or underlay data to the layout document. The result SHALL NOT mirror or shear the image. The existing distance-only calibration SHALL keep working unchanged.

#### Scenario: Two reference points place the plan
- **GIVEN** an uploaded underlay of 1000 x 600 px, point 1 at pixel (100, 100) known to be grid (10, 20) and point 2 at pixel (900, 100) known to be grid (50, 20)
- **WHEN** the user saves the reference alignment
- **THEN** the saved scale is 0.05 m per pixel, the rotation is 0 degrees and drawing pixel (100, 100) and (900, 100) with the editor transform yields grid (10, 20) and (50, 20)

#### Scenario: Rotated plan
- **GIVEN** an uploaded underlay of 1000 x 600 px, point 1 at pixel (0, 0) known to be grid (0, 0) and point 2 at pixel (100, 0) known to be grid (0, 10)
- **WHEN** the alignment is computed
- **THEN** scale is 0.1 m per pixel, rotation is 90 degrees clockwise and pixel (100, 0) maps to grid (0, 10)

#### Scenario: Layout document untouched
- **WHEN** the reference alignment is saved
- **THEN** exactly one underlay save request is sent and no layout version is created or changed

#### Scenario: Distance-only calibration unchanged
- **WHEN** the user chooses the default mode "Entfernung" and saves two points with a distance
- **THEN** only the scale (and optional horizontal rotation) is saved as before

### Requirement: Reference alignment is validated and checked
The reference alignment SHALL reject, with a German message and without saving, reference points whose image positions are closer than 1 pixel, whose grid positions are closer than 1 m, that are not finite numbers, whose grid positions lie outside 0 to 1000 m, or whose image positions lie outside the image. Values SHALL be rounded to the storage precision (scale 10, offsets 6, rotation 4 decimals) before saving. When an optional third check point is given, the editor SHALL show the deviation in meters between its predicted and entered grid position and SHALL warn when it exceeds 0.5 m; the warning SHALL NOT prevent saving.

#### Scenario: Reference points too close
- **WHEN** the user enters grid positions (5, 5) and (5.4, 5)
- **THEN** the dialog shows "Referenzpunkte müssen mindestens 1 m auseinander liegen" and nothing is saved

#### Scenario: Check point agrees
- **GIVEN** a fitted alignment and a third point whose entered grid position equals the predicted one within 0.01 m
- **THEN** the dialog shows the deviation and no warning

#### Scenario: Check point disagrees
- **GIVEN** a third point whose entered grid position differs from the predicted one by 1.2 m
- **THEN** the dialog shows a warning with the value 1.2 m and the save button stays enabled

#### Scenario: Locked underlay
- **GIVEN** the underlay is locked
- **THEN** the reference alignment controls are disabled
