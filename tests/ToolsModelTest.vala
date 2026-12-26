const string GOOD = """{"app":"com.oculusdesktop.mail","name":"Mail","tools":[
 {"name":"mail.read_message","description":"Read a message","tier":"read","permissions":["mail.read"]},
 {"name":"mail.draft_reply","description":"Draft a reply","tier":"draft","permissions":["mail.read","mail.write"],"watched":["to"]},
 {"name":"calendar.add_event","description":"Add an event","tier":"act","permissions":["calendar.write"],"undoable":true},
 {"name":"bad.tier","tier":"nope","permissions":["x.read"]},
 {"name":"bad.perms","tier":"read","permissions":[]}]}""";

// The fixture of the cases that read descriptions: a folder of them, removed afterwards
string dir;

void put (string name, string text) {
    try {
        FileUtils.set_contents (Path.build_filename (dir, name), text);
    } catch (Error e) {
        error (e.message);
    }
}

void folder_up () {
    try {
        dir = DirUtils.make_tmp ("tools-XXXXXX");
    } catch (Error e) {
        error (e.message);
    }
    put ("com.oculusdesktop.mail.json", GOOD);
    put ("broken.json", "{ not json");
    put ("noapp.json", "{\"tools\":[]}");
    put ("notes.txt", "x");
    put ("aaa.json", "{\"app\":\"com.oculusdesktop.aaa\",\"name\":\"Aaa\",\"tools\":[]}");
}

void folder_down () {
    foreach (unowned var name in new string[] { "com.oculusdesktop.mail.json", "broken.json", "noapp.json", "notes.txt",
                                                "aaa.json" }) {
        FileUtils.remove (Path.build_filename (dir, name));
    }
    assert_cmpint (DirUtils.remove (dir), CompareOperator.EQ, 0);
}

void test_load_dir () {
    var apps = AI.Tools.load_dir (dir);
    assert_cmpuint (apps.length, CompareOperator.EQ, 2);
    // Sorted by name
    assert_cmpstr (apps[0].name, CompareOperator.EQ, "Aaa");
    assert_cmpstr (apps[1].name, CompareOperator.EQ, "Mail");
    var mail = apps[1];
    // Bad tools are skipped
    assert_cmpuint (mail.tools.length, CompareOperator.EQ, 3);
    // Each permission once
    assert_cmpstr (string.joinv (",", mail.permissions ()), CompareOperator.EQ, "mail.read,mail.write,calendar.write");
    // Reading and drafting are allowed by default
    assert_cmpstr (mail.default_for ("mail.read"), CompareOperator.EQ, "allow");
    assert_cmpstr (mail.default_for ("mail.write"), CompareOperator.EQ, "allow");
    assert_cmpstr (mail.default_for ("calendar.write"), CompareOperator.EQ, "ask");
    assert_true (mail.tools[2].undoable);
    assert_false (mail.tools[0].undoable);
    assert_cmpuint (mail.tools_using ("mail.read").length, CompareOperator.EQ, 2);
    assert_cmpuint (AI.Tools.load_dir (dir + "/missing").length, CompareOperator.EQ, 0);
}

void test_plain_names () {
    assert_cmpstr (AI.Tools.plain_permission ("files:/home/me"), CompareOperator.NE, "");
    assert_cmpstr (AI.Tools.plain_name ("mail.read_message"), CompareOperator.EQ, "Read message");
    assert_cmpstr (AI.Tools.plain_name ("system_info"), CompareOperator.EQ, "System info");
    // An ID with nothing to show stays as it is
    assert_cmpstr (AI.Tools.plain_name ("odd."), CompareOperator.EQ, "odd.");
}

void test_choices () {
    var map = new Variant.parsed ("@a{ss} {}");
    assert_null (AI.Tools.get_choice (map, "a", "p"));
    map = AI.Tools.set_choice (map, "a", "p", "allow");
    map = AI.Tools.set_choice (map, "a", "q", "never");
    assert_cmpstr (AI.Tools.get_choice (map, "a", "p"), CompareOperator.EQ, "allow");
    assert_cmpstr (AI.Tools.get_choice (map, "a", "q"), CompareOperator.EQ, "never");
    // The key is app|permission
    assert_true (map.print (false).contains ("'a|p': 'allow'"));
    map = AI.Tools.set_choice (map, "a", "p", "ask");
    assert_cmpstr (AI.Tools.get_choice (map, "a", "p"), CompareOperator.EQ, "ask");
    assert_cmpuint ((uint) map.n_children (), CompareOperator.EQ, 2);
    map = AI.Tools.set_choice (map, "a", "p", null);
    // The default clears the key
    assert_null (AI.Tools.get_choice (map, "a", "p"));
    assert_cmpuint ((uint) map.n_children (), CompareOperator.EQ, 1);
    var odd = new Variant.parsed ("{'a|p': 'maybe'}");
    // An unknown value counts as the default
    assert_null (AI.Tools.get_choice (odd, "a", "p"));
}

int main (string[] args) {
    Test.init (ref args);
    var folder = new TestSuite ("folder");
    folder.add (new TestCase ("load", folder_up, test_load_dir, folder_down));
    TestSuite.get_root ().add_suite ((owned) folder);
    Test.add_func ("/plain-names", test_plain_names);
    Test.add_func ("/choices", test_choices);
    return Test.run ();
}
