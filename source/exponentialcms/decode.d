/++
 + Reading the values of the contract from std.json: the generated `fromJson` of every model calls `field`, and
 + `exponentialcms.fieldAs` calls `decodeAs`.
 +/
module exponentialcms.decode;

import std.conv : to;
import std.json : JSONType, JSONValue;
import std.traits : EnumMembers;
import std.typecons : Nullable;

/// A JSON value that does not follow the contract; the message names where it is (`ContentPage.items[1].id`).
class DecodeException : Exception
{
    this(string msg, string file = __FILE__, size_t line = __LINE__) @safe pure nothrow
    {
        super(msg, file, line);
    }
}

/++
 + Reads `value` as a `T`: a `Nullable`, string, bool, long, double, an enum of the contract (a string; one this
 + client does not know is `T.unknown`), an array, a `JSONValue` as it is, or a struct with a static `fromJson`.
 + `where` names the value in the message of the `DecodeException` thrown when it is not one.
 +/
T decodeAs(T)(JSONValue value, string where)
{
    static if (is(T == JSONValue))
    {
        return value;
    }
    else static if (is(T == Nullable!U, U))
    {
        if (value.type == JSONType.null_)
            return T.init;
        return T(decodeAs!U(value, where));
    }
    else static if (is(T == enum))
    {
        const text = decodeAs!string(value, where);
        static foreach (member; EnumMembers!T)
        {
            if (text == cast(string) member)
                return member;
        }
        static if (__traits(hasMember, T, "unknown"))
            return T.unknown;
        else
            throw new DecodeException(where ~ ": " ~ text ~ " is not a value of " ~ T.stringof);
    }
    else static if (is(T == string))
    {
        if (value.type != JSONType.string)
            throw expected("a string", value, where);
        return value.str;
    }
    else static if (is(T == bool))
    {
        if (value.type == JSONType.true_)
            return true;
        if (value.type == JSONType.false_)
            return false;
        throw expected("a boolean", value, where);
    }
    else static if (is(T == long))
    {
        if (value.type == JSONType.integer)
            return value.integer;
        if (value.type == JSONType.uinteger && value.uinteger <= long.max)
            return cast(long) value.uinteger;
        throw expected("an integer", value, where);
    }
    else static if (is(T == double))
    {
        if (value.type == JSONType.float_)
            return value.floating;
        if (value.type == JSONType.integer)
            return cast(double) value.integer;
        if (value.type == JSONType.uinteger)
            return cast(double) value.uinteger;
        throw expected("a number", value, where);
    }
    else static if (is(T : U[], U))
    {
        if (value.type != JSONType.array)
            throw expected("an array", value, where);
        T result;
        result.reserve(value.array.length);
        foreach (i, item; value.array)
            result ~= decodeAs!U(item, where ~ "[" ~ i.to!string ~ "]");
        return result;
    }
    else static if (is(T == struct) && __traits(hasMember, T, "fromJson"))
    {
        if (value.type != JSONType.object)
            throw expected("an object", value, where);
        return T.fromJson(value, where);
    }
    else
    {
        static assert(false, "exponentialcms cannot read a " ~ T.stringof ~ " from JSON");
    }
}

/++
 + Reads the property `name` of the object `json` as a `T`. A property that is absent is null when `T` is a
 + `Nullable`; for any other `T` it is a `DecodeException`.
 +/
T field(T)(JSONValue json, string name, string where)
{
    if (json.type != JSONType.object)
        throw expected("an object", json, where);
    auto found = name in json.object;
    if (found is null)
    {
        static if (is(T == Nullable!U, U))
            return T.init;
        else
            throw new DecodeException(where ~ "." ~ name ~ " is missing");
    }
    return decodeAs!T(*found, where ~ "." ~ name);
}

private DecodeException expected(string what, JSONValue value, string where)
{
    return new DecodeException(where ~ ": expected " ~ what ~ ", got " ~ value.type.to!string);
}

unittest
{
    import std.json : parseJSON;

    enum Colour : string
    {
        red = "red",
        unknown = "",
    }

    auto json = parseJSON(`{"n": 3, "f": 2, "s": "x", "b": true, "z": null, "a": [1, null], "c": "blue"}`);
    assert(field!long(json, "n", "t") == 3);
    assert(field!double(json, "f", "t") == 2.0);
    assert(field!string(json, "s", "t") == "x");
    assert(field!bool(json, "b", "t"));
    assert(field!(Nullable!long)(json, "z", "t").isNull);
    assert(field!(Nullable!long)(json, "missing", "t").isNull);
    auto items = field!(Nullable!(long)[])(json, "a", "t");
    assert(items.length == 2 && items[0].get == 1 && items[1].isNull);
    assert(field!Colour(json, "c", "t") == Colour.unknown);
    assert(decodeAs!Colour(JSONValue("red"), "t") == Colour.red);

    bool thrown;
    try
        field!long(json, "missing", "t");
    catch (DecodeException e)
        thrown = e.msg == "t.missing is missing";
    assert(thrown);
    thrown = false;
    try
        field!long(json, "s", "t");
    catch (DecodeException e)
        thrown = true;
    assert(thrown);
}
