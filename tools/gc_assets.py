#!/usr/bin/env python3
"""Bring the text and 1024x1024 art of every Game Center leaderboard and
achievement up to the repository's. Idempotent: matching items are left alone.
Nothing here submits for review (tools/gc_submit.py does).

    tools/with_asc.sh /usr/bin/python3 tools/gc_assets.py
"""
import os
import sys
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from asc import call  # noqa: E402
from gc_achievements import ACHIEVEMENTS, detail_id  # noqa: E402

ART = os.path.join(HERE, "branding", "gamecenter")
# vendor id: (name, description, suffix, art)
BOARDS = {
    "tidbits.classic.high": ("Classic High Score", "Your best single Classic-mode score.",
                             "Points", "leaderboard-classic-high.png"),
    "tidbits.classic.weekly": ("Classic This Week", "Your best Classic score this week.",
                               "Points", "leaderboard-classic-high.png"),
    "tidbits.daily.streak": ("Longest Daily Streak", "Your longest run of consecutive Daily Tidbits.",
                             "Days", "leaderboard-daily-streak.png"),
}


def ok(response):
    if "_error" in response:
        sys.exit(f"{response['_error']}: {response['_detail'][:600]}")
    return response


def localization(plural, ident, versions):
    version = ok(call(f"v2/{plural}/{ident}/versions"))["data"][0]["id"]
    return ok(call(f"v2/{versions}/{version}/localizations"))["data"][0]


def set_text(kind, loc, wanted):
    changed = {k: v for k, v in wanted.items() if loc["attributes"].get(k) != v}
    if changed:
        ok(call(f"v2/{kind}/{loc['id']}", "PATCH",
                {"data": {"type": kind, "id": loc["id"], "attributes": changed}}))
    return bool(changed)


def set_image(images, loc_type, loc_id, art):
    """Upload art unless a 1024-wide image is already there."""
    old = call(f"v2/{loc_type}/{loc_id}/image").get("data")
    if old:
        if (old["attributes"].get("imageAsset") or {}).get("width") == 1024:
            return False
        ok(call(f"v2/{images}/{old['id']}", "DELETE"))
    with open(os.path.join(ART, art), "rb") as f:
        blob = f.read()
    new = ok(call(f"v2/{images}", "POST", {"data": {
        "type": images, "attributes": {"fileName": art, "fileSize": len(blob)},
        "relationships": {"localization": {"data": {"type": loc_type, "id": loc_id}}}}}))["data"]
    for op in new["attributes"]["uploadOperations"]:
        part = blob[op["offset"]:op["offset"] + op["length"]]
        headers = {h["name"]: h["value"] for h in op["requestHeaders"]}
        urllib.request.urlopen(urllib.request.Request(
            op["url"], data=part, method=op["method"], headers=headers), timeout=60).close()
    ok(call(f"v2/{images}/{new['id']}", "PATCH",
            {"data": {"type": images, "id": new["id"], "attributes": {"uploaded": True}}}))
    return True


def main():
    detail = f"v1/gameCenterDetails/{detail_id()}"
    boards = {r["attributes"]["vendorIdentifier"]: r["id"]
              for r in ok(call(f"{detail}/gameCenterLeaderboardsV2?limit=50"))["data"]}
    for vid, (name, description, suffix, art) in BOARDS.items():
        loc = localization("gameCenterLeaderboards", boards[vid], "gameCenterLeaderboardVersions")
        text = set_text("gameCenterLeaderboardLocalizations", loc,
                        {"name": name, "description": description, "formatterSuffix": suffix})
        image = set_image("gameCenterLeaderboardImages", "gameCenterLeaderboardLocalizations", loc["id"], art)
        print(f"{vid}: text {'updated' if text else 'ok'}, image {'uploaded' if image else 'ok'}")

    achievements = {r["attributes"]["vendorIdentifier"]: r["id"]
                    for r in ok(call(f"{detail}/gameCenterAchievementsV2?limit=50"))["data"]}
    for vid, _, _, title, before, after in ACHIEVEMENTS:
        loc = localization("gameCenterAchievements", achievements[vid], "gameCenterAchievementVersions")
        text = set_text("gameCenterAchievementLocalizations", loc,
                        {"name": title, "beforeEarnedDescription": before, "afterEarnedDescription": after})
        image = set_image("gameCenterAchievementImages", "gameCenterAchievementLocalizations",
                          loc["id"], f"ach-{vid.rsplit('.', 1)[1]}.png")
        print(f"{vid}: text {'updated' if text else 'ok'}, image {'uploaded' if image else 'ok'}")


if __name__ == "__main__":
    main()
