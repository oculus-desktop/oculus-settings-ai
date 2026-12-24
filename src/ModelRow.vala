/*
 * SPDX-License-Identifier: GPL-2.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

// One model in the list: what it is, whether it fits this PC, and the button for it.
public class AI.ModelRow : Gtk.ListBoxRow {
    public string model_id { get; construct; }
    public bool installed { get; construct set; }
    public uint64 download_bytes { get; construct; }
    public string model_name { get; construct; }

    public signal void install_clicked (string id);
    public signal void cancel_clicked (string id);
    public signal void remove_clicked (string id);
    public signal void update_clicked (string id);

    private Gtk.Button button;
    private Gtk.Button update_button;
    private Gtk.Spinner spinner;
    private Gtk.Label detail;
    private Gtk.ProgressBar bar;
    private bool can_install;
    // An install of this model is running (here or in another app): the button cancels it
    private bool installing = false;
    // The last install failed: the button tries again
    private bool failed = false;
    private string plain_detail = "";

    public ModelRow (string id, string name, string kind, uint64 download_bytes, string fit_text, bool can_install, bool installed) {
        Object (model_id: id, installed: installed, download_bytes: download_bytes, model_name: name);
        this.can_install = can_install;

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
        plain_detail = detail.label;

        bar = new Gtk.ProgressBar () { visible = false, margin_top = 2 };

        var text = new Gtk.Box (VERTICAL, 2) {
            hexpand = true,
            valign = CENTER
        };
        text.append (title);
        text.append (detail);
        text.append (bar);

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
            if (installing) cancel_clicked (model_id);
            else if (installed) remove_clicked (model_id);
            else install_clicked (model_id);
        });

        // Shown only when the mirror has a newer copy; a model is never replaced without this being clicked
        update_button = new Gtk.Button.with_label (_("Update")) {
            valign = CENTER,
            visible = false
        };
        update_button.add_css_class (Granite.CssClass.SUGGESTED);
        update_button.clicked.connect (confirm_update);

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

    // An install of this model is going on in the service, however it was started: show how far it has got, live, and let the
    // button cancel it. state is queued, downloading, verifying, done or failed. A finished install shows nothing: the page
    // lists the model as installed. A failed one says why and offers another try.
    public void show_install (string state, int64 done, int64 total, int64 speed, string message) {
        if (state == "done") {
            clear_install ();
            return;
        }
        if (state == "failed") {
            installing = false;
            failed = true;
            bar.visible = false;
            spinner.visible = false;
            spinner.spinning = false;
            detail.label = message != "" ? message : _("The install failed.");
            button.label = _("Try Again");
            button.remove_css_class (Granite.CssClass.DESTRUCTIVE);
            button.sensitive = can_install;
            update_button.visible = false;
            return;
        }
        installing = true;
        failed = false;
        spinner.visible = false;
        spinner.spinning = false;
        bar.visible = true;
        update_button.sensitive = false;
        button.label = _("Cancel");
        button.remove_css_class (Granite.CssClass.DESTRUCTIVE);
        button.sensitive = state != "verifying";
        var shown = total > 0 ? ((double) done / total).clamp (0, 1) : 0.0;
        if (state == "queued" || total <= 0) {
            bar.pulse ();
        } else {
            bar.fraction = shown;
        }
        if (state == "queued") {
            detail.label = _("Starting the download…");
        } else if (state == "verifying") {
            detail.label = _("Checking the download…");
        } else {
            var line = _("%s of %s · %d%%").printf (format_size (done), format_size (total), (int) (shown * 100));
            if (speed > 0) line += " · " + _("%s/s").printf (format_size (speed));
            detail.label = line;
        }
    }

    // Back to the model's own row: no install is going on
    public void clear_install () {
        installing = false;
        failed = false;
        bar.visible = false;
        detail.label = plain_detail;
        update_button.sensitive = true;
        if (installed) {
            button.label = _("Remove");
            button.add_css_class (Granite.CssClass.DESTRUCTIVE);
            button.sensitive = true;
        } else if (can_install) {
            button.label = _("Install");
            button.remove_css_class (Granite.CssClass.DESTRUCTIVE);
            button.sensitive = true;
        } else {
            button.label = _("Not Available Yet");
            button.sensitive = false;
        }
    }

    // The mirror has a newer copy of this installed model: say so, with the dates and short digests of both, and offer the
    // update. Nothing is downloaded until the person clicks and confirms.
    public void offer_update (int64 installed_at, string old_digest, string new_digest) {
        if (!installed) return;
        update_button.visible = true;
        var when = installed_at > 0 ? new DateTime.from_unix_local (installed_at).format ("%x") : _("earlier");
        detail.label = _("A newer version is available. Installed %s (%s), new %s. %s").printf (
            when, old_digest.substring (0, 8), new_digest.substring (0, 8), detail.label);
    }

    private void confirm_update () {
        var dialog = new Granite.MessageDialog (
            _("Update “%s”?").printf (model_name),
            _("This downloads %s and replaces the installed copy when it is done. The current copy keeps working until then.").printf (format_size (download_bytes)),
            new ThemedIcon ("software-update-available"),
            Gtk.ButtonsType.NONE
        ) {
            modal = true,
            transient_for = get_root () as Gtk.Window
        };
        dialog.add_button (_("Cancel"), Gtk.ResponseType.CANCEL);
        var go = (Gtk.Button) dialog.add_button (_("Download and Update"), Gtk.ResponseType.ACCEPT);
        go.add_css_class (Granite.CssClass.SUGGESTED);
        // Focus the button, not the title text (which would show selected)
        dialog.set_default_response (Gtk.ResponseType.ACCEPT);
        go.grab_focus ();
        dialog.response.connect ((response) => {
            dialog.destroy ();
            if (response == Gtk.ResponseType.ACCEPT) update_clicked (model_id);
        });
        dialog.present ();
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
