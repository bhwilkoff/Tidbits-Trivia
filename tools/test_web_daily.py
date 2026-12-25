#!/usr/bin/env python3
"""A Daily across midnight, a reused match code, and a refused remote PIN, in the web app.

Firebase is replaced by an in-memory stand-in, so nothing reaches the real database.

    pip install playwright && playwright install chromium
    python3 tools/test_web_daily.py
"""
import datetime
import functools
import http.server
import os
import threading

from playwright.sync_api import expect, sync_playwright

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")

FAKE_APP = "export const initializeApp = () => ({});"
FAKE_AUTH = """
export const getAuth = () => ({ currentUser: { uid: 'me', isAnonymous: true, providerData: [] } });
export const setPersistence = async () => {};
export const browserLocalPersistence = {};
export const onAuthStateChanged = (a, cb) => { setTimeout(() => cb(a.currentUser)); return () => {}; };
export const signInAnonymously = async (a) => ({ user: a.currentUser });
"""
FAKE_DB = """
const tree = (window.__db ||= {}), subs = (window.__subs ||= new Set());
const parts = (p) => p.split('/').filter(Boolean);
const read = (p) => parts(p).reduce((n, k) => n?.[k], tree) ?? null;
const snap = (p) => { const v = read(p); return { val: () => structuredClone(v), exists: () => v !== null }; };
const write = (p, v) => {
  const k = parts(p), last = k.pop();
  let n = tree;
  for (const x of k) n = (n[x] ||= {});
  if (v === null) delete n[last]; else n[last] = structuredClone(v);
  subs.forEach((s) => s());
};
window.__write = write;
export const getDatabase = () => ({});
export const ref = (db, path) => ({ path });
export const get = async (r) => snap(r.path);
export const set = async (r, v) => write(r.path, v);
export const update = async (r, v) => Object.entries(v).forEach(([k, x]) => write(r.path + '/' + k, x));
export const remove = async (r) => write(r.path, null);
export const onValue = (r, cb) => {
  let seen;
  const fire = () => { const now = JSON.stringify(read(r.path)); if (now !== seen) { seen = now; cb(snap(r.path)); } };
  subs.add(fire); setTimeout(fire);
  return () => subs.delete(fire);
};
export const onDisconnect = () => ({ remove: async () => {}, cancel: async () => {} });
export const runTransaction = async (r, fn) => {
  const next = fn(structuredClone(read(r.path)));
  if (next !== undefined) write(r.path, next);
  return { committed: next !== undefined, snapshot: snap(r.path) };
};
export const serverTimestamp = () => Date.now();
"""


class Quiet(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *args):
        pass


def serve(body):
    return lambda route: route.fulfill(body=body, content_type="text/javascript",
                                       headers={"access-control-allow-origin": "*"})


def open_page(browser, base, when):
    page = browser.new_page(service_workers="block")
    page.route(lambda url: not url.startswith(base), lambda route: route.abort())
    for name, body in (("app", FAKE_APP), ("auth", FAKE_AUTH), ("database", FAKE_DB)):
        page.route(f"**/firebasejs/**/firebase-{name}.js", serve(body))
    page.add_init_script("localStorage.setItem('tidbits.onboarded', '1')")
    page.clock.install(time=when)
    page.goto(base + "/#/play")
    page.wait_for_selector("#app [data-mode], #app button")
    return page


def check_midnight(browser, base):
    page = open_page(browser, base, datetime.datetime(2027, 3, 2, 23, 58, 0))
    page.evaluate("""() => {
        localStorage.setItem('tidbits.streak', JSON.stringify({ current: 3, best: 3, lastDay: '2027-03-01' }));
    }""")
    page.evaluate("location.hash = '#/daily'")
    page.reload()
    page.wait_for_selector("[data-opt='0']")
    for i in range(7):
        page.locator("[data-opt='0']").click()
        if i == 0:
            page.clock.set_system_time(datetime.datetime(2027, 3, 3, 0, 1, 0))
        page.locator("[data-next]").click()
    page.wait_for_function("() => window.__db?.dailyBoard")
    got = page.evaluate("""() => ({
        results: Object.keys(JSON.parse(localStorage.getItem('tidbits.daily.results') || '{}')),
        streak: JSON.parse(localStorage.getItem('tidbits.streak')),
        board: Object.keys(window.__db.dailyBoard),
    })""")
    assert got["results"] == ["2027-03-02"], f"the Daily was filed under {got['results']}"
    assert got["board"] == ["2027-03-02"], f"the board row went to {got['board']}"
    assert (got["streak"]["current"], got["streak"]["lastDay"]) == (4, "2027-03-02"), got["streak"]
    page.close()


def check_reused_code(browser, base):
    page = open_page(browser, base, datetime.datetime(2027, 3, 2, 12, 0, 0))
    players = page.evaluate("""async () => {
        Math.random = () => 0;
        const { FirebaseNet } = await import('/js/firebase.js');
        await FirebaseNet.ensureUid();
        window.__write('rooms/AAAA/players/ghost', { name: 'Last week', score: 900 });
        const { roomId } = await FirebaseNet.quickMatch('Me');
        return [roomId, Object.keys(window.__db.rooms[roomId].players)];
    }""")
    assert players == ["AAAA", ["me"]], f"a new room on a used code lists {players}"
    page.close()


def check_refused_pin(browser, base):
    page = open_page(browser, base, datetime.datetime(2027, 3, 2, 12, 0, 0))
    page.evaluate("""async () => {
        const { FirebaseNet } = await import('/js/firebase.js');
        await FirebaseNet.ensureUid();
        window.__write('live/ABCD/meta', { host: 'host', createdAt: 1 });
    }""")
    page.goto(base + "/#/live")
    page.locator("#live-hostrmt").click()
    page.locator("#rmt-code").fill("ABCD")
    page.locator("#rmt-pin").fill("000000")
    page.locator("#rmt-go").click()
    page.locator("[data-rmt='reveal']").click()
    page.wait_for_function("() => window.__db.live.ABCD.control")
    page.evaluate("""() => window.__write('live/ABCD/remoteAck',
        { id: window.__db.live.ABCD.control.id, to: 'me', reason: 'pin' })""")
    expect(page.get_by_role("alert")).to_contain_text("The host refused that PIN.", timeout=5000)
    page.close()


def main():
    handler = functools.partial(Quiet, directory=ROOT)
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    base = f"http://127.0.0.1:{server.server_port}"
    failed = []
    with sync_playwright() as p:
        browser = p.chromium.launch()
        for check in (check_midnight, check_reused_code, check_refused_pin):
            try:
                check(browser, base)
                print("ok  ", check.__name__)
            except Exception as e:  # report every check, then fail
                print("FAIL", check.__name__, str(e).splitlines()[0:8])
                failed.append(check.__name__)
        browser.close()
    server.shutdown()
    raise SystemExit(1 if failed else 0)


if __name__ == "__main__":
    main()
