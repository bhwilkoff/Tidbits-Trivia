#!/usr/bin/env python3
"""Static share pages: a real page at every /item/{id} path, and the sitemap.

    python3 tools/build_share_pages.py <site dir>

Every app shares `https://tidbitstrivia.com/item/<id>`. GitHub Pages answers a path it
does not hold with a 404, which no preview bot reads, so the deploy writes
`item/<id>.html` (served at `/item/<id>`) for every question the web app can look up.
The page is the same fact the app's `openSharedItem` shows, readable without script,
so a person, a preview bot, and a search engine all get it. A retired or unknown id
has no page and stays with 404.html.

Published quizzes get no page: a quiz can be read only by someone holding its link,
and a sitemap would list it for everyone.
"""
import html
import json
import math
import re
import shutil
import sys
from pathlib import Path
from urllib.parse import quote
from xml.sax.saxutils import escape

ROOT = Path(__file__).resolve().parent.parent
ORIGIN = "https://tidbitstrivia.com"
SITEMAP_LIMIT = 50000  # the sitemap protocol's ceiling for one file


def question(r, cat, expl, title, url, answer):
    return {"id": r[0], "prompt": r[1], "cat": r[cat], "answer": answer,
            "expl": r[expl] if expl is not None else "", "title": r[title] if title is not None else "",
            "url": r[url] if url is not None else ""}


def choice(r):
    return question(r, 4, 6, 7, 8, r[2][r[3]])


def closest(r):
    # As js/store.js answerTextOf says it: rounded as Math.round does, then the unit.
    n = math.floor(r[2] + 0.5)
    return question(r, 8, 9, 10, 11, f"{n} {r[7]}" if r[7] else str(n))


# One row parser per bundled set, the same columns js/api.js reads. Picture ID reuses many of
# the corpus's ids for a different question; one URL holds one page, and the corpus wins.
SETS = [
    ("corpus.json", choice),
    ("picture.json", choice),
    ("thisorthat.json", choice),
    ("closest.json", closest),
    ("order.json", lambda r: question(r, 4, 5, 6, 7, "")),
    ("match.json", lambda r: question(r, 4, 5, None, None, "")),
    ("typeanswer.json", lambda r: question(r, 4, 5, 6, 7, r[2])),
    ("oddoneout.json", choice),
    ("enumerate.json", lambda r: question(r, 3, None, None, 5, ", ".join(g[0] for g in r[2]))),
]


def questions(assets):
    """Every id once, as the app would resolve it."""
    seen = set()
    for name, parse in SETS:
        rows = json.loads((assets / name).read_text(encoding="utf-8"))["questions"]
        for row in rows:
            if row[0] not in seen:
                seen.add(row[0])
                yield parse(row)


def categories():
    source = (ROOT / "js/store.js").read_text(encoding="utf-8")
    return dict(re.findall(r"\{ id: '(\w+)', name: '([^']+)'", source))


def header():
    """js/app.js header('play'), as links into the app."""
    source = (ROOT / "js/app.js").read_text(encoding="utf-8")
    tabs = ""
    for tab in ("play", "create", "records"):
        icon = re.search(rf"^  {tab}: '(<svg.*</svg>)',$", source, re.M).group(1)
        current = ' active" aria-current="page' if tab == "play" else ""
        tabs += f'<a class="tab{current}" href="/#/{tab}">{icon}<span>{tab.title()}</span></a>'
    return ('<header class="topbar"><div class="brand">TIDBITS</div>'
            f'<nav class="tabs" aria-label="Main">{tabs}</nav></header>')


def item_url(qid):
    # The same escaping as js/app.js itemURL (encodeURIComponent).
    return f"{ORIGIN}/item/{quote(qid, safe=chr(33) + chr(39) + '()*')}"


def page(q, category, top):
    e = lambda s: html.escape(str(s), quote=True)
    url = item_url(q["id"])
    title = e(q["prompt"])
    description = e(" ".join(p for p in (f"{q['answer']}." if q["answer"] else "", q["expl"]) if p)[:300])
    source = q["url"] or (f"https://en.wikipedia.org/wiki/{quote(q['title'].replace(' ', '_'))}" if q["title"] else "")
    card = ""
    if q["answer"]:
        card += ('<div class="muted" style="font-size:.75rem;font-weight:800;letter-spacing:.06em">ANSWER</div>'
                 f'<div style="font-weight:900;font-size:1.4rem;margin:2px 0 10px">{e(q["answer"])}</div>')
    if q["expl"]:
        card += f'<p class="body" style="margin:0">{e(q["expl"])}</p>'
    if source:
        card += (f'<p style="margin:12px 0 0"><a href="{e(source)}" target="_blank" rel="noopener">'
                 'Read on Wikipedia ↗</a></p>')
    return (
        '<!DOCTYPE html><html lang="en"><head><meta charset="utf-8">'
        '<meta name="viewport" content="width=device-width, initial-scale=1">'
        f'<title>{title} | Tidbits Trivia</title><meta name="description" content="{description}">'
        f'<link rel="canonical" href="{e(url)}"><meta property="og:site_name" content="Tidbits Trivia">'
        f'<meta property="og:type" content="website"><meta property="og:url" content="{e(url)}">'
        f'<meta property="og:title" content="{title}"><meta property="og:description" content="{description}">'
        f'<meta property="og:image" content="{ORIGIN}/assets/icon.png"><meta name="twitter:card" content="summary">'
        '<link rel="icon" href="/assets/icon.png"><script src="/js/theme.js"></script>'
        '<link rel="stylesheet" href="/css/styles.css"></head><body><div id="app">'
        f'{top}<main class="main"><div class="view">'
        '<p class="muted" style="text-transform:uppercase;letter-spacing:.06em;font-weight:800;font-size:.75rem">'
        f'{e(category)}</p><h1 class="page-title" style="margin-top:2px">{title}</h1>'
        f'<div class="card pad" style="margin-top:14px">{card}</div>'
        '<a class="btn btn-primary btn-full" style="margin-top:16px;text-align:center;text-decoration:none" '
        'href="/">Play Tidbits</a><button class="btn btn-text btn-full" '
        'onclick="navigator.clipboard.writeText(location.href).then(()=>this.textContent=\'Link copied\')">'
        'Copy link</button></div></main></div></body></html>\n')


def write_sitemaps(site, urls):
    """sitemap.xml becomes the index: the hand-written pages first, then the items."""
    shutil.copyfile(ROOT / "sitemap.xml", site / "sitemap-pages.xml")
    names = ["sitemap-pages.xml"]
    head = '<?xml version="1.0" encoding="UTF-8"?>\n'
    ns = 'xmlns="http://www.sitemaps.org/schemas/sitemap/0.9"'
    for n, start in enumerate(range(0, len(urls), SITEMAP_LIMIT), 1):
        body = "".join(f"<url><loc>{escape(u)}</loc></url>\n" for u in urls[start:start + SITEMAP_LIMIT])
        names.append(f"sitemap-items-{n}.xml")
        (site / names[-1]).write_text(f"{head}<urlset {ns}>\n{body}</urlset>\n", encoding="utf-8")
    index = "".join(f"<sitemap><loc>{ORIGIN}/{name}</loc></sitemap>\n" for name in names)
    (site / "sitemap.xml").write_text(f"{head}<sitemapindex {ns}>\n{index}</sitemapindex>\n", encoding="utf-8")


def build(assets, site):
    names, top = categories(), header()
    urls, made = [], set()
    for q in questions(assets):
        # An id with a slash is shared as %2F, which the host reads back as a folder.
        path = site / "item" / f"{q['id']}.html"
        if any(part in ("", ".", "..") for part in q["id"].split("/")) or len(path.name.encode()) > 255:
            print(f"::warning::no share page for {q['id']!r}")
            continue
        if path.parent not in made:
            path.parent.mkdir(parents=True, exist_ok=True)
            made.add(path.parent)
        path.write_text(page(q, names.get(q["cat"], "Tidbits"), top), encoding="utf-8")
        urls.append(item_url(q["id"]))
    if not urls:
        sys.exit("::error::no share pages written")
    write_sitemaps(site, urls)
    return len(urls)


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    print(f"share pages: {build(ROOT / 'assets', Path(sys.argv[1]))} items")


if __name__ == "__main__":
    main()
