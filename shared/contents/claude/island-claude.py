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
import os
import shutil
import signal
import subprocess
import sys
import time
import uuid

HERE = os.path.abspath(__file__)
STATE = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"),
                     "dynamic-island", "claude")
SESSIONS = os.path.join(STATE, "sessions")
APPROVALS = os.path.join(STATE, "approvals")
ASK = os.path.join(STATE, "ask.json")
USAGE = os.path.join(STATE, "usage.json")
OLD_STATUSLINE = os.path.join(STATE, "previous-statusline.json")
SETTINGS = os.path.expanduser("~/.claude/settings.json")

ASK_ENV = "DYNAMIC_ISLAND_ASK"      # set for Claude runs the island started, so their hooks stay quiet
MARK = "island-claude.py"           # how our entries in settings.json are recognised
HOOK_EVENTS = ["SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse", "Notification",
               "Stop", "StopFailure", "SessionEnd"]
STALE_SECONDS = 6 * 3600            # a session file untouched this long is dropped
APPROVAL_TIMEOUT = 10 * 60          # unanswered approvals are denied after this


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
    s.update(id=session, cwd=cwd, project=os.path.basename(cwd.rstrip("/")) or cwd, updated=now)
    if data.get("session_title"):
        s["title"] = data["session_title"]
    s.setdefault("state", "idle")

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
        usage = {"updated": time.time()}
        for key in ("five_hour", "seven_day"):
            window = limits.get(key) or {}
            if "used_percentage" in window:
                usage[key] = {"used": window.get("used_percentage"), "resets": window.get("resets_at")}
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

def cmd_status():
    ensure_dirs()
    now = time.time()
    sessions = []
    for name in os.listdir(SESSIONS):
        path = os.path.join(SESSIONS, name)
        if not name.endswith(".json"):
            continue
        s = read_json(path)
        if not s or now - s.get("updated", 0) > STALE_SECONDS:
            try:
                os.remove(path)
            except OSError:
                pass
            continue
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
    json.dump({"now": now, "sessions": sessions, "usage": read_json(USAGE), "ask": ask,
               "approvals": approvals, "claude": bool(find_claude())}, sys.stdout, ensure_ascii=False)


def pid_alive(pid):
    try:
        os.kill(int(pid), 0)
        return True
    except (TypeError, ValueError, OSError):
        return False


# ---------------------------------------------------------------- ask

def find_claude():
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
           "--include-partial-messages", "--permission-mode", "default",
           "--mcp-config", json.dumps(mcp), "--permission-prompt-tool", "mcp__island__approve"]
    if ask.get("session"):
        cmd += ["--resume", ask["session"]]
    env = dict(os.environ, **{ASK_ENV: "1"})
    try:
        proc = subprocess.Popen(cmd, cwd=ask["folder"], env=env, stdin=subprocess.DEVNULL,
                                stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, bufsize=1)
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
        os.killpg(os.getpgid(int(ask.get("pid"))), signal.SIGTERM)
    except (TypeError, ValueError, OSError):
        pass
    for name in os.listdir(APPROVALS):   # pending approvals go with it
        if name.endswith(".json"):
            write_answer(name[:-5], "deny")


# ---------------------------------------------------------------- approvals

def write_answer(approval_id, decision):
    path = os.path.join(APPROVALS, safe_name(approval_id) + ".answer")
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as f:
        f.write(decision)


def cmd_answer(args):
    if len(args) != 2 or args[1] not in ("allow", "deny"):
        sys.exit("usage: answer ID allow|deny")
    ensure_dirs()
    if not os.path.exists(os.path.join(APPROVALS, safe_name(args[0]) + ".json")):
        sys.exit("No such request.")
    write_answer(args[0], args[1])


def wait_for_approval(tool_name, tool_input):
    """Shows the request in the island and blocks until the user answers (or it times out)."""
    ensure_dirs()
    approval_id = uuid.uuid4().hex[:12]
    request = os.path.join(APPROVALS, approval_id + ".json")
    answer = os.path.join(APPROVALS, approval_id + ".answer")
    detail = ""
    if isinstance(tool_input, dict):
        detail = tool_input.get("command") or tool_input.get("file_path") or tool_input.get("url") or ""
    ask = read_json(ASK, {}) or {}
    write_json(request, {"id": approval_id, "tool": tool_name, "what": describe_tool(tool_name, tool_input),
                         "detail": first_line(detail, 200), "folder": ask.get("folder", ""),
                         "created": time.time()})
    decision = "deny"
    deadline = time.time() + APPROVAL_TIMEOUT
    while time.time() < deadline:
        if os.path.exists(answer):
            with open(answer) as f:
                decision = f.read().strip()
            break
        time.sleep(0.25)
    for path in (request, answer):
        try:
            os.remove(path)
        except OSError:
            pass
    return decision == "allow"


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


def cmd_install():
    try:
        settings = load_settings()
    except ValueError:
        sys.exit("~/.claude/settings.json is not valid JSON; nothing was changed.")
    ensure_dirs()
    before = json.dumps(settings, sort_keys=True)
    command = "python3 '%s'" % HERE
    hooks = settings.setdefault("hooks", {})
    for event in HOOK_EVENTS:
        entries = [e for e in hooks.get(event, []) if not ours(e)]
        entry = {"hooks": [{"type": "command", "command": command + " hook", "async": True}]}
        if event in ("PreToolUse", "PostToolUse"):
            entry["matcher"] = "*"
        hooks[event] = entries + [entry]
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
    args = sys.argv[1:]
    command = args[0] if args else ""
    handlers = {
        "hook": cmd_hook, "statusline": cmd_statusline, "status": cmd_status, "_run": cmd_run,
        "stop": cmd_stop, "mcp": cmd_mcp, "install": cmd_install, "uninstall": cmd_uninstall,
    }
    if command in handlers:
        handlers[command]()
    elif command == "ask":
        cmd_ask(args[1:])
    elif command == "answer":
        cmd_answer(args[1:])
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
