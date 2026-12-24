#!/usr/bin/env python3
"""Submit named Game Center items to App Review, without an app version.

tools/asc_release.py submits only the app version, so Game Center items have to
go in a submission of their own (or be added here before an app's).

    tools/with_asc.sh /usr/bin/python3 tools/gc_submit.py <vendor id>... [--dry-run]
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from asc import call  # noqa: E402
from gc_achievements import APP_ID, detail_id  # noqa: E402

# kind -> (list, versions path, relationship on a review submission item)
KINDS = [
    ("gameCenterLeaderboardsV2", "v2/gameCenterLeaderboards", "gameCenterLeaderboardVersion"),
    ("gameCenterAchievementsV2", "v2/gameCenterAchievements", "gameCenterAchievementVersion"),
    ("gameCenterChallenges", "v1/gameCenterChallenges", "gameCenterChallengeVersion"),
    ("gameCenterActivities", "v1/gameCenterActivities", "gameCenterActivityVersion"),
]


def ok(response):
    if "_error" in response:
        sys.exit(f"{response['_error']}: {response['_detail'][:1500]}")
    return response


def main():
    wanted = [a for a in sys.argv[1:] if not a.startswith("--")]
    detail = f"v1/gameCenterDetails/{detail_id()}"
    found = {}
    for listing, path, relation in KINDS:
        for row in ok(call(f"{detail}/{listing}?limit=50"))["data"]:
            vid = row["attributes"].get("vendorIdentifier")
            if vid in wanted:
                version = ok(call(f"{path}/{row['id']}/versions"))["data"][0]
                found[vid] = (relation, version["id"], version["attributes"]["state"])
    missing = set(wanted) - set(found)
    if missing or not wanted:
        sys.exit(f"not found: {sorted(missing)}")
    for vid, (_, _, state) in found.items():
        print(f"{vid}: {state}")
    if "--dry-run" in sys.argv:
        return

    open_states = {"READY_FOR_REVIEW", "WAITING_FOR_REVIEW", "IN_REVIEW", "UNRESOLVED_ISSUES"}
    existing = ok(call(f"v1/reviewSubmissions?filter[app]={APP_ID}&filter[platform]=IOS&limit=50"))["data"]
    open_ones = [s for s in existing if s["attributes"].get("state") in open_states]
    draft, have = None, set()
    if open_ones:
        if open_ones[0]["attributes"]["state"] != "READY_FOR_REVIEW":
            sys.exit(f"an iOS submission is already {open_ones[0]['attributes']['state']}; leaving it alone")
        draft = open_ones[0]["id"]
        include = ",".join(k[2] for k in KINDS) + ",appStoreVersion"
        for item in ok(call(f"v1/reviewSubmissions/{draft}/items?limit=50&include={include}"))["data"]:
            for name, value in item.get("relationships", {}).items():
                if value.get("data"):
                    if name == "appStoreVersion":
                        sys.exit("the open draft holds an app version; leaving it alone")
                    have.add(value["data"]["id"])
    sub = draft or ok(call("v1/reviewSubmissions", "POST", {"data": {
        "type": "reviewSubmissions", "attributes": {"platform": "IOS"},
        "relationships": {"app": {"data": {"type": "apps", "id": APP_ID}}}}}))["data"]["id"]
    for vid, (relation, version, _) in found.items():
        if version in have:
            continue
        ok(call("v1/reviewSubmissionItems", "POST", {"data": {
            "type": "reviewSubmissionItems",
            "relationships": {
                "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sub}},
                relation: {"data": {"type": relation + "s", "id": version}}}}}))
    done = call(f"v1/reviewSubmissions/{sub}", "PATCH", {"data": {
        "type": "reviewSubmissions", "id": sub, "attributes": {"submitted": True}}})
    if "FIRST_OF_TYPE_MUST_ATTACH_VERSION" in done.get("_detail", ""):
        # An app's first achievements cannot go alone. asc_release.py reuses this
        # draft, so the next iOS ship adds the version and sends everything.
        print(f"LEFT IN DRAFT {sub}: it goes to review with the next app version")
        return
    ok(done)
    print(f"SUBMITTED {len(found)} item(s), submission {sub}")


if __name__ == "__main__":
    main()
