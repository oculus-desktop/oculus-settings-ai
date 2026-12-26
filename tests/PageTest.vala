/* usage: page-test general|agent-defaults|models|providers|tools */

[CCode (cname = "g_assert_cmpint", cheader_filename = "glib.h")]
extern void assert_cmpint64 (int64 n1, CompareOperator cmp, int64 n2);

delegate bool Condition ();

string home;

void wait_until (Condition condition) {
    var deadline = get_monotonic_time () + 15 * TimeSpan.SECOND;
    while (!condition ()) {
        assert_cmpint64 (get_monotonic_time (), CompareOperator.LT, deadline);
        if (!MainContext.default ().iteration (false)) {
            Thread.usleep (2000);
        }
    }
}

void spin (uint milliseconds) {
    var deadline = get_monotonic_time () + milliseconds * TimeSpan.MILLISECOND;
    while (get_monotonic_time () < deadline) {
        if (!MainContext.default ().iteration (false)) {
            Thread.usleep (2000);
        }
    }
}

void wait_call (string call) {
    wait_until (() => Calls.has (call));
}

Gee.ArrayList<Gtk.Widget> find_all (Gtk.Widget root, Type type) {
    var found = new Gee.ArrayList<Gtk.Widget> ();
    if (root.get_type ().is_a (type)) {
        found.add (root);
    }

    for (var child = root.get_first_child (); child != null; child = child.get_next_sibling ()) {
        found.add_all (find_all (child, type));
    }

    return found;
}

/* The label on screen that contains the text, if there is one */
Gtk.Label? label_with (Gtk.Widget root, string text) {
    foreach (var widget in find_all (root, typeof (Gtk.Label))) {
        var label = (Gtk.Label) widget;
        if (text in label.label && label.is_drawable ()) {
            return label;
        }
    }

    return null;
}

void wait_label (Gtk.Widget root, string text) {
    wait_until (() => label_with (root, text) != null);
}

Gtk.Button? button_labelled (Gtk.Widget root, string text) {
    foreach (var widget in find_all (root, typeof (Gtk.Button))) {
        var button = (Gtk.Button) widget;
        if (button.label == text && button.visible) {
            return button;
        }
    }

    return null;
}

void press (Gtk.Widget root, string text) {
    var button = button_labelled (root, text);
    assert_nonnull (button);
    assert_true (button.sensitive);
    button.clicked ();
}

/* The list row that shows the title */
Gtk.ListBoxRow row_titled (Gtk.Widget root, string title) {
    foreach (var widget in find_all (root, typeof (Gtk.ListBoxRow))) {
        foreach (var label in find_all (widget, typeof (Gtk.Label))) {
            if (((Gtk.Label) label).label == title) {
                return (Gtk.ListBoxRow) widget;
            }
        }
    }

    error ("no row titled %s", title);
}

Gtk.Window show (Gtk.Widget child) {
    var window = new Gtk.Window () { child = child, default_width = 1000, default_height = 900 };
    window.present ();
    spin (300);
    return window;
}

void write_file (string name, string contents, int mode = 0600) {
    var path = Path.build_filename (home, name);
    try {
        FileUtils.set_contents (path, contents);
    } catch (Error e) {
        error (e.message);
    }

    FileUtils.chmod (path, mode);
}

string read_file (string name) {
    string contents = "";
    try {
        FileUtils.get_contents (Path.build_filename (home, name), out contents);
    } catch (Error e) {
        return "";
    }

    return contents;
}

const string AGENTS = """[
 {"id":"claude","name":"Claude Code","state":"not-installed","local":"yes"},
 {"id":"codex","name":"Codex","state":"not-signed-in","local":"untested"},
 {"id":"other","name":"Other","state":"signed-in","local":"no","local_note":"Cloud only"}]""";

/* oculus-agent and the terminal, as scripts that write down what they were asked */
void stand_in_agent () {
    write_file ("agents.json", AGENTS);
    write_file ("agent", """#!/bin/sh
if [ "$1" = --list ]; then cat "$HOME/agents.json"; else echo "$*" >> "$HOME/agent.log"; fi
""", 0700);
    // Installing in the terminal leaves the agent installed
    write_file ("terminal", """#!/bin/sh
printf '%s\n' "$@" >> "$HOME/terminal.log"
sed -i 's/"not-installed"/"signed-in"/' "$HOME/agents.json"
""", 0700);
    Environment.set_variable ("OCULUS_AGENT_PROGRAM", Path.build_filename (home, "agent"), true);
    Environment.set_variable ("OCULUS_AGENT_TERMINAL", Path.build_filename (home, "terminal"), true);
}

/* Terminal is given -e and the whole command as one argument */
bool terminal_ran (string arguments) {
    var expected = "-e\n%s %s\n".printf (Path.build_filename (home, "agent"), arguments);
    return expected in read_file ("terminal.log");
}

string dropdown_names (Gtk.DropDown dropdown) {
    var model = (Gtk.StringList) dropdown.model;
    string[] names = {};
    for (uint i = 0; i < model.get_n_items (); i++) {
        names += model.get_string (i);
    }

    return string.joinv (", ", names);
}

/* A saved default that is not installed gives way to one that is; with none installed there is nothing to choose */
void test_agent_defaults () {
    var agent_settings = new Settings ("com.oculusdesktop.agent");

    agent_settings.set_string ("default-agent", "claude");
    var section = new AI.AgentsSection ();
    var window = show (section);
    wait_label (section, "Claude Code");
    var dropdown = (Gtk.DropDown) find_all (section, typeof (Gtk.DropDown))[0];
    assert_cmpstr (dropdown_names (dropdown), CompareOperator.EQ, "Codex, Other");
    assert_cmpstr (agent_settings.get_string ("default-agent"), CompareOperator.EQ, "codex");
    window.destroy ();

    write_file ("agents.json", """[{"id":"claude","name":"Claude Code","state":"not-installed","local":"yes"}]""");
    section = new AI.AgentsSection ();
    show (section);
    wait_label (section, "Claude Code");
    dropdown = (Gtk.DropDown) find_all (section, typeof (Gtk.DropDown))[0];
    assert_cmpstr (dropdown_names (dropdown), CompareOperator.EQ, "No agents installed");
    assert_false (dropdown.sensitive);
    assert_cmpstr (agent_settings.get_string ("default-agent"), CompareOperator.EQ, "codex");
}

void test_general () {
    var plug = new AI.Plug ();
    var page = (AI.Page) plug.get_widget ();
    assert_true (page == plug.get_widget ());
    show (page);
    var agent_settings = new Settings ("com.oculusdesktop.agent");
    var ai_settings = new Settings ("com.oculusdesktop.ai");
    var stack = (Gtk.Stack) find_all (page, typeof (Gtk.Stack))[0];

    Gee.TreeMap<string, string>? results = null;
    plug.search.begin ("", (obj, res) => results = plug.search.end (res));
    wait_until (() => results != null);
    foreach (var location in results.values) {
        plug.search_callback (location);
        assert_cmpstr (stack.visible_child_name, CompareOperator.EQ, location);
    }

    plug.search_callback ("nonsense");
    plug.search_callback ("general");
    var general = stack.visible_child;

    wait_label (general, "Claude Code");
    assert_nonnull (label_with (general, "Not installed · Can use the models on this computer"));
    assert_nonnull (label_with (general, "Installed, not signed in · Can use the models on this computer (not tested)"));
    assert_nonnull (label_with (general, "Ready · Cloud only"));
    // Claude Code is not installed, so it cannot be chosen
    var dropdown = (Gtk.DropDown) find_all (general, typeof (Gtk.DropDown))[0];
    assert_cmpstr (dropdown_names (dropdown), CompareOperator.EQ, "Codex, Other");
    assert_cmpuint (dropdown.selected, CompareOperator.EQ, 0);
    dropdown.selected = 1;
    assert_cmpstr (agent_settings.get_string ("default-agent"), CompareOperator.EQ, "other");

    var switches = new Gee.ArrayList<Gtk.Switch> ();
    foreach (var widget in find_all (general, typeof (Gtk.Switch))) {
        var sw = (Gtk.Switch) widget;
        var grid = sw.parent as Gtk.Grid;
        if (grid != null) {
            switches.add (sw);
        }
    }

    assert_cmpint (switches.size, CompareOperator.EQ, 3);
    switches[0].active = false;
    assert_false (agent_settings.get_boolean ("snapshot-before-auto"));
    switches[1].active = true;
    assert_true (agent_settings.get_boolean ("use-local-models"));
    switches[2].active = false;
    assert_false (agent_settings.get_boolean ("system-skills"));
    wait_until (() => "--sync-skills" in read_file ("agent.log"));

    press (row_titled (general, "<b>Codex</b>"), "Sign In");
    wait_until (() => terminal_ran ("--login --agent codex"));

    // The list is read again until the terminal has done its work
    press (row_titled (general, "<b>Claude Code</b>"), "Install");
    wait_until (() => terminal_ran ("--install --agent claude"));
    wait_until (() => button_labelled (row_titled (general, "<b>Claude Code</b>"), "Install") == null);
    wait_until (() => dropdown_names (dropdown) == "Claude Code, Codex, Other");
    assert_cmpuint (dropdown.selected, CompareOperator.EQ, 2);

    // Turning AI off closes the other pages and takes the skills away
    FileUtils.remove (Path.build_filename (home, "agent.log"));
    plug.search_callback ("models");
    ai_settings.set_boolean ("enabled", false);
    wait_label (stack.visible_child, "AI Features Are Off");
    wait_until (() => "--sync-skills" in read_file ("agent.log"));
    plug.search_callback ("general");
    wait_until (() => ((AI.GeneralPage) general).status == "Off");
    assert_null (label_with (general, "Coding Agents"));
    ai_settings.set_boolean ("enabled", true);
    wait_label (general, "Coding Agents");
    plug.search_callback ("models");
    spin (100);
    assert_null (label_with (stack.visible_child, "AI Features Are Off"));
}

const string CATALOG = """{"models":[
 {"id":"have","name":"Have","kind":"chat","download_bytes":1000000,"redistributable":"yes","fit":{"placement":"cpu"}},
 {"id":"gpu","name":"Graphics","kind":"coding","download_bytes":4000000,"redistributable":"yes","fit":{"placement":"gpu"}},
 {"id":"off","name":"Offload","kind":"image","download_bytes":1,"redistributable":"yes","fit":{"placement":"gpu-offload"}},
 {"id":"npu","name":"Accelerated","kind":"speech","download_bytes":1,"redistributable":"no","fit":{"placement":"npu"}},
 {"id":"big","name":"Big","kind":"video","download_bytes":1,"redistributable":"yes",
  "fit":{"placement":"none","suggestion":"Small"}},
 {"id":"bat","name":"Battery","kind":"music","download_bytes":1,"redistributable":"yes",
  "fit":{"placement":"none","reason":"on battery"}},
 {"id":"npuonly","name":"Npu Only","kind":"odd","download_bytes":1,"redistributable":"yes","devices":["npu"],
  "fit":{"placement":"none"}}]}""";

void progress (string id, string state, int64 done, int64 total, int64 speed, string message) {
    var json = "{\"id\":\"%s\",\"state\":\"%s\",\"done\":%s,\"total\":%s,\"speed\":%s,\"message\":\"%s\"}".printf (
        id, state, done.to_string (), total.to_string (), speed.to_string (), message);
    announce ("InstallProgress", new Variant ("(ss)", id, json));
}

void test_models () {
    FakeModels.hardware = """{"gpus":[{"name":"Test GPU","vram_bytes":8000000000}],"ram_bytes":16000000000,
                              "npu":true,"power":"battery"}""";
    FakeModels.catalog = CATALOG;
    FakeModels.installed = { "have" };
    FakeModels.installs = """{"installs":[{"id":"off","state":"verifying","done":1,"total":1,"speed":0,"message":""}]}""";
    FakeModels.updates = """[{"id":"have","installed_at":0,"installed_sha256":"aaaaaaaaaaaa",
                              "mirror_sha256":"bbbbbbbbbbbb"}]""";

    var page = new AI.ModelsPage ();
    show (page);
    wait_label (page, "Test GPU");
    assert_nonnull (label_with (page, "an AI accelerator (NPU)"));
    assert_nonnull (label_with (page, "It is on battery"));
    wait_label (page, "A newer version is available. Installed earlier (aaaaaaaa), new bbbbbbbb.");
    assert_nonnull (label_with (row_titled (page, "Graphics"), "Coding"));
    assert_nonnull (label_with (row_titled (page, "Graphics"), "Runs on the graphics card"));
    assert_nonnull (label_with (row_titled (page, "Big"), "Needs more memory than this computer has. Try “Small”"));
    assert_nonnull (label_with (row_titled (page, "Battery"), "not used on battery"));
    assert_false (button_labelled (row_titled (page, "Accelerated"), "Not Available Yet").sensitive);
    assert_null (label_with (page, "Npu Only"));
    // An install started somewhere else shows
    assert_nonnull (label_with (row_titled (page, "Offload"), "Checking the download…"));

    var graphics = row_titled (page, "Graphics");
    press (graphics, "Install");
    wait_call ("StartInstall gpu");
    progress ("gpu", "queued", 0, 0, 0, "");
    wait_label (graphics, "Starting the download…");
    progress ("gpu", "downloading", 1000000, 4000000, 500000, "");
    wait_label (graphics, "%s of %s · 25%% · %s/s".printf (format_size (1000000), format_size (4000000),
                                                         format_size (500000)));
    var bar = (Gtk.ProgressBar) find_all (graphics, typeof (Gtk.ProgressBar))[0];
    assert_cmpfloat (bar.fraction, CompareOperator.EQ, 0.25);
    press (graphics, "Cancel");
    wait_call ("CancelInstall gpu");
    progress ("gpu", "cancelled", 0, 0, 0, "");
    wait_until (() => button_labelled (graphics, "Install") != null);
    assert_false (bar.visible);
    assert_nonnull (label_with (graphics, "Runs on the graphics card"));
    progress ("gpu", "failed", 0, 0, 0, "The disk is full");
    wait_label (graphics, "The disk is full");
    Calls.clear ();
    press (graphics, "Try Again");
    wait_call ("StartInstall gpu");
    Calls.refuse = "StartInstall";
    progress ("gpu", "failed", 0, 0, 0, "");
    wait_label (graphics, "The install failed.");
    press (graphics, "Try Again");
    wait_label (graphics, "the service said no");

    // The update is only made once it is confirmed
    press (row_titled (page, "Have"), "Update");
    Gtk.Window? dialog = null;
    wait_until (() => {
        foreach (var top in Gtk.Window.list_toplevels ()) {
            if (top is Granite.MessageDialog && top.visible) {
                dialog = (Gtk.Window) top;
            }
        }

        return dialog != null;
    });
    assert_false (Calls.has ("StartUpdate have"));
    press (dialog, "Download and Update");
    wait_call ("StartUpdate have");
    wait_label (row_titled (page, "Have"), "Downloading the newer version…");

    // A finished install reads the lists again
    FakeModels.installed = { "have", "gpu" };
    FakeModels.installs = """{"installs":[]}""";
    FakeModels.updates = "[]";
    progress ("gpu", "done", 1, 1, 0, "");
    wait_until (() => button_labelled (row_titled (page, "Graphics"), "Remove") != null);

    Calls.clear ();
    press (row_titled (page, "Graphics"), "Remove");
    wait_call ("Remove gpu");
    wait_until (() => button_labelled (row_titled (page, "Graphics"), "Install") != null);
}

const string PROVIDERS = """{"enabled":true,"allowed":false,"providers":[
 {"id":"openai","name":"GPT","monogram":"GP","has_key":false,"on":false},
 {"id":"claude","name":"Claude plan","monogram":"Cl","has_key":false,"on":false,"kind":"cli","installed":false}]}""";

void test_providers () {
    FakeModels.providers = PROVIDERS;
    FakeSocket.apps = """{"com.example.Mail":{"policy":"ask","consent":["cloud:anthropic","paired:Workshop PC",
                          "cloud:gemini","cloud:claude","cloud:openai","cloud:xai","cloud:new","local"]},
                          "com.example.Notes":{"policy":"never","consent":[]}}""";
    var page = new AI.ProvidersPage ();
    show (page);
    wait_label (page, "A parent has not allowed cloud providers");
    var openai = row_titled (page, "GPT");
    assert_nonnull (label_with (openai, "No key yet"));
    assert_false (button_labelled (openai, "Save").sensitive);
    assert_false (button_labelled (openai, "Test").sensitive);

    // The switch in the header is the one for all cloud providers
    Gtk.Switch? header = null;
    foreach (var widget in find_all (page, typeof (Gtk.Switch))) {
        if (widget.get_ancestor (typeof (Gtk.ListBoxRow)) == null && header == null) {
            header = (Gtk.Switch) widget;
        }
    }

    assert_true (header.active);
    header.active = false;
    wait_call ("SetCloudEnabled false");
    wait_until (() => !openai.is_sensitive ());
    header.active = true;
    wait_until (() => openai.is_sensitive ());

    var on = (Gtk.Switch) find_all (openai, typeof (Gtk.Switch))[0];
    on.active = true;
    wait_call ("SetProviderEnabled openai true");
    // A refusal puts the switch back and says why
    spin (100);
    Calls.refuse = "SetProviderEnabled";
    on.active = false;
    wait_label (page, "the service said no");
    assert_true (on.active);

    var entry = (Gtk.PasswordEntry) find_all (openai, typeof (Gtk.PasswordEntry))[0];
    entry.text = "test-key";
    press (openai, "Save");
    assert_cmpstr (entry.text, CompareOperator.EQ, "");
    wait_call ("SetProviderKey openai test-key");
    wait_label (openai, "Key saved in your keyring");
    wait_until (() => button_labelled (openai, "Replace") != null);
    press (openai, "Test");
    wait_label (openai, "Works: 3 models available");
    wait_until (() => button_labelled (openai, "Test").sensitive);
    FakeModels.test_result = """{"ok":false,"message":"The key was rejected"}""";
    press (openai, "Test");
    wait_label (openai, "The key was rejected");
    wait_until (() => button_labelled (openai, "Test").sensitive);
    Calls.refuse = "TestProvider";
    press (openai, "Test");
    wait_label (openai, "the service said no");
    press (openai, "Remove");
    wait_call ("ClearProviderKey openai");
    wait_label (openai, "No key yet");

    // Claude through the person's plan: set up, sign in with a code, sign out
    var claude = row_titled (page, "Claude plan");
    press (claude, "Set up Claude");
    wait_call ("InstallClaude");
    wait_until (() => button_labelled (claude, "Sign in") != null);
    press (claude, "Sign in");
    wait_call ("StartClaudeLogin");
    wait_label (claude, "Finish signing in in your browser");
    announce ("ClaudeLogin", new Variant ("(ss)", "url", "https://example.invalid/login"));
    wait_until (() => button_labelled (claude, "Open sign-in page").sensitive);
    Gtk.Entry? code = null;
    foreach (var widget in find_all (claude, typeof (Gtk.Entry))) {
        code = (Gtk.Entry) widget;
    }

    assert_false (button_labelled (claude, "Continue").sensitive);
    code.text = "  1234  ";
    press (claude, "Continue");
    wait_call ("ClaudeLoginCode 1234");
    assert_nonnull (label_with (claude, "Checking the code…"));
    announce ("ClaudeLogin", new Variant ("(ss)", "failed", ""));
    wait_label (page, "Signing in did not finish. Try again.");
    Calls.clear ();
    press (claude, "Sign in");
    wait_call ("StartClaudeLogin");
    press (claude, "Cancel");
    wait_call ("CancelClaudeLogin");
    announce ("ClaudeLogin", new Variant ("(ss)", "done", ""));
    wait_label (claude, "Signed in. Uses your Claude plan's limits");
    press (claude, "Sign out");
    wait_call ("SignOutClaude");
    wait_label (claude, "Not signed in");

    // What each app may do with models elsewhere comes from the service's socket
    var mail = row_titled (page, "com.example.Mail");
    assert_nonnull (label_with (mail,
        "Agreed to send to Claude, Workshop PC, Gemini, Claude (your plan), GPT, Grok, new, local without asking"));
    var notes = row_titled (page, "com.example.Notes");
    assert_nonnull (label_with (notes, "Asks before sending anything away"));
    var policy = (Gtk.DropDown) find_all (notes, typeof (Gtk.DropDown))[0];
    assert_cmpuint (policy.selected, CompareOperator.EQ, 1);
    policy.selected = 0;
    wait_call ("POST /oculus/v1/prefs?app=com.example.Notes {\"policy\":\"ask\"}");
    press (mail, "Ask Again");
    wait_call ("POST /oculus/v1/prefs?app=com.example.Mail {\"consent_clear\":true}");
}

void test_tools () {
    var dir = Path.build_filename (home, "tools");
    DirUtils.create_with_parents (dir, 0700);
    write_file ("tools/com.example.Mail.json", """{"app":"com.example.Mail","name":"Mail","tools":[
        {"name":"mail.read_message","description":"Read a message.","tier":"read","permissions":["mail.read"]},
        {"name":"mail.send","description":"Send a message.","tier":"act","permissions":["mail.write"],"undoable":true},
        {"name":"mail.purge","tier":"act","permissions":["files:/tmp"]},
        {"name":"mail.draft","tier":"draft","permissions":["calendar.read"]}]}""");
    var settings = new Settings ("com.oculusdesktop.ai");
    settings.set_value ("tool-permissions", new Variant.parsed ("{'com.example.Mail|mail.write': 'allow'}"));

    var section = new AI.ToolsSection (dir);
    show (section);
    assert_nonnull (label_with (row_titled (section, "Send"), "It changes things, and you can undo it."));
    assert_nonnull (label_with (row_titled (section, "Purge"), "It changes things."));
    assert_nonnull (label_with (row_titled (section, "Read message"), "Reads"));
    assert_nonnull (label_with (row_titled (section, "Draft"), "Suggests"));

    var write = row_titled (section, "Write mail drafts and organize mail");
    var choice = (Gtk.DropDown) find_all (write, typeof (Gtk.DropDown))[0];
    assert_cmpuint (choice.selected, CompareOperator.EQ, 1);
    // Allowing something that changes things carries a caution
    assert_nonnull (label_with (write, "Runs without asking unless"));
    choice.selected = 3;
    assert_null (label_with (write, "Runs without asking unless"));
    assert_cmpstr (AI.Tools.get_choice (settings.get_value ("tool-permissions"), "com.example.Mail", "mail.write"),
                   CompareOperator.EQ, "never");
    choice.selected = 0;
    assert_null (AI.Tools.get_choice (settings.get_value ("tool-permissions"), "com.example.Mail", "mail.write"));

    FileUtils.remove (Path.build_filename (dir, "com.example.Mail.json"));
    section.rebuild ();
    spin (100);
    assert_nonnull (label_with (section, "No Tools Yet"));
}

void remove_tree (string path) {
    if (FileUtils.test (path, FileTest.IS_DIR) && !FileUtils.test (path, FileTest.IS_SYMLINK)) {
        try {
            var dir = Dir.open (path);
            unowned string? name;
            while ((name = dir.read_name ()) != null) {
                remove_tree (Path.build_filename (path, name));
            }
        } catch (FileError e) {
            error (e.message);
        }
    }
    FileUtils.remove (path);
}

/* The fixture: the stand-in programs in the temporary home. Its path was set up in main, before GLib read it. */
void page_up () {
    stand_in_agent ();
    Calls.clear ();
    Calls.refuse = "";
}

/* Closes the windows the case left open and removes the home */
void page_down () {
    foreach (var top in Gtk.Window.list_toplevels ()) {
        if (top is Gtk.Window && top.visible) {
            ((Gtk.Window) top).destroy ();
        }
    }
    remove_tree (home);
}

int main (string[] args) {
    if (Environment.find_program_in_path ("dbus-daemon") == null) {
        return 77;
    }

    var area = args.length > 1 ? args[1] : "general";
    try {
        home = DirUtils.make_tmp ("ai-test-XXXXXX");
    } catch (Error e) {
        error (e.message);
    }

    // Nothing of the person's is read or written
    Environment.set_variable ("HOME", home, true);
    Environment.set_variable ("XDG_DATA_HOME", Path.build_filename (home, "data"), true);
    Environment.set_variable ("XDG_CONFIG_HOME", Path.build_filename (home, "config"), true);
    var socket = Path.build_filename (home, "api.sock");
    Environment.set_variable ("OCULUS_MODELS_SOCKET", socket, true);

    var display = Environment.get_variable ("DISPLAY"); // up () unsets it
    var bus = new TestDBus (TestDBusFlags.NONE);
    bus.up ();
    if (display != null) {
        Environment.set_variable ("DISPLAY", display, true);
    }

    Environment.set_variable ("DBUS_SYSTEM_BUS_ADDRESS", bus.get_bus_address (), true);
    Test.init (ref args);
    Log.set_always_fatal (LogLevelFlags.LEVEL_ERROR | LogLevelFlags.LEVEL_CRITICAL);
    if (!Gtk.init_check ()) {
        bus.stop ();
        return 77;
    }

    start_fake_services ();
    FakeSocket.start (socket);
    Adw.init ();

    var suite = new TestSuite ("ai");
    switch (area) {
        case "general": suite.add (new TestCase ("general", page_up, test_general, page_down)); break;
        case "agent-defaults": suite.add (new TestCase ("agent-defaults", page_up, test_agent_defaults, page_down)); break;
        case "models": suite.add (new TestCase ("models", page_up, test_models, page_down)); break;
        case "providers": suite.add (new TestCase ("providers", page_up, test_providers, page_down)); break;
        default: suite.add (new TestCase ("tools", page_up, test_tools, page_down)); break;
    }
    TestSuite.get_root ().add_suite ((owned) suite);

    var result = Test.run ();
    Process.exit (result); // disposing of the TestDBus would wait half a minute
}
