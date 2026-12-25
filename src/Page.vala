/*
 * SPDX-License-Identifier: GPL-2.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

/**
 * The AI settings, laid out like the other settings: a sidebar of pages, each a Switchboard.SettingsPage with the
 * standard header (icon, title, description, and a switch where the page has one).
 */
public class AI.Page : Gtk.Box {
    private Gtk.Stack stack;
    private Switchboard.SettingsSidebar sidebar;
    private GLib.Settings? ai_settings = null;
    private Gee.ArrayList<Gtk.Stack> gates = new Gee.ArrayList<Gtk.Stack> ();
    private GeneralPage general;

    construct {
        orientation = VERTICAL;

        stack = new Gtk.Stack ();

        // One switch for every AI feature, per user. Without the schema (not installed) there is no switch and AI counts as on.
        var source = SettingsSchemaSource.get_default ();
        if (source != null && source.lookup ("com.oculusdesktop.ai", true) != null) {
            ai_settings = new GLib.Settings ("com.oculusdesktop.ai");
            ai_settings.changed["enabled"].connect (sync_enabled);
            // With AI off the agents' skills are taken away, and put back when it is turned on
            if (AgentsSection.available ()) ai_settings.changed["enabled"].connect (() => AgentsSection.sync_skills ());
        }

        general = new GeneralPage (ai_settings);
        stack.add_titled (general, "general", general.title);
        stack.add_titled (gate (new ModelsPage ()), "models", _("Models"));
        stack.add_titled (gate (new ProvidersPage ()), "providers", _("Cloud Providers"));
        stack.add_titled (gate (new ToolsPage ()), "tools", _("Tools"));

        sidebar = new Switchboard.SettingsSidebar (stack) {
            show_title_buttons = true
        };

        var paned = new Gtk.Paned (HORIZONTAL) {
            start_child = sidebar,
            end_child = stack,
            resize_start_child = false,
            shrink_end_child = false,
            shrink_start_child = false,
            vexpand = true
        };

        // Remember the sidebar width the same way the other settings do
        var sss = SettingsSchemaSource.get_default ().lookup ("io.elementary.settings", true);
        if (sss != null && sss.has_key ("sidebar-position")) {
            var settings = new Settings ("io.elementary.settings");
            settings.bind ("sidebar-position", paned, "position", DEFAULT);
        }

        append (paned);
        sync_enabled ();
    }

    /** An empty list drawn as a card, the way every list on these pages looks */
    public static Gtk.ListBox card_list () {
        var list = new Gtk.ListBox () {
            overflow = HIDDEN,
            selection_mode = NONE
        };
        list.add_css_class (Granite.STYLE_CLASS_RICH_LIST);
        list.add_css_class (Granite.STYLE_CLASS_CARD);
        list.add_css_class (Granite.STYLE_CLASS_ROUNDED);
        return list;
    }

    /** Takes every row out of a list; its placeholder stays */
    public static void clear_list (Gtk.ListBox list) {
        for (var row = list.get_row_at_index (0); row != null; row = list.get_row_at_index (0)) list.remove (row);
    }

    /** Shows one of the pages by its id: general, models, providers or tools */
    public void show_page (string name) {
        if (stack.get_child_by_name (name) != null) stack.visible_child_name = name;
    }

    // While AI is off, the pages that only matter when it is on say so instead of showing their settings
    private Gtk.Widget gate (Switchboard.SettingsPage page) {
        var inner = page.child;
        page.child = null;
        var off = new Granite.Placeholder (_("AI Features Are Off")) {
            description = _("Turn on “Use AI features” in AI Features to use this page."),
            icon = new ThemedIcon ("preferences-desktop-ai"),
            vexpand = true,
            hexpand = true
        };
        var gated = new Gtk.Stack ();
        gated.add_named (inner, "on");
        gated.add_named (off, "off");
        page.child = gated;
        gates.add (gated);
        return page;
    }

    private void sync_enabled () {
        var on = ai_settings == null || ai_settings.get_boolean ("enabled");
        foreach (var gated in gates) gated.visible_child_name = on ? "on" : "off";
    }
}

/** The switch for every AI feature, and the coding agent controls */
public class AI.GeneralPage : Switchboard.SettingsPage {
    public GLib.Settings? ai_settings { get; construct; }

    public GeneralPage (GLib.Settings? ai_settings) {
        Object (
            title: _("AI Features"),
            icon: new ThemedIcon ("preferences-desktop-ai"),
            activatable: ai_settings != null,
            ai_settings: ai_settings,
            description: _("Turns every AI feature in apps and on the desktop on or off for this account. When off, nothing AI-related is shown.")
        );
    }

    construct {
        var box = new Gtk.Box (VERTICAL, 24);
        if (AgentsSection.available ()) {
            var agents = new Gtk.Box (VERTICAL, 12);
            agents.append (new Granite.HeaderLabel (_("Coding Agents")));
            agents.append (new AgentsSection ());
            box.append (agents);
            if (ai_settings != null) ai_settings.bind ("enabled", agents, "visible", GLib.SettingsBindFlags.GET);
        }
        if (ai_settings == null) {
            status = _("On");
            status_type = StatusType.SUCCESS;
        } else {
            ai_settings.bind ("enabled", status_switch, "active", GLib.SettingsBindFlags.DEFAULT);
            status_switch.notify["active"].connect (update_status);
            update_status ();
        }
        child = box;
    }

    private void update_status () {
        status = status_switch.active ? _("On") : _("Off");
        status_type = status_switch.active ? StatusType.SUCCESS : StatusType.OFFLINE;
    }
}

/** Cloud providers (key or plan sign-in) and what each app may do with models elsewhere */
public class AI.ProvidersPage : Switchboard.SettingsPage {
    public ProvidersPage () {
        Object (
            title: _("Cloud Providers"),
            icon: new ThemedIcon ("com.oculusdesktop.settings.ai.providers"),
            activatable: true,
            description: ProvidersSection.description ()
        );
    }

    construct {
        var providers = new ProvidersSection ();
        var box = new Gtk.Box (VERTICAL, 24);
        box.append (providers);
        box.append (new CloudSection ());
        child = box;
        providers.master.bind_property ("active", status_switch, "active", BIDIRECTIONAL | SYNC_CREATE);
        status_switch.notify["active"].connect (update_status);
        update_status ();
    }

    private void update_status () {
        status = status_switch.active ? _("On") : _("Off");
        status_type = status_switch.active ? StatusType.SUCCESS : StatusType.OFFLINE;
    }
}

/** What each app's tools may do */
public class AI.ToolsPage : Switchboard.SettingsPage {
    public ToolsPage () {
        Object (
            title: _("Tools"),
            icon: new ThemedIcon ("com.oculusdesktop.settings.ai.tools"),
            description: ToolsSection.description ()
        );
    }

    construct {
        child = new ToolsSection (null, false);
    }
}
