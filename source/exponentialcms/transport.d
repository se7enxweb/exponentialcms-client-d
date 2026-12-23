/++
 + The part every operation shares: the settings of a client, the address and headers of a request, the exchange
 + on std.net.curl and the reading of the answer.
 +/
module exponentialcms.transport;

import core.time : Duration, dur;
import std.array : Appender;
import std.conv : ConvException, to;
import std.json : parseJSON;
import std.string : strip, toLower;
import std.typecons : Nullable;
import exponentialcms.decode : decodeAs;
import exponentialcms.errors;
import exponentialcms.models : Problem, contractSchemaHash = schemaHash;

/// The version of this client.
enum string clientVersion = "0.0.2";

/// The `User-Agent` of every request unless `Options.userAgent` sets another.
enum string defaultUserAgent = "exponentialcms-client-d/" ~ clientVersion;

/// The settings of a client.
struct Options
{
    /// The API of the installation: `https://www.example.com/api/content/v1`.
    string baseUrl;
    /// The translation every content operation reads (`lang`, `eng-GB`) unless a request sets its own; empty:
    /// the siteaccess languages in order.
    string language;
    /// The image aliases every image field lists (`imageAliases`, comma separated) unless a request sets its own.
    string imageAliases;
    /// A personal API key (`expk_...`, scope `read` or `graphql:read`) or an OAuth2 access token, sent as
    /// `Authorization: Bearer <token>`. Without one the requests run as the anonymous user. With one, redirects
    /// are not followed, so the token never goes to another host.
    string bearerToken;
    /// The `User-Agent` of every request.
    string userAgent = defaultUserAgent;
    /// How long to wait for the connection.
    Duration connectTimeout = dur!"seconds"(30);
    /// How long a request may take in all.
    Duration timeout = dur!"seconds"(120);
    /// The longest answer read, in bytes.
    size_t maxResponseBytes = 64 * 1024 * 1024;
}

/// The headers of an answer.
struct Meta
{
    /// The HTTP status.
    int status;
    /// `ETag`: give it as `ifNoneMatch` to get a `NotModifiedException` while it is current.
    Nullable!string etag;
    /// `X-Exponential-Schema`: the schema hash of the contract the answer follows.
    Nullable!string schemaHash;
    /// `X-Exponential-Cache-Tags`: the cache tags of the answer, for purging.
    Nullable!string cacheTags;
    /// `X-Request-Id`: the id the installation logged the request with.
    Nullable!string requestId;
    /// `X-RateLimit-Remaining`.
    Nullable!ulong rateLimitRemaining;
    /// `Retry-After`, in seconds.
    Nullable!ulong retryAfter;

    /// Whether the answer follows the contract this client was generated from (`exponentialcms.schemaHash`);
    /// null when the answer has no `X-Exponential-Schema`.
    Nullable!bool schemaMatches() const
    {
        if (schemaHash.isNull)
            return Nullable!bool.init;
        return Nullable!bool(schemaHash.get == contractSchemaHash);
    }

    /// Takes the header `name` (any case) of an answer.
    void read(string name, string raw)
    {
        const value = raw.strip;
        switch (name.toLower)
        {
        case "etag":
            etag = value;
            break;
        case "x-exponential-schema":
            schemaHash = value;
            break;
        case "x-exponential-cache-tags":
            cacheTags = value;
            break;
        case "x-request-id":
            requestId = value;
            break;
        case "x-ratelimit-remaining":
            rateLimitRemaining = number(value);
            break;
        case "retry-after":
            retryAfter = number(value);
            break;
        default:
            break;
        }
    }

    private static Nullable!ulong number(string value)
    {
        try
            return Nullable!ulong(value.to!ulong);
        catch (ConvException)
            return Nullable!ulong.init;
    }
}

/// The value of an answer and its headers.
struct Response(T)
{
    /// The value, a type of `exponentialcms.models` (or the JSON document for `getOpenApiDocument`).
    T value;
    /// The status and headers.
    Meta meta;
}

/// One query parameter of a request.
struct Pair
{
    string name;
    string value;
}

/// One request of an operation, as a generated method describes it.
struct Request
{
    /// The operation of the contract (`getContent`).
    string operation;
    /// The path segments below the base URL, not encoded.
    string[] path;
    /// The query parameters, not encoded.
    Pair[] query;
    /// `If-None-Match`.
    Nullable!string ifNoneMatch;
    /// `If-Match`: the ETag a write is about; 412 when it changed since.
    Nullable!string ifMatch;
    /// "GET", "POST", "PUT", "PATCH" or "DELETE".
    string method = "GET";
    /// The request body, JSON; null sends none.
    Nullable!string payload;
    /// The operation takes `lang`: the client's language is added when the request sets none.
    bool acceptsLanguage;
    /// The operation takes `imageAliases`: the client's image aliases are added when the request sets none.
    bool acceptsImageAliases;
}

/// The settings of a `Client`, checked, and the exchange of its requests.
final class Transport
{
    /// The settings, as they were checked.
    const Options options;
    private string authorization;

    /// Checks `options`; throws `ConfigurationException` when one is not valid.
    this(Options options)
    {
        options.baseUrl = checkBaseUrl(options.baseUrl);
        options.language = options.language.strip;
        options.imageAliases = options.imageAliases.strip;
        options.bearerToken = options.bearerToken.strip;
        checkHeaderValue(options.bearerToken, "the bearer token");
        checkHeaderValue(options.userAgent, "the user agent");
        this.options = options;
        authorization = options.bearerToken.length ? "Bearer " ~ options.bearerToken : null;
    }

    /// The address of a request: the base URL, the path segments (each percent-encoded) and the query, with the
    /// client's language and image aliases when the operation takes them and the request sets none.
    string url(const Request request) const
    {
        Appender!string out_;
        out_.put(options.baseUrl);
        foreach (segment; request.path)
        {
            out_.put('/');
            out_.put(percentEncode(segment));
        }
        bool first = true;
        void add(string name, string value)
        {
            out_.put(first ? '?' : '&');
            first = false;
            out_.put(percentEncode(name));
            out_.put('=');
            out_.put(percentEncode(value));
        }

        foreach (pair; request.query)
            add(pair.name, pair.value);
        if (request.acceptsLanguage && options.language.length && !has(request.query, "lang"))
            add("lang", options.language);
        if (request.acceptsImageAliases && options.imageAliases.length && !has(request.query, "imageAliases"))
            add("imageAliases", options.imageAliases);
        return out_.data;
    }

    /// Sends a request and reads its answer as a `T`.
    Response!T execute(T)(Request request)
    {
        import std.net.curl : CurlException, CurlOption, HTTP;

        auto http = HTTP(url(request));
        http.method = HTTP.Method.get;
        if (request.method != "GET")
        {
            if (!request.payload.isNull)
            {
                // the body is not copied by curl: request.payload outlives perform()
                http.setPostData(request.payload.get, "application/json");
            }
            else
            {
                static immutable char[1] none = "\0";
                http.handle.set(CurlOption.postfields, cast(void*) none.ptr);
                http.handle.set(CurlOption.postfieldsize, 0L);
            }
            switch (request.method)
            {
            case "PATCH":
                http.method = HTTP.Method.patch;
                break;
            case "DELETE":
                http.method = HTTP.Method.del;
                break;
            case "PUT":
                // a PUT with the body of a POST: curl sends the method by name
                http.method = HTTP.Method.post;
                http.handle.set(CurlOption.customrequest, "PUT");
                break;
            default:
                http.method = HTTP.Method.post;
                break;
            }
        }
        http.setUserAgent(options.userAgent);
        http.addRequestHeader("Accept", "application/json, application/problem+json");
        if (!request.ifNoneMatch.isNull)
        {
            checkHeaderValue(request.ifNoneMatch.get, "ifNoneMatch");
            http.addRequestHeader("If-None-Match", request.ifNoneMatch.get);
        }
        if (!request.ifMatch.isNull)
        {
            checkHeaderValue(request.ifMatch.get, "ifMatch");
            http.addRequestHeader("If-Match", request.ifMatch.get);
        }
        if (authorization.length)
        {
            // The token goes to the host of the base URL only: with one, a redirect is not followed (it comes back
            // as an UnexpectedStatusException with its status), so the token never reaches another host.
            http.addRequestHeader("Authorization", authorization);
            http.maxRedirects = 0;
        }
        http.connectTimeout = options.connectTimeout;
        http.operationTimeout = options.timeout;

        Appender!(ubyte[]) received;
        bool tooLarge;
        const limit = options.maxResponseBytes;
        http.onReceive = (ubyte[] data) {
            if (received.data.length + data.length > limit)
            {
                tooLarge = true;
                return cast(size_t) 0; // ends the transfer
            }
            received.put(data);
            return data.length;
        };

        try
            http.perform();
        catch (CurlException e)
        {
            if (!tooLarge)
                throw new TransportException(request.operation ~ ": " ~ e.msg);
        }

        Meta meta;
        meta.status = http.statusLine.code;
        foreach (name, value; http.responseHeaders)
            meta.read(name, value);
        const text = cast(string) received.data.idup;
        if (tooLarge)
            throw new InvalidResponseException(request.operation ~ ": the answer is longer than "
                    ~ limit.to!string ~ " bytes", meta.status, "", meta);

        if (meta.status >= 200 && meta.status < 300)
        {
            // A body that is not JSON (JSONException, UTFException) or not what the contract says (DecodeException)
            try
                return Response!T(decodeAs!T(parseJSON(text), T.stringof), meta);
            catch (Exception e)
                throw new InvalidResponseException(request.operation ~ ": " ~ e.msg, meta.status, text, meta);
        }

        Nullable!Problem problem;
        if (meta.status != 304 && text.length)
        {
            try
                problem = Problem.fromJson(parseJSON(text));
            catch (Exception)
                problem = Nullable!Problem.init;
        }
        throw statusException(request.operation, meta.status, problem, text, meta);
    }
}

/// The values of a list parameter, comma separated (style form, explode false).
string joinList(T)(const T[] values)
{
    Appender!string out_;
    foreach (i, value; values)
    {
        if (i)
            out_.put(',');
        out_.put(value.to!string);
    }
    return out_.data;
}

/// The base URL without trailing slashes; throws `ConfigurationException` when it is not an http or https address
/// with a host and without a query or fragment.
string checkBaseUrl(string raw)
{
    import std.algorithm.searching : canFind, startsWith;

    auto text = raw.strip;
    const lower = text.toLower;
    size_t start;
    if (lower.startsWith("https://"))
        start = 8;
    else if (lower.startsWith("http://"))
        start = 7;
    else
        throw new ConfigurationException("the base URL is not an http or https address: " ~ raw);
    size_t hostEnd = start;
    while (hostEnd < text.length && text[hostEnd] != '/')
        hostEnd++;
    const host = text[start .. hostEnd];
    if (host.length == 0 || host.canFind('@'))
        throw new ConfigurationException("the base URL has no host: " ~ raw);
    foreach (c; text)
    {
        if (c == '?' || c == '#' || c <= ' ' || c == 0x7f)
            throw new ConfigurationException("the base URL has a query, a fragment or a blank: " ~ raw);
    }
    while (text.length > hostEnd && text[$ - 1] == '/')
        text = text[0 .. $ - 1];
    return text;
}

private void checkHeaderValue(string value, string what)
{
    foreach (c; value)
    {
        if (c == '\r' || c == '\n' || c == 0)
            throw new ConfigurationException(what ~ " has a line break");
    }
}

private bool has(const Pair[] query, string name)
{
    foreach (pair; query)
    {
        if (pair.name == name)
            return true;
    }
    return false;
}

/// Percent-encodes everything but the unreserved characters of RFC 3986.
string percentEncode(string text)
{
    enum hex = "0123456789ABCDEF";
    Appender!string out_;
    foreach (char c; text)
    {
        if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '-' || c == '.'
                || c == '_' || c == '~')
            out_.put(c);
        else
        {
            out_.put('%');
            out_.put(hex[c >> 4]);
            out_.put(hex[c & 15]);
        }
    }
    return out_.data;
}

unittest
{
    Options options;
    options.baseUrl = " https://www.example.com/api/content/v1/ ";
    options.language = "ger-DE";
    options.imageAliases = "original,large";
    auto transport = new Transport(options);
    Request request;
    request.path = ["content", "remote", "a b/c"];
    request.query = [Pair("lang", "eng-GB")];
    request.acceptsLanguage = true;
    request.acceptsImageAliases = true;
    assert(transport.url(request)
            == "https://www.example.com/api/content/v1/content/remote/a%20b%2Fc?lang=eng-GB&imageAliases=original%2Clarge");
    request.query = null;
    assert(transport.url(request)
            == "https://www.example.com/api/content/v1/content/remote/a%20b%2Fc?lang=ger-DE&imageAliases=original%2Clarge");
}

unittest
{
    bool fails(string url)
    {
        try
            checkBaseUrl(url);
        catch (ConfigurationException)
            return true;
        return false;
    }

    assert(fails("ftp://www.example.com/api"));
    assert(fails("not a url"));
    assert(fails("https://www.example.com/api?x=1"));
    assert(fails("https:///api"));
    assert(checkBaseUrl(" http://localhost:8080/api// ") == "http://localhost:8080/api");
}

unittest
{
    Meta meta;
    meta.read("ETag", ` "v1" `);
    meta.read("X-RateLimit-Remaining", "99");
    meta.read("Retry-After", "Wed, 21 Oct 2026 07:28:00 GMT");
    assert(meta.etag.get == `"v1"`);
    assert(meta.rateLimitRemaining.get == 99);
    assert(meta.retryAfter.isNull);
    assert(meta.schemaMatches.isNull);
    meta.read("x-exponential-schema", contractSchemaHash);
    assert(meta.schemaMatches.get);
}
