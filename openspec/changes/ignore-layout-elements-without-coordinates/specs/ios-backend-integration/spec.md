## ADDED Requirements

### Requirement: Layout elements without coordinates are ignored
When the iOS app decodes a layout, an element of `elements` whose `x` or `y` is absent or `null` SHALL be ignored: it SHALL NOT appear in `LayoutData.elements`, it SHALL block no cell, and it SHALL NOT make the layout fail to decode. All other elements SHALL be kept in their original order and decoded exactly as before. Ignoring SHALL cover only an absent or `null` `x` or `y`: an element with a coordinate of another JSON type, an element that is not an object, and any other decoding error of an element that has both coordinates (a missing `id` or `type`, a value rejected by a numeric range rule) SHALL still make the layout decoding throw. Decoding a single `LayoutElement` directly SHALL still require `x` and `y`.

#### Scenario: One element without x
- **GIVEN** a layout with the elements `{"id":1,"type":"shelf","x":0,"y":0}`, `{"id":2,"type":"shelf","y":0,"width":1,"height":1}` and `{"id":3,"type":"shelf","x":2,"y":0}`
- **WHEN** the layout is decoded with `JSONDecoder`
- **THEN** decoding succeeds and `elements` has the ids 1 and 3 in this order

#### Scenario: Null coordinate
- **GIVEN** an element with `"x": 1` and `"y": null`
- **WHEN** the layout containing it is decoded
- **THEN** the element is ignored and the other elements are decoded

#### Scenario: Every element lacks a coordinate
- **GIVEN** a layout whose only elements lack `x` or `y`
- **WHEN** it is decoded
- **THEN** decoding succeeds with an empty `elements` array

#### Scenario: Wrong type is not missing
- **GIVEN** an element with `"x": "3"`
- **WHEN** the layout containing it is decoded
- **THEN** decoding throws `DecodingError.typeMismatch`

#### Scenario: Other element errors still fail the layout
- **GIVEN** an element with `x` and `y` but without `type`
- **WHEN** the layout containing it is decoded
- **THEN** decoding throws `DecodingError.keyNotFound`

#### Scenario: Directly decoded element
- **GIVEN** the JSON `{"id":1,"type":"shelf","y":0}`
- **WHEN** it is decoded as a single `LayoutElement`
- **THEN** decoding throws `DecodingError.keyNotFound`

#### Scenario: Conformance vector
- **GIVEN** the vector `invalid-size-ignored-and-missing-size`
- **WHEN** the Swift conformance runner builds the layout
- **THEN** the layout decodes, the element without `x` blocks no cell, and the case is no longer flagged as not decodable
