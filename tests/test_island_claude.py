import contextlib
import importlib.util
import io
import json
import os
import subprocess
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

    def permission(self, decision=None, wait=1, data=None):
        data = data or {"session_id": "session-1", "cwd": "/tmp/project",
                        "tool_name": "Write", "tool_input": {"file_path": "/tmp/a.txt"}}
        self.module.ensure_dirs()
        responder = None
        if decision is not None:
            def answerer():
                deadline = time.time() + 2
                while time.time() < deadline:
                    names = [n for n in os.listdir(self.module.APPROVALS)
                             if n.endswith(".json")]
                    if names:
                        self.module.write_answer(names[0][:-5], decision)
                        return
                    time.sleep(0.01)
            responder = threading.Thread(target=answerer)
        output = io.StringIO()
        with mock.patch.object(sys, "stdin", io.StringIO(json.dumps(data))), \
                contextlib.redirect_stdout(output):
            if responder:
                responder.start()
            self.module.cmd_permission(["--wait", str(wait)])
        if responder:
            responder.join(2)
        return output.getvalue(), data

    def test_permission_outputs_decisions_and_cleans_request_files(self):
        output, data = self.permission("allow")
        self.assertEqual(json.loads(output)["hookSpecificOutput"]["decision"],
                         {"behavior": "allow"})
        self.assertEqual(os.listdir(self.module.APPROVALS), [])

        output, _ = self.permission("deny")
        denied = json.loads(output)["hookSpecificOutput"]["decision"]
        self.assertEqual(denied["behavior"], "deny")
        self.assertIn("Denied", denied["message"])
        self.assertEqual(os.listdir(self.module.APPROVALS), [])

        output, _ = self.permission("app")
        self.assertEqual(output, "")
        self.assertEqual(os.listdir(self.module.APPROVALS), [])

        self.permission(wait=0)
        self.assertEqual(os.listdir(self.module.APPROVALS), [])

        captured = {}
        original = self.module.write_json
        def capture(path, value):
            if path.endswith(".json") and path.startswith(self.module.APPROVALS):
                captured.update(value)
            original(path, value)
        with mock.patch.object(self.module, "write_json", side_effect=capture):
            self.permission("allow", data=data)
        self.assertEqual(captured["source"], "session")
        self.assertEqual(captured["session"], "session-1")
        self.assertEqual(captured["project"], "project")
        self.assertEqual(captured["folder"], "/tmp/project")

    def test_permission_is_quiet_for_ask_env_and_invalid_json(self):
        with mock.patch.dict(os.environ, {"DYNAMIC_ISLAND_ASK": "1"}):
            output = self.call_with_stdin(lambda: self.module.cmd_permission([]), "not json")
        self.assertEqual(output, "")
        self.assertFalse(os.path.exists(self.module.APPROVALS))
        self.assertEqual(self.call_with_stdin(lambda: self.module.cmd_permission([]), "not json"), "")

    def test_answer_accepts_app(self):
        self.module.ensure_dirs()
        self.module.write_json(os.path.join(self.module.APPROVALS, "app.json"), {"id": "app"})
        self.module.cmd_answer(["app", "app"])
        with open(os.path.join(self.module.APPROVALS, "app.answer")) as answer:
            self.assertEqual(answer.read(), "app")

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

    def test_state_dir_windows(self):
        local_app_data = r"C:\Users\me\AppData\Local"
        with mock.patch.object(self.module, "IS_WINDOWS", True), \
                mock.patch.dict(os.environ, {"LOCALAPPDATA": local_app_data}):
            self.assertEqual(self.module.state_dir(),
                             os.path.join(local_app_data, "DynamicIsland", "claude"))

    def test_install_windows_quotes_paths(self):
        here = r"C:\Users\إسلام\AppData\Local\Programs\DynamicIsland\claude\island-claude.py"
        executable = r"C:\Program Files\Dynamic Island\python\python.exe"
        with mock.patch.object(self.module, "IS_WINDOWS", True), \
                mock.patch.object(self.module, "HERE", here), \
                mock.patch.object(self.module.sys, "executable", executable):
            self.module.cmd_install()
            installed = self.module.load_settings()
            command = '"%s" -X utf8 "%s" hook' % (executable, here)
            self.assertEqual(installed["hooks"]["UserPromptSubmit"][-1]["hooks"][0]["command"], command)
            self.assertTrue(installed["statusLine"]["command"].endswith(" statusline"))
            self.module.cmd_uninstall()
            uninstalled = self.module.load_settings()
            self.assertNotIn("hooks", uninstalled)
            self.assertNotIn("statusLine", uninstalled)

    def test_stop_windows_uses_taskkill(self):
        self.module.ensure_dirs()
        self.module.write_json(self.module.ASK, {"pid": 4242})
        with mock.patch.object(self.module, "IS_WINDOWS", True), \
                mock.patch.object(self.module.subprocess, "run") as run, \
                mock.patch.object(self.module.os, "killpg") as killpg:
            self.module.cmd_stop()
        run.assert_called_once_with(["taskkill", "/T", "/F", "/PID", "4242"],
                                    capture_output=True,
                                    creationflags=getattr(self.module.subprocess, "CREATE_NO_WINDOW", 0x08000000))
        killpg.assert_not_called()

    def test_pid_alive_windows_never_calls_os_kill(self):
        with mock.patch.object(self.module, "IS_WINDOWS", True), \
                mock.patch.object(self.module.os, "kill", side_effect=AssertionError), \
                mock.patch.object(self.module, "windows_pid_alive", return_value=True):
            self.assertTrue(self.module.pid_alive(5))

    def test_ancestor_pids_windows(self):
        with mock.patch.object(self.module, "IS_WINDOWS", True), \
                mock.patch.object(self.module, "windows_parent_map", return_value={10: 20, 20: 30, 30: 4}), \
                mock.patch.object(self.module.os, "getppid", return_value=10):
            self.assertEqual(self.module.ancestor_pids(), [20, 30])

    def test_windows_stdio_is_utf8_for_arabic_and_arrows(self):
        import io
        stdin = io.TextIOWrapper(io.BytesIO("سؤال → جواب".encode("utf-8")), encoding="cp1252")
        out = io.BytesIO()
        stdout = io.TextIOWrapper(out, encoding="cp1252")
        with mock.patch.object(self.module, "IS_WINDOWS", True), \
                mock.patch.object(self.module.sys, "stdin", stdin), \
                mock.patch.object(self.module.sys, "stdout", stdout):
            self.module.use_utf8_stdio()
            self.assertEqual(self.module.sys.stdin.read(), "سؤال → جواب")
            self.module.sys.stdout.write("مشروف →")
            self.module.sys.stdout.flush()
        self.assertEqual(out.getvalue().decode("utf-8"), "مشروف →")

    def test_install_windows_hook_runs_python_in_utf8_mode(self):
        with mock.patch.object(self.module, "IS_WINDOWS", True):
            self.module.cmd_install([])
        settings = self.module.load_settings()
        command = settings["hooks"]["Stop"][-1]["hooks"][0]["command"]
        self.assertIn(" -X utf8 ", command)

    def test_focus_windows_calls_windows_focus(self):
        self.module.ensure_dirs()
        self.module.write_json(os.path.join(self.module.SESSIONS, "sid.json"), {"pids": [7, 8]})
        with mock.patch.object(self.module, "IS_WINDOWS", True), \
                mock.patch.object(self.module, "windows_focus", return_value=True) as focus, \
                mock.patch.object(self.module, "run_dbus") as dbus:
            self.module.cmd_focus(["sid"])
        focus.assert_called_once_with([7, 8])
        dbus.assert_not_called()

    def test_install_permission_approval_hook_is_clamped_idempotent_and_uninstallable(self):
        user_hook = {"matcher": "User", "hooks": [{"type": "command", "command": "echo user"}]}
        settings = {"hooks": {"PermissionRequest": [user_hook]}}
        os.makedirs(os.path.dirname(self.settings_file()))
        with open(self.settings_file(), "w") as f:
            json.dump(settings, f)

        self.module.cmd_install(["--approvals", "25"])
        installed = self.module.load_settings()["hooks"]["PermissionRequest"]
        ours = [e for e in installed if self.module.ours(e)]
        self.assertEqual(len(ours), 1)
        self.assertEqual(ours[0]["matcher"], "*")
        self.assertEqual(ours[0]["hooks"][0]["timeout"], 40)
        self.assertFalse(ours[0]["hooks"][0].get("async", False))
        self.assertTrue(ours[0]["hooks"][0]["command"].endswith("permission --wait 25"))

        self.module.cmd_install(["--approvals", "1"])
        installed = self.module.load_settings()["hooks"]["PermissionRequest"]
        self.assertEqual(len([e for e in installed if self.module.ours(e)]), 1)
        self.assertTrue(self.module.load_settings()["statusLine"])
        self.module.cmd_install(["--approvals", "999"])
        command = [e for e in self.module.load_settings()["hooks"]["PermissionRequest"]
                   if self.module.ours(e)][0]["hooks"][0]
        self.assertTrue(command["command"].endswith("permission --wait 120"))
        self.assertEqual(command["timeout"], 135)
        self.module.cmd_install(["--approvals", "0"])
        command = [e for e in self.module.load_settings()["hooks"]["PermissionRequest"]
                   if self.module.ours(e)][0]["hooks"][0]
        self.assertTrue(command["command"].endswith("permission --wait 5"))
        with self.assertRaises(SystemExit):
            self.module.cmd_install(["--bad"])
        self.module.cmd_install([])
        remaining = self.module.load_settings()["hooks"]["PermissionRequest"]
        self.assertEqual(remaining, [user_hook])
        self.module.cmd_uninstall()
        self.assertEqual(self.module.load_settings()["hooks"]["PermissionRequest"], [user_hook])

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

    def test_main_routes_new_commands_with_arguments(self):
        cases = [("install", ["--approvals", "30"]), ("focus", ["X"]), ("permission", ["--wait", "1"])]
        for command, expected in cases:
            with self.subTest(command=command):
                target = getattr(self.module, "cmd_" + command)
                with mock.patch.object(self.module, target.__name__) as handler, \
                        mock.patch.object(sys, "argv", [SCRIPT, command] + expected):
                    self.module.main()
                handler.assert_called_once_with(expected)

    def test_usage_forecast_and_statusline_history_rules(self):
        forecast = self.module.usage_forecast
        rising = {"five_hour": {"used": 50, "resets": 5000},
                  "history": [[0, 10], [900, 30], [1800, 50]]}
        self.assertIsInstance(forecast(rising, 1800), int)
        for history in ([[0, 10], [900, 10], [1800, 10]], [[0, 30], [900, 20], [1800, 10]]):
            self.assertIsNone(forecast({"five_hour": {"used": 50, "resets": 5000},
                                        "history": history}, 1800))
        self.assertIsNone(forecast({"five_hour": {"used": 50, "resets": 5000},
                                    "history": [[0, 10], [100, 20]]}, 100))
        self.assertIsNone(forecast({"five_hour": {"used": 50, "resets": 1000},
                                    "history": [[0, 10], [900, 30], [1800, 50]]}, 1800))
        self.assertIsNone(forecast({"five_hour": {"used": 100, "resets": 5000},
                                    "history": [[0, 10], [900, 30], [1800, 50]]}, 1800))

        now = [1000]
        limits = {"rate_limits": {"five_hour": {"used_percentage": 10, "resets_at": 2000}}}
        with mock.patch.object(self.module.time, "time", side_effect=lambda: now[0]):
            self.call_with_stdin(self.module.cmd_statusline, json.dumps(limits))
            now[0] += 30
            self.call_with_stdin(self.module.cmd_statusline, json.dumps(limits))
            self.assertEqual(len(self.module.read_json(self.module.USAGE)["history"]), 1)
            now[0] += 31
            changed = {"rate_limits": {"five_hour": {"used_percentage": 20, "resets_at": 3000}}}
            self.call_with_stdin(self.module.cmd_statusline, json.dumps(changed))
        self.assertEqual(self.module.read_json(self.module.USAGE)["history"], [[1061, 20]])

    def test_parse_stat_ppid_and_hook_stores_ancestor_pids_once(self):
        self.assertEqual(self.module.parse_stat_ppid("123 (my (odd) name) S 456 ..."), 456)
        self.assertIsNone(self.module.parse_stat_ppid("garbage"))
        with mock.patch.object(self.module, "ancestor_pids", side_effect=[[123], [456]]):
            self.hook({"session_id": "p", "hook_event_name": "UserPromptSubmit"})
            self.hook({"session_id": "p", "hook_event_name": "PreToolUse"})
        self.assertEqual(self.session("p")["pids"], [123])

    def test_focus_runs_script_and_fallback_then_removes_temp_file(self):
        self.module.ensure_dirs()
        self.module.write_json(os.path.join(self.module.SESSIONS, "focus.json"), {"pids": [7]})
        with self.assertRaises(SystemExit):
            self.module.cmd_focus(["missing"])
        self.module.write_json(os.path.join(self.module.SESSIONS, "empty.json"), {})
        with self.assertRaises(SystemExit):
            self.module.cmd_focus(["empty"])
        calls = []
        def dbus(command):
            calls.append(command)
            if any("loadScript" in part for part in command):
                return subprocess.CompletedProcess(command, 0, "int32 7", "")
            if any("/Scripting/Script7" in part for part in command):
                return subprocess.CompletedProcess(command, 1, "", "")
            return subprocess.CompletedProcess(command, 0, "", "")
        with mock.patch.object(self.module, "run_dbus", side_effect=dbus):
            self.module.cmd_focus(["focus"])
        self.assertEqual(len(calls), 5)
        self.assertIn("/Scripting/Script7", calls[2])
        self.assertIn("/7", calls[3])
        self.assertFalse(os.path.exists(os.path.join(self.module.STATE, "dynamic-island-focus.js")))

    def test_answer_accepts_all(self):
        self.module.ensure_dirs()
        self.module.write_json(os.path.join(self.module.APPROVALS, "all.json"), {"id": "all"})
        self.module.cmd_answer(["all", "all"])
        with open(os.path.join(self.module.APPROVALS, "all.answer")) as answer:
            self.assertEqual(answer.read(), "all")

    def test_answering_all_allows_and_auto_allows_same_ask_id(self):
        self.module.ensure_dirs()
        self.module.write_json(self.module.ASK, {"id": "ask1"})

        def answerer():
            deadline = time.time() + 2
            while time.time() < deadline:
                names = [n for n in os.listdir(self.module.APPROVALS) if n.endswith(".json")]
                if names:
                    self.module.write_answer(names[0][:-5], "all")
                    return
                time.sleep(0.01)

        responder = threading.Thread(target=answerer)
        responder.start()
        result = self.module.wait_for_approval("Write", {}, timeout=1)
        responder.join(2)
        self.assertTrue(result)

        with open(self.module.ALLOW_ALL) as f:
            self.assertEqual(f.read().strip(), "ask1")

        with mock.patch.object(self.module, "write_json") as mock_write:
            result2 = self.module.wait_for_approval("Write", {}, timeout=1)
            self.assertTrue(result2)
            mock_write.assert_not_called()

    def test_different_ask_id_is_not_auto_allowed(self):
        self.module.ensure_dirs()
        self.module.write_private(self.module.ALLOW_ALL, "ask1")
        self.module.write_json(self.module.ASK, {"id": "ask2"})

        def answerer():
            deadline = time.time() + 2
            while time.time() < deadline:
                names = [n for n in os.listdir(self.module.APPROVALS) if n.endswith(".json")]
                if names:
                    self.module.write_answer(names[0][:-5], "deny")
                    return
                time.sleep(0.01)

        responder = threading.Thread(target=answerer)
        responder.start()
        result = self.module.wait_for_approval("Write", {}, timeout=1)
        responder.join(2)
        self.assertFalse(result)

    def test_waiting_request_released_when_allow_all_written(self):
        self.module.ensure_dirs()
        self.module.write_json(self.module.ASK, {"id": "ask1"})

        def answerer():
            time.sleep(0.1)
            self.module.write_private(self.module.ALLOW_ALL, "ask1")

        responder = threading.Thread(target=answerer)
        responder.start()
        result = self.module.wait_for_approval("Write", {}, timeout=1)
        responder.join(2)
        self.assertTrue(result)

    def test_cmd_run_passes_allowed_tools(self):
        self.module.ensure_dirs()
        self.module.write_json(self.module.ASK, {"prompt": "hello", "folder": "."})

        with mock.patch.object(self.module, "find_claude", return_value="/bin/claude"), \
             mock.patch.object(self.module.subprocess, "Popen") as mock_popen:
            mock_popen.return_value.pid = 12345
            self.module.cmd_run()

        mock_popen.assert_called_once()
        cmd = mock_popen.call_args[0][0]
        self.assertIn("--allowedTools", cmd)
        idx = cmd.index("--allowedTools")
        self.assertEqual(cmd[idx + 1:idx + 1 + len(self.module.READ_ONLY_TOOLS)], self.module.READ_ONLY_TOOLS)

    def write_transcript(self, name, entries):
        path = os.path.join(self.temp_dir.name, name)
        with open(path, "w", encoding="utf-8") as f:
            for entry in entries:
                f.write(json.dumps(entry) + "\n")
        return path

    @staticmethod
    def stamp(seconds):
        return time.strftime("%Y-%m-%dT%H:%M:%S.000Z", time.gmtime(seconds))

    def test_status_marks_a_session_stopped_by_the_user(self):
        start = time.time() - 60
        stopped = self.write_transcript("stopped.jsonl", [
            {"type": "user", "timestamp": self.stamp(start), "message": {"content": "do it"}},
            {"type": "assistant", "timestamp": self.stamp(start + 5), "message": {"content": [{"type": "text", "text": "On it"}]}},
            {"type": "user", "timestamp": self.stamp(start + 9),
             "message": {"content": [{"type": "text", "text": "[Request interrupted by user for tool use]"}]}},
            {"type": "system", "timestamp": self.stamp(start + 9)},
        ])
        busy = self.write_transcript("busy.jsonl", [
            {"type": "user", "timestamp": self.stamp(start + 1),
             "message": {"content": [{"type": "text", "text": "[Request interrupted by user]"}]}},
            {"type": "user", "timestamp": self.stamp(start + 30), "message": {"content": "next prompt"}},
        ])
        # Interrupted before this prompt started: the new prompt isn't in the transcript yet.
        old = self.write_transcript("old.jsonl", [
            {"type": "user", "timestamp": self.stamp(start - 30),
             "message": {"content": [{"type": "text", "text": "[Request interrupted by user]"}]}},
        ])
        self.module.ensure_dirs()
        for name, transcript in (("stopped", stopped), ("busy", busy), ("old", old)):
            self.module.write_json(os.path.join(self.module.SESSIONS, name + ".json"),
                                   {"id": name, "updated": time.time(), "state": "working",
                                    "started": start, "transcript": transcript, "pids": [os.getpid()]})
        status = json.loads(self.call_with_stdin(self.module.cmd_status, ""))
        states = {s["id"]: s["state"] for s in status["sessions"]}
        self.assertEqual(states, {"stopped": "stopped", "busy": "working", "old": "working"})
        self.assertEqual(self.session("stopped")["state"], "stopped")

    def test_status_drops_a_session_whose_claude_ended_and_hook_keeps_transcript(self):
        self.module.ensure_dirs()
        gone = os.path.join(self.module.SESSIONS, "gone.json")
        self.module.write_json(gone, {"id": "gone", "updated": time.time(), "state": "working",
                                      "pids": [99999999]})
        status = json.loads(self.call_with_stdin(self.module.cmd_status, ""))
        self.assertEqual(status["sessions"], [])
        self.assertFalse(os.path.exists(gone))
        self.hook({"session_id": "t", "hook_event_name": "UserPromptSubmit",
                   "transcript_path": "/tmp/t.jsonl"})
        self.assertEqual(self.session("t")["transcript"], "/tmp/t.jsonl")


if __name__ == "__main__":
    unittest.main()
