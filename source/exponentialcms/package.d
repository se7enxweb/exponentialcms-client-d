/++
 + The D client of the Exponential content REST API (`/api/content/v1`), generated from the kernel's headless
 + contract (OpenAPI 3.1, `schema/exponential-core.openapi.json`).
 +
 + ---
 + import exponentialcms;
 +
 + auto options = Options("https://www.example.com/api/content/v1");
 + options.language = "eng-GB";
 + auto client = new Client(options);
 +
 + ListChildrenParams params;
 + params.limit = 10;
 + params.sort = Sort.PUBLISHED;
 + foreach (item; client.listChildren(2, params).value.items)
 +     writefln("%s %s", item.id, item.name);
 + ---
 +/
module exponentialcms;

public import exponentialcms.client;
public import exponentialcms.decode : DecodeException;
public import exponentialcms.errors;
public import exponentialcms.models;
public import exponentialcms.transport : clientVersion, defaultUserAgent, Meta, Options, Response;

import std.json : JSONType;
import std.typecons : Nullable;
import exponentialcms.decode : decodeAs;

/++
 + Resolves a URL alias (`/about/company`) to its content. The alias is sent as `urlAlias` and as the deprecated
 + `path`: a kernel before the 6.0.15 contract knows only `path`, a current one takes `urlAlias` when both are sent.
 +/
Response!Content resolve(Client client, string urlAlias, ResolvePathParams params = ResolvePathParams.init)
{
    params.urlAlias = urlAlias;
    params.path = urlAlias;
    return client.resolvePath(params);
}

/++
 + Reads the field `name` of a content as a value type of the contract (`Image`, `RichText`, `Price`,
 + `ContentReference[]` ...) or any other type `decodeAs` reads (`string`, `long`, `string[]` ...); null when the
 + content has no such field or it is null. Throws `DecodeException` when the field is not a `T`.
 +/
Nullable!T fieldAs(T)(Content content, string name)
{
    if (content.fields.type != JSONType.object)
        return Nullable!T.init;
    auto found = name in content.fields.object;
    if (found is null || found.type == JSONType.null_)
        return Nullable!T.init;
    return Nullable!T(decodeAs!T(*found, "fields." ~ name));
}

unittest
{
    import std.json : parseJSON;

    Content content;
    content.fields = parseJSON(`{"title": "Hello", "image": {"alt": null, "url": "u", "width": 8, "height": 6,
        "mimeType": "image/jpeg", "focalPoint": null, "variations": []}, "empty": null}`);
    assert(fieldAs!string(content, "title").get == "Hello");
    auto image = fieldAs!Image(content, "image").get;
    assert(image.width.get == 8 && image.alt.isNull && image.focalPoint.isNull);
    assert(fieldAs!Image(content, "empty").isNull);
    assert(fieldAs!Image(content, "missing").isNull);
    assert(defaultUserAgent == "exponentialcms-client-d/" ~ clientVersion);
}
