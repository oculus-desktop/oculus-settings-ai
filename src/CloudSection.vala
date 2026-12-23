/*
 * SPDX-License-Identifier: GPL-2.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

/**
 * What each app may do with models that run somewhere else (a paired computer, a cloud provider): "Ask each time" shows
 * what would leave the computer before the app first uses one; "Never" keeps the app to the models on this computer.
 * The choices are kept by the model service, which also tells apps, so a sandboxed app sees what is shown here.
 */
public class AI.CloudSection : Gtk.Box {
    private Gtk.ListBox list;
    private Gtk.Label empty;
    private Gtk.Frame frame;
    private bool loading = false;

    construct {
        orientation = VERTICAL;
        spacing = 12;

        var header = new Granite.HeaderLabel (_("Cloud and remote")) {
            secondary_text = _("Models on other computers and cloud services are never used without your say. Choose what each app may do.")
        };
        append (header);

        empty = new Gtk.Label (_("No app has asked for a model yet")) {
            halign = START,
            xalign = 0,
            visible = false
        };
        empty.add_css_class (Granite.CssClass.DIM);
        append (empty);

        list = new Gtk.ListBox () {
            selection_mode = NONE
        };
        list.add_css_class (Granite.STYLE_CLASS_RICH_LIST);
        frame = new Gtk.Frame (null) {
            child = list
        };
        append (frame);

        map.connect (() => reload ());
    }

    public static string socket_path () {
        return Environment.get_variable ("OCULUS_MODELS_SOCKET")
            ?? Path.build_filename (Environment.get_user_runtime_dir (), "oculus-models", "api.sock");
    }

    // One request to the model service on its Unix socket (private to the user, answers at once). Returns the status, or 0.
    private static uint request (string path, string? body, out string reply) {
        reply = "";
        try {
            var conn = new SocketClient ().connect (new UnixSocketAddress (socket_path ()));
            var data = body ?? "";
            var head = "%s %s HTTP/1.0\r\nHost: localhost\r\nContent-Type: application/json\r\nContent-Length: %d\r\n\r\n"
                .printf (body != null ? "POST" : "GET", path, data.length);
            conn.output_stream.write_all ((head + data).data, null);
            var input = new DataInputStream (conn.input_stream);
            var status_line = input.read_line (null);
            if (status_line == null) return 0;
            var parts = status_line.split (" ");
            uint status = parts.length > 1 ? (uint) int.parse (parts[1]) : 0;
            string? line;
            while ((line = input.read_line (null)) != null && line.strip () != "") {
                // Headers are not needed
            }
            var sb = new StringBuilder ();
            while ((line = input.read_line (null)) != null) sb.append (line);
            reply = sb.str;
            conn.close ();
            return status;
        } catch (Error e) {
            return 0;
        }
    }

    private static string app_name (string id) {
        var info = new DesktopAppInfo (id + ".desktop");
        return info != null ? info.get_display_name () : id;
    }

    // "cloud:anthropic" as "Claude", "paired:Workshop PC" as "Workshop PC"
    private static string origin_name (string origin) {
        if (origin.has_prefix ("paired:")) return origin.substring (7);
        if (!origin.has_prefix ("cloud:")) return origin;
        switch (origin.substring (6)) {
            case "anthropic": return _("Claude");
            case "gemini": return _("Gemini");
            case "claude": return _("Claude (your plan)");
            case "openai": return _("GPT");
            case "xai": return _("Grok");
            default: return origin.substring (6);
        }
    }

    public void reload () {
        string reply;
        if (request ("/oculus/v1/prefs", null, out reply) != 200) {
            // An older service, or none: there is nothing to show
            visible = false;
            return;
        }
        loading = true;
        for (var child = list.get_first_child (); child != null; child = list.get_first_child ()) list.remove (child);
        try {
            var apps = Json.from_string (reply).get_object ().get_object_member ("apps");
            var ids = apps.get_members ();
            ids.sort ((a, b) => strcmp (app_name (a).down (), app_name (b).down ()));
            foreach (var id in ids) {
                list.append (make_row (id, apps.get_object_member (id)));
            }
            visible = true;
            empty.visible = ids.length () == 0;
            frame.visible = ids.length () > 0;
        } catch (Error e) {
            visible = false;
        }
        loading = false;
    }

    private Gtk.Widget make_row (string id, Json.Object prefs) {
        var consent = new string[0];
        foreach (var n in prefs.get_array_member ("consent").get_elements ()) consent += origin_name (n.get_string ());

        var title = new Gtk.Label (app_name (id)) {
            halign = START,
            xalign = 0
        };
        var sub = new Gtk.Label (consent.length > 0
            ? _("Agreed to send to %s without asking").printf (string.joinv (", ", consent))
            : _("Asks before sending anything away")) {
            halign = START,
            xalign = 0,
            wrap = true
        };
        sub.add_css_class (Granite.CssClass.DIM);
        var text = new Gtk.Box (VERTICAL, 2) {
            hexpand = true,
            valign = CENTER
        };
        text.append (title);
        text.append (sub);

        var policy = new Gtk.DropDown.from_strings ({ _("Ask each time"), _("Never") }) {
            valign = CENTER,
            selected = prefs.get_string_member ("policy") == "never" ? 1 : 0
        };
        policy.notify["selected"].connect (() => {
            if (loading) return;
            string reply;
            request ("/oculus/v1/prefs?app=" + Uri.escape_string (id, null, false),
                     "{\"policy\":\"%s\"}".printf (policy.selected == 1 ? "never" : "ask"), out reply);
        });

        var row = new Gtk.Box (HORIZONTAL, 12);
        row.append (text);
        if (consent.length > 0) {
            var forget = new Gtk.Button.with_label (_("Ask Again")) {
                valign = CENTER,
                tooltip_text = _("Forget what you agreed to, so this app asks before sending anything away")
            };
            forget.clicked.connect (() => {
                string reply;
                request ("/oculus/v1/prefs?app=" + Uri.escape_string (id, null, false), "{\"consent_clear\":true}", out reply);
                reload ();
            });
            row.append (forget);
        }
        row.append (policy);
        return row;
    }
}
