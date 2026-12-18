# Changelog

## 0.0.2

- Updated: The client is generated from the kernel's core contract `share/api/exponential-core.openapi.json` (schema
  `32822b8b68a6`, published by se7enxweb/exponential since `d867300022`, before `da5fb4df49c5`), the read API with
  the editorial, media and access feature sets. The scripts take `CONTRACT=core|extended` (default core).
- Added: The operations of the editorial, media and access feature sets: drafts, versions, diff, locks, locations,
  translations, approval, scheduling, preview tokens, uploads, image aliases and focal points, access checks.
- Updated: `GET /resolve` takes `urlAlias`; `path` is deprecated and still accepted.
- Updated: `Content` is one object schema instead of an `allOf`, every cacheable GET takes `If-None-Match`, and
  eztags fields carry `<field>_tags`.
- Added: Every operation of the contract is generated, not only GET: POST, PUT, PATCH and DELETE, with the request
  body as a `<OperationId>Body` of `Nullable`s sent as JSON without the null ones (`payload`). List parameters are
  arrays, sent comma separated; validation keywords, unions of several shapes and values of several types (as
  `JSONValue`) and path-level parameters are known to the generator.
- Added: `resolve(client, alias)` sends the alias as `urlAlias` and as the deprecated `path` (a kernel before the
  6.0.15 contract knows only `path`).
- Added: Tests: a POST with a JSON body, a POST without one, a comma separated list with a 403 problem, `/resolve`
  with `urlAlias` and `path`.

## 0.0.1

- Added: The D client of the content REST API `/api/content/v1`, generated from the kernel's core contract
  (OpenAPI 3.1, schema da5fb4df49c5): a struct for every schema, read from std.json with `Nullable` for what may be
  null or absent, and a method with a parameter struct for every operation.
- Added: Transport on std.net.curl: the client's language and image aliases, the bearer token (redirects are not
  followed with one), an exception for every error answer with the RFC 9457 problem details and `Retry-After`, the
  headers of every answer, and 304 for `ifNoneMatch`.
- Added: `fieldAs!T` reads a field of a content as a value type of the contract.
- Added: `dub.json`, so the client is taken from code.dlang.org or straight from this repository.
- Added: The example `children`, which lists the content below a location page by page.
- Added: CI validates the contract, checks that the generated client is current, runs the tests against a mock of the
  API with DMD and LDC on Linux and Windows and LDC on macOS, and builds a project that takes the client as a DUB
  dependency; the Contract workflow regenerates the client from the kernel's current contract and opens a pull
  request.
