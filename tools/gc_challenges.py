#!/usr/bin/env python3
"""Create the Classic Game Center challenge and the activity that deep-links it.

The challenge is built on a Classic leaderboard that resets every week: Apple
offers no duration, and so no way to send, for a repeatable challenge on a board
that never resets. The activity on the same leaderboard is how Game Center
hands "Play" back to the app (GameCenterManager routes it into Classic).

Idempotent: anything already there is left alone. Nothing here submits for
review; new items go out with an app version.

    tools/with_asc.sh /usr/bin/python3 tools/gc_challenges.py [--dry-run]
"""
import os
import sys
from datetime import datetime, timedelta, timezone

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from asc import call  # noqa: E402

APP_ID = "6782202277"
LOCALE = "en-US"
LEADERBOARD = "tidbits.classic.weekly"   # GameCenterManager.Leaderboard.classicWeekly
CHALLENGE = "tidbits.challenge.classic"
ACTIVITY = "tidbits.activity.classic"   # matches GameCenterManager.Activity.classic
NAME, DESCRIPTION = "Classic", "Ten questions. Speed counts."   # GameMode.classic's own copy


def ok(response):
    if "_error" in response:
        sys.exit(f"{response['_error']}: {response['_detail'][:600]}")
    return response


def ref(kind, ident):
    return {"data": {"type": kind, "id": ident}}


def create(kind, attributes, relationships):
    data = {"type": kind, "relationships": relationships}
    if attributes:
        data["attributes"] = attributes
    return ok(call(f"v1/{kind}", "POST", {"data": data}))["data"]["id"]


def find(path, vendor_id=None):
    rows = ok(call(path))["data"]
    for row in rows:
        if vendor_id is None or row["attributes"].get("vendorIdentifier") == vendor_id:
            return row["id"]
    return None


def weekly_board(gc, detail):
    """The leaderboard that resets every week, with its version and en-US name."""
    board = find(f"{detail}/gameCenterLeaderboardsV2?limit=200", LEADERBOARD)
    if not board:
        # Apple wants a future start. It sets the weekday and time of every reset.
        start = (datetime.now(timezone.utc) + timedelta(minutes=10)).strftime("%Y-%m-%dT%H:%M:00Z")
        board = ok(call("v2/gameCenterLeaderboards", "POST", {"data": {
            "type": "gameCenterLeaderboards",
            "attributes": {"referenceName": "Classic This Week", "vendorIdentifier": LEADERBOARD,
                           "defaultFormatter": "INTEGER", "submissionType": "BEST_SCORE",
                           "scoreSortType": "DESC", "recurrenceStartDate": start,
                           "recurrenceDuration": "PT168H", "recurrenceRule": "FREQ=DAILY;INTERVAL=7"},
            # The API wants the first version made in the same request.
            "relationships": {"gameCenterDetail": ref("gameCenterDetails", gc),
                              "versions": {"data": [{"type": "gameCenterLeaderboardVersions", "id": "${version}"}]}}},
            "included": [{"type": "gameCenterLeaderboardVersions", "id": "${version}"}]}))["data"]["id"]
    version = find(f"v2/gameCenterLeaderboards/{board}/versions") or ok(call(
        "v2/gameCenterLeaderboardVersions", "POST", {"data": {
            "type": "gameCenterLeaderboardVersions",
            "relationships": {"leaderboard": ref("gameCenterLeaderboards", board)}}}))["data"]["id"]
    if not find(f"v2/gameCenterLeaderboardVersions/{version}/localizations"):
        ok(call("v2/gameCenterLeaderboardLocalizations", "POST", {"data": {
            "type": "gameCenterLeaderboardLocalizations",
            "attributes": {"locale": LOCALE, "name": "Classic This Week"},
            "relationships": {"version": ref("gameCenterLeaderboardVersions", version)}}}))
    return board


def localize(kind, ident):
    """Give the item one version and one en-US localization on it."""
    plural, singular = ("gameCenterChallenges", "challenge") if kind == "Challenge" else ("gameCenterActivities", "activity")
    versions, localizations = f"gameCenter{kind}Versions", f"gameCenter{kind}Localizations"
    version = find(f"v1/{plural}/{ident}/versions") or create(versions, None, {singular: ref(plural, ident)})
    if not find(f"v1/{versions}/{version}/localizations"):
        create(localizations, {"locale": LOCALE, "name": NAME, "description": DESCRIPTION},
               {"version": ref(versions, version)})


def main():
    gc = ok(call(f"v1/apps/{APP_ID}/gameCenterDetail"))["data"]["id"]
    detail = f"v1/gameCenterDetails/{gc}"
    board = find(f"{detail}/gameCenterLeaderboardsV2?limit=200", LEADERBOARD)
    challenge = find(f"{detail}/gameCenterChallenges?limit=200", CHALLENGE)
    activity = find(f"{detail}/gameCenterActivities?limit=200", ACTIVITY)
    print(f"challenge: {challenge or 'missing'}\nactivity:  {activity or 'missing'}\nboard:     {board or 'missing'}")
    if "--dry-run" in sys.argv:
        return

    board = weekly_board(gc, detail)
    owner = ref("gameCenterDetails", gc)
    if not challenge:
        challenge = create("gameCenterChallenges",
                           {"referenceName": NAME, "vendorIdentifier": CHALLENGE,
                            "challengeType": "LEADERBOARD", "repeatable": True},
                           {"gameCenterDetail": owner, "leaderboardV2": ref("gameCenterLeaderboards", board)})
    # App Store Connect accepts the leaderboard on create and drops it, so set it
    # through the link itself and read it back.
    ok(call(f"v1/gameCenterChallenges/{challenge}/relationships/leaderboardV2", "PATCH",
            ref("gameCenterLeaderboards", board)))
    got = ok(call(f"v1/gameCenterChallenges/{challenge}?include=leaderboardV2")).get("included", [])
    if [i["id"] for i in got] != [board]:
        sys.exit("the challenge has no leaderboard after linking it")
    localize("Challenge", challenge)

    if not activity:
        activity = create("gameCenterActivities",
                          {"referenceName": NAME, "vendorIdentifier": ACTIVITY, "playStyle": "ASYNCHRONOUS",
                           "minimumPlayersCount": 1, "maximumPlayersCount": 16},
                          {"gameCenterDetail": owner})
    localize("Activity", activity)
    linked = ok(call(f"v1/gameCenterActivities/{activity}?include=leaderboardsV2"))
    others = [{"type": i["type"], "id": i["id"]} for i in linked.get("included", []) if i["id"] != board]
    path = f"v1/gameCenterActivities/{activity}/relationships/leaderboardsV2"
    if others:
        ok(call(path, "DELETE", {"data": others}))
    if not any(i["id"] == board for i in linked.get("included", [])):
        ok(call(path, "POST", {"data": [{"type": "gameCenterLeaderboards", "id": board}]}))
    print(f"ready: challenge {challenge}, activity {activity} on {LEADERBOARD}")


if __name__ == "__main__":
    main()
