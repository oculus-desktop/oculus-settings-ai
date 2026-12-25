int failures = 0;
void check (bool ok, string what) {
    if (!ok) { failures++; printerr ("FAIL: %s\n", what); }
}

const string GOOD = """{"app":"com.oculusdesktop.mail","name":"Mail","tools":[
 {"name":"mail.read_message","description":"Read a message","tier":"read","permissions":["mail.read"]},
 {"name":"mail.draft_reply","description":"Draft a reply","tier":"draft","permissions":["mail.read","mail.write"],"watched":["to"]},
 {"name":"calendar.add_event","description":"Add an event","tier":"act","permissions":["calendar.write"],"undoable":true},
 {"name":"bad.tier","tier":"nope","permissions":["x.read"]},
 {"name":"bad.perms","tier":"read","permissions":[]}]}""";

void put (string dir, string name, string text) {
    try {
        FileUtils.set_contents (Path.build_filename (dir, name), text);
    } catch (Error e) {
        error (e.message);
    }
}

int main () {
    string dir = "";
    try {
        dir = DirUtils.make_tmp ("tools-XXXXXX");
    } catch (Error e) {
        error (e.message);
    }
    put (dir, "com.oculusdesktop.mail.json", GOOD);
    put (dir, "broken.json", "{ not json");
    put (dir, "noapp.json", "{\"tools\":[]}");
    put (dir, "notes.txt", "x");
    put (dir, "aaa.json", "{\"app\":\"com.oculusdesktop.aaa\",\"name\":\"Aaa\",\"tools\":[]}");

    var apps = AI.Tools.load_dir (dir);
    check (apps.length == 2, "two good files, got %u".printf (apps.length));
    check (apps[0].name == "Aaa" && apps[1].name == "Mail", "sorted by name");
    var mail = apps[1];
    check (mail.tools.length == 3, "bad tools skipped, got %u".printf (mail.tools.length));
    check (string.joinv (",", mail.permissions ()) == "mail.read,mail.write,calendar.write", "permissions once each");
    check (mail.default_for ("mail.read") == "allow" && mail.default_for ("mail.write") == "allow", "read and draft default to allow");
    check (mail.default_for ("calendar.write") == "ask", "act defaults to ask");
    check (mail.tools[2].undoable && !mail.tools[0].undoable, "undoable read");
    check (mail.tools_using ("mail.read").length == 2, "tools using a permission");
    check (AI.Tools.load_dir (dir + "/missing").length == 0, "missing folder is empty");
    check (AI.Tools.plain_permission ("files:/home/me") != "", "plain text for a scoped permission");
    check (AI.Tools.plain_name ("mail.read_message") == "Read message", "plain name of a namespaced tool");
    check (AI.Tools.plain_name ("system_info") == "System info", "plain name of a plain tool");
    check (AI.Tools.plain_name ("odd.") == "odd.", "an id with nothing to show stays as it is");

    // choices round trip
    var map = new Variant.parsed ("@a{ss} {}");
    check (AI.Tools.get_choice (map, "a", "p") == null, "nothing chosen");
    map = AI.Tools.set_choice (map, "a", "p", "allow");
    map = AI.Tools.set_choice (map, "a", "q", "never");
    check (AI.Tools.get_choice (map, "a", "p") == "allow" && AI.Tools.get_choice (map, "a", "q") == "never", "choices stored");
    check (map.print (false).contains ("'a|p': 'allow'"), "key format app|permission: " + map.print (false));
    map = AI.Tools.set_choice (map, "a", "p", "ask");
    check (AI.Tools.get_choice (map, "a", "p") == "ask" && map.n_children () == 2, "changed in place");
    map = AI.Tools.set_choice (map, "a", "p", null);
    check (AI.Tools.get_choice (map, "a", "p") == null && map.n_children () == 1, "default clears the key");
    var odd = new Variant.parsed ("{'a|p': 'maybe'}");
    check (AI.Tools.get_choice (odd, "a", "p") == null, "unknown value counts as default");

    DirUtils.remove (dir);
    print (failures == 0 ? "OK\n" : "FAILED\n");
    return failures == 0 ? 0 : 1;
}
