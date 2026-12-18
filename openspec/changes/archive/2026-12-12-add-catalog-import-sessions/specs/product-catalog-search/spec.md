## ADDED Requirements

### Requirement: Product identity within a store is the article id
Within one store a product SHALL be identified by its integer `id` (1 to 2 147 483 647), which is the retailer article number; the OpenSearch document id SHALL stay `<storeCode>:<id>`. Writing a product with an existing id of the same store SHALL replace that product; the same id in two stores SHALL be two different products. Import sessions SHALL apply the identity rule defined in `catalog-maintenance-operations` and SHALL NOT create a second product for an unchanged row.

#### Scenario: Same id in two stores
- **GIVEN** store A and store B each import a product with id 100
- **WHEN** both imports finish
- **THEN** two documents `A:100` and `B:100` exist and a search scoped to store A returns only the first

#### Scenario: Replace by id
- **GIVEN** store A holds product 100 at price 1.99
- **WHEN** an applied import row has id 100 and price 2.19
- **THEN** store A holds one product 100 with price 2.19
