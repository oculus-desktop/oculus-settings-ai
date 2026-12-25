/*
 * SPDX-License-Identifier: GPL-2.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

/** One agent as oculus-agent lists it. */
public class AI.Agent : Object {
    public string id { get; construct; }
    public string name { get; construct; }
    public string state { get; construct; }
    public string local { get; construct; }
    public string? local_note { get; construct; }

    public Agent (string id, string name, string state, string local = "no", string? local_note = null) {
        Object (id: id, name: name, state: state, local: local, local_note: local_note);
    }

    public bool installed {
        get { return state != "not-installed"; }
    }
}

/** What AI.AgentsSection decides about the agents, kept apart from the widgets. */
namespace AI.AgentList {
    /** The agents that can be the default one, in the order listed. */
    public Agent[] installed (Agent[] agents) {
        Agent[] found = {};
        foreach (var agent in agents) {
            if (agent.installed) {
                found += agent;
            }
        }

        return found;
    }

    /**
     * Which of the installed agents to show as the default: the saved one, otherwise the first, so that the list shows
     * what the shortcut will open. -1 when none is installed.
     */
    public int default_index (Agent[] installed, string saved) {
        for (var i = 0; i < installed.length; i++) {
            if (installed[i].id == saved) {
                return i;
            }
        }

        return installed.length > 0 ? 0 : -1;
    }

    /** Terminal's -e takes the whole command as one string; anything after it is read as Terminal's own options. */
    public string[] terminal_argv (string terminal, string program, string action, string id) {
        return { terminal, "-e", "%s %s --agent %s".printf (program, action, id) };
    }

    /**
     * Whether an agent a terminal was opened for has got where it was going. Installing goes on to signing in, in the
     * same terminal, so an agent that has only been installed is still being worked on.
     */
    public bool watch_done (string was, string now) {
        return now != was && !(was == "not-installed" && now == "not-signed-in");
    }
}
