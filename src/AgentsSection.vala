/*
 * SPDX-License-Identifier: GPL-2.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

/**
 * The coding agent controls: which agent opens with the shortcut, whether a snapshot is taken before one runs without
 * asking, and whether agents are pointed at the models on this computer. These are the settings of oculus-agent;
 * the section is left out when it is not installed.
 *
 * It also lists every agent oculus-agent knows (it prints the list as JSON), says whether each is installed and
 * signed in, and installs or signs in on a terminal, where the person can see and answer what the agent asks.
 */
public class AI.AgentsSection : Gtk.Box {
    private const string SCHEMA = "com.oculusdesktop.agent";

    public static bool available () {
        var source = SettingsSchemaSource.get_default ();
        return source != null && source.lookup (SCHEMA, true) != null;
    }

    private GLib.Settings settings;
    private Gtk.DropDown agent_dropdown;
    private Gtk.ListBox agent_rows;
    private AI.Agent[] agents = {};
    // The ones in the dropdown
    private AI.Agent[] installed = {};
    private bool updating = false;
    // Looked at again for a while after a terminal was opened for an agent, until its state changes
    private uint watch_id = 0;

    private static string program () {
        return Environment.get_variable ("OCULUS_AGENT_PROGRAM") ?? "oculus-agent";
    }

    construct {
        orientation = VERTICAL;
        spacing = 12;

        settings = new GLib.Settings (SCHEMA);

        agent_dropdown = new Gtk.DropDown (new Gtk.StringList (null), null) {
            halign = END,
            valign = CENTER,
            hexpand = true
        };
        agent_dropdown.notify["selected"].connect (() => {
            if (updating || agent_dropdown.selected >= installed.length) return;
            settings.set_string ("default-agent", installed[agent_dropdown.selected].id);
        });

        append (row (
            _("Default agent"),
            _("Opens with %s.").printf ("<b>Super</b> + <b>Shift</b> + <b>A</b>"),
            agent_dropdown
        ));

        agent_rows = AI.Page.card_list ();
        agent_rows.visible = false;
        append (agent_rows);

        var snapshot_switch = new Gtk.Switch () {
            halign = END,
            valign = CENTER,
            hexpand = true
        };
        settings.bind ("snapshot-before-auto", snapshot_switch, "active", DEFAULT);
        append (row (
            _("Snapshot before an agent runs without asking"),
            _("Strata saves your home folder first, so the whole session can be undone. Without a snapshot, the agent does not run without asking."),
            snapshot_switch
        ));

        var local_switch = new Gtk.Switch () {
            halign = END,
            valign = CENTER,
            hexpand = true
        };
        settings.bind ("use-local-models", local_switch, "active", DEFAULT);
        append (row (
            _("Use the models on this computer"),
            _("Agents that can are set up to use them while they run, and nothing of their own is changed. The others keep using their own models."),
            local_switch
        ));

        // An oculus-agent from before the skills has no such key
        if (settings.settings_schema.has_key ("system-skills")) {
            var skills_switch = new Gtk.Switch () {
                halign = END,
                valign = CENTER,
                hexpand = true
            };
            settings.bind ("system-skills", skills_switch, "active", DEFAULT);
            settings.changed["system-skills"].connect (sync_skills);
            append (row (
                _("Teach agents about this computer"),
                _("Gives them instructions for Oculus Desktop: changing settings, installing apps, finding out why something crashed and reporting it."),
                skills_switch
            ));
        }

        // Each time the page is shown: something may have been installed since
        map.connect (() => refresh.begin ());
    }

    /** Puts the Oculus skills in place for this account, or takes them away, after a setting that decides it changed. */
    public static void sync_skills () {
        try {
            new Subprocess.newv ({ program (), "--sync-skills" }, SubprocessFlags.STDERR_SILENCE);
        } catch (Error e) {
            warning ("Could not update the agent skills: %s", e.message);
        }
    }

    /** Asks oculus-agent which agents there are and where each stands, then shows them. */
    private async void refresh () {
        try {
            var launcher = new SubprocessLauncher (SubprocessFlags.STDOUT_PIPE | SubprocessFlags.STDERR_SILENCE);
            var child = launcher.spawnv ({ program (), "--list", "--json" });
            string? output = null;
            yield child.communicate_utf8_async (null, null, out output, null);
            if (output == null) return;
            var parser = new Json.Parser ();
            parser.load_from_data (output);
            AI.Agent[] list = {};
            parser.get_root ().get_array ().foreach_element ((array, i, node) => {
                var o = node.get_object ();
                list += new AI.Agent (
                    o.get_string_member ("id"),
                    o.get_string_member ("name"),
                    o.get_string_member ("state"),
                    o.get_string_member ("local"),
                    o.has_member ("local_note") ? o.get_string_member ("local_note") : null
                );
            });
            agents = list;
            show_agents ();
        } catch (Error e) {
            warning ("Could not list the coding agents: %s", e.message);
        }
    }

    private void show_agents () {
        updating = true;
        installed = AI.AgentList.installed (agents);
        var names = new Gtk.StringList (null);
        foreach (var agent in installed) names.append (agent.name);
        var saved = settings.get_string ("default-agent");
        var selected = AI.AgentList.default_index (installed, saved);
        if (selected < 0) {
            names.append (_("No agents installed"));
        } else if (installed[selected].id != saved) {
            settings.set_string ("default-agent", installed[selected].id);
        }

        agent_dropdown.model = names;
        agent_dropdown.selected = int.max (selected, 0);
        agent_dropdown.sensitive = selected >= 0;
        updating = false;

        AI.Page.clear_list (agent_rows);
        foreach (var agent in agents) agent_rows.append (agent_row (agent));
        agent_rows.visible = agents.length > 0;
    }

    private static string state_text (string state) {
        switch (state) {
            case "signed-in": return _("Ready");
            case "not-signed-in": return _("Installed, not signed in");
            case "not-installed": return _("Not installed");
            default: return _("Installed");
        }
    }

    private static string local_text (AI.Agent e) {
        switch (e.local) {
            case "yes": return _("Can use the models on this computer");
            case "untested": return _("Can use the models on this computer (not tested)");
            default: return e.local_note ?? _("Uses its own models only");
        }
    }

    private Gtk.ListBoxRow agent_row (AI.Agent entry) {
        // Two plain labels in a box centred on the icon: Granite's header label leaves room above its text, which put the
        // icon higher than the words
        var title = new Gtk.Label ("<b>%s</b>".printf (Markup.escape_text (entry.name))) { halign = START, xalign = 0, use_markup = true };
        var detail = new Gtk.Label ("%s · %s".printf (state_text (entry.state), local_text (entry))) {
            halign = START, xalign = 0, wrap = true
        };
        detail.add_css_class (Granite.STYLE_CLASS_SMALL_LABEL);
        detail.add_css_class (Granite.STYLE_CLASS_DIM_LABEL);
        var header = new Gtk.Box (VERTICAL, 1) { hexpand = true, valign = CENTER };
        header.append (title);
        header.append (detail);
        var box = new Gtk.Box (HORIZONTAL, 12);
        // The icon theme has oculus-agent-<id> for each agent in the catalog; an agent added later without one shows a generic icon
        box.append (new Gtk.Image.from_icon_name ("oculus-agent-" + entry.id) { pixel_size = 32, valign = CENTER });
        box.append (header);

        // Both open a terminal: an install can take a while, and signing in asks the person things only they can answer
        if (entry.state == "not-installed") {
            var install = new Gtk.Button.with_label (_("Install")) { valign = CENTER };
            install.add_css_class (Granite.STYLE_CLASS_SUGGESTED_ACTION);
            install.clicked.connect (() => open_terminal (entry, "--install"));
            box.append (install);
        } else if (entry.state == "not-signed-in") {
            var sign_in = new Gtk.Button.with_label (_("Sign In")) { valign = CENTER };
            sign_in.add_css_class (Granite.STYLE_CLASS_SUGGESTED_ACTION);
            sign_in.clicked.connect (() => open_terminal (entry, "--login"));
            box.append (sign_in);
        }
        return new Gtk.ListBoxRow () { child = box, activatable = false };
    }

    private void open_terminal (AI.Agent entry, string action) {
        try {
            var terminal = Environment.get_variable ("OCULUS_AGENT_TERMINAL") ?? "com.oculusdesktop.terminal";
            new Subprocess.newv (AI.AgentList.terminal_argv (terminal, program (), action, entry.id), SubprocessFlags.NONE);
        } catch (Error e) {
            warning ("Could not open a terminal: %s", e.message);
            return;
        }
        watch (entry.id, entry.state);
    }

    // The terminal runs on its own, so look again until this agent has got further, for a few minutes at most
    private void watch (string id, string was) {
        if (watch_id != 0) Source.remove (watch_id);
        var polls = 0;
        watch_id = Timeout.add_seconds (4, () => {
            polls++;
            refresh.begin ((o, r) => {
                refresh.end (r);
                foreach (var e in agents) {
                    if (e.id == id && AI.AgentList.watch_done (was, e.state)) polls = 1000;
                }
            });
            if (polls >= 45 || polls >= 1000) {
                watch_id = 0;
                return Source.REMOVE;
            }
            return Source.CONTINUE;
        });
    }

    ~AgentsSection () {
        if (watch_id != 0) Source.remove (watch_id);
    }

    private static Gtk.Widget row (string title, string subtitle, Gtk.Widget control) {
        var header = new Granite.HeaderLabel (title) {
            mnemonic_widget = control,
            secondary_text = subtitle
        };
        var grid = new Gtk.Grid () {
            column_spacing = 12
        };
        grid.attach (header, 0, 0);
        grid.attach (control, 1, 0);
        return grid;
    }
}
