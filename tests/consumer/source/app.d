import std.stdio : writeln;
import exponentialcms;

void main()
{
    auto client = new Client(Options("https://www.example.com/api/content/v1"));
    assert(client.options.baseUrl == "https://www.example.com/api/content/v1");
    writeln(defaultUserAgent, " ", schemaHash);
}
