#!/usr/bin/env python3
"""Connects Claude Code to the Dynamic Island.

Subcommands:
  hook               Claude Code hook: records what each session is doing (reads the hook JSON on stdin).
  statusline         Claude Code status line: saves the plan usage, then prints a status line.
  status             Prints everything the island shows, as one JSON object.
  ask DIR PROMPT     Starts Claude in DIR in the background ("ask --resume" continues the last ask).
  stop               Stops the running ask.
  answer ID allow|deny   Answers an approval request.
  mcp                The approval server Claude calls before it changes anything (stdio MCP).
  install / uninstall    Adds or removes the hooks and the status line in ~/.claude/settings.json.

Everything is kept in ~/.cache/dynamic-island/claude, readable only by the user.
Only the standard library is used.
"""
import json
import ctypes
import os
import re
import shutil
import signal
import subprocess
import sys
import time
import uuid
from datetime import datetime

IS_WINDOWS = os.name == "nt"
HERE = os.path.abspath(__file__)


def use_utf8_stdio():
    """On Windows pipes default to the ANSI code page; Claude Code and the island speak UTF-8."""
    if not IS_WINDOWS:
        return
    for stream in (sys.stdin, sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            try:
                stream.reconfigure(encoding="utf-8", errors="replace")
            except (ValueError, OSError):
                pass


def state_dir():
    if IS_WINDOWS:
        return os.path.join(os.environ.get("LOCALAPPDATA") or
                            os.path.expanduser("~\\AppData\\Local"),
                            "DynamicIsland", "claude")
    return os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"),
                        "dynamic-island", "claude")


STATE = state_dir()
SESSIONS = os.path.join(STATE, "sessions")
APPROVALS = os.path.join(STATE, "approvals")
ASK = os.path.join(STATE, "ask.json")
ALLOW_ALL = os.path.join(STATE, "allow-all")   # holds the id of the island task you chose "Allow all" for
USAGE = os.path.join(STATE, "usage.json")
OLD_STATUSLINE = os.path.join(STATE, "previous-statusline.json")
SETTINGS = os.path.expanduser("~/.claude/settings.json")

ASK_ENV = "DYNAMIC_ISLAND_ASK"      # set for Claude runs the island started, so their hooks stay quiet
MARK = "island-claude.py"           # how our entries in settings.json are recognised
HOOK_EVENTS = ["SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse", "Notification",
               "Stop", "StopFailure", "SessionEnd"]
STALE_SECONDS = 6 * 3600            # a session file untouched this long is dropped
APPROVAL_TIMEOUT = 10 * 60          # unanswered approvals are denied after this
USAGE_HISTORY_SECONDS = 90 * 60
USAGE_SAMPLE_SECONDS = 60
MAX_USAGE_SAMPLES = 60
# Commands that only look (at checks, logs and the working tree) run in the island's tasks without asking.
READ_ONLY_TOOLS = ["Bash(gh pr checks:*)", "Bash(gh pr view:*)", "Bash(gh pr diff:*)", "Bash(gh run view:*)",
                   "Bash(gh run list:*)", "Bash(git status:*)", "Bash(git diff:*)", "Bash(git log:*)",
                   "Bash(git show:*)"]


# ---------------------------------------------------------------- files

def ensure_dirs():
    for d in (STATE, SESSIONS, APPROVALS):
        os.makedirs(d, mode=0o700, exist_ok=True)


def read_json(path, default=None):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return default


def write_json(path, data):
    """Writes atomically, so the island never reads half a file."""
    tmp = "%s.%d.tmp" % (path, os.getpid())
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False)
    os.replace(tmp, path)


def safe_name(text):
    return "".join(c for c in str(text) if c.isalnum() or c in "-_")[:80] or "unknown"


def first_line(text, limit=160):
    for line in str(text or "").splitlines():
        line = line.strip().lstrip("#*-> ").strip()
        if line:
            return line if len(line) <= limit else line[:limit - 1] + "…"
    return ""


def parse_stat_ppid(line):
    """Reads ppid after the last closing parenthesis in /proc/<pid>/stat."""
    try:
        fields = line.rsplit(")", 1)[1].split()
        return int(fields[1])
    except (IndexError, ValueError):
        return None


def read_proc_stat(pid):
    try:
        with open("/proc/%d/stat" % pid, encoding="utf-8") as f:
            return f.read()
    except OSError:
        return ""


def ancestor_pids():
    if IS_WINDOWS:
        parents = windows_parent_map()
        pids = []
        pid = os.getppid()
        seen = set()
        while pid and pid not in (4,) and pid in parents and pid not in seen and len(pids) < 30:
            seen.add(pid)
            pid = parents[pid]
            if pid and pid != 4:
                pids.append(pid)
        return pids
    pids = []
    stat = read_proc_stat(os.getppid())
    pid = parse_stat_ppid(stat) if stat else None
    while pid and pid != 1 and len(pids) < 30:
        pids.append(pid)
        stat = read_proc_stat(pid)
        pid = parse_stat_ppid(stat) if stat else None
    return pids


def windows_parent_map():
    class PROCESSENTRY32W(ctypes.Structure):
        _fields_ = [("dwSize", ctypes.c_uint32), ("cntUsage", ctypes.c_uint32),
                    ("th32ProcessID", ctypes.c_uint32), ("th32DefaultHeapID", ctypes.c_size_t),
                    ("th32ModuleID", ctypes.c_uint32), ("cntThreads", ctypes.c_uint32),
                    ("th32ParentProcessID", ctypes.c_uint32), ("pcPriClassBase", ctypes.c_long),
                    ("dwFlags", ctypes.c_uint32), ("szExeFile", ctypes.c_wchar * 260)]
    kernel32 = ctypes.windll.kernel32
    snapshot = kernel32.CreateToolhelp32Snapshot(2, 0)
    if snapshot == -1:
        return {}
    try:
        entry = PROCESSENTRY32W()
        entry.dwSize = ctypes.sizeof(entry)
        parents = {}
        if kernel32.Process32FirstW(snapshot, ctypes.byref(entry)):
            while True:
                parents[entry.th32ProcessID] = entry.th32ParentProcessID
                if not kernel32.Process32NextW(snapshot, ctypes.byref(entry)):
                    break
        return parents
    finally:
        kernel32.CloseHandle(snapshot)


# ---------------------------------------------------------------- describing a step

def describe_tool(name, tool_input):
    """A short, human description of what a tool call does: "Editing Logic.qml"."""
    tool_input = tool_input if isinstance(tool_input, dict) else {}
    base = lambda key: os.path.basename(str(tool_input.get(key) or "")) or "a file"
    if name in ("Edit", "MultiEdit", "NotebookEdit"):
        return "Editing " + base("file_path" if "file_path" in tool_input else "notebook_path")
    if name == "Write":
        return "Writing " + base("file_path")
    if name == "Read":
        return "Reading " + base("file_path")
    if name == "Bash":
        # Claude describes each command as an action ("List files"); show that as it is.
        what = first_line(tool_input.get("description"), 80)
        if what:
            return what[0].upper() + what[1:]
        command = first_line(tool_input.get("command"), 60)
        return "Running " + command if command else "Running a command"
    if name in ("Grep", "Glob"):
        return "Searching the code"
    if name in ("WebSearch", "WebFetch"):
        return "Searching the web"
    if name in ("Task", "Agent"):
        return "Running a helper agent"
    if name.startswith("mcp__"):
        return "Using " + name.split("__")[-1].replace("_", " ")
    return "Using " + name


# ---------------------------------------------------------------- hook

def cmd_hook():
    if os.environ.get(ASK_ENV):
        return  # the island already follows its own runs
    try:
        data = json.load(sys.stdin)
    except ValueError:
        return
    session = safe_name(data.get("session_id"))
    event = data.get("hook_event_name", "")
    ensure_dirs()
    path = os.path.join(SESSIONS, session + ".json")
    if event == "SessionEnd":
        try:
            os.remove(path)
        except OSError:
            pass
        return
    now = time.time()
    s = read_json(path, {}) or {}
    cwd = data.get("cwd") or s.get("cwd") or ""
    slash = "/\\" if IS_WINDOWS else "/"
    s.update(id=session, cwd=cwd, project=os.path.basename(cwd.rstrip(slash)) or cwd, updated=now)
    if data.get("session_title"):
        s["title"] = data["session_title"]
    if data.get("transcript_path"):
        s["transcript"] = data["transcript_path"]
    s.setdefault("state", "idle")
    if "pids" not in s:
        s["pids"] = ancestor_pids()

    if event == "UserPromptSubmit":
        s.update(state="working", started=now, step="Thinking", message="",
                 prompt=first_line(data.get("prompt"), 120))
    elif event == "PreToolUse":
        if s.get("state") != "working":
            s.setdefault("started", now)
        s.update(state="working", step=describe_tool(data.get("tool_name", ""), data.get("tool_input")))
    elif event == "PostToolUse":
        if s.get("state") == "waiting":
            s["state"] = "working"
    elif event == "Notification":
        kind = data.get("notification_type", "")
        if kind in ("permission_prompt", "elicitation_dialog", "agent_needs_input"):
            s.update(state="waiting", message=first_line(data.get("message"), 160), asked=now)
    elif event == "Stop":
        s.update(state="done", finished=now, message=first_line(data.get("last_assistant_message"), 200))
    elif event == "StopFailure":
        s.update(state="error", finished=now, message=first_line(data.get("error") or data.get("message"), 160))
    write_json(path, s)


# ---------------------------------------------------------------- status line

def cmd_statusline():
    raw = sys.stdin.read()
    try:
        data = json.loads(raw)
    except ValueError:
        data = {}
    limits = data.get("rate_limits") or {}
    if limits:
        ensure_dirs()
        now = time.time()
        old = read_json(USAGE, {}) or {}
        usage = {"updated": now}
        for key in ("five_hour", "seven_day"):
            window = limits.get(key) or {}
            if "used_percentage" in window:
                usage[key] = {"used": window.get("used_percentage"), "resets": window.get("resets_at")}
        window = usage.get("five_hour")
        if window:
            history = old.get("history", [])
            if (old.get("five_hour") or {}).get("resets") != window.get("resets"):
                history = []
            if not history or now - history[-1][0] >= USAGE_SAMPLE_SECONDS:
                history = (history + [[now, window["used"]]])[-MAX_USAGE_SAMPLES:]
            usage["history"] = history
        write_json(USAGE, usage)

    previous = read_json(OLD_STATUSLINE)
    if previous and previous.get("command"):
        # Keep the user's own status line working: run it with the same input.
        try:
            out = subprocess.run(previous["command"], shell=True, input=raw, capture_output=True,
                                 text=True, timeout=10).stdout
            sys.stdout.write(out)
            return
        except (OSError, subprocess.SubprocessError):
            pass
    model = (data.get("model") or {}).get("display_name") or ""
    parts = [model] if model else []
    for key, label in (("five_hour", "5h"), ("seven_day", "week")):
        window = limits.get(key) or {}
        if "used_percentage" in window:
            parts.append("%s %d%%" % (label, round(window["used_percentage"])))
    print(" · ".join(parts))


# ---------------------------------------------------------------- status (read by the island)

INTERRUPTED = "[Request interrupted by user"


def interrupted(transcript, since):
    """True when the transcript's last message is Claude Code's note that the user stopped it,
    written after `since` (an older one is from before the current prompt). Claude Code runs no
    Stop hook when you stop it (Esc), so this is the only sign."""
    try:
        with open(transcript, "rb") as f:
            f.seek(0, os.SEEK_END)
            f.seek(max(0, f.tell() - 65536))
            lines = f.read().decode("utf-8", "replace").splitlines()
    except (OSError, TypeError, ValueError):
        return False
    for line in reversed(lines):
        try:
            entry = json.loads(line)
        except ValueError:
            continue
        if not isinstance(entry, dict) or entry.get("type") not in ("user", "assistant"):
            continue
        content = (entry.get("message") or {}).get("content")
        if isinstance(content, str):
            texts = [content]
        else:
            texts = [c.get("text", "") for c in content or [] if isinstance(c, dict) and c.get("type") == "text"]
        if not any(t.startswith(INTERRUPTED) for t in texts):
            return False
        try:
            written = datetime.fromisoformat(str(entry.get("timestamp")).replace("Z", "+00:00")).timestamp()
        except ValueError:
            return False
        return written >= since
    return False


def cmd_status():
    ensure_dirs()
    now = time.time()
    sessions = []
    for name in os.listdir(SESSIONS):
        path = os.path.join(SESSIONS, name)
        if not name.endswith(".json"):
            continue
        s = read_json(path)
        pids = (s or {}).get("pids") or []
        # Gone: untouched for hours, or its Claude process ended (a closed terminal runs no hooks).
        if not s or now - s.get("updated", 0) > STALE_SECONDS or (pids and not pid_alive(pids[0])):
            try:
                os.remove(path)
            except OSError:
                pass
            continue
        if s.get("state") in ("working", "waiting") and interrupted(s.get("transcript"), s.get("started", 0)):
            s.update(state="stopped", finished=now, step="")
            write_json(path, s)
        sessions.append(s)
    approvals = []
    for name in sorted(os.listdir(APPROVALS)):
        if name.endswith(".json"):
            a = read_json(os.path.join(APPROVALS, name))
            if a and not os.path.exists(os.path.join(APPROVALS, a["id"] + ".answer")):
                approvals.append(a)
    ask = read_json(ASK)
    if ask and ask.get("state") in ("starting", "working") and not pid_alive(ask.get("pid")):
        ask.update(state="error", message="Claude stopped unexpectedly.")
    usage = read_json(USAGE)
    if usage:
        usage["forecast"] = usage_forecast(usage, now)
    json.dump({"now": now, "sessions": sessions, "usage": usage, "ask": ask,
               "approvals": approvals, "claude": bool(find_claude())}, sys.stdout, ensure_ascii=False)


def usage_forecast(usage, now):
    window = usage.get("five_hour") or {}
    used = window.get("used")
    reset = window.get("resets")
    if used is None or reset is None or used >= 100:
        return None
    samples = [(float(t), float(value)) for t, value in usage.get("history", [])
               if now - USAGE_HISTORY_SECONDS <= t <= now]
    if len(samples) < 3 or samples[-1][0] - samples[0][0] < 10 * 60:
        return None
    mean_t = sum(t for t, _ in samples) / len(samples)
    mean_y = sum(value for _, value in samples) / len(samples)
    denominator = sum((t - mean_t) ** 2 for t, _ in samples)
    if not denominator:
        return None
    slope = sum((t - mean_t) * (value - mean_y) for t, value in samples) / denominator
    if slope <= 0:
        return None
    projected = (100 - mean_y) / slope + mean_t
    return int(projected) if projected <= reset else None


def pid_alive(pid):
    if IS_WINDOWS:
        return windows_pid_alive(pid)
    try:
        os.kill(int(pid), 0)
        return True
    except (TypeError, ValueError, OSError):
        return False


def windows_pid_alive(pid):
    try:
        kernel32 = ctypes.windll.kernel32
        handle = kernel32.OpenProcess(0x1000, False, int(pid))
        if not handle:
            return False
        try:
            code = ctypes.c_uint32()
            return bool(kernel32.GetExitCodeProcess(handle, ctypes.byref(code)) and code.value == 259)
        finally:
            kernel32.CloseHandle(handle)
    except (TypeError, ValueError, OSError):
        return False


# ---------------------------------------------------------------- ask

def find_claude():
    if IS_WINDOWS:
        extra = [os.path.expanduser(os.path.expandvars(p))
                 for p in (r"%USERPROFILE%\.local\bin", r"%APPDATA%\npm",
                           r"%LOCALAPPDATA%\Programs\claude", r"~\.claude\local")]
    else:
        extra = [os.path.expanduser(p) for p in ("~/.local/bin", "~/.claude/local", "~/.npm-global/bin",
                                                 "~/bin", "/usr/local/bin")]
    return shutil.which("claude", path=os.pathsep.join([os.environ.get("PATH", "")] + extra))


def cmd_ask(args):
    resume = False
    if args and args[0] == "--resume":
        resume, args = True, args[1:]
    if len(args) < 2 or not args[1].strip():
        sys.exit("usage: ask [--resume] DIR PROMPT")
    folder = os.path.expanduser(args[0]) or os.path.expanduser("~")
    prompt = args[1]
    ensure_dirs()
    old = read_json(ASK, {}) or {}
    if old.get("state") in ("starting", "working") and pid_alive(old.get("pid")):
        sys.exit("Claude is still working on the last question.")
    if not os.path.isdir(folder):
        sys.exit("The folder %s does not exist." % folder)
    session = old.get("session") if resume else None
    history = old.get("history", []) if resume else []
    if resume and old.get("prompt"):
        history = (history + [{"prompt": old.get("prompt"), "answer": old.get("text", "")}])[-6:]
    write_json(ASK, {"id": uuid.uuid4().hex, "state": "starting", "prompt": prompt, "folder": folder,
                     "session": session, "history": history, "text": "", "step": "Starting",
                     "started": time.time(), "pid": None})
    # Detach, so the island's command returns at once.
    if IS_WINDOWS:
        subprocess.Popen([sys.executable, HERE, "_run"], cwd=folder,
                         creationflags=getattr(subprocess, "CREATE_NEW_PROCESS_GROUP", 0x00000200) |
                         getattr(subprocess, "CREATE_NO_WINDOW", 0x08000000),
                         stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    else:
        subprocess.Popen([sys.executable, HERE, "_run"], cwd=folder, start_new_session=True,
                         stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def cmd_run():
    """The background worker of `ask`: runs Claude and keeps ask.json up to date."""
    ask = read_json(ASK, {})
    claude = find_claude()
    if not claude:
        ask.update(state="error", message="Claude Code was not found. Install it, then try again.")
        write_json(ASK, ask)
        return
    mcp = {"mcpServers": {"island": {"command": sys.executable, "args": [HERE, "mcp"]}}}
    cmd = [claude, "-p", ask["prompt"], "--output-format", "stream-json", "--verbose",
           "--include-partial-messages", "--permission-mode", "default", "--allowedTools", *READ_ONLY_TOOLS,
           "--mcp-config", json.dumps(mcp), "--permission-prompt-tool", "mcp__island__approve"]
    if ask.get("session"):
        cmd += ["--resume", ask["session"]]
    env = dict(os.environ, **{ASK_ENV: "1"})
    try:
        kwargs = {}
        if IS_WINDOWS:
            kwargs["creationflags"] = getattr(subprocess, "CREATE_NO_WINDOW", 0x08000000)
            kwargs.update(encoding="utf-8", errors="replace")
        proc = subprocess.Popen(cmd, cwd=ask["folder"], env=env, stdin=subprocess.DEVNULL,
                                stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, bufsize=1, **kwargs)
    except OSError as e:
        ask.update(state="error", message=str(e))
        write_json(ASK, ask)
        return
    ask.update(state="working", pid=proc.pid, step="Thinking")
    write_json(ASK, ask)
    # `stop` signals the whole process group: remember it, let Claude end, then write the result.
    signal.signal(signal.SIGTERM, lambda *_: ask.update(state="stopped"))
    text, last_write = "", 0.0
    for line in proc.stdout:
        try:
            msg = json.loads(line)
        except ValueError:
            continue
        kind = msg.get("type")
        if kind == "system" and msg.get("session_id"):
            ask["session"] = msg["session_id"]
        elif kind == "stream_event":
            event = msg.get("event") or {}
            delta = event.get("delta") or {}
            if event.get("type") == "content_block_delta" and delta.get("type") == "text_delta":
                text += delta.get("text", "")
                ask.update(text=text, step="Writing")
            elif event.get("type") == "content_block_start":
                block = event.get("content_block") or {}
                if block.get("type") == "tool_use":   # its input arrives later, with the full message
                    ask["step"] = describe_tool(block.get("name", ""), {})
                elif text and not text.endswith("\n\n"):
                    text += "\n\n"   # keep separate answer parts apart
        elif kind == "assistant":
            for block in (msg.get("message") or {}).get("content") or []:
                if block.get("type") == "tool_use":
                    ask["step"] = describe_tool(block.get("name", ""), block.get("input"))
        elif kind == "result":
            ask.update(session=msg.get("session_id") or ask.get("session"),
                       text=(msg.get("result") or text).strip() if not msg.get("is_error") else text,
                       state="error" if msg.get("is_error") else "done",
                       message=first_line(msg.get("result"), 200) if msg.get("is_error") else "",
                       cost=msg.get("total_cost_usd"))
        if time.time() - last_write > 0.25 or kind == "result":
            write_json(ASK, ask)
            last_write = time.time()
    proc.wait()
    if ask.get("state") not in ("done", "error", "stopped"):
        err = first_line(proc.stderr.read(), 200)
        ask.update(state="error", message=err or "Claude stopped (exit code %s)." % proc.returncode)
    ask["finished"] = time.time()
    write_json(ASK, ask)


def cmd_stop():
    ask = read_json(ASK)
    if not ask:
        return
    ask["state"] = "stopped"
    write_json(ASK, ask)
    try:
        if IS_WINDOWS:
            subprocess.run(["taskkill", "/T", "/F", "/PID", str(int(ask.get("pid")))],
                           capture_output=True,
                           creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0x08000000))
        else:
            os.killpg(os.getpgid(int(ask.get("pid"))), signal.SIGTERM)
    except (TypeError, ValueError, OSError, subprocess.SubprocessError):
        pass
    for name in os.listdir(APPROVALS):   # pending approvals go with it
        if name.endswith(".json"):
            write_answer(name[:-5], "deny")


# ---------------------------------------------------------------- approvals

def write_private(path, text):
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as f:
        f.write(text)


def write_answer(approval_id, decision):
    write_private(os.path.join(APPROVALS, safe_name(approval_id) + ".answer"), decision)


def cmd_answer(args):
    if len(args) != 2 or args[1] not in ("allow", "deny", "app", "all"):
        sys.exit("usage: answer ID allow|deny|app|all")
    ensure_dirs()
    if not os.path.exists(os.path.join(APPROVALS, safe_name(args[0]) + ".json")):
        sys.exit("No such request.")
    write_answer(args[0], args[1])


def allowing_all(ask_id):
    """True after "Allow all" was chosen in this island task; a new task asks again."""
    try:
        with open(ALLOW_ALL, encoding="utf-8") as f:
            return bool(ask_id) and f.read().strip() == ask_id
    except OSError:
        return False


def wait_for_approval(tool_name, tool_input, timeout=None, extra=None):
    """Shows the request in the island and blocks until the user answers (or it times out)."""
    ask = read_json(ASK, {}) or {}
    ask_id = ask.get("id", "")
    if allowing_all(ask_id):
        return True
    timeout = APPROVAL_TIMEOUT if timeout is None else timeout
    request_extra = {"folder": ask.get("folder", "")}
    request_extra.update(extra or {})
    decision = wait_for_decision(tool_name, tool_input, timeout, request_extra,
                                 settled=lambda: allowing_all(ask_id))
    if decision == "all" and ask_id:
        write_private(ALLOW_ALL, ask_id)
    return decision in ("allow", "all")


def wait_for_decision(tool_name, tool_input, timeout, extra, settled=None):
    """Waits for an approval while retaining the actual answer for hook output.
    settled() returning True answers "allow" (another request of the task chose "Allow all")."""
    ensure_dirs()
    tool_input = tool_input if isinstance(tool_input, dict) else {}
    extra = extra or {}
    approval_id = uuid.uuid4().hex[:12]
    request = os.path.join(APPROVALS, approval_id + ".json")
    answer = os.path.join(APPROVALS, approval_id + ".answer")
    detail = tool_input.get("command") or tool_input.get("file_path") or tool_input.get("url") or ""
    request_data = {"id": approval_id, "tool": tool_name, "what": describe_tool(tool_name, tool_input),
                    "detail": first_line(detail, 200), "folder": extra.get("folder", ""),
                    "created": time.time()}
    request_data.update(extra)
    decision = "timeout"
    try:
        write_json(request, request_data)
        deadline = time.time() + timeout
        while time.time() < deadline:
            if os.path.exists(answer):
                with open(answer, encoding="utf-8") as f:
                    decision = f.read().strip()
                break
            if settled and settled():
                decision = "allow"
                break
            time.sleep(0.25)
    finally:
        for path in (request, answer):
            try:
                os.remove(path)
            except OSError:
                pass
    return decision


def cmd_permission(args):
    if os.environ.get(ASK_ENV):
        return
    wait = 25
    if args:
        if len(args) != 2 or args[0] != "--wait":
            sys.exit("usage: permission --wait N")
        try:
            wait = max(0, int(args[1]))
        except ValueError:
            sys.exit("usage: permission --wait N")
    try:
        data = json.load(sys.stdin)
    except ValueError:
        return
    session = safe_name(data.get("session_id"))
    cwd = data.get("cwd") or ""
    decision = wait_for_decision(data.get("tool_name", ""), data.get("tool_input") or {}, wait,
                                 {"source": "session", "session": session,
                                  "project": os.path.basename(cwd.rstrip("/\\" if IS_WINDOWS else "/")) or cwd,
                                  "folder": cwd})
    if decision == "allow":
        print(json.dumps({"hookSpecificOutput": {"hookEventName": "PermissionRequest",
              "decision": {"behavior": "allow"}}}))
    elif decision == "deny":
        print(json.dumps({"hookSpecificOutput": {"hookEventName": "PermissionRequest",
              "decision": {"behavior": "deny", "message": "Denied in the Dynamic Island."}}}))


def cmd_mcp():
    """A minimal MCP server (JSON-RPC over stdio) with one tool, `approve`."""
    tool = {
        "name": "approve",
        "description": "Asks the user in the Dynamic Island whether Claude may use a tool.",
        "inputSchema": {"type": "object", "properties": {
            "tool_name": {"type": "string"}, "input": {"type": "object"}, "tool_use_id": {"type": "string"}}},
    }
    for line in sys.stdin:
        try:
            req = json.loads(line)
        except ValueError:
            continue
        method, rid = req.get("method"), req.get("id")
        if rid is None:
            continue  # a notification
        if method == "initialize":
            result = {"protocolVersion": (req.get("params") or {}).get("protocolVersion", "2025-06-18"),
                      "capabilities": {"tools": {}},
                      "serverInfo": {"name": "dynamic-island", "version": "1.0"}}
        elif method == "tools/list":
            result = {"tools": [tool]}
        elif method == "tools/call":
            args = (req.get("params") or {}).get("arguments") or {}
            tool_input = args.get("input") or {}
            if wait_for_approval(args.get("tool_name", ""), tool_input):
                decision = {"behavior": "allow", "updatedInput": tool_input}
            else:
                decision = {"behavior": "deny", "message": "The user said no in the Dynamic Island."}
            result = {"content": [{"type": "text", "text": json.dumps(decision)}]}
        elif method == "ping":
            result = {}
        else:
            reply = {"jsonrpc": "2.0", "id": rid, "error": {"code": -32601, "message": "Unknown method"}}
            sys.stdout.write(json.dumps(reply) + "\n")
            sys.stdout.flush()
            continue
        sys.stdout.write(json.dumps({"jsonrpc": "2.0", "id": rid, "result": result}) + "\n")
        sys.stdout.flush()


# ---------------------------------------------------------------- focus

def cmd_focus(args):
    if len(args) != 1:
        sys.exit("usage: focus SESSION_ID")
    session = read_json(os.path.join(SESSIONS, safe_name(args[0]) + ".json"))
    pids = session.get("pids") if session else None
    if not pids:
        sys.exit(1)
    if IS_WINDOWS:
        if not windows_focus(pids):
            sys.exit(1)
        return
    ensure_dirs()
    path = os.path.join(STATE, "dynamic-island-focus.js")
    script = "const pids = %s;\nconst wins = workspace.windowList ? workspace.windowList() : workspace.clientList();\nfor (const pid of pids) { const w = wins.find(c => c.pid === pid && !c.skipTaskbar); if (w) { if (workspace.windowList) workspace.activeWindow = w; else workspace.activeClient = w; break; } }\n" % json.dumps(pids)
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    os.chmod(path, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(script)
    try:
        run_dbus(["dbus-send", "--session", "--print-reply", "--dest=org.kde.KWin",
                  "/Scripting", "org.kde.kwin.Scripting.unloadScript", "string:dynamic-island-focus"])
        result = run_dbus(["dbus-send", "--session", "--print-reply", "--dest=org.kde.KWin",
                           "/Scripting", "org.kde.kwin.Scripting.loadScript", "string:" + path,
                           "string:dynamic-island-focus"])
        match = re.search(r"int32\s+(-?\d+)", result.stdout)
        if match:
            script_id = match.group(1)
            result = run_dbus(["dbus-send", "--session", "--print-reply", "--dest=org.kde.KWin",
                               "/Scripting/Script" + script_id, "org.kde.kwin.Script.run"])
            if result.returncode:
                run_dbus(["dbus-send", "--session", "--print-reply", "--dest=org.kde.KWin",
                          "/" + script_id, "org.kde.kwin.Script.run"])
            run_dbus(["dbus-send", "--session", "--print-reply", "--dest=org.kde.KWin",
                      "/Scripting", "org.kde.kwin.Scripting.unloadScript", "string:dynamic-island-focus"])
    finally:
        try:
            os.remove(path)
        except OSError:
            pass


def run_dbus(command):
    try:
        return subprocess.run(command, capture_output=True, text=True, timeout=5)
    except (OSError, subprocess.SubprocessError):
        return subprocess.CompletedProcess(command, 1, "", "")


def windows_focus(pids):
    user32 = ctypes.windll.user32
    windows = {}

    @ctypes.WINFUNCTYPE(ctypes.c_bool, ctypes.c_void_p, ctypes.c_void_p)
    def visit(hwnd, _):
        if not user32.IsWindowVisible(hwnd) or user32.GetWindow(hwnd, 4):
            return True
        get_pid = ctypes.c_ulong()
        user32.GetWindowThreadProcessId(hwnd, ctypes.byref(get_pid))
        windows.setdefault(get_pid.value, hwnd)
        return True

    user32.EnumWindows(visit, 0)
    for pid in pids:
        hwnd = windows.get(pid)
        if hwnd:
            if user32.IsIconic(hwnd):
                user32.ShowWindow(hwnd, 9)
            return bool(user32.SetForegroundWindow(hwnd))
    return False


# ---------------------------------------------------------------- install / uninstall

def ours(entry):
    return any(MARK in str(h.get("command", "")) for h in (entry or {}).get("hooks", []))


def load_settings():
    if not os.path.exists(SETTINGS):
        return {}
    with open(SETTINGS, encoding="utf-8") as f:
        text = f.read()
    return json.loads(text) if text.strip() else {}


def save_settings(settings):
    os.makedirs(os.path.dirname(SETTINGS), exist_ok=True)
    backup = SETTINGS + ".before-dynamic-island"
    if os.path.exists(SETTINGS) and not os.path.exists(backup):
        shutil.copy2(SETTINGS, backup)
    tmp = SETTINGS + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(settings, f, indent=2, ensure_ascii=False)
        f.write("\n")
    os.replace(tmp, SETTINGS)


def cmd_install(args=None):
    try:
        settings = load_settings()
    except ValueError:
        sys.exit("~/.claude/settings.json is not valid JSON; nothing was changed.")
    ensure_dirs()
    before = json.dumps(settings, sort_keys=True)
    # Does nothing once the widget is removed (e.g. from the KDE Store, where uninstall.sh never
    # runs), instead of every hook failing on a missing file.
    if IS_WINDOWS:
        command = '"%s" -X utf8 "%s"' % (sys.executable, HERE)
    else:
        command = "test ! -f '%s' || python3 '%s'" % (HERE, HERE)
    hooks = settings.setdefault("hooks", {})
    for event in HOOK_EVENTS:
        entries = [e for e in hooks.get(event, []) if not ours(e)]
        entry = {"hooks": [{"type": "command", "command": command + " hook", "async": True}]}
        if event in ("PreToolUse", "PostToolUse"):
            entry["matcher"] = "*"
        hooks[event] = entries + [entry]
    approvals = None
    args = args or []
    if args:
        if len(args) != 2 or args[0] != "--approvals":
            sys.exit("usage: install [--approvals N]")
        try:
            approvals = min(120, max(5, int(args[1])))
        except ValueError:
            sys.exit("usage: install [--approvals N]")
    permission_entries = [e for e in hooks.get("PermissionRequest", []) if not ours(e)]
    if approvals is not None:
        permission_entries.append({"matcher": "*", "hooks": [{"type": "command",
            "command": command + " permission --wait %d" % approvals,
            "timeout": approvals + 15}]})
    if permission_entries:
        hooks["PermissionRequest"] = permission_entries
    else:
        hooks.pop("PermissionRequest", None)
    current = settings.get("statusLine") or {}
    if current and MARK not in str(current.get("command", "")):
        write_json(OLD_STATUSLINE, current)   # wrapped: it keeps showing through ours
    settings["statusLine"] = {"type": "command", "command": command + " statusline"}
    if json.dumps(settings, sort_keys=True) != before:   # the island runs this at every start
        save_settings(settings)
    print("installed")


def cmd_uninstall():
    try:
        settings = load_settings()
    except ValueError:
        sys.exit("~/.claude/settings.json is not valid JSON; nothing was changed.")
    hooks = settings.get("hooks", {})
    for event in list(hooks):
        kept = [e for e in hooks[event] if not ours(e)]
        if kept:
            hooks[event] = kept
        else:
            del hooks[event]
    if not hooks:
        settings.pop("hooks", None)
    if MARK in str((settings.get("statusLine") or {}).get("command", "")):
        previous = read_json(OLD_STATUSLINE)
        if previous:
            settings["statusLine"] = previous
        else:
            settings.pop("statusLine", None)
    save_settings(settings)
    try:
        os.remove(OLD_STATUSLINE)
    except OSError:
        pass
    print("removed")


def main():
    use_utf8_stdio()
    args = sys.argv[1:]
    command = args[0] if args else ""
    handlers = {
        "hook": cmd_hook, "statusline": cmd_statusline, "status": cmd_status, "_run": cmd_run,
        "stop": cmd_stop, "mcp": cmd_mcp, "uninstall": cmd_uninstall,
    }
    with_args = {"install": cmd_install, "permission": cmd_permission, "focus": cmd_focus}
    if command in with_args:
        with_args[command](args[1:])
    elif command in handlers:
        handlers[command]()
    elif command == "answer":
        cmd_answer(args[1:])
    elif command == "ask":
        cmd_ask(args[1:])
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
