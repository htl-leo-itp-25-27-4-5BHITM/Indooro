## Decisions

Export a route-to-access map from the compiled JAX-RS resources during the existing Maven contract export. Resolve the method annotation before consulting the class default. Match entries by HTTP method and path, including resources that share a class path. Fail on missing or ambiguous mappings.

Compare role lists as sets. Run the access check alongside OpenAPI parity in CI, with no exception list for access differences. This check covers declared resource access. HTTP permission configuration and service-level scope checks have their own tests.
