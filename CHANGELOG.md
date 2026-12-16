# Changelog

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
