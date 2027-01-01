#!/usr/bin/env python3
"""The press page: the owner's words are the owner's, and facts have sources."""
import json
import re
import shutil
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import press_page  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
EXAMPLE = ROOT / "docs/templates/press/example"
PRESS = ROOT / "press" if (ROOT / "press/_press.json").is_file() else EXAMPLE


def with_owner(text):
    """The problems the real page would have if _owner.md held `text`."""
    with tempfile.TemporaryDirectory(dir=PRESS.parent) as tmp:
        copy = Path(tmp) / "press"
        shutil.copytree(PRESS, copy)
        (copy / "_owner.md").write_text(text, encoding="utf-8")
        try:
            _, page = press_page.load(copy, ROOT)
        except press_page.Problem as error:
            return str(error), ""
        return "", page


class PressPage(unittest.TestCase):
    # MEASURES (copy): words in the owner's place reach visitors only as a dated entry of the owner's
    # IF RED (3): stop; the page could say something in the owner's name that he never wrote
    # SEEN RED: tools/press_page.py: `raise Problem(f"_owner.md: {slot} holds` -> `print(f"_owner.md: {slot} holds`
    # EXPECTS: docs/templates/press/README.md "Text with no dated owner line fails the"
    def test_words_with_no_dated_owner_entry_are_refused(self):
        problem, _ = with_owner("## quote\n\nThe best app of the year.\n")
        self.assertIn("no dated owner entry", problem)

    # MEASURES (copy): an empty slot is marked for builders and shows a visitor no box or placeholder
    # IF RED (2): hold the merge; visitors would see an empty box or lose the marker
    # SEEN RED: tools/press_page.py: `return f"<!-- owner-slot:{name} empty -->"` -> `return f"<section><!-- owner-slot:{name} empty --></section>"`
    # EXPECTS: docs/templates/press/README.md "An empty slot puts a comment in the"
    def test_empty_slots_leave_only_a_comment(self):
        _, page = with_owner("")
        for name in press_page.SLOTS:
            self.assertIn(f"\n<!-- owner-slot:{name} empty -->\n", page)
        self.assertNotIn('class="owner', page)

    # MEASURES (copy): every claim on the page is still what the listing or the docs say, and the page is the build
    # IF RED (2): hold the merge and correct the fact from its source
    # SEEN RED: tools/press_page.py: `if flat(s) not in text]` -> `if flat(s) in text]`
    # EXPECTS: docs/templates/press/README.md "a claim its source no longer makes"
    def test_the_published_page_holds_only_sourced_facts(self):
        self.assertEqual(press_page.check(PRESS, ROOT), [])


class ShippedWords(unittest.TestCase):
    # MEASURES (copy): no line a person reads, in any app or listing, names another company's puzzle
    # IF RED (3): stop; describe the game in its own words
    # SEEN RED: js/app.js: `A second daily: find all four` -> `A second daily, NYT-Connections style: find all four`
    # EXPECTS: the owner, 2026-12-31: "Remove the name"
    def test_no_screen_or_listing_names_another_companys_puzzle(self):
        files = []
        for pattern in ("js/*.js", "*.html", "TidbitsTrivia/**/*.swift", "android/app/src/main/**/*.kt",
                        "android/app/src/main/res/**/*.xml", "windows/Tidbits.*/**/*.cs",
                        "windows/Tidbits.*/**/*.axaml", "docs/*store-listing.md", "press/*.md"):
            files += [f for f in ROOT.glob(pattern) if not {"bin", "obj"} & set(f.parts)]
        self.assertGreater(len(files), 100, "the scan lost its files")
        named = []
        for f in files:
            for number, line in enumerate(f.read_text(encoding="utf-8", errors="replace").splitlines(), 1):
                if line.lstrip().startswith(("//", "*", "/*", "<!--")):
                    continue
                if re.search(r"\bNYT\b|New York Times|\bWordle\b", line.split(" // ")[0]):
                    named.append(f"{f.relative_to(ROOT)}:{number}")
        self.assertEqual(named, [])


if __name__ == "__main__":
    unittest.main()
