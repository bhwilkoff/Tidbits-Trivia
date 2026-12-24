#!/usr/bin/env python3
"""Set "What's new" on the pending Microsoft Store submission, then commit it.

`msstore publish` uploads a package but leaves the previous version's text, so
the workflow publishes a draft (-nc) and this finishes it. Credentials come from
the environment (CI secrets). Partner Center's submission API:
https://learn.microsoft.com/windows/uwp/monetize/manage-app-submissions
"""
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

API = "https://manage.devcenter.microsoft.com/v1.0/my/applications/"


def send(url, method="GET", body=None, headers=None, form=None):
    data = urllib.parse.urlencode(form).encode() if form else None
    if body is not None:
        data = json.dumps(body).encode()
    if method == "POST" and data is None:
        data = b""
    req = urllib.request.Request(url, data=data, method=method, headers=headers or {})
    try:
        with urllib.request.urlopen(req, timeout=120) as r:
            raw = r.read()
    except urllib.error.HTTPError as e:
        sys.exit(f"::error::{method} {url.split('/my/')[-1]} -> {e.code} {e.read().decode()[:600]}")
    return json.loads(raw) if raw else {}


def main():
    env = os.environ
    notes = env["RELEASE_NOTES"].strip()
    if not notes:
        sys.exit("::error::RELEASE_NOTES is empty")
    token = send(f"https://login.microsoftonline.com/{env['TENANT']}/oauth2/token", "POST", form={
        "grant_type": "client_credentials", "client_id": env["CLIENT"],
        "client_secret": env["SECRET"], "resource": "https://manage.devcenter.microsoft.com"})
    head = {"Authorization": f"Bearer {token['access_token']}", "Content-Type": "application/json"}
    app = API + env["PRODUCT"]
    pending = send(app, headers=head).get("pendingApplicationSubmission")
    if not pending:
        sys.exit("::error::no pending submission to finish")
    url = f"{app}/submissions/{pending['id']}"
    sub = send(url, headers=head)
    for listing in sub["listings"].values():
        listing["baseListing"]["releaseNotes"] = notes
    send(url, "PUT", body=sub, headers=head)
    print(f"set What's new on {sorted(sub['listings'])}")
    send(url + "/commit", "POST", headers=head)
    for _ in range(40):
        status = send(url + "/status", headers=head)
        if status.get("status") != "CommitStarted":
            break
        time.sleep(15)
    print("status:", status.get("status"))
    if "Failed" in status.get("status", "") or status.get("status") == "CommitStarted":
        sys.exit(f"::error::commit did not finish: {json.dumps(status.get('statusDetails'))[:800]}")


if __name__ == "__main__":
    main()
