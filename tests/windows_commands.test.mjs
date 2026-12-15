import {test} from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';

const root = path.join(path.dirname(new URL(import.meta.url).pathname), '..');
const box = {};
vm.runInNewContext(fs.readFileSync(path.join(root, 'windows', 'qml', 'commands.js'), 'utf8')
    .replace(/^\.pragma library\s*$/m, ''), box);

const context = {python: 'C:\\py\\python.exe'};
const value = (result) => JSON.parse(JSON.stringify(result));

test('routes python status', () => {
    assert.deepEqual(value(box.route("python3 '/x/island-claude.py' status", context)), {
        kind: 'process', program: context.python, args: ['/x/island-claude.py', 'status']
    });
});

test('parses python paths with spaces, Arabic, and quoted apostrophes', () => {
    const command = "python3 'C:\\Users\\إسلام\\My Apps\\island-claude.py' focus 'a'\\''b'";
    assert.deepEqual(value(box.route(command, context)), {
        kind: 'process', program: context.python,
        args: ['C:\\Users\\إسلام\\My Apps\\island-claude.py', 'focus', "a'b"]
    });
});

test('ignores the trailing Linux output redirection for python', () => {
    assert.deepEqual(value(box.route("python3 '/x/island-claude.py' status >/dev/null 2>&1", context)), {
        kind: 'process', program: context.python, args: ['/x/island-claude.py', 'status']
    });
});

test('rejects python shell operators', () => {
    assert.deepEqual(value(box.route("python3 '/x/island-claude.py' status; rm -rf x", context)), {
        kind: 'none'
    });
});

test('routes pw-play and paplay sound commands', () => {
    assert.deepEqual(value(box.route("pw-play '/a b/done.oga' || paplay '/a b/done.oga'", context)), {
        kind: 'sound', file: '/a b/done.oga'
    });
});

test('routes idle-time queries', () => {
    const command = 'dbus-send --session GetSessionIdleTime; dbus-send --session GetSessionIdleTime';
    assert.deepEqual(value(box.route(command, context)), {kind: 'idle'});
});

test('routes resume in terminal to Windows Terminal', () => {
    const quote = (value) => "'" + value.replace(/'/g, "'\\''") + "'";
    const dir = 'C:\\Users\\me\\proj x';
    const session = 'abc-123';
    const inner = 'claude --resume ' + quote(session);
    const command = 'cd ' + quote(dir) + ' && (konsole -e "${SHELL:-bash}" -lic '
        + quote(inner) + ' || x-terminal-emulator -e "${SHELL:-bash}" -lic '
        + quote(inner) + ') >/dev/null 2>&1 &';
    assert.deepEqual(value(box.route(command, context)), {
        kind: 'process', program: 'wt.exe',
        args: ['-d', dir, 'cmd', '/k', 'claude', '--resume', session]
    });
});

test('does not translate nmcli commands', () => {
    assert.deepEqual(value(box.route('nmcli -t -f TYPE,NAME connection show --active', context)), {kind: 'none'});
});

test('drive paths from file URLs lose their leading slash', () => {
    const ctx = {python: 'C:\\py\\python.exe'};
    assert.deepEqual(value(box.route("python3 '/C:/Program Files/DynamicIsland/claude/island-claude.py' status", ctx)),
        {kind: 'process', program: 'C:\\py\\python.exe', args: ['C:/Program Files/DynamicIsland/claude/island-claude.py', 'status']});
    assert.deepEqual(value(box.route("pw-play '/D:/Adhan/a.wav' || paplay '/D:/Adhan/a.wav'", ctx)),
        {kind: 'sound', file: 'D:/Adhan/a.wav'});
});
