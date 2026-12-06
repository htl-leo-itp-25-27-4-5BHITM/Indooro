## ADDED Requirements

### Requirement: Exported Belegplan keeps product ids readable up to the largest Integer

The Belegplan PDF written by the export SHALL draw the product id in a column that is wide enough for every positive `Integer` value (up to ten digits, `2147483647`) and leaves a visible gap to the article name, so that text extraction returns the id, the article name and the layout code of each product as separate words in the order of the list columns. A product SHALL NOT be lost or altered by a PDF export followed by a PDF import because of the number of digits of its id.

#### Scenario: Ten-digit id is exported next to its name

- **GIVEN** a product with id `2147483647`, name `Milch` and layout code `310/1/1/1`
- **WHEN** the backend generates the Belegplan PDF and extracts its text
- **THEN** the text contains the line `B1-P1 2147483647 Milch 310/1/1/1` (single spaces, no characters of the name inside the id)

#### Scenario: Eight-digit id does not touch the name

- **GIVEN** a product with id `10000000`, name `a` and layout code `1/1/1/1`
- **WHEN** the backend generates the Belegplan PDF and extracts its text
- **THEN** the text contains the line `B1-P1 10000000 a 1/1/1/1`

#### Scenario: Widest importable layout code stays on the page

- **GIVEN** the code column of the exported list on the A4 landscape page
- **WHEN** the width of the string `999999999/999/50/50` in Courier 9 pt is added to the left edge of the code column
- **THEN** the sum is not larger than the page width

#### Scenario: Column geometry keeps a gap for the widest id

- **GIVEN** the id column and the name column of the exported list
- **WHEN** the width of the string `2147483647` in Helvetica 9 pt is compared with the distance between the two columns
- **THEN** the distance is at least that width plus 5 pt

### Requirement: PDF import accepts product ids of up to ten digits

The PDF import SHALL recognise a Belegplan item line whose product id has one to ten digits. An id that does not fit into an `Integer` SHALL NOT drop the item: the item is returned with a null id. An id of more than ten digits SHALL still not match, and the line parser SHALL still finish in bounded time for very long digit sequences.

#### Scenario: Largest Integer id is imported

- **GIVEN** the text line `B1-P1 2147483647 Milch 1/1/1/1`
- **WHEN** the importer parses the extracted text
- **THEN** it returns one item with id `2147483647`, name `Milch` and layout code `1/1/1/1`

#### Scenario: Ten-digit id above Integer.MAX_VALUE keeps the item

- **GIVEN** the text line `B1-P1 9999999999 Milch 1/1/1/1`
- **WHEN** the importer parses the extracted text
- **THEN** it returns one item with a null id, name `Milch` and layout code `1/1/1/1`

#### Scenario: Eleven-digit id is not an item line

- **GIVEN** the text line `B1-P1 12345678901 Milch 1/1/1/1`
- **WHEN** the importer parses the extracted text
- **THEN** it returns no item for that line

#### Scenario: Export and import round trip over the whole id range

- **GIVEN** any list of products with unique layout codes, positive `Integer` ids up to `2147483647`, names of at most 27 characters and layout codes inside the export limits
- **WHEN** the backend exports them to a PDF and imports that PDF
- **THEN** the imported items have the same layout codes, the same names and the same ids as the products
