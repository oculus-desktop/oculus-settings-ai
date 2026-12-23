// Shows the page in a window and saves a screenshot, for checking it off-screen. Not installed.
int main (string[] args) {
    var out_path = args.length > 1 ? args[1] : "page.png";
    Gtk.init ();
    Granite.init ();
    // Granite follows the settings daemon, which an off-screen session does not have: PAGE_SHOT_DARK=1 asks for dark
    if (Environment.get_variable ("PAGE_SHOT_DARK") != null) Gtk.Settings.get_default ().gtk_application_prefer_dark_theme = true;
    var loop = new MainLoop ();

    var window = new Gtk.Window () {
        default_width = 760,
        default_height = 700,
        child = new AI.Page ()
    };
    window.present ();

    Timeout.add_seconds (4, () => {
        var paintable = new Gtk.WidgetPaintable (window.child);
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
