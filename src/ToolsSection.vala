/*
 * SPDX-License-Identifier: GPL-2.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

/**
 * What apps may do when you ask them to use AI: one group per app, with the tools it offers and, for each thing those
 * tools may touch, whether it is allowed, asked about each time, or never. The choices are kept in
 * com.oculusdesktop.ai "tool-permissions". Nothing is shown for an app until it has used AI once and listed its tools.
 */
public class AI.ToolsSection : Gtk.Box {
    private GLib.Settings? settings = null;
    private string dir;
    private Gtk.Box groups;
    private Granite.Placeholder empty;
    private const string[] VALUES = { "", "allow", "ask", "never" };

    // The folder apps write their declarations to; OCULUS_TOOLS_DIR is for tests and screenshots
    public static string default_dir () {
        return Environment.get_variable ("OCULUS_TOOLS_DIR") ??
               Path.build_filename (Environment.get_user_data_dir (), "oculus-marble", "tools");
    }

    public static string description () {
        return _("What apps may do for you when you ask them to use AI. Reading and suggesting run on their own; anything that changes something asks you first unless you allow it here.");
    }

    public ToolsSection (string? dir = null, bool with_header = true) {
        Object (orientation: Gtk.Orientation.VERTICAL, spacing: 12);
        this.dir = dir ?? default_dir ();

        var source = SettingsSchemaSource.get_default ();
        if (source != null) {
            var schema = source.lookup ("com.oculusdesktop.ai", true);
            if (schema != null && schema.has_key ("tool-permissions")) {
                settings = new GLib.Settings ("com.oculusdesktop.ai");
            }
        }

        if (with_header) {
            append (new Granite.HeaderLabel (_("Tools")) {
                secondary_text = description ()
            });
        }

        empty = new Granite.Placeholder (_("No Tools Yet")) {
            description = _("Apps list the tools they offer here after you first use AI in them.")
        };
        append (empty);

        groups = new Gtk.Box (VERTICAL, 24);
        append (groups);
        rebuild ();
    }

    public void rebuild () {
        for (var c = groups.get_first_child (); c != null; c = groups.get_first_child ()) groups.remove (c);
        var apps = AI.Tools.load_dir (dir);
        empty.visible = apps.length == 0;
        foreach (var app in apps.data) groups.append (build_app (app));
    }

    private Gtk.Widget build_app (AI.Tools.App app) {
        var list = AI.Page.card_list ();
        foreach (var t in app.tools.data) {
            var detail = t.description;
            if (t.tier == "act") {
                detail += (detail != "" ? " " : "") + (t.undoable ? _("It changes things, and you can undo it.") : _("It changes things."));
            }
            var tier = new Gtk.Label (AI.Tools.plain_tier (t.tier)) { valign = CENTER };
            tier.add_css_class (Granite.CssClass.DIM);
            Gtk.Box text;
            list.append (row (AI.Tools.plain_name (t.name), detail, tier, out text));
            var internal_id = new Gtk.Label (t.name) { halign = START, xalign = 0, wrap = true, wrap_mode = WORD_CHAR };
            internal_id.add_css_class ("monospace");
            internal_id.add_css_class (Granite.STYLE_CLASS_SMALL_LABEL);
            internal_id.add_css_class (Granite.CssClass.DIM);
            text.append (internal_id);
        }

        var perm_list = AI.Page.card_list ();
        foreach (var p in app.permissions ()) {
            perm_list.append (permission_row (app, p));
        }

        var box = new Gtk.Box (VERTICAL, 6);
        box.append (new Granite.HeaderLabel (app.name) { size = H3, mnemonic_widget = list });
        box.append (list);
        box.append (new Granite.HeaderLabel (_("What %s may do").printf (app.name)) { margin_top = 6, mnemonic_widget = perm_list });
        box.append (perm_list);
        return box;
    }

    private Gtk.ListBoxRow permission_row (AI.Tools.App app, string permission) {
        var dflt = app.default_for (permission);
        var names = new string[0];
        foreach (var t in app.tools_using (permission)) names += AI.Tools.plain_name (t.name);
        var dropdown = new Gtk.DropDown.from_strings ({ AI.Tools.default_label (dflt), _("Allow"), _("Ask"), _("Never") }) {
            valign = CENTER
        };
        var current = settings != null ? AI.Tools.get_choice (settings.get_value ("tool-permissions"), app.id, permission) : null;
        for (var i = 1; i < VALUES.length; i++) {
            if (VALUES[i] == current) dropdown.selected = i;
        }
        var caution = new Gtk.Label (_("Runs without asking unless text from a message or page was read first.")) {
            halign = START, xalign = 0, wrap = true, visible = false
        };
        caution.add_css_class (Granite.CssClass.DIM);
        var acts = dflt == "ask";
        caution.visible = acts && current == "allow";
        if (settings == null) dropdown.sensitive = false;
        dropdown.notify["selected"].connect (() => {
            var choice = VALUES[dropdown.selected];
            if (settings != null) {
                settings.set_value ("tool-permissions",
                    AI.Tools.set_choice (settings.get_value ("tool-permissions"), app.id, permission, choice == "" ? null : choice));
            }
            caution.visible = acts && choice == "allow";
        });
        Gtk.Box text;
        var r = row (AI.Tools.plain_permission (permission), _("Used by %s").printf (string.joinv (", ", names)), dropdown, out text);
        // The caution goes under the row's text
        text.append (caution);
        return r;
    }

    // text is the column holding the title and subtitle, for callers that add a line under them
    private static Gtk.ListBoxRow row (string title, string subtitle, Gtk.Widget control, out Gtk.Box text) {
        text = new Gtk.Box (VERTICAL, 2) { hexpand = true, valign = CENTER };
        var head = new Gtk.Label (title) { halign = START, xalign = 0, wrap = true };
        var sub = new Gtk.Label (subtitle) { halign = START, xalign = 0, wrap = true };
        sub.add_css_class (Granite.CssClass.DIM);
        text.append (head);
        if (subtitle != "") text.append (sub);
        var box = new Gtk.Box (HORIZONTAL, 12);
        box.append (text);
        box.append (control);
        return new Gtk.ListBoxRow () { child = box, activatable = false };
    }
}
