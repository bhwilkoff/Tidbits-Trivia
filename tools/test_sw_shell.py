#!/usr/bin/env python3
"""Every module the app imports must be in the offline shell, or the app opens blank offline.

    python3 tools/test_sw_shell.py
"""
import os
import re
import sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
STATIC = re.compile(r"^\s*(?:import|export)\b[^;'\"]*?(?:from\s*)?['\"](\.[^'\"]+)['\"]", re.M)


def graph(entry):
    seen, todo = set(), [entry]
    while todo:
        path = todo.pop()
        if path in seen:
            continue
        seen.add(path)
        with open(os.path.join(ROOT, path)) as f:
            source = f.read()
        todo += [os.path.normpath(os.path.join(os.path.dirname(path), m)) for m in STATIC.findall(source)]
    return seen


with open(os.path.join(ROOT, "sw.js")) as f:
    shell = set(re.findall(r"'([^']+)'", re.search(r"const SHELL = \[(.*?)\];", f.read(), re.S).group(1)))
missing = sorted(graph("js/app.js") - shell)
if missing:
    sys.exit("not in sw.js SHELL, so missing offline: " + ", ".join(missing))
print(f"sw shell: all {len(graph('js/app.js'))} imported modules are cached")
