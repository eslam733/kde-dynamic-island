#!/usr/bin/env python3
"""Compiles the .po files next to this script into an extension's locale folder.

Usage: compile.py <extension folder>
Writes <extension>/locale/<lang>/LC_MESSAGES/dynamic-island.mo for every <lang>.po here
(pt_BR is also installed as plain "pt", as the KDE build uses it for every Portuguese locale).
Plain Python, so installing doesn't need gettext's msgfmt.
"""
import ast
import pathlib
import struct
import sys

DOMAIN = 'dynamic-island'
ALSO = {'pt_BR': ['pt']}


def parse(path):
    """Returns {msgid: msgstr} with plural entries as 'singular\\0plural': 'form0\\0form1'."""
    entries, entry, field = {}, {}, None

    def flush():
        if 'msgid' in entry:
            key = entry['msgid'] + ('\0' + entry['msgid_plural'] if 'msgid_plural' in entry else '')
            forms = [entry[k] for k in sorted(k for k in entry if k.startswith('msgstr'))]
            value = '\0'.join(forms)
            if value or key == '':
                entries[key] = value
        entry.clear()

    # Entries are separated by blank lines.
    for line in path.read_text(encoding='utf8').splitlines():
        line = line.strip()
        if not line:
            flush()
        elif line.startswith('"'):
            entry[field] += ast.literal_eval(line)
        elif not line.startswith('#'):
            field, _, rest = line.partition(' ')
            entry[field] = ast.literal_eval(rest)
    flush()
    return entries


def mo_bytes(entries):
    keys = sorted(entries)
    ids = [k.encode() for k in keys]
    strs = [entries[k].encode() for k in keys]
    count = len(keys)
    start = 7 * 4 + 16 * count
    offsets, data = [], b''
    for blob in ids + strs:
        offsets.append((len(blob), start + len(data)))
        data += blob + b'\0'
    header = struct.pack('<7I', 0x950412de, 0, count, 7 * 4, 7 * 4 + 8 * count, 0, 0)
    table = b''.join(struct.pack('<2I', *o) for o in offsets)
    return header + table + data


def main():
    extension = pathlib.Path(sys.argv[1])
    for po in sorted(pathlib.Path(__file__).parent.glob('*.po')):
        blob = mo_bytes(parse(po))
        for lang in [po.stem] + ALSO.get(po.stem, []):
            target = extension / 'locale' / lang / 'LC_MESSAGES' / (DOMAIN + '.mo')
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(blob)


if __name__ == '__main__':
    main()
