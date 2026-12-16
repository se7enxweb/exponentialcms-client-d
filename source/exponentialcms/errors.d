/++
 + The exceptions of the client.
 +
 + An answer of the API with an error status throws an `ApiException`: one of its subclasses for the status
 + (`NotFoundException`, `RateLimitedException` ...), with the status, the problem details (RFC 9457), `Retry-After`,
 + the body and the headers. A failure below HTTP (DNS, TCP, TLS, a timeout) is a `TransportException`; a 2xx answer
 + that is not what the contract says is an `InvalidResponseException`. All of them are `ExponentialException`s.
 +/
module exponentialcms.errors;

import std.conv : to;
import std.typecons : Nullable;
import exponentialcms.models : Problem, ProblemCode;
import exponentialcms.transport : Meta;

/// Every exception of the client.
class ExponentialException : Exception
{
    this(string msg, string file = __FILE__, size_t line = __LINE__) @safe pure nothrow
    {
        super(msg, file, line);
    }
}

/// An option of the client is not valid: a base URL that is not an http or https address, a line break in a header.
class ConfigurationException : ExponentialException
{
    this(string msg, string file = __FILE__, size_t line = __LINE__) @safe pure nothrow
    {
        super(msg, file, line);
    }
}

/// The request failed below HTTP: DNS, TCP, TLS, a timeout. The message is the one of libcurl.
class TransportException : ExponentialException
{
    this(string msg, string file = __FILE__, size_t line = __LINE__) @safe pure nothrow
    {
        super(msg, file, line);
    }
}

/// A 2xx answer that is not what the contract says, or one longer than `Options.maxResponseBytes`.
class InvalidResponseException : ExponentialException
{
    /// The HTTP status.
    int status;
    /// The body of the answer.
    string responseBody;
    /// The headers of the answer.
    Meta meta;

    this(string msg, int status, string responseBody, Meta meta, string file = __FILE__, size_t line = __LINE__)
    {
        super(msg, file, line);
        this.status = status;
        this.responseBody = responseBody;
        this.meta = meta;
    }
}

/// An answer with an error status (or 304 to `ifNoneMatch`).
class ApiException : ExponentialException
{
    /// The operation of the contract (`getContent`).
    string operation;
    /// The HTTP status.
    int status;
    /// The problem details of the answer, when it had them.
    Nullable!Problem problem;
    /// The body of the answer.
    string responseBody;
    /// The headers of the answer.
    Meta meta;

    this(string operation, int status, Nullable!Problem problem, string responseBody, Meta meta,
        string file = __FILE__, size_t line = __LINE__)
    {
        string text = operation ~ ": HTTP " ~ status.to!string;
        if (!problem.isNull)
        {
            text ~= " " ~ problem.get.title;
            if (!problem.get.detail.isNull)
                text ~= ": " ~ problem.get.detail.get;
        }
        super(text, file, line);
        this.operation = operation;
        this.status = status;
        this.problem = problem;
        this.responseBody = responseBody;
        this.meta = meta;
    }

    /// `Retry-After` in seconds (429, 503).
    @property Nullable!ulong retryAfter() const
    {
        return meta.retryAfter;
    }
}

private mixin template ApiConstructor()
{
    this(string operation, int status, Nullable!Problem problem, string responseBody, Meta meta,
        string file = __FILE__, size_t line = __LINE__)
    {
        super(operation, status, problem, responseBody, meta, file, line);
    }
}

/// 304: the ETag given as `ifNoneMatch` is current; `meta.etag` is it.
class NotModifiedException : ApiException
{
    mixin ApiConstructor;
}

/// 400: a parameter is not valid.
class BadRequestException : ApiException
{
    mixin ApiConstructor;
}

/// 401: the key or token is not valid.
class UnauthorizedException : ApiException
{
    mixin ApiConstructor;
}

/// 403: not allowed for this user.
class ForbiddenException : ApiException
{
    mixin ApiConstructor;
}

/// 404: not there, or not readable by this user.
class NotFoundException : ApiException
{
    mixin ApiConstructor;
}

/// 406: the API cannot answer in JSON.
class NotAcceptableException : ApiException
{
    mixin ApiConstructor;
}

/// 429: over the rate limit; `retryAfter` says when to try again.
class RateLimitedException : ApiException
{
    mixin ApiConstructor;
}

/// The API is switched off on the installation (problem code `disabled`).
class DisabledException : ApiException
{
    mixin ApiConstructor;
}

/// 5xx: the installation failed.
class ServerErrorException : ApiException
{
    mixin ApiConstructor;
}

/// Any other status that is not 2xx, a redirect among them when the client has a bearer token.
class UnexpectedStatusException : ApiException
{
    mixin ApiConstructor;
}

/// The exception of an answer with an error status.
ApiException statusException(string operation, int status, Nullable!Problem problem, string responseBody, Meta meta)
{
    if (!problem.isNull && problem.get.code == ProblemCode.disabled)
        return new DisabledException(operation, status, problem, responseBody, meta);
    switch (status)
    {
    case 304:
        return new NotModifiedException(operation, status, problem, responseBody, meta);
    case 400:
        return new BadRequestException(operation, status, problem, responseBody, meta);
    case 401:
        return new UnauthorizedException(operation, status, problem, responseBody, meta);
    case 403:
        return new ForbiddenException(operation, status, problem, responseBody, meta);
    case 404:
        return new NotFoundException(operation, status, problem, responseBody, meta);
    case 406:
        return new NotAcceptableException(operation, status, problem, responseBody, meta);
    case 429:
        return new RateLimitedException(operation, status, problem, responseBody, meta);
    case 500: .. case 599:
        return new ServerErrorException(operation, status, problem, responseBody, meta);
    default:
        return new UnexpectedStatusException(operation, status, problem, responseBody, meta);
    }
}

unittest
{
    Nullable!Problem none;
    Meta meta;
    assert(cast(NotFoundException) statusException("t", 404, none, "", meta));
    assert(cast(RateLimitedException) statusException("t", 429, none, "", meta));
    assert(cast(ServerErrorException) statusException("t", 502, none, "", meta));
    assert(cast(UnexpectedStatusException) statusException("t", 418, none, "", meta));
    assert(cast(UnexpectedStatusException) statusException("t", 302, none, "", meta));
    Problem disabled;
    disabled.code = ProblemCode.disabled;
    disabled.title = "Disabled";
    assert(cast(DisabledException) statusException("t", 403, Nullable!Problem(disabled), "", meta));
}
