## Why

Several OpenAPI operations document a different access class from the corresponding JAX-RS resource method. The OpenAPI parity check does not compare resource security annotations.

## What Changes

- Check each reviewed operation's access class against its backend method and class annotations in the contract job.
- Correct the reviewed access classes and advance the contract version.

## Capabilities

### Modified Capabilities

- `shared-api` describes how access classes are derived and checked.

## Impact

The reviewed contract, mobile export, Maven contract export, CI contract job, and agent guides change. Backend authorization remains as implemented.
