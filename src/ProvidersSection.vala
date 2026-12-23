/*
 * SPDX-License-Identifier: GPL-2.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

/**
 * Cloud AI providers: a switch for all of them, and for each one a switch, the API key, Test and Remove. Keys go to the
 * model service, which keeps them in the keyring; this page never reads one back, and the field is emptied the moment a
 * key is saved. Nothing is sent to a provider until an app asks and the person agrees (see "Cloud and remote").
 */
public class AI.ProvidersSection : Gtk.Box {
    private ModelsClient client = new ModelsClient ();
    private Gtk.Switch master;
    private Gtk.Box rows;
    private Gtk.Label note;
    private bool loading = false;

    construct {
        orientation = VERTICAL;
        spacing = 12;

        var header = new Granite.HeaderLabel (_("Cloud providers")) {
            secondary_text = _("Use an AI service on the internet with your own API key. The provider bills you for it; it does not use a chat subscription. Nothing is sent until an app asks and you agree.")
        };
        header.hexpand = true;
        header.valign = CENTER;
        master = new Gtk.Switch () {
            valign = CENTER
        };
        header.mnemonic_widget = master;
        var top = new Gtk.Box (HORIZONTAL, 12);
        top.append (header);
        top.append (master);
        append (top);

        note = new Gtk.Label ("") {
            halign = START,
            xalign = 0,
            wrap = true,
            visible = false
        };
        note.add_css_class (Granite.CssClass.DIM);
        append (note);

        rows = new Gtk.Box (VERTICAL, 6);
        append (rows);

        master.notify["active"].connect (() => {
            if (loading) return;
            client.service.set_cloud_enabled.begin (master.active, (o, r) => {
                try { client.service.set_cloud_enabled.end (r); } catch (Error e) { show_note (e.message); }
                rows.sensitive = master.active;
            });
        });
        map.connect (() => reload.begin ());
    }

    private void show_note (string text) {
        note.label = text;
        note.visible = text != "";
    }

    public async void reload () {
        if (!yield client.connect_to_service ()) {
            visible = false;
            return;
        }
        try {
            var status = ModelsClient.parse (yield client.service.get_providers ());
            if (!status.has_member ("providers")) {
                // AI is off or the service is older: show nothing
                visible = false;
                return;
            }
            loading = true;
            master.active = status.get_boolean_member ("enabled");
            rows.sensitive = master.active;
            loading = false;
            for (var child = rows.get_first_child (); child != null; child = rows.get_first_child ()) rows.remove (child);
            var allowed = status.get_boolean_member ("allowed");
            show_note (allowed ? "" : _("A parent has not allowed cloud providers on this account. Turning one on sends them a request."));
            foreach (var node in status.get_array_member ("providers").get_elements ()) {
                rows.append (new ProviderRow (client, node.get_object (), (text) => { show_note (text); }));
            }
            visible = true;
        } catch (Error e) {
            visible = false;
        }
    }
}

public delegate void AI.NoteFunc (string text);

public class AI.ProviderRow : Gtk.Box {
    private ModelsClient client;
    private string id;
    private bool has_key;
    private Gtk.Switch on_switch;
    private Gtk.PasswordEntry key_entry;
    private Gtk.Button save_button;
    private Gtk.Button test_button;
    private Gtk.Button remove_button;
    private Gtk.Label state;
    private AI.NoteFunc say;
    private bool loading = true;

    private static Gtk.CssProvider? mark_css = null;

    public ProviderRow (ModelsClient client, Json.Object p, owned AI.NoteFunc say) {
        Object (orientation: Gtk.Orientation.VERTICAL, spacing: 6);
        this.client = client;
        this.say = (owned) say;
        id = p.get_string_member ("id");
        has_key = p.get_boolean_member ("has_key");

        if (mark_css == null) {
            mark_css = new Gtk.CssProvider ();
            mark_css.load_from_string (".provider-mark { background: alpha(currentColor, 0.12); border-radius: 8px; font-weight: 700; min-width: 32px; min-height: 32px; }");
            Gtk.StyleContext.add_provider_for_display (Gdk.Display.get_default (), mark_css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION);
        }

        // A two-letter mark, not a logo
        var mark = new Gtk.Label (p.get_string_member ("monogram")) {
            valign = CENTER
        };
        mark.add_css_class ("provider-mark");

        var title = new Gtk.Label (p.get_string_member ("name")) {
            halign = START,
            xalign = 0
        };
        title.add_css_class ("heading");
        state = new Gtk.Label ("") {
            halign = START,
            xalign = 0,
            wrap = true
        };
        state.add_css_class (Granite.CssClass.DIM);
        var text = new Gtk.Box (VERTICAL, 2) {
            hexpand = true,
            valign = CENTER
        };
        text.append (title);
        text.append (state);

        on_switch = new Gtk.Switch () {
            valign = CENTER,
            active = p.get_boolean_member ("on"),
            tooltip_text = _("Allow apps to use this provider")
        };
        on_switch.notify["active"].connect (on_toggled);

        var head = new Gtk.Box (HORIZONTAL, 12);
        head.append (mark);
        head.append (text);
        head.append (on_switch);

        key_entry = new Gtk.PasswordEntry () {
            hexpand = true,
            show_peek_icon = true,
            placeholder_text = _("Paste an API key")
        };
        key_entry.update_property (Gtk.AccessibleProperty.LABEL, _("API key"), -1);
        key_entry.changed.connect (sync);
        key_entry.activate.connect (save_key);
        save_button = new Gtk.Button.with_label (_("Save"));
        save_button.clicked.connect (save_key);
        test_button = new Gtk.Button.with_label (_("Test"));
        test_button.clicked.connect (test);
        remove_button = new Gtk.Button.with_label (_("Remove"));
        remove_button.clicked.connect (remove_key);

        var keys = new Gtk.Box (HORIZONTAL, 6) {
            margin_start = 44
        };
        keys.append (key_entry);
        keys.append (save_button);
        keys.append (test_button);
        keys.append (remove_button);

        var box = new Gtk.Box (VERTICAL, 6) {
            margin_top = 8,
            margin_bottom = 8,
            margin_start = 8,
            margin_end = 8
        };
        box.append (head);
        box.append (keys);
        append (new Gtk.Frame (null) { child = box });

        loading = false;
        sync ();
    }

    private void sync () {
        state.label = has_key ? _("Key saved in your keyring") : _("No key yet");
        save_button.label = has_key ? _("Replace") : _("Save");
        save_button.sensitive = key_entry.text.length > 0;
        test_button.sensitive = has_key;
        remove_button.sensitive = has_key;
    }

    private void on_toggled () {
        if (loading) return;
        var want = on_switch.active;
        client.service.set_provider_enabled.begin (id, want, (o, r) => {
            try {
                client.service.set_provider_enabled.end (r);
                say ("");
            } catch (Error e) {
                loading = true;
                on_switch.active = !want;
                loading = false;
                say (clean (e.message));
            }
        });
    }

    private void save_key () {
        var key = key_entry.text;
        if (key == "") return;
        // The field is emptied now; the key lives on only in this call and then in the keyring
        key_entry.text = "";
        client.service.set_provider_key.begin (id, key, (o, r) => {
            try {
                client.service.set_provider_key.end (r);
                has_key = true;
                state.label = _("Key saved in your keyring");
                say ("");
            } catch (Error e) {
                say (clean (e.message));
            }
            sync ();
        });
    }

    private void remove_key () {
        client.service.clear_provider_key.begin (id, (o, r) => {
            try {
                client.service.clear_provider_key.end (r);
                has_key = false;
                say ("");
            } catch (Error e) {
                say (clean (e.message));
            }
            sync ();
        });
    }

    private void test () {
        test_button.sensitive = false;
        state.label = _("Testing…");
        client.service.test_provider.begin (id, (o, r) => {
            try {
                var result = ModelsClient.parse (client.service.test_provider.end (r));
                state.label = result.get_boolean_member ("ok")
                    ? ngettext ("Works: %d model available", "Works: %d models available", (ulong) result.get_int_member ("models")).printf ((int) result.get_int_member ("models"))
                    : result.get_string_member ("message");
            } catch (Error e) {
                state.label = clean (e.message);
            }
            test_button.sensitive = has_key;
        });
    }

    // D-Bus prefixes errors with "GDBus.Error:org.freedesktop.DBus.Error.X: "
    private static string clean (string message) {
        var at = message.last_index_of ("Error.");
        var colon = at >= 0 ? message.index_of (": ", at) : -1;
        return colon >= 0 ? message.substring (colon + 2) : message;
    }
}
