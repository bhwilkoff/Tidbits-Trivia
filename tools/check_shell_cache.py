#!/usr/bin/env python3
"""A changed shell file needs a new CACHE name in sw.js, or people keep the old copy.

    python3 tools/check_shell_cache.py [BASE]     # BASE defaults to where this branch left origin/main

web-tests.yml asks before a merge, pages.yml again before a deploy, and tools/preflight.py before a push.
Exit 1 names the files. No BASE to compare with is said, and is not a failure.
"""
import re
import subprocess
import sys


def git(*args):
    r = subprocess.run(["git", *args], capture_output=True, text=True)
    return r.stdout if r.returncode == 0 else None


def main():
    base = sys.argv[1] if len(sys.argv) > 1 else (git("merge-base", "origin/main", "HEAD") or "").strip()
    head = (git("rev-parse", "HEAD") or "").strip()
    # On main itself (a deploy started by hand) there is no branch point: look at the last commit.
    if not base or base == head or git("cat-file", "-e", base + "^{commit}") is None:
        base = "HEAD~1"
        if git("rev-parse", "-q", "--verify", base) is None:
            print("Nothing to compare with, so nothing was checked")
            return 0
    shell = re.search(r"^const SHELL.*?\];", open("sw.js").read(), re.M | re.S)
    if not shell:
        print("::error::sw.js has no SHELL list")
        return 1
    files = set(re.findall(r"[A-Za-z0-9_./-]+\.(?:css|js|json|html)\b", shell[0]))
    files = {re.sub(r"^\.?/", "", f) for f in files}
    changed = set((git("diff", "--name-only", base, "HEAD") or "").splitlines())
    hits = sorted(files & changed)
    bumped = re.search(r"^\+const CACHE", git("diff", base, "HEAD", "--", "sw.js") or "", re.M)
    if hits and not bumped:
        print(f"::error::Changed without a new CACHE name in sw.js: {', '.join(hits)}. People would keep the old copy. "
              "Raise 'const CACHE' in sw.js.")
        return 1
    print(f"Shell and cache agree ({len(files)} shell files, {len(hits)} changed)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
