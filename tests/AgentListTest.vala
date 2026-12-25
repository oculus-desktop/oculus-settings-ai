/*
 * SPDX-License-Identifier: GPL-2.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

AI.Agent[] sample () {
    return {
        new AI.Agent ("claude", "Claude Code", "not-installed"),
        new AI.Agent ("codex", "Codex", "not-signed-in"),
        new AI.Agent ("agy", "Antigravity", "not-installed"),
        new AI.Agent ("gemini", "Gemini CLI", "signed-in"),
        new AI.Agent ("goose", "Goose", "unknown")
    };
}

string ids (AI.Agent[] agents) {
    string[] found = {};
    foreach (var agent in agents) {
        found += agent.id;
    }

    return string.joinv (" ", found);
}

void test_installed_only () {
    assert_cmpstr (ids (AI.AgentList.installed (sample ())), CompareOperator.EQ, "codex gemini goose");
}

void test_default_kept () {
    var installed = AI.AgentList.installed (sample ());
    assert_cmpint (AI.AgentList.default_index (installed, "gemini"), CompareOperator.EQ, 1);
}

void test_default_falls_back () {
    var installed = AI.AgentList.installed (sample ());
    assert_cmpint (AI.AgentList.default_index (installed, "claude"), CompareOperator.EQ, 0);
}

void test_default_none_installed () {
    var none = AI.AgentList.installed ({ new AI.Agent ("claude", "Claude Code", "not-installed") });
    assert_cmpint (none.length, CompareOperator.EQ, 0);
    assert_cmpint (AI.AgentList.default_index (none, "claude"), CompareOperator.EQ, -1);
}

void test_terminal_argv () {
    foreach (var action in new string[] { "--install", "--login" }) {
        var argv = AI.AgentList.terminal_argv ("term", "oculus-agent", action, "agy");
        assert_cmpint (argv.length, CompareOperator.EQ, 3);
        assert_cmpstr (argv[0], CompareOperator.EQ, "term");
        assert_cmpstr (argv[1], CompareOperator.EQ, "-e");
        assert_cmpstr (argv[2], CompareOperator.EQ, "oculus-agent %s --agent agy".printf (action));
    }
}

void test_watch () {
    assert_false (AI.AgentList.watch_done ("not-installed", "not-installed"));
    assert_false (AI.AgentList.watch_done ("not-installed", "not-signed-in"));
    assert_true (AI.AgentList.watch_done ("not-installed", "signed-in"));
    assert_true (AI.AgentList.watch_done ("not-installed", "unknown"));
    assert_false (AI.AgentList.watch_done ("not-signed-in", "not-signed-in"));
    assert_true (AI.AgentList.watch_done ("not-signed-in", "signed-in"));
}

int main (string[] args) {
    Test.init (ref args);
    Test.add_func ("/agents/installed-only", test_installed_only);
    Test.add_func ("/agents/default/kept", test_default_kept);
    Test.add_func ("/agents/default/falls-back", test_default_falls_back);
    Test.add_func ("/agents/default/none-installed", test_default_none_installed);
    Test.add_func ("/agents/terminal-argv", test_terminal_argv);
    Test.add_func ("/agents/watch", test_watch);
    return Test.run ();
}
