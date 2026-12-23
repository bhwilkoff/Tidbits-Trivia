#!/usr/bin/env python3
"""Create the Classic Game Center challenge and the activity that deep-links it.

The challenge is built on the Classic leaderboard, so the scores the app already
submits count toward it. The activity on the same leaderboard is how Game Center
hands "Play" back to the app (GameCenterManager routes it into Classic).

Idempotent: anything already there is left alone. Nothing here submits for
review; new items go out with an app version.

    tools/with_asc.sh /usr/bin/python3 tools/gc_challenges.py [--dry-run]
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from asc import call  # noqa: E402

APP_ID = "6782202277"
LOCALE = "en-US"
LEADERBOARD = "tidbits.classic.high"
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
    board = find(f"{detail}/gameCenterLeaderboardsV2?limit=200", LEADERBOARD) or sys.exit(f"no leaderboard {LEADERBOARD}")
    challenge = find(f"{detail}/gameCenterChallenges?limit=200", CHALLENGE)
    activity = find(f"{detail}/gameCenterActivities?limit=200", ACTIVITY)
    print(f"challenge: {challenge or 'missing'}\nactivity:  {activity or 'missing'}")
    if "--dry-run" in sys.argv:
        return

    owner = ref("gameCenterDetails", gc)
    if not challenge:
        challenge = create("gameCenterChallenges",
                           {"referenceName": NAME, "vendorIdentifier": CHALLENGE,
                            "challengeType": "LEADERBOARD", "repeatable": True},
                           {"gameCenterDetail": owner, "leaderboardV2": ref("gameCenterLeaderboards", board)})
    localize("Challenge", challenge)

    if not activity:
        activity = create("gameCenterActivities",
                          {"referenceName": NAME, "vendorIdentifier": ACTIVITY, "playStyle": "ASYNCHRONOUS",
                           "minimumPlayersCount": 1, "maximumPlayersCount": 16},
                          {"gameCenterDetail": owner})
    localize("Activity", activity)
    linked = ok(call(f"v1/gameCenterActivities/{activity}?include=leaderboardsV2"))
    if not any(i["id"] == board for i in linked.get("included", [])):
        ok(call(f"v1/gameCenterActivities/{activity}/relationships/leaderboardsV2", "POST",
                {"data": [{"type": "gameCenterLeaderboards", "id": board}]}))
    print(f"ready: challenge {challenge}, activity {activity} on {LEADERBOARD}")


if __name__ == "__main__":
    main()
