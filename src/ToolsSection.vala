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
    private Gtk.Label empty;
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

        empty = new Gtk.Label (_("Apps list the tools they offer here after you first use AI in them.")) {
            halign = START, xalign = 0, wrap = true
        };
        empty.add_css_class (Granite.CssClass.DIM);
        append (empty);

        groups = new Gtk.Box (VERTICAL, 12);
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
        var box = new Gtk.Box (VERTICAL, 6);
        var title = new Gtk.Label (app.name) { halign = START, xalign = 0 };
        title.add_css_class ("title-4");
        box.append (title);

        var list = new Gtk.ListBox () { selection_mode = NONE };
        list.add_css_class (Granite.STYLE_CLASS_RICH_LIST);
        var perm_list = new Gtk.ListBox () { selection_mode = NONE };
        perm_list.add_css_class (Granite.STYLE_CLASS_RICH_LIST);

        foreach (var t in app.tools.data) {
            var detail = t.description;
            if (t.tier == "act") {
                detail += (detail != "" ? " " : "") + (t.undoable ? _("It changes things, and you can undo it.") : _("It changes things."));
            }
            list.append (row ("%s  ·  %s".printf (t.name, AI.Tools.plain_tier (t.tier)), detail, null, true));
        }
        foreach (var p in app.permissions ()) {
            perm_list.append (permission_row (app, p));
        }
        box.append (new Gtk.Frame (null) { child = list });
        var perm_title = new Gtk.Label (_("What %s may do").printf (app.name)) { halign = START, xalign = 0, margin_top = 6 };
        perm_title.add_css_class (Granite.CssClass.DIM);
        box.append (perm_title);
        box.append (new Gtk.Frame (null) { child = perm_list });
        return box;
    }

    private Gtk.Widget permission_row (AI.Tools.App app, string permission) {
        var dflt = app.default_for (permission);
        var names = new string[0];
        foreach (var t in app.tools_using (permission)) names += t.name;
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
        var r = row (AI.Tools.plain_permission (permission), _("Used by %s").printf (string.joinv (", ", names)), dropdown, false);
        // The caution goes under the row's text
        ((Gtk.Box) ((Gtk.Box) ((Gtk.ListBoxRow) r).child).get_first_child ()).append (caution);
        return r;
    }

    private static Gtk.Widget row (string title, string subtitle, Gtk.Widget? control, bool is_tool) {
        var text = new Gtk.Box (VERTICAL, 2) { hexpand = true, valign = CENTER };
        var head = new Gtk.Label (title) { halign = START, xalign = 0, wrap = true };
        if (is_tool) head.add_css_class ("monospace");
        var sub = new Gtk.Label (subtitle) { halign = START, xalign = 0, wrap = true };
        sub.add_css_class (Granite.CssClass.DIM);
        text.append (head);
        if (subtitle != "") text.append (sub);
        var box = new Gtk.Box (HORIZONTAL, 12);
        box.append (text);
        if (control != null) box.append (control);
        return new Gtk.ListBoxRow () { child = box, activatable = false };
    }
}
