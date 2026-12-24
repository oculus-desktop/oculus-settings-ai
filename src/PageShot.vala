// Shows the page in a window and saves a screenshot, for checking it off-screen. Not installed.
Gtk.Button? find_button (Gtk.Widget w, string label) {
    var b = w as Gtk.Button;
    if (b != null && b.label == label) return b;
    for (var c = w.get_first_child (); c != null; c = c.get_next_sibling ()) {
        var f = find_button (c, label);
        if (f != null) return f;
    }
    return null;
}

Gtk.ScrolledWindow? find_scroller (Gtk.Widget w) {
    var s = w as Gtk.ScrolledWindow;
    if (s != null) return s;
    for (var c = w.get_first_child (); c != null; c = c.get_next_sibling ()) {
        var f = find_scroller (c);
        if (f != null) return f;
    }
    return null;
}

delegate Switchboard.Plug PlugFunc (Module module);

// PAGE_SHOT_PLUG=/path/to/plug.so shows that plug's widget instead, to compare AI Settings with another plug
Switchboard.Plug? kept_plug = null;

Gtk.Widget? other_plug (string path) {
    var module = Module.open (path, ModuleFlags.LAZY);
    void* sym = null;
    if (module == null || !module.symbol ("get_plug", out sym)) {
        warning ("cannot load plug %s: %s", path, Module.error ());
        return null;
    }
    kept_plug = ((PlugFunc) sym) (module);
    module.make_resident ();
    return kept_plug.get_widget ();
}

int main (string[] args) {
    var out_path = args.length > 1 ? args[1] : "page.png";
    Gtk.init ();
    Granite.init ();
    // Granite follows the settings daemon, which an off-screen session does not have: PAGE_SHOT_DARK=1 asks for dark
    if (Environment.get_variable ("PAGE_SHOT_DARK") != null) Gtk.Settings.get_default ().gtk_application_prefer_dark_theme = true;
    var gs = Gtk.Settings.get_default ();
    // The portal in an off-screen session answers with Adwaita defaults and wins over settings.ini
    if (Environment.get_variable ("PAGE_SHOT_ICON_THEME") != null) {
        gs.gtk_icon_theme_name = Environment.get_variable ("PAGE_SHOT_ICON_THEME");
        gs.gtk_font_name = "Inter 9";
    }
    var loop = new MainLoop ();
    // PAGE_SHOT_TOOLS shows only the Tools page; these choices stand in for ones the person made
    if (Environment.get_variable ("PAGE_SHOT_TOOLS") != null) {
        var ai = new GLib.Settings ("com.oculusdesktop.ai");
        var map = ai.get_value ("tool-permissions");
        map = AI.Tools.set_choice (map, "com.oculusdesktop.mail", "calendar.write", "allow");
        map = AI.Tools.set_choice (map, "com.oculusdesktop.web", "page.read", "never");
        ai.set_value ("tool-permissions", map);
    }

    var window = new Gtk.Window () {
        default_width = int.parse (Environment.get_variable ("PAGE_SHOT_WIDTH") ?? "1000"),
        default_height = int.parse (Environment.get_variable ("PAGE_SHOT_HEIGHT") ?? "700"),
        child = Environment.get_variable ("PAGE_SHOT_PLUG") != null
            ? other_plug (Environment.get_variable ("PAGE_SHOT_PLUG"))
            : Environment.get_variable ("PAGE_SHOT_TOOLS") != null
            ? (Gtk.Widget) new Gtk.ScrolledWindow () { child = new AI.ToolsSection () { margin_top = 12, margin_bottom = 12, margin_start = 12, margin_end = 12 }, hscrollbar_policy = Gtk.PolicyType.NEVER }
            : (Gtk.Widget) new AI.Page ()
    };
    // PAGE_SHOT_PAGE=models|providers|tools|general picks the sidebar page
    var shown = window.child as AI.Page;
    if (shown != null && Environment.get_variable ("PAGE_SHOT_PAGE") != null) shown.show_page (Environment.get_variable ("PAGE_SHOT_PAGE"));
    window.present ();

    // PAGE_SHOT_CLICK="Sign in": presses that button first, to show what it leads to
    var click = Environment.get_variable ("PAGE_SHOT_CLICK");
    if (click != null) {
        Timeout.add_seconds (2, () => {
            var b = find_button (window, click);
            if (b != null) b.activate ();
            return Source.REMOVE;
        });
    }
    // PAGE_SHOT_BOTTOM=1 scrolls to the end first
    if (Environment.get_variable ("PAGE_SHOT_BOTTOM") != null) {
        Timeout.add_seconds (click != null ? 5 : 3, () => {
            var sc = find_scroller (window);
            // PAGE_SHOT_BOTTOM is the label of a button to bring near the top
            var target = find_button (window, Environment.get_variable ("PAGE_SHOT_BOTTOM"));
            Graphene.Point p = {};
            if (sc != null && target != null && target.compute_point (sc.child, Graphene.Point.zero (), out p)) {
                sc.vadjustment.value = p.y - 120;
            }
            return Source.REMOVE;
        });
    }
    Timeout.add_seconds (click != null ? 7 : 4, () => {
        var paintable = new Gtk.WidgetPaintable (window);
        var snapshot = new Gtk.Snapshot ();
        paintable.snapshot (snapshot, window.get_width (), window.get_height ());
        var node = snapshot.free_to_node ();
        var texture = window.get_native ().get_renderer ().render_texture (node, null);
        texture.save_to_png (out_path);
        print ("saved %s\n", out_path);
        loop.quit ();
        return Source.REMOVE;
    });
    loop.run ();
    return 0;
}
