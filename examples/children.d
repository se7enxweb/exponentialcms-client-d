/+ dub.sdl:
    name "children"
    dependency "exponentialcms-client" path=".."
+/
// Lists the content below a location, page by page:
// dub run --single examples/children.d -- https://www.example.com/api/content/v1 2 eng-GB
import std.conv : to;
import std.process : environment;
import std.stdio : stderr, writefln;
import exponentialcms;

int main(string[] args)
{
    if (args.length < 3)
    {
        stderr.writeln("usage: children <base URL> <location id> [language]");
        return 2;
    }
    auto options = Options(args[1]);
    if (args.length > 3)
        options.language = args[3];
    options.bearerToken = environment.get("EXPONENTIAL_API_KEY", "");
    auto client = new Client(options);

    ListChildrenParams params;
    params.limit = 50;
    while (true)
    {
        auto page = client.listChildren(args[2].to!long, params).value;
        foreach (item; page.items)
            writefln("%s %s (%s)", item.id, item.name, item.classIdentifier);
        if (page.nextCursor.isNull)
            break;
        params.cursor = page.nextCursor.get;
    }
    return 0;
}
