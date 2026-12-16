# exponentialcms-client (D)

The D client of the [Exponential](https://github.com/se7enxweb/exponential) content REST API
(`/api/content/v1`), generated from the kernel's headless contract: the OpenAPI 3.1 document every installation serves
at `/api/openapi.json` and the kernel keeps as `share/api/exponential-core.openapi.json` (copied to `schema/`, with
its source commit and schema hash in `schema/SOURCE.json`).

A DUB package on Phobos alone: `std.net.curl` for the requests (libcurl, with the system's TLS and certificates),
`std.json` for the answers, a struct for every schema with `Nullable` for what the contract lets be null or absent,
an exception for every error answer with the RFC 9457 problem details, and the headers of every answer.

Nothing in `source/exponentialcms/models.d` and `source/exponentialcms/client.d` is written by hand:
`scripts/generate.sh` generates them from the contract, and CI fails when the committed code differs from what the
contract generates. The Contract workflow takes the kernel's current contract every day, validates it as OpenAPI 3.1,
regenerates the client and opens a pull request.

## Install

DMD and LDC (current releases) are supported and tested on Linux, macOS and Windows. `std.net.curl` loads libcurl
when the program runs: it is part of Linux distributions and macOS, and DMD and LDC ship it for Windows.

From [code.dlang.org](https://code.dlang.org/packages/exponentialcms-client):

```sh
dub add exponentialcms-client
```

or straight from this repository, in `dub.json` (the commit of a tag `v<version>`, as its release notes give it):

```json
"dependencies": {
    "exponentialcms-client": {
        "repository": "git+https://github.com/se7enxweb/exponentialcms-client-d.git",
        "version": "<commit>"
    }
}
```

## Use

```d
import std.process : environment;
import std.stdio : writefln;
import exponentialcms;

void main()
{
    auto options = Options("https://www.example.com/api/content/v1");
    options.language = "eng-GB";
    options.bearerToken = environment.get("EXPONENTIAL_API_KEY", "");
    auto client = new Client(options);

    ListChildrenParams params;
    params.limit = 10;
    params.sort = Sort.PUBLISHED;
    auto page = client.listChildren(2, params);
    foreach (item; page.value.items)
    {
        writefln("%s %s (%s)", item.id, item.name, item.classIdentifier);
        auto image = fieldAs!Image(item, "image");
        if (!image.isNull && !image.get.url.isNull)
            writefln("  image %s", image.get.url.get);
    }

    try
        writefln("%s", client.getContent(57).value.name);
    catch (NotFoundException e)
        writefln("not there, or not readable (%s)", e.problem.isNull ? "" : e.problem.get.title);
}
```

- Every operation of the contract is a method of `Client`: the required parameters are arguments, the optional ones
  a struct of `Nullable`s (`ListChildrenParams`, `SearchParams` ..., left out for none): `limit`, `offset`,
  `cursor`, `sort`, `order`, `lang`, `imageAliases`, `ifNoneMatch` ... A name that is a D keyword gets a trailing
  underscore (`class_`, `version_`, `alias_`).
- A method gives a `Response!T`: `value` (a struct of `exponentialcms.models`) and `meta` (the status, `ETag`,
  `X-Exponential-Schema`, `X-Exponential-Cache-Tags`, `X-Request-Id`, `X-RateLimit-Remaining`, `Retry-After`).
- `Options` holds the base URL, the language and image aliases every request reads unless it sets its own, the
  bearer token (a personal API key `expk_...` or an OAuth2 access token; without one the requests run as the
  anonymous user), the user agent, the timeouts and the longest answer.
- An error answer throws an `ApiException`: `NotFoundException`, `UnauthorizedException`, `ForbiddenException`,
  `BadRequestException`, `RateLimitedException` (`retryAfter`), `DisabledException`, `ServerErrorException`,
  `NotModifiedException` (304 to `ifNoneMatch`) ..., with `status`, `problem` (`code`, `title`, `detail`,
  `requestId`), `responseBody` and `meta`. A failure below HTTP is a `TransportException`, a 2xx answer that is not
  what the contract says an `InvalidResponseException`; all are `ExponentialException`s. With a bearer token,
  redirects are not followed, so the token never goes to another host (a 3xx is an `UnexpectedStatusException`).
- The fields of a content are a `JSONValue` keyed by the attribute identifier; `fieldAs!T(content, name)` reads one
  as a value type of the contract (`Image`, `RichText`, `Price`, `ContentReference[]` ...) or a plain type
  (`string`, `long` ...). Field names are the contract's JSON names (`remoteId`, `mainLocationId`). An enum value
  this client does not know yet is `unknown`.
- A `Client` keeps only its settings; every request runs on its own curl handle.

The example lists the content below a location, page by page:

```sh
dub run --single examples/children.d -- https://www.example.com/api/content/v1 2 eng-GB
```

Every answer carries the server's schema hash (`X-Exponential-Schema`); `meta.schemaMatches` compares it with
`exponentialcms.schemaHash`, the hash this client was generated from, to know when the client should be regenerated.

## Tests

`dub test` runs the unit tests and the decoding of the fixtures. The client tests run against a mock of the API:

```sh
python3 tests/mock_server.py mock-port.txt &
EXPONENTIAL_MOCK_URL=http://127.0.0.1:$(cat mock-port.txt) dub test
```

CI runs them with DMD and LDC on Linux and Windows and LDC on macOS, runs the example against the mock, and builds a
project that takes the client as a DUB dependency on this repository.

## Your own classes

This client covers the kernel's core contract: the operations and value types every installation has. A class's
content comes as `Content` with its fields as JSON values. For typed structs of your site's own classes, point the
generator at its document: `scripts/generate.sh` with `schema/exponential-core.openapi.json` replaced by
`https://www.example.com/api/openapi.json`.

## Other clients

The same contract, generated for other platforms. The contract itself is described in the
[headless guides](https://github.com/se7enxweb/exponential/tree/main/doc/eng-us/headless) and on
[eZpedia](https://ezpedia.exponential.earth/en/exp/headless).

- Go: [github.com/se7enxweb/exponentialcms-client-go](https://pkg.go.dev/github.com/se7enxweb/exponentialcms-client-go)
- TypeScript: [@exponentialcms/client-typescript](https://www.npmjs.com/package/@exponentialcms/client-typescript) on npm
- Python: [exponentialcms-client](https://pypi.org/project/exponentialcms-client/) on PyPI
- Dart and Flutter: [exponentialcms_client](https://pub.dev/packages/exponentialcms_client) on pub.dev
- PHP: [se7enxweb/exponentialcms-client-php](https://packagist.org/packages/se7enxweb/exponentialcms-client-php) on Packagist
- Swift and Objective-C: [exponentialcms-client-swift](https://swiftpackageindex.com/se7enxweb/exponentialcms-client-swift) for Swift Package Manager
- C++/Qt (KDE): [exponentialcms-client-qt](https://github.com/se7enxweb/exponentialcms-client-qt)
- Vala/GObject (GNOME): [exponentialcms-client-vala](https://github.com/se7enxweb/exponentialcms-client-vala)
- Haiku: [exponentialcms-client-haiku](https://github.com/se7enxweb/exponentialcms-client-haiku), native C++ on the Network Kit
- Amiga: [exponentialcms-client-amiga](https://github.com/se7enxweb/exponentialcms-client-amiga), AmigaOS 3.x, 4.x and MorphOS
- A Flutter reader app built on the Dart client: [exponentialcms-example-flutter](https://github.com/se7enxweb/exponentialcms-example-flutter)

## Versions

The first version is 0.0.1 (`clientVersion` in `source/exponentialcms/transport.d`; DUB takes it from the tag). A
version is a tag `v<version>` on `main` with a GitHub release; a published version is never changed or replaced.

## Licensing

MIT OR LGPL-2.1-or-later OR GPL-2.0-or-later, at your choice. See [LICENSING.md](LICENSING.md).
