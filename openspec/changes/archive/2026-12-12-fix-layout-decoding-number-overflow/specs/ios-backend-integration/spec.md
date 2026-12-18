## MODIFIED Requirements

### Requirement: Store and layout responses are decoded tolerantly
The iOS app SHALL decode store lists from a bare array or from an envelope with `stores`, `items`, or `data`; SHALL decode store coordinates from `latitude`/`lat`, `longitude`/`lng`/`lon`, nested `coordinate` or `location` objects, and numeric or string values; SHALL decode layouts from a bare layout object, from `MobileLayoutResponse.layout`, or from an envelope with `layout`, `data`, `current`, or `version`; and SHALL decode layout history from a bare array or an envelope with `versions`, `history`, `items`, or `data`. Tolerance SHALL cover shape and number spelling only: a JSON number that is not finite or does not fit the integer type it is converted to SHALL NOT be converted by a trapping conversion and SHALL make the decoding throw `DecodingError.dataCorrupted` (see the requirement "Layout numbers outside their range are rejected, not trapped").

#### Scenario: Coordinates arrive as strings
- **GIVEN** a store response contains `"latitude": "48.2680495"`
- **WHEN** the app decodes the store
- **THEN** `latitude` equals 48.2680495

#### Scenario: Layout is wrapped
- **GIVEN** `/mobile/stores/{id}/layout/current` returns `{ "storeId": …, "layoutId": …, "layout": { … } }`
- **WHEN** the app decodes the response
- **THEN** the nested layout is applied

#### Scenario: Layout id is numeric
- **GIVEN** a layout history entry has `"layoutId": 1718000000000`
- **WHEN** the app decodes it
- **THEN** the id is stored as the string `"1718000000000"`

## ADDED Requirements

### Requirement: Layout numbers outside their range are rejected, not trapped
Decoding `LayoutData`, `LayoutElement` and `LayoutVersionSummary` SHALL NOT terminate the process for any JSON input. A number for `beaconMajor`, `beaconMinor`, `measuredPowerDbm`, `major` or `minor` that is not finite or whose truncated value is outside `Int` SHALL throw `DecodingError.dataCorrupted` whose coding path ends in that key. An integral number for `layoutId` outside `Int64` SHALL throw `DecodingError.dataCorrupted`. `gridSize.width` and `gridSize.height` SHALL be finite and within 0 to 1000 inclusive, and element `x`, `y`, `width` and `height` SHALL be finite with an absolute value of at most 2000; otherwise decoding SHALL throw `DecodingError.dataCorrupted`. A fractional number within range for `beaconMajor` or `beaconMinor` SHALL keep decoding as its truncation, and strings that do not parse as `Int` SHALL keep decoding as absent. Every value that decoded before this requirement and satisfies these bounds SHALL decode to the same value.

#### Scenario: Beacon major beyond Int
- **GIVEN** a beacon element with `"beaconMajor": 1e30`
- **WHEN** the element is decoded with `JSONDecoder`
- **THEN** decoding throws `DecodingError.dataCorrupted` and the coding path ends in `beaconMajor`

#### Scenario: Value between Int64 and Double range
- **GIVEN** a beacon element with `"beaconMinor": 18446744073709551615` or `"beaconMajor": 9.3e18` or `-1e30`
- **WHEN** the element is decoded
- **THEN** decoding throws `DecodingError.dataCorrupted`

#### Scenario: Measured power and aliases use the same rule
- **GIVEN** a beacon element with `"measuredPowerDbm": 1e30`, or with `"major": 1e30` and no `beaconMajor`
- **WHEN** the element is decoded
- **THEN** decoding throws `DecodingError.dataCorrupted`

#### Scenario: Layout id beyond Int64
- **GIVEN** a layout with `"layoutId": 1e30` or `18446744073709551615`
- **WHEN** the layout is decoded
- **THEN** decoding throws `DecodingError.dataCorrupted` and the coding path ends in `layoutId`

#### Scenario: Valid numbers are unchanged
- **GIVEN** a beacon element with `"beaconMajor": 65535`, `"beaconMinor": "7"`, `"measuredPowerDbm": -59.0` and a layout with `"layoutId": 1718000000000`
- **WHEN** they are decoded
- **THEN** the values are 65535, 7, -59 and `"1718000000000"`

#### Scenario: Fraction and unparsable string keep their behaviour
- **GIVEN** a beacon element with `"beaconMajor": 1.5` and another with `"beaconMajor": "abc"`
- **WHEN** they are decoded
- **THEN** the first has major 1 and the second has no major

#### Scenario: Grid size outside the backend limit
- **GIVEN** a layout with `"gridSize": {"width": 1e30, "height": 10}`, or a negative width, or a width of 1001
- **WHEN** the layout is decoded
- **THEN** decoding throws `DecodingError.dataCorrupted` and no graph is built from it

#### Scenario: Element geometry beyond the bound
- **GIVEN** an element with `"x": 1e30` or `"width": 5000`
- **WHEN** the element is decoded
- **THEN** decoding throws `DecodingError.dataCorrupted`

#### Scenario: Token Foundation cannot hold
- **GIVEN** a beacon element with `"beaconMajor": 1e999`
- **WHEN** the element is decoded
- **THEN** the process does not terminate, and decoding either throws a `DecodingError` or yields no major

### Requirement: Display and pipeline conversions of decoded numbers never trap
Code that converts a `Double` taken from decoded data to an integer for display, sorting or validation SHALL use a total conversion (`NumericConversion`) and SHALL NOT call `Int(_:)` or `Int64(_:)` on it directly. A recipe ingredient `quantity` that is not representable as `Int` SHALL be shown through `String(Double)`; a shopping list item whose `addedAt` is out of range SHALL get a saturated `effectiveSortOrder`; a layout reference power that is not representable SHALL be skipped like any other invalid value.

#### Scenario: Huge recipe quantity
- **GIVEN** an ingredient decoded from `"quantity": 1e30` without `quantityText`
- **WHEN** `amountText` and `quantityTextForList` are read
- **THEN** both return `1e+30` and the process does not terminate

#### Scenario: Infinite recipe quantity
- **GIVEN** an ingredient built with quantity `Double.infinity`
- **WHEN** `amountText` is read
- **THEN** it returns `inf` and the process does not terminate

#### Scenario: Stored list item with an absurd date
- **GIVEN** a stored shopping list item whose `addedAt` decodes to a date of 1e30 seconds and that has no `sortOrder`
- **WHEN** `effectiveSortOrder` is read
- **THEN** it returns `Int.max`

#### Scenario: Reference power not representable
- **GIVEN** `ReferenceRSSI.select(layout: 1e30, advertisedByte: -59, advertisedLevel: nil, default: -65)`
- **WHEN** it is evaluated
- **THEN** the layout stage is skipped and the result is -59
