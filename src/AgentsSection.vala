/*
 * SPDX-License-Identifier: GPL-2.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

/**
 * The coding agent controls: which agent opens with the shortcut, whether a snapshot is taken before one runs without
 * asking, and whether agents are pointed at the models on this computer. These are the settings of oculus-agent;
 * the section is left out when it is not installed.
 */
public class AI.AgentsSection : Gtk.Box {
    private const string SCHEMA = "com.oculusdesktop.agent";
    private const string[] AGENT_IDS = { "claude", "codex", "opencode" };

    public static bool available () {
        var source = SettingsSchemaSource.get_default ();
        return source != null && source.lookup (SCHEMA, true) != null;
    }

    construct {
        orientation = VERTICAL;
        spacing = 12;

        var settings = new Settings (SCHEMA);

        var agent_dropdown = new Gtk.DropDown.from_strings ({ "Claude Code", "Codex", "OpenCode" }) {
            halign = END,
            valign = CENTER,
            hexpand = true
        };
        var current = settings.get_string ("default-agent");
        for (var i = 0; i < AGENT_IDS.length; i++) {
            if (AGENT_IDS[i] == current) agent_dropdown.selected = i;
        }
        agent_dropdown.notify["selected"].connect (() => {
            settings.set_string ("default-agent", AGENT_IDS[agent_dropdown.selected]);
        });

        append (row (
            _("Default agent"),
            _("Opens with %s. Agents are not installed by Oculus Desktop.").printf ("<b>Super</b> + <b>Shift</b> + <b>A</b>"),
            agent_dropdown
        ));

        var snapshot_switch = new Gtk.Switch () {
            halign = END,
            valign = CENTER,
            hexpand = true
        };
        settings.bind ("snapshot-before-auto", snapshot_switch, "active", DEFAULT);
        append (row (
            _("Snapshot before an agent runs without asking"),
            _("Strata saves your home folder first, so the whole session can be undone. If the snapshot fails, the agent is not started."),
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
            _("Agents are pointed at the local model service while they run."),
            local_switch
        ));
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
