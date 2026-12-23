/*
 * SPDX-License-Identifier: GPL-2.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

// One model in the list: what it is, whether it fits this PC, and the button for it.
public class AI.ModelRow : Gtk.ListBoxRow {
    public string model_id { get; construct; }
    public bool installed { get; construct set; }

    public signal void install_clicked (string id);
    public signal void remove_clicked (string id);
    public signal void update_clicked (string id);

    private Gtk.Button button;
    private Gtk.Button update_button;
    private Gtk.Spinner spinner;
    private Gtk.Label detail;

    public ModelRow (string id, string name, string kind, uint64 download_bytes, string fit_text, bool can_install, bool installed) {
        Object (model_id: id, installed: installed);

        var title = new Gtk.Label (name) {
            halign = START,
            xalign = 0
        };
        title.add_css_class (Granite.STYLE_CLASS_H4_LABEL);

        detail = new Gtk.Label ("%s · %s · %s".printf (kind_label (kind), format_size (download_bytes), fit_text)) {
            halign = START,
            xalign = 0,
            wrap = true
        };
        detail.add_css_class (Granite.CssClass.DIM);

        var text = new Gtk.Box (VERTICAL, 2) {
            hexpand = true,
            valign = CENTER
        };
        text.append (title);
        text.append (detail);

        spinner = new Gtk.Spinner () {
            visible = false
        };

        button = new Gtk.Button () {
            valign = CENTER
        };
        if (installed) {
            button.label = _("Remove");
            button.add_css_class (Granite.CssClass.DESTRUCTIVE);
        } else if (can_install) {
            button.label = _("Install");
        } else {
            button.label = _("Not Available Yet");
            button.sensitive = false;
        }
        button.clicked.connect (() => {
            if (installed) remove_clicked (model_id); else install_clicked (model_id);
        });

        // Shown only when the mirror has a newer copy; a model is never replaced without this being clicked
        update_button = new Gtk.Button.with_label (_("Update")) {
            valign = CENTER,
            visible = false
        };
        update_button.add_css_class (Granite.CssClass.SUGGESTED);
        update_button.clicked.connect (() => update_clicked (model_id));

        var box = new Gtk.Box (HORIZONTAL, 12) {
            margin_top = 9,
            margin_bottom = 9,
            margin_start = 12,
            margin_end = 12
        };
        box.append (text);
        box.append (spinner);
        box.append (update_button);
        box.append (button);
        child = box;
    }

    public void set_busy (bool busy, string? message = null) {
        spinner.visible = busy;
        spinner.spinning = busy;
        button.sensitive = !busy;
        update_button.sensitive = !busy;
        if (message != null) detail.label = message;
    }

    // The mirror has a newer copy of this installed model: say so and offer the update. Nothing is downloaded yet.
    public void offer_update () {
        if (!installed) return;
        update_button.visible = true;
        detail.label = _("A newer version is available. %s").printf (detail.label);
    }

    private static string kind_label (string kind) {
        switch (kind) {
            case "chat": return _("Chat");
            case "coding": return _("Coding");
            case "music": return _("Music");
            case "image": return _("Images");
            case "video": return _("Video");
            case "speech": return _("Speech");
            default: return kind;
        }
    }
}
