#!/usr/bin/env python3
"""A shared /item/<id> link: the page sits where the link points and carries its card."""
import json
import sys
import tempfile
import unittest
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import unquote, urlparse
from xml.etree import ElementTree

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_share_pages as share  # noqa: E402

LOC = "{http://www.sitemaps.org/schemas/sitemap/0.9}loc"


class Meta(HTMLParser):
    def __init__(self, text):
        super().__init__()
        self.tags = {}
        self.feed(text)

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        if tag == "meta" and "property" in a:
            self.tags[a["property"]] = a["content"]


class SharePages(unittest.TestCase):
    def test_every_set_gets_a_page_where_its_link_points(self):
        # The first row of each bundled set, plus an id the host has to decode into a folder.
        with tempfile.TemporaryDirectory() as tmp:
            assets, site = Path(tmp, "assets"), Path(tmp, "site")
            assets.mkdir()
            site.mkdir()
            expected = {}
            for name, parse in share.SETS:
                rows = json.loads((share.ROOT / "assets" / name).read_text(encoding="utf-8"))["questions"]
                picked = [r for r in rows if r[0] not in expected][:1]
                if name == "corpus.json":
                    picked += [r for r in rows if "/" in r[0]][:1]
                for row in picked:
                    expected[row[0]] = parse(row)
                (assets / name).write_text(json.dumps({"questions": picked}), encoding="utf-8")
            self.assertEqual(share.build(assets, site), len(expected))

            index = ElementTree.parse(site / "sitemap.xml")
            urls = [loc.text for part in index.iter(LOC)
                    for loc in ElementTree.parse(site / urlparse(part.text).path[1:]).iter(LOC)]
            items = [u for u in urls if "/item/" in u]
            self.assertIn(share.ORIGIN + "/", urls)
            self.assertEqual(len(items), len(expected))
            for url in items:
                path = unquote(urlparse(url).path)[1:]  # as the host decodes it
                q = expected[path.removeprefix("item/")]
                tags = Meta((site / f"{path}.html").read_text(encoding="utf-8")).tags
                self.assertEqual(tags["og:title"], q["prompt"])
                self.assertEqual(tags["og:url"], url)
                self.assertIn(q["answer"][:40], tags["og:description"])
                self.assertTrue(tags["og:image"].endswith(".png"))

    def test_closest_call_keeps_its_unit(self):
        q = share.closest(["closest:elevation:X", "How high?", 4477.54, 0, 1, 1, 5, "m", "geography", "", "X", ""])
        self.assertEqual(q["answer"], "4478 m")


if __name__ == "__main__":
    unittest.main()
