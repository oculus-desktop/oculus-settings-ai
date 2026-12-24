/*
 * SPDX-License-Identifier: GPL-2.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

/**
 * Local AI models: what this PC can run, the models installed, and the ones that can be installed. Everything is
 * done by the model service (oculus-modelsd); nothing here talks to the network.
 */
public class AI.ModelsPage : Switchboard.SettingsPage {
    private ModelsClient client = new ModelsClient ();
    private Gtk.Label hardware_label;
    private Gtk.Label status_label;
    private Gtk.ListBox installed_list;
    private Gtk.ListBox available_list;
    private Gtk.Label none_installed;
    private Gee.HashMap<string, ModelRow> rows = new Gee.HashMap<string, ModelRow> ();
    private bool following = false;

    public ModelsPage () {
        Object (
            title: _("Models"),
            icon: new ThemedIcon ("drive-harddisk"),
            description: _("Models run on this computer. What you ask them stays here unless you choose a model that runs elsewhere.")
        );
    }

    construct {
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

        var box = new Gtk.Box (VERTICAL, 12);
        box.append (hardware_label);
        box.append (status_label);
        box.append (new Granite.HeaderLabel (_("Installed")));
        box.append (none_installed);
        box.append (new Gtk.Frame (null) { child = installed_list });
        box.append (new Granite.HeaderLabel (_("Available")));
        box.append (new Gtk.Frame (null) { child = available_list });
        child = box;

        refresh.begin ();
    }

    public async void refresh () {
        if (!yield client.connect_to_service ()) {
            status_label.label = _("The model service could not be started.");
            status_label.visible = true;
            return;
        }
        status_label.visible = false;
        // Once: the page is refreshed again whenever an install ends
        if (!following) {
            following = true;
            client.service.install_state.connect (on_install_state);
            client.service.install_progress.connect (on_install_progress);
        }

        try {
            var hardware = ModelsClient.parse (yield client.service.get_hardware ());
            hardware_label.label = describe (hardware);
            var installed = yield client.service.list_installed ();
            var catalog = ModelsClient.parse (yield client.service.get_catalog ());
            populate (catalog, installed);
            yield show_installs ();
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
            text += " " + _("It is on battery: models that use the graphics card draw about 60 W while they answer, so the battery will not last long.");
        }
        return text;
    }

    private static bool only_npu (Json.Object model) {
        if (!model.has_member ("devices")) return false;
        var devices = model.get_array_member ("devices");
        return devices.get_length () == 1 && devices.get_string_element (0) == "npu";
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

            // A model for the AI accelerator is no choice on a PC without one: leave it out, unless it is already installed
            if (placement == "none" && !is_installed && only_npu (m)) continue;

            string fit_text;
            switch (placement) {
                case "npu": fit_text = _("Runs on the AI accelerator"); break;
                case "gpu": fit_text = _("Runs on the graphics card"); break;
                case "gpu-offload": fit_text = _("Runs on the graphics card, using some system memory (slower)"); break;
                case "cpu": fit_text = _("Runs on the processor (slow)"); break;
                default:
                    var reason = fit.has_member ("reason") ? fit.get_string_member ("reason") : "";
                    fit_text = reason.contains ("battery")
                        ? _("Needs the graphics card, which is not used on battery")
                        : _("Needs more memory than this computer has");
                    if (fit.has_member ("suggestion")) {
                        fit_text += ". " + _("Try “%s”").printf (fit.get_string_member ("suggestion"));
                    }
                    break;
            }

            var can_install = placement != "none" && m.get_string_member ("redistributable") == "yes";
            var row = new ModelRow (id, m.get_string_member ("name"), m.get_string_member ("kind"),
                                    (uint64) m.get_int_member ("download_bytes"), fit_text, can_install, is_installed);
            row.install_clicked.connect (on_install);
            row.cancel_clicked.connect (on_cancel);
            row.remove_clicked.connect (on_remove);
            row.update_clicked.connect (on_update);
            rows[id] = row;
            if (is_installed) installed_list.append (row); else available_list.append (row);
        }
        none_installed.visible = installed_list.get_first_child () == null;
        installed_list.get_parent ().visible = !none_installed.visible;
        status = none_installed.visible ? _("None installed") : _("Installed");
    }

    // Installs that were started elsewhere (another app, an earlier visit to this page) show on their rows at once
    private async void show_installs () {
        try {
            var list = ModelsClient.parse (yield client.service.get_installs ());
            foreach (var node in list.get_array_member ("installs").get_elements ()) show_install (node.get_object ());
        } catch (Error e) {
            debug ("Could not read the installs: %s", e.message);
        }
    }

    private void show_install (Json.Object o) {
        var id = o.get_string_member ("id");
        if (!rows.has_key (id)) return;
        rows[id].show_install (o.get_string_member ("state"), o.get_int_member ("done"), o.get_int_member ("total"),
                               o.get_int_member ("speed"), o.get_string_member ("message"));
    }

    private void on_install_progress (string id, string json) {
        try {
            var o = ModelsClient.parse (json);
            var state = o.get_string_member ("state");
            if (state == "cancelled") {
                if (rows.has_key (id)) rows[id].clear_install ();
                return;
            }
            show_install (o);
            // The model is there now (or the update replaced it): the lists are rebuilt
            if (state == "done") refresh.begin ();
        } catch (Error e) {
            debug ("Unreadable install progress: %s", e.message);
        }
    }

    // The download is the service's: asking returns at once, and the progress arrives as it goes on, here or from another
    // app. Nothing waits on the download, so nothing can time out.
    private void on_install (string id) {
        rows[id].set_busy (true);
        client.service.start_install.begin (id, (obj, res) => {
            try {
                client.service.start_install.end (res);
            } catch (Error e) {
                rows[id].set_busy (false, e.message);
            }
        });
    }

    private void on_cancel (string id) {
        client.service.cancel_install.begin (id, (obj, res) => {
            try {
                client.service.cancel_install.end (res);
            } catch (Error e) {
                debug ("Could not cancel: %s", e.message);
            }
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
        client.service.start_update.begin (id, (obj, res) => {
            try {
                client.service.start_update.end (res);
            } catch (Error e) {
                rows[id].set_busy (false, e.message);
            }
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
        // Failures arrive with the progress (show_install), which keeps the reason and the retry on the row
    }
}
