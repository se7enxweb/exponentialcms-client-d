/++
 + The client against the mock of the API (tests/mock_server.py):
 + `EXPONENTIAL_MOCK_URL=http://127.0.0.1:<port> dub test`. Without EXPONENTIAL_MOCK_URL the tests against the mock
 + are skipped; the decoding of the fixtures runs always.
 +/
module client_test;

import std.exception : collectException;
import std.json : JSONType, parseJSON;
import std.process : environment;
import exponentialcms;

private Client mockClient(Options options)
{
    options.baseUrl = environment.get("EXPONENTIAL_MOCK_URL") ~ "/api/content/v1";
    return new Client(options);
}

private bool haveMock()
{
    return environment.get("EXPONENTIAL_MOCK_URL", "").length > 0;
}

@("reads the version and the headers of the answer")
unittest
{
    if (!haveMock)
        return;
    Options options;
    options.language = "ger-DE";
    auto client = mockClient(options);
    auto version_ = client.getVersion();
    assert(version_.value.api == 1);
    assert(version_.value.kernel == "6.0.15stable");
    assert(version_.value.graphql.enabled);
    assert(version_.meta.status == 200);
    assert(version_.meta.etag.get == `"v1"`);
    assert(version_.meta.cacheTags.get == "exp-schema, c57 l59");
    assert(version_.meta.requestId.get == "req-7");
    assert(version_.meta.rateLimitRemaining.get == 99);
    assert(version_.meta.schemaMatches.get);
}

@("lists children with the parameters and the client defaults")
unittest
{
    if (!haveMock)
        return;
    Options options;
    options.language = "ger-DE";
    options.imageAliases = "original,large";
    options.bearerToken = "expk_test";
    auto client = mockClient(options);
    ListChildrenParams params;
    params.limit = 2;
    params.sort = Sort.NAME;
    params.order = Order.DESC;
    params.class_ = "article,folder";
    params.depth = 2;
    Response!ContentPage page;
    try
        page = client.listChildren(2, params);
    catch (ApiException e)
        assert(false, e.msg ~ ": " ~ e.responseBody);
    assert(page.value.items.length == 2);
    assert(page.value.total == 42);
    assert(page.value.nextCursor.get == "ZXhwOjk=");
    assert(page.value.items[1].name == "Second");
    assert(page.value.links.prev.isNull);

    auto first = page.value.items[0];
    auto image = fieldAs!Image(first, "image").get;
    assert(image.width.get == 800);
    assert(image.variations[0].alias_ == "large");
    assert(image.focalPoint.get.x == 50);
    auto related = fieldAs!(ContentReference[])(first, "related").get;
    assert(related[0].mainLocationId.get == 62);
    auto intro = fieldAs!RichText(first, "intro").get;
    assert(intro.text.get == "Hi");
    assert(intro.customTags[0].name == "factbox");
    assert(intro.customTags[0].attributes[0].value.get == "Facts");
    assert(intro.customTags[0].children[0].name == "note");
    assert(intro.customTags[0].children[0].tag.isNull);
    assert(intro.customTags[0].children[0].text.get == "Nested");
    assert(fieldAs!Image(first, "empty").isNull);
    assert(fieldAs!Image(first, "missing").isNull);
}

@("a request language replaces the client language, and a current ETag is not modified")
unittest
{
    if (!haveMock)
        return;
    Options options;
    options.language = "ger-DE";
    auto client = mockClient(options);
    GetContentParams params;
    params.lang = "eng-GB";
    auto content = client.getContent(57, params);
    assert(content.value.name == "Hello");
    assert(content.value.location.get.id == 59);

    GetContentParams again;
    again.ifNoneMatch = content.meta.etag.get;
    auto e = collectException!NotModifiedException(client.getContent(57, again));
    assert(e !is null);
    assert(e.status == 304);
    assert(e.meta.etag.get == `"v1"`);
}

@("path parameters are percent-encoded")
unittest
{
    if (!haveMock)
        return;
    auto client = mockClient(Options.init);
    assert(client.getContentByRemoteId("a b/c").value.id == 57);
}

@("resolves a path, searches and reads the contract document")
unittest
{
    if (!haveMock)
        return;
    auto client = mockClient(Options.init);
    // the alias as urlAlias and as path (the mock wants both)
    assert(client.resolve("/about/company").value.classIdentifier == "article");

    SearchParams params;
    params.parentLocationId = 2;
    params.cursor = "ZXhwOjk=";
    assert(client.search("hello world", params).value.items.length == 2);

    auto document = client.getOpenApiDocument().value;
    assert(document["openapi"].str == "3.1.0");
}

@("a POST with a JSON body, a POST without one, and a list parameter")
unittest
{
    if (!haveMock)
        return;
    auto client = mockClient(Options.init);

    EditorialDraftsCreateParams params;
    EditorialDraftsCreateBody payload;
    payload.fromVersion = 3;
    payload.language = "eng-GB";
    params.payload = payload;
    params.ifMatch = `"c57-3"`;
    auto draft = client.editorialDraftsCreate(57, params).value;
    assert(draft.version_ == 4);
    assert(draft.status == EditorialVersionStatus.draft);

    assert(client.editorialDraftsPublish(57, 4).value.status == EditorialScheduleResultStatus.published);

    // a list, comma separated, and a 403 problem
    auto forbidden = collectException!ForbiddenException(client.accessCheck(["content/read", "content/edit"]));
    assert(forbidden !is null);
    assert(forbidden.status == 403);
    assert(forbidden.problem.get.code == ProblemCode.forbidden);
}

@("an error answer gives its problem details")
unittest
{
    if (!haveMock)
        return;
    auto client = mockClient(Options.init);

    auto notFound = collectException!NotFoundException(client.getContent(999));
    assert(notFound !is null);
    assert(notFound.status == 404);
    assert(notFound.operation == "getContent");
    assert(notFound.problem.get.code == ProblemCode.not_found);
    assert(notFound.problem.get.detail.get == "No content 999");
    assert(notFound.problem.get.requestId.get == "req-mock");

    auto limited = collectException!RateLimitedException(client.getContent(429));
    assert(limited !is null);
    assert(limited.retryAfter.get == 30);

    auto bad = collectException!BadRequestException(client.getContent(400));
    assert(bad !is null);
    assert(bad.problem.get.code == ProblemCode.unknown);

    auto gateway = collectException!ServerErrorException(client.getContent(502));
    assert(gateway !is null);
    assert(gateway.problem.isNull);
    assert(gateway.responseBody == "<h1>Bad gateway</h1>");

    auto invalid = collectException!InvalidResponseException(client.getContent(500));
    assert(invalid !is null);
    assert(invalid.status == 200);
    assert(invalid.responseBody == `{"api":"one"}`);

    // Every one is an ApiException and an ExponentialException.
    assert(collectException!ApiException(client.getContent(999)) !is null);
    assert(collectException!ExponentialException(client.getContent(999)) !is null);
}

@("a host that does not answer is a transport failure")
unittest
{
    Options options;
    options.baseUrl = "http://127.0.0.1:1/api/content/v1";
    auto client = new Client(options);
    auto e = collectException!TransportException(client.getVersion());
    assert(e !is null);
    assert(e.msg.length > 0);
}

@("an option that is not valid is a configuration error")
unittest
{
    Options options;
    options.baseUrl = "ftp://www.example.com/api";
    assert(collectException!ConfigurationException(new Client(options)) !is null);
    options.baseUrl = "https://www.example.com/api";
    options.bearerToken = "a\r\nX-Injected: 1";
    assert(collectException!ConfigurationException(new Client(options)) !is null);
}

@("decodes the fixtures of the contract")
unittest
{
    auto content = Content.fromJson(parseJSON(import("content.json")));
    assert(content.remoteId == "9b47a1c2");
    assert(content.languages.length == 2);
    assert(content.fields.type == JSONType.object);

    auto version_ = Version.fromJson(parseJSON(import("version.json")));
    assert(version_.graphql.schemaHash.get == "5070c75d4671");
    assert(version_.openapi.version_ == "3.1.0");

    auto page = ContentPage.fromJson(parseJSON(import("page.json")));
    assert(page.limit == 2);
}
