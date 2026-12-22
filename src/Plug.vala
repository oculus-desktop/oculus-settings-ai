/*
 * SPDX-License-Identifier: GPL-2.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

public class AI.Plug : Switchboard.Plug {
    private AI.Page? page = null;

    public Plug () {
        GLib.Intl.bindtextdomain (GETTEXT_PACKAGE, LOCALEDIR);
        GLib.Intl.bind_textdomain_codeset (GETTEXT_PACKAGE, "UTF-8");

        var settings = new Gee.TreeMap<string, string?> (null, null);
        settings.set ("system/ai", null);
        Object (category: Category.SYSTEM,
                code_name: "com.oculusdesktop.settings.ai",
                display_name: _("AI"),
                description: _("Choose and manage the AI models that run on this computer"),
                icon: "preferences-desktop-ai",
                supported_settings: settings);
    }

    public override Gtk.Widget get_widget () {
        if (page == null) {
            page = new AI.Page ();
        }
        return page;
    }

    public override void shown () {
    }

    public override void hidden () {
    }

    public override void search_callback (string location) {
    }

    // 'search' returns results like ("AI → Installed models", "ai")
    public override async Gee.TreeMap<string, string> search (string search) {
        var results = new Gee.TreeMap<string, string> ((GLib.CompareDataFunc<string>) strcmp, (Gee.EqualDataFunc<string>) str_equal);
        results.set ("%s → %s".printf (display_name, _("Models")), "");
        results.set ("%s → %s → %s".printf (display_name, _("Models"), _("Install a model")), "");
        return results;
    }
}

public Switchboard.Plug get_plug (Module module) {
    debug ("Activating AI plug");
    return new AI.Plug ();
}
