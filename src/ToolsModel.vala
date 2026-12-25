/*
 * SPDX-License-Identifier: GPL-2.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

/**
 * What the Tools page knows, with no toolkit in it so it can be tested: the tools each app declared (read from
 * $XDG_DATA_HOME/oculus-marble/tools/<app id>.json, written by Marble's tool registry) and the person's choices
 * (com.oculusdesktop.ai, "tool-permissions", an a{ss} of "<app id>|<permission>" to "allow", "ask" or "never").
 * The key and the defaults are the ones Marble.ToolSettings uses: a permission nobody chose runs for tools that read or
 * draft and asks for tools that change something.
 */
namespace AI.Tools {

public class Decl : Object {
    public string name { get; set; default = ""; }
    public string description { get; set; default = ""; }
    // "read", "draft" or "act"
    public string tier { get; set; default = "read"; }
    public string[] permissions { get; set; default = {}; }
    public bool undoable { get; set; default = false; }
}

public class App : Object {
    public string id { get; set; default = ""; }
    public string name { get; set; default = ""; }
    public GenericArray<Decl> tools = new GenericArray<Decl> ();

    // Every permission the app's tools declare, once, in the order they appear
    public string[] permissions () {
        string[] result = {};
        foreach (var t in tools.data) {
            foreach (var p in t.permissions) {
                if (!(p in result)) result += p;
            }
        }
        return result;
    }

    // "allow" for a permission only reads and drafts use, "ask" where a tool that acts uses it
    public string default_for (string permission) {
        foreach (var t in tools.data) {
            if (t.tier == "act" && permission in t.permissions) return "ask";
        }
        return "allow";
    }

    public Decl[] tools_using (string permission) {
        Decl[] result = {};
        foreach (var t in tools.data) {
            if (permission in t.permissions) result += t;
        }
        return result;
    }
}

public string plain_tier (string tier) {
    switch (tier) {
        case "act": return _("Changes things");
        case "draft": return _("Suggests");
        default: return _("Reads");
    }
}

// The id a tool is declared under, as words: "mail.read_message" is "Read message", "system_info" is "System info".
// Declarations carry no title of their own.
public string plain_name (string name) {
    var words = name.substring (name.last_index_of_char ('.') + 1).replace ("_", " ").replace ("-", " ").strip ();
    if (words == "") return name;
    var rest = 0;
    unichar first;
    words.get_next_char (ref rest, out first);
    return first.toupper ().to_string () + words.substring (rest);
}

// "mail.read" as a person would say it
public string plain_permission (string permission) {
    var halves = permission.split (":", 2);
    var head = halves[0];
    var where = halves.length > 1 ? halves[1] : "";
    var parts = head.split (".");
    var verb = parts.length > 1 ? parts[parts.length - 1] : "read";
    var what = parts[0];
    switch (permission) {
        case "network": return _("Reach the internet");
        case "context.read": return _("Read what you are working on");
        case "selection.read": return _("Read your selection");
        case "ui.read": return _("Ask you questions");
        case "history.write": return _("Take back its own changes");
        case "mail.read": return _("Read your mail");
        case "mail.write": return _("Write mail drafts and organize mail");
        case "calendar.read": return _("Read your calendar");
        case "calendar.write": return _("Add to your calendar");
        case "tasks.read": return _("Read your tasks");
        case "tasks.write": return _("Add tasks");
        case "page.read": return _("Read the web page");
        case "page.write": return _("Show things on the web page");
        case "terminal.read": return _("Read terminal output");
        case "document.read": return _("Read the open document");
        case "document.write": return _("Change the open document");
        case "settings.read": return _("Read your settings");
        case "settings.write": return _("Change your settings");
    }
    var action = verb == "read" || verb == "list" || verb == "search" ? _("Read") : _("Change");
    if (where != "") return _("%s %s in %s").printf (action, what, where);
    return _("%s: %s").printf (action, permission);
}

// Every well-formed declaration file in a folder, sorted by the app's name. Anything malformed is skipped.
public GenericArray<App> load_dir (string dir) {
    var apps = new GenericArray<App> ();
    Dir d;
    try {
        d = Dir.open (dir);
    } catch (Error e) {
        return apps;
    }
    string? file;
    while ((file = d.read_name ()) != null) {
        if (!file.has_suffix (".json")) continue;
        var app = parse_file (Path.build_filename (dir, file));
        if (app != null) apps.add (app);
    }
    apps.sort ((a, b) => strcmp (a.name.down (), b.name.down ()));
    return apps;
}

public App? parse_file (string path) {
    try {
        var parser = new Json.Parser ();
        parser.load_from_file (path);
        return parse (parser.get_root ());
    } catch (Error e) {
        return null;
    }
}

public App? parse (Json.Node? root) {
    if (root == null || root.get_node_type () != Json.NodeType.OBJECT) return null;
    var obj = root.get_object ();
    var id = str (obj, "app");
    if (id == "" || !obj.has_member ("tools") || obj.get_member ("tools").get_node_type () != Json.NodeType.ARRAY) return null;
    var app = new App () { id = id, name = str (obj, "name") != "" ? str (obj, "name") : id };
    foreach (var node in obj.get_array_member ("tools").get_elements ()) {
        if (node.get_node_type () != Json.NodeType.OBJECT) continue;
        var t = node.get_object ();
        var tier = str (t, "tier");
        if (str (t, "name") == "" || (tier != "read" && tier != "draft" && tier != "act")) continue;
        string[] perms = {};
        if (t.has_member ("permissions") && t.get_member ("permissions").get_node_type () == Json.NodeType.ARRAY) {
            foreach (var p in t.get_array_member ("permissions").get_elements ()) {
                if (p.get_node_type () == Json.NodeType.VALUE && p.get_value_type () == typeof (string)) perms += p.get_string ();
            }
        }
        if (perms.length == 0) continue;
        app.tools.add (new Decl () {
            name = str (t, "name"), description = str (t, "description"), tier = tier, permissions = perms,
            undoable = t.has_member ("undoable") && t.get_member ("undoable").get_node_type () == Json.NodeType.VALUE
                       && t.get_member ("undoable").get_value_type () == typeof (bool) && t.get_boolean_member ("undoable")
        });
    }
    return app;
}

private string str (Json.Object o, string key) {
    if (!o.has_member (key)) return "";
    var n = o.get_member (key);
    return n.get_node_type () == Json.NodeType.VALUE && n.get_value_type () == typeof (string) ? n.get_string () : "";
}

public string key_of (string app_id, string permission) {
    return app_id + "|" + permission;
}

// The person's choice ("allow", "ask" or "never"), or null when the default applies
public string? get_choice (Variant map, string app_id, string permission) {
    string? value = null;
    map.lookup (key_of (app_id, permission), "s", out value);
    return value == "allow" || value == "ask" || value == "never" ? value : null;
}

// The map with one choice set, or cleared when choice is null (choosing "Default" removes the key)
public Variant set_choice (Variant map, string app_id, string permission, string? choice) {
    var key = key_of (app_id, permission);
    var builder = new VariantBuilder (new VariantType ("a{ss}"));
    var iter = map.iterator ();
    string k, v;
    while (iter.next ("{ss}", out k, out v)) {
        if (k != key) builder.add ("{ss}", k, v);
    }
    if (choice != null) builder.add ("{ss}", key, choice);
    return builder.end ();
}

// Text for the "default" entry of a permission's menu
public string default_label (string default_choice) {
    switch (default_choice) {
        case "ask": return _("Default (Ask)");
        case "never": return _("Default (Never)");
        default: return _("Default (Allow)");
    }
}

}
