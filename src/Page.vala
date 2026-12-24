/*
 * SPDX-License-Identifier: GPL-2.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

/**
 * Local AI models: what this PC can run, the models installed, and the ones that can be installed. Everything is
 * done by the model service (oculus-modelsd); nothing here talks to the network.
 */
public class AI.Page : Gtk.Box {
    private ModelsClient client = new ModelsClient ();
    private Gtk.Label hardware_label;
    private Gtk.Label status_label;
    private Gtk.ListBox installed_list;
    private Gtk.ListBox available_list;
    private Gtk.Label none_installed;
    private Gtk.Box content;
    private GLib.Settings? ai_settings = null;
    private Gtk.Box ai_content;
    private Gee.HashMap<string, ModelRow> rows = new Gee.HashMap<string, ModelRow> ();

    construct {
        orientation = VERTICAL;

        var intro = new Granite.HeaderLabel (_("Local AI")) {
            secondary_text = _("Models run on this computer. What you ask them stays here unless you choose a model that runs elsewhere.")
        };

        hardware_label = new Gtk.Label ("") {
            halign = START,
            xalign = 0,
            wrap = true
        };
        hardware_label.add_css_class (Granite.CssClass.DIM);

        status_label = new Gtk.Label ("") {
            halign = START,
            xalign = 0,
            wrap = true,
            visible = false
        };

        installed_list = new Gtk.ListBox () {
            selection_mode = NONE
        };
        installed_list.add_css_class (Granite.STYLE_CLASS_RICH_LIST);
        none_installed = new Gtk.Label (_("No models installed yet")) {
            halign = START,
            xalign = 0,
            visible = false
        };
        none_installed.add_css_class (Granite.CssClass.DIM);

        available_list = new Gtk.ListBox () {
            selection_mode = NONE
        };
        available_list.add_css_class (Granite.STYLE_CLASS_RICH_LIST);

        content = new Gtk.Box (VERTICAL, 12) {
            margin_top = 12,
            margin_bottom = 12,
            margin_start = 12,
            margin_end = 12
        };
        var outer = content;
        ai_content = new Gtk.Box (VERTICAL, 12);

        // One switch for every AI feature, per user. Without the schema (not installed) there is no switch and AI counts as on.
        var source = SettingsSchemaSource.get_default ();
        if (source != null && source.lookup ("com.oculusdesktop.ai", true) != null) {
            ai_settings = new GLib.Settings ("com.oculusdesktop.ai");
            var use_header = new Granite.HeaderLabel (_("Use AI features")) {
                secondary_text = _("Turns every AI feature in apps and on the desktop on or off for this account. When off, nothing AI-related is shown."),
                hexpand = true,
                valign = CENTER
            };
            var use_switch = new Gtk.Switch () {
                valign = CENTER
            };
            use_header.mnemonic_widget = use_switch;
            ai_settings.bind ("enabled", use_switch, "active", GLib.SettingsBindFlags.DEFAULT);
            var use_row = new Gtk.Box (HORIZONTAL, 12);
            use_row.append (use_header);
            use_row.append (use_switch);
            content.append (use_row);
            ai_settings.changed["enabled"].connect (sync_enabled);
        }
        content.append (ai_content);
        content = ai_content;
        content.append (intro);
        content.append (hardware_label);
        content.append (status_label);
        if (AgentsSection.available ()) {
            content.append (new Granite.HeaderLabel (_("Coding agents")));
            content.append (new AgentsSection ());
        }
        content.append (new ProvidersSection ());
        content.append (new CloudSection ());
        content.append (new ToolsSection ());
        content.append (new Granite.HeaderLabel (_("Installed")));
        content.append (none_installed);
        content.append (framed (installed_list));
        content.append (new Granite.HeaderLabel (_("Available")));
        content.append (framed (available_list));

        var scrolled = new Gtk.ScrolledWindow () {
            child = outer,
            hscrollbar_policy = NEVER,
            vexpand = true
        };
        append (scrolled);

        sync_enabled ();
        refresh.begin ();
    }

    private void sync_enabled () {
        ai_content.visible = ai_settings == null || ai_settings.get_boolean ("enabled");
    }

    private static Gtk.Widget framed (Gtk.Widget w) {
        var frame = new Gtk.Frame (null) {
            child = w
        };
        return frame;
    }

    public async void refresh () {
        if (!yield client.connect_to_service ()) {
            status_label.label = _("The model service could not be started.");
            status_label.visible = true;
            return;
        }
        status_label.visible = false;
        client.service.install_state.connect (on_install_state);

        try {
            var hardware = ModelsClient.parse (yield client.service.get_hardware ());
            hardware_label.label = describe (hardware);
            var installed = yield client.service.list_installed ();
            var catalog = ModelsClient.parse (yield client.service.get_catalog ());
            populate (catalog, installed);
            check_updates.begin ();
        } catch (Error e) {
            status_label.label = _("Could not read the model list: %s").printf (e.message);
            status_label.visible = true;
        }
    }

    private static string describe (Json.Object hw) {
        var parts = new Gee.ArrayList<string> ();
        foreach (var node in hw.get_array_member ("gpus").get_elements ()) {
            var gpu = node.get_object ();
            parts.add (_("%s with %s of memory").printf (gpu.get_string_member ("name"), format_size (gpu.get_int_member ("vram_bytes"))));
        }
        parts.add (_("%s of system memory").printf (format_size (hw.get_int_member ("ram_bytes"))));
        if (hw.get_boolean_member ("npu")) parts.add (_("an AI accelerator (NPU)"));
        var text = _("This computer has %s.").printf (string.joinv (", ", parts.to_array ()));
        if (hw.get_string_member ("power") == "battery") {
            text += " " + _("It is on battery, so the graphics card is not used for models.");
        }
        return text;
    }

    private void populate (Json.Object catalog, string[] installed) {
        rows.clear ();
        for (var child = installed_list.get_first_child (); child != null; child = installed_list.get_first_child ()) installed_list.remove (child);
        for (var child = available_list.get_first_child (); child != null; child = available_list.get_first_child ()) available_list.remove (child);

        foreach (var node in catalog.get_array_member ("models").get_elements ()) {
            var m = node.get_object ();
            var id = m.get_string_member ("id");
            var fit = m.get_object_member ("fit");
            var placement = fit.get_string_member ("placement");
            var is_installed = id in installed;

            string fit_text;
            switch (placement) {
                case "npu": fit_text = _("Runs on the AI accelerator"); break;
                case "gpu": fit_text = _("Runs on the graphics card"); break;
                case "gpu-offload": fit_text = _("Runs on the graphics card, using some system memory (slower)"); break;
                case "cpu": fit_text = _("Runs on the processor (slow)"); break;
                default:
                    fit_text = _("Needs more memory than this computer has");
                    if (fit.has_member ("suggestion")) {
                        fit_text += ". " + _("Try “%s”").printf (fit.get_string_member ("suggestion"));
                    }
                    break;
            }

            var can_install = placement != "none" && m.get_string_member ("redistributable") == "yes";
            var row = new ModelRow (id, m.get_string_member ("name"), m.get_string_member ("kind"),
                                    (uint64) m.get_int_member ("download_bytes"), fit_text, can_install, is_installed);
            row.install_clicked.connect (on_install);
            row.remove_clicked.connect (on_remove);
            row.update_clicked.connect (on_update);
            rows[id] = row;
            if (is_installed) installed_list.append (row); else available_list.append (row);
        }
        none_installed.visible = installed_list.get_first_child () == null;
        installed_list.get_parent ().visible = !none_installed.visible;
    }

    private void on_install (string id) {
        rows[id].set_busy (true);
        client.service.install.begin (id, (obj, res) => {
            try {
                client.service.install.end (res);
            } catch (Error e) {
                rows[id].set_busy (false, e.message);
                return;
            }
            refresh.begin ();
        });
    }

    // Asks the service which installed models have a newer copy on the mirror. It only reports; the person decides.
    private async void check_updates () {
        try {
            var updates = ModelsClient.parse_array (yield client.service.check_updates ());
            foreach (var node in updates.get_elements ()) {
                var u = node.get_object ();
                var id = u.get_string_member ("id");
                if (rows.has_key (id)) {
                    rows[id].offer_update (u.get_int_member ("installed_at"), u.get_string_member ("installed_sha256"),
                                           u.get_string_member ("mirror_sha256"));
                }
            }
        } catch (Error e) {
            // Offline or the mirror is unreachable: no offer, nothing else changes
            debug ("Could not check for model updates: %s", e.message);
        }
    }

    private void on_update (string id) {
        rows[id].set_busy (true, _("Downloading the newer version…"));
        client.service.update.begin (id, (obj, res) => {
            try {
                client.service.update.end (res);
            } catch (Error e) {
                rows[id].set_busy (false, e.message);
                return;
            }
            refresh.begin ();
        });
    }

    private void on_remove (string id) {
        rows[id].set_busy (true);
        client.service.remove.begin (id, (obj, res) => {
            try {
                client.service.remove.end (res);
            } catch (Error e) {
                rows[id].set_busy (false, e.message);
                return;
            }
            refresh.begin ();
        });
    }

    private void on_install_state (string id, string state, string message) {
        if (!rows.has_key (id)) return;
        if (state == "failed") rows[id].set_busy (false, message);
    }
}
