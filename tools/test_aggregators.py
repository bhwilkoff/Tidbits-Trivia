#!/usr/bin/env python3
"""One planted row must not stop the hourly boards, or push the real days off them.

    python3 tools/test_aggregators.py
"""
import datetime
import json
import os
import subprocess
import sys
import tempfile
from unittest import mock

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import aggregate_leaderboard as L  # noqa: E402

GOOD = {"name": "Ann", "score": 100, "correct": 1, "marks": "1000000"}


def daily():
    today = datetime.datetime.now(datetime.timezone.utc).date()
    day = lambda n: (today + datetime.timedelta(days=n)).isoformat()
    rows = {"ok": GOOD, "text": {**GOOD, "score": "x"}, "huge": {**GOOD, "score": 10 ** 9},
            "num": {**GOOD, "name": 7}, "none": {**GOOD, "correct": None}}
    data = {day(0): rows, day(1): {"u": GOOD}, "zzzz": {"u": GOOD}}
    data.update({day(n): {"u": GOOD} for n in range(30, 35)})
    with tempfile.TemporaryDirectory() as tmp:
        src = os.path.join(tmp, "in.json")
        with open(src, "w") as f:
            json.dump(data, f)
        subprocess.run([sys.executable, os.path.join(HERE, "aggregate_dailyboard.py"),
                        "--input", src, "--out", tmp], check=True, stdout=subprocess.DEVNULL)
        with open(os.path.join(tmp, "index.json")) as f:
            index = json.load(f)
        assert index == {"latest": day(1), "days": [day(0), day(1)]}, index
        with open(os.path.join(tmp, f"{day(0)}.json")) as f:
            board = json.load(f)
        assert board["n"] == 1 and board["top"][0]["name"] == "Ann", board


def leaderboard():
    data = {"2027-q1": {"pub": {"ok": {"name": "Ann", "score": 5, "nights": 1},
                                "bad": {"name": "B", "score": "x"}, "mixed": {"name": 3, "score": 5}},
                        "../../x": {"ok": {"name": "Ann", "score": 5}}}}
    with tempfile.TemporaryDirectory() as tmp:
        with mock.patch.object(L, "fetch_standings", lambda: data), mock.patch.object(L, "OUT", tmp):
            L.main()
        with open(os.path.join(tmp, "2027-q1", "_overall.json")) as f:
            assert [r["uid"] for r in json.load(f)] == ["ok"]
        with open(os.path.join(tmp, "index.json")) as f:
            assert json.load(f) == {"2027-q1": ["pub"]}


if __name__ == "__main__":
    daily()
    leaderboard()
    print("aggregators: malformed rows are skipped and future days are ignored")
