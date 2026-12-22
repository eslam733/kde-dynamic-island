.pragma library

function shellWords(text) {
    var words = [];
    var word = "";
    var started = false;
    var quoted = false;

    for (var i = 0; i < text.length; i++) {
        var character = text[i];
        if (quoted) {
            if (character === "'") {
                quoted = false;
            } else {
                word += character;
            }
            started = true;
            continue;
        }
        if (character === "'") {
            quoted = true;
            started = true;
        } else if (character === "\\" && text[i + 1] === "'") {
            word += "'";
            started = true;
            i++;
        } else if (character === " " || character === "\t" || character === "\n") {
            if (started) {
                words.push(word);
                word = "";
                started = false;
            }
        } else if (character === ";" || character === "&" || character === "|"
                   || character === ">" || character === "<") {
            return null;
        } else {
            word += character;
            started = true;
        }
    }
    if (quoted) {
        return null;
    }
    if (started) {
        words.push(word);
    }
    return words;
}

function withoutTrailingRedirect(command) {
    if (command.slice(-15) === ">/dev/null 2>&1") {
        return command.slice(0, -15).replace(/ $/, "");
    }
    if (command.slice(-10) === ">/dev/null") {
        return command.slice(0, -10).replace(/ $/, "");
    }
    return command;
}

function resumeCommand(command) {
    var separator = command.indexOf(" && ");
    if (separator < 0 || command.slice(0, 3) !== "cd ") {
        return null;
    }
    var directoryWords = shellWords(command.slice(0, separator));
    if (!directoryWords || directoryWords.length !== 2 || directoryWords[0] !== "cd") {
        return null;
    }

    var firstTerminal = command.indexOf("-lic ", separator);
    var fallback = command.indexOf(" || ", firstTerminal);
    if (firstTerminal < 0 || fallback < 0) {
        return null;
    }
    var innerWords = shellWords(command.slice(firstTerminal + 5, fallback));
    if (!innerWords || innerWords.length !== 1) {
        return null;
    }
    var resumeWords = shellWords(innerWords[0]);
    if (!resumeWords || resumeWords.length !== 3 || resumeWords[0] !== "claude"
        || resumeWords[1] !== "--resume") {
        return null;
    }
    return {
        kind: "process",
        program: "wt.exe",
        args: ["-d", directoryWords[1], "cmd", "/k", "claude", "--resume", resumeWords[2]]
    };
}

// Logic.qml turns file:///C:/x into /C:/x (its Linux paths start with a slash); Windows needs C:/x.
function windowsPath(path) {
    return /^\/[A-Za-z]:\//.test(path) ? path.slice(1) : path;
}

function route(command, ctx) {
    if (command.indexOf("GetSessionIdleTime") >= 0) {
        return {kind: "idle"};
    }

    var sound = /^pw-play ('[^']*') \|\| paplay ('[^']*')$/.exec(command);
    if (sound) {
        return {kind: "sound", file: windowsPath(sound[1].slice(1, -1))};
    }

    var terminal = resumeCommand(command);
    if (terminal) {
        return terminal;
    }

    var pythonPrefix = "python3 ";
    if (command.slice(0, pythonPrefix.length) === pythonPrefix) {
        var words = shellWords(withoutTrailingRedirect(command).slice(pythonPrefix.length));
        if (words) {
            return {kind: "process", program: ctx.python, args: words.map(windowsPath)};
        }
    }
    return {kind: "none"};
}
