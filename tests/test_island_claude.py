import contextlib
import importlib.util
import io
import json
import os
import sys
import tempfile
import threading
import time
import unittest
from unittest import mock


SCRIPT = os.path.join(os.path.dirname(os.path.dirname(__file__)),
                      "shared", "contents", "claude", "island-claude.py")


class IslandClaudeTest(unittest.TestCase):
    def setUp(self):
        self.temp_dir = tempfile.TemporaryDirectory()
        self.home = os.path.join(self.temp_dir.name, "home")
        os.makedirs(self.home)
        self.module_name = "island_claude_test_%d" % id(self)
        self.env = mock.patch.dict(os.environ, {
            "HOME": self.home,
            "XDG_CACHE_HOME": os.path.join(self.temp_dir.name, "cache"),
        }, clear=False)
        self.env.start()
        spec = importlib.util.spec_from_file_location(self.module_name, SCRIPT)
        self.module = importlib.util.module_from_spec(spec)
        sys.modules[self.module_name] = self.module
        spec.loader.exec_module(self.module)

    def tearDown(self):
        sys.modules.pop(self.module_name, None)
        self.env.stop()
        self.temp_dir.cleanup()

    def call_with_stdin(self, function, value):
        with mock.patch.object(sys, "stdin", io.StringIO(value)):
            output = io.StringIO()
            with contextlib.redirect_stdout(output):
                function()
        return output.getvalue()

    def hook(self, data):
        self.call_with_stdin(self.module.cmd_hook, json.dumps(data))

    def session(self, session_id="one"):
        return self.module.read_json(os.path.join(self.module.SESSIONS,
                                                  session_id + ".json"))

    def test_hook_tracks_events_and_ignores_invalid_or_island_runs(self):
        self.hook({"session_id": "one", "hook_event_name": "UserPromptSubmit",
                   "cwd": "/tmp/project", "prompt": "# Think about this\nmore"})
        self.assertEqual(self.session()["state"], "working")
        self.assertEqual(self.session()["step"], "Thinking")
        self.assertEqual(self.session()["prompt"], "Think about this")

        self.hook({"session_id": "one", "hook_event_name": "PreToolUse",
                   "tool_name": "Edit", "tool_input": {"file_path": "/x/a.txt"}})
        self.assertEqual(self.session()["step"], "Editing a.txt")
        self.hook({"session_id": "one", "hook_event_name": "Notification",
                   "notification_type": "permission_prompt", "message": "Allow it?"})
        self.assertEqual(self.session()["state"], "waiting")
        self.assertEqual(self.session()["message"], "Allow it?")
        self.hook({"session_id": "one", "hook_event_name": "PostToolUse"})
        self.assertEqual(self.session()["state"], "working")
        self.hook({"session_id": "one", "hook_event_name": "Stop",
                   "last_assistant_message": "## Finished\nDetails"})
        self.assertEqual(self.session()["state"], "done")
        self.assertEqual(self.session()["message"], "Finished")
        self.hook({"session_id": "one", "hook_event_name": "StopFailure",
                   "error": "## Failed\nDetails"})
        self.assertEqual(self.session()["state"], "error")
        self.assertEqual(self.session()["message"], "Failed")
        self.hook({"session_id": "one", "hook_event_name": "SessionEnd"})
        self.assertIsNone(self.session())

        self.call_with_stdin(self.module.cmd_hook, "not json")
        with mock.patch.dict(os.environ, {"DYNAMIC_ISLAND_ASK": "1"}):
            self.hook({"session_id": "quiet", "hook_event_name": "UserPromptSubmit",
                       "prompt": "ignored"})
        self.assertFalse(os.path.exists(os.path.join(self.module.SESSIONS, "quiet.json")))

    def test_hook_sanitizes_session_paths(self):
        self.hook({"session_id": "../x", "hook_event_name": "UserPromptSubmit",
                   "prompt": "safe"})
        self.assertTrue(os.path.commonpath([self.module.SESSIONS,
                                            os.path.join(self.module.SESSIONS, "x.json")])
                        == self.module.SESSIONS)
        self.assertEqual(len(os.listdir(self.module.SESSIONS)), 1)

    def test_describe_tool_variants(self):
        describe = self.module.describe_tool
        cases = [
            ("Edit", {"file_path": "/x/a.txt"}, "Editing a.txt"),
            ("Write", {"file_path": "/x/a.txt"}, "Writing a.txt"),
            ("Read", {"file_path": "/x/a.txt"}, "Reading a.txt"),
            ("Bash", {"description": "list files"}, "List files"),
            ("Bash", {"command": "echo hello"}, "Running echo hello"),
            ("Grep", {}, "Searching the code"),
            ("WebFetch", {}, "Searching the web"),
            ("Agent", {}, "Running a helper agent"),
            ("mcp__server__some_tool", {}, "Using some tool"),
            ("Mystery", {}, "Using Mystery"),
        ]
        for name, tool_input, expected in cases:
            with self.subTest(name=name):
                self.assertEqual(describe(name, tool_input), expected)
        self.assertEqual(describe("Edit", None), "Editing a file")

    def test_statusline_saves_usage_and_prints_percentages(self):
        data = {"model": {"display_name": "Opus"}, "rate_limits": {
            "five_hour": {"used_percentage": 12.4, "resets_at": 123},
            "seven_day": {"used_percentage": 89.6, "resets_at": 456},
        }}
        output = self.call_with_stdin(self.module.cmd_statusline, json.dumps(data))
        self.assertEqual(output, "Opus · 5h 12% · week 90%\n")
        self.assertEqual(self.module.read_json(self.module.USAGE)["five_hour"],
                         {"used": 12.4, "resets": 123})
        self.assertEqual(self.module.read_json(self.module.USAGE)["seven_day"],
                         {"used": 89.6, "resets": 456})

    def test_statusline_without_limits_writes_nothing_and_previous_runs(self):
        output = self.call_with_stdin(self.module.cmd_statusline,
                                      json.dumps({"model": {"display_name": "Haiku"}}))
        self.assertEqual(output, "Haiku\n")
        self.assertFalse(os.path.exists(self.module.USAGE))
        self.module.ensure_dirs()
        self.module.write_json(self.module.OLD_STATUSLINE, {"command": "echo custom"})
        self.assertEqual(self.call_with_stdin(self.module.cmd_statusline, "{}"), "custom\n")

    def test_status_removes_stale_sessions_and_reports_approvals_and_dead_ask(self):
        self.module.ensure_dirs()
        self.module.write_json(os.path.join(self.module.SESSIONS, "fresh.json"),
                               {"id": "fresh", "updated": time.time()})
        stale = os.path.join(self.module.SESSIONS, "stale.json")
        self.module.write_json(stale, {"id": "stale", "updated": 0})
        self.module.write_json(os.path.join(self.module.APPROVALS, "a.json"), {"id": "a"})
        self.module.write_json(os.path.join(self.module.APPROVALS, "answered.json"),
                               {"id": "answered"})
        self.module.write_answer("answered", "deny")
        self.module.write_json(self.module.ASK, {"state": "working", "pid": 99999999})
        output = self.call_with_stdin(self.module.cmd_status, "")
        status = json.loads(output)
        self.assertEqual([s["id"] for s in status["sessions"]], ["fresh"])
        self.assertFalse(os.path.exists(stale))
        self.assertEqual(status["approvals"], [{"id": "a"}])
        self.assertEqual(status["ask"]["state"], "error")

    def test_answer_rejects_bad_requests_and_writes_known_answer(self):
        self.module.ensure_dirs()
        with self.assertRaises(SystemExit):
            self.module.cmd_answer(["id", "maybe"])
        with self.assertRaises(SystemExit):
            self.module.cmd_answer(["missing", "allow"])
        self.module.write_json(os.path.join(self.module.APPROVALS, "known.json"), {"id": "known"})
        self.module.cmd_answer(["known", "allow"])
        with open(os.path.join(self.module.APPROVALS, "known.answer")) as answer:
            self.assertEqual(answer.read(), "allow")

    def settings_file(self):
        return self.module.SETTINGS

    def test_install_uninstall_preserve_user_settings_and_are_idempotent(self):
        settings = {"hooks": {"PreToolUse": [{"matcher": "Edit", "hooks": [
            {"type": "command", "command": "echo mine"}]}]},
                    "statusLine": {"type": "command", "command": "echo old"}}
        os.makedirs(os.path.dirname(self.settings_file()))
        with open(self.settings_file(), "w") as f:
            json.dump(settings, f)
        self.call_with_stdin(self.module.cmd_install, "")
        installed = self.module.load_settings()
        self.assertEqual(len(installed["hooks"]["PreToolUse"]), 2)
        self.assertEqual(installed["hooks"]["PreToolUse"][0]["hooks"][0]["command"], "echo mine")
        for event in self.module.HOOK_EVENTS:
            entry = installed["hooks"][event][-1]
            self.assertTrue(entry["hooks"][0]["async"])
            if event in ("PreToolUse", "PostToolUse"):
                self.assertEqual(entry["matcher"], "*")
        self.assertEqual(self.module.read_json(self.module.OLD_STATUSLINE), settings["statusLine"])
        self.assertTrue(os.path.exists(self.settings_file() + ".before-dynamic-island"))
        self.call_with_stdin(self.module.cmd_install, "")
        installed_twice = self.module.load_settings()
        self.assertEqual(len(installed_twice["hooks"]["PreToolUse"]), 2)
        self.call_with_stdin(self.module.cmd_uninstall, "")
        uninstalled = self.module.load_settings()
        self.assertEqual(uninstalled["hooks"]["PreToolUse"], settings["hooks"]["PreToolUse"])
        self.assertEqual(uninstalled["statusLine"], settings["statusLine"])

    def test_install_missing_settings_and_invalid_settings(self):
        self.call_with_stdin(self.module.cmd_install, "")
        self.assertTrue(os.path.exists(self.settings_file()))
        with open(self.settings_file(), "w") as f:
            f.write("{")
        with open(self.settings_file()) as f:
            before = f.read()
        with self.assertRaises(SystemExit):
            self.module.cmd_install()
        with open(self.settings_file()) as f:
            self.assertEqual(f.read(), before)

    def run_mcp(self, decision=None, timeout=None):
        self.module.ensure_dirs()
        requests = [
            {"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {}},
            {"jsonrpc": "2.0", "method": "notifications/initialized"},
            {"jsonrpc": "2.0", "id": 2, "method": "tools/list"},
            {"jsonrpc": "2.0", "id": 3, "method": "unknown"},
            {"jsonrpc": "2.0", "id": 4, "method": "tools/call", "params": {
                "name": "approve", "arguments": {"tool_name": "Write",
                "input": {"file_path": "/x/a.txt"}}}},
        ]
        stdin = io.StringIO("".join(json.dumps(request) + "\n" for request in requests))
        output = io.StringIO()
        if timeout is not None:
            self.module.APPROVAL_TIMEOUT = timeout

        def answerer():
            if decision is None:
                return
            deadline = time.time() + 2
            while time.time() < deadline:
                names = [name for name in os.listdir(self.module.APPROVALS)
                         if name.endswith(".json")]
                if names:
                    approval_id = names[0][:-5]
                    self.module.write_answer(approval_id, decision)
                    return
                time.sleep(0.01)

        responder = threading.Thread(target=answerer)
        with mock.patch.object(sys, "stdin", stdin), contextlib.redirect_stdout(output):
            responder.start()
            self.module.cmd_mcp()
        responder.join(2)
        return [json.loads(line) for line in output.getvalue().splitlines()]

    def test_mcp_replies_and_allows_or_denies_approval(self):
        replies = self.run_mcp("allow")
        self.assertEqual([reply["id"] for reply in replies], [1, 2, 3, 4])
        self.assertEqual(replies[2]["error"]["code"], -32601)
        self.assertEqual(replies[1]["result"]["tools"][0]["name"], "approve")
        allowed = json.loads(replies[3]["result"]["content"][0]["text"])
        self.assertEqual(allowed, {"behavior": "allow", "updatedInput": {"file_path": "/x/a.txt"}})

        replies = self.run_mcp("deny")
        denied = json.loads(replies[3]["result"]["content"][0]["text"])
        self.assertEqual(denied["behavior"], "deny")

    def test_mcp_timeout_denies_approval(self):
        replies = self.run_mcp(timeout=0.01)
        denied = json.loads(replies[3]["result"]["content"][0]["text"])
        self.assertEqual(denied["behavior"], "deny")


if __name__ == "__main__":
    unittest.main()
