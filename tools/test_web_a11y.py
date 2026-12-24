#!/usr/bin/env python3
"""What a keyboard or screen-reader player, or one who is offline, gets from the web app.

    pip install playwright && playwright install chromium
    python3 tools/test_web_a11y.py
"""
import functools
import http.server
import os
import threading

from playwright.sync_api import expect, sync_playwright

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")


class Quiet(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *args):
        pass


def focused(page, selector):
    return page.evaluate("s => !!document.activeElement?.closest(s)", selector)


def check_queue(page):
    """Games finished while a save is in flight reach the cloud profile once each."""
    got = page.evaluate("""async () => {
        const { Identity } = await import('/js/identity.js');
        const { FirebaseNet } = await import('/js/firebase.js');
        const blank = () => ({ name: 'Ann', createdAt: 1, rating: { value: 1200, games: 0, provisional: true },
            streak: { current: 0, longest: 0, freezes: 0 },
            stats: { gamesPlayed: 0, questionsAnswered: 0, correct: 0, liveNights: 0 } });
        let cloud = blank(), release;
        const gate = new Promise((done) => { release = done; });
        FirebaseNet.transactProfile = async (key, change) => { await gate; cloud = change(cloud); return cloud; };
        localStorage.removeItem('tidbits.pending');
        Object.assign(Identity, { profile: blank(), profileId: 'u1', _loaded: true });
        for (let i = 0; i < 3; i++) Identity.recordGame(5, 7);
        release();
        for (let i = 0; i < 20 && localStorage.getItem('tidbits.pending') !== '[]'; i++) await new Promise((r) => setTimeout(r, 50));
        await new Promise((r) => setTimeout(r, 200));
        return [cloud.stats.gamesPlayed, Identity.profile.stats.gamesPlayed];
    }""")
    assert got == [3, 3], f"three games were counted as {got} (cloud, device)"


def check_delete(page):
    """The sign-in window opens from the tap itself; saying no afterward deletes nothing."""
    page.evaluate("""async () => {
        const { FirebaseNet } = await import('/js/firebase.js');
        window.steps = [];
        FirebaseNet.reauthenticate = async () => { window.steps.push('sign-in'); };
        FirebaseNet.removePath = async () => { window.steps.push('remove'); };
        FirebaseNet.deleteAuthUser = async () => { window.steps.push('delete'); return 'u2'; };
        window.confirm = () => { window.steps.push('confirm'); return false; };
    }""")
    page.goto(page.url.split("#")[0] + "#/profile")
    button = page.locator("[data-delete-account]")
    button.click()
    page.wait_for_timeout(200)
    assert page.evaluate("window.steps") == ["sign-in", "confirm"], page.evaluate("window.steps")
    expect(button).to_be_enabled()

    # A cancelled sign-in window deletes nothing, so it must not take Club away either.
    page.evaluate("""async () => {
        const { FirebaseNet } = await import('/js/firebase.js');
        const { Entitlement } = await import('/js/entitlement.js');
        window.alert = () => {};
        window.steps = [];
        FirebaseNet.reauthenticate = async () => { window.steps.push('sign-in'); throw new Error('closed'); };
        Entitlement._set(true);
    }""")
    page.locator("[data-delete-account]").click()
    page.wait_for_timeout(200)
    after = page.evaluate("[window.steps, localStorage.getItem('tidbits.entitlement.isClub')]")
    assert after == [["sign-in"], "1"], f"a cancelled deletion left {after}"


def main():
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), functools.partial(Quiet, directory=ROOT))
    threading.Thread(target=server.serve_forever, daemon=True).start()
    base = f"http://127.0.0.1:{server.server_port}/"
    with sync_playwright() as p:
        browser = p.chromium.launch()

        # No service worker and no Firebase: these checks are about this page alone.
        page = browser.new_page(service_workers="block")
        page.route("**/*gstatic.com/**", lambda r: r.abort())
        # The first-run walkthrough is a modal dialog: everything behind it is inert.
        page.add_init_script("localStorage.setItem('tidbits.onboarded', '1')")
        page.goto(base + "#/records")
        page.wait_for_load_state("networkidle")   # boot renders again once its data is in
        page.wait_for_selector("main")
        page.locator(".skip-link").focus()
        page.keyboard.press("Enter")
        assert page.evaluate("location.hash") == "#/records", "the skip link left the page"
        assert focused(page, "main"), "the skip link did not move focus to the content"

        page.goto(base + "#/play")
        page.wait_for_load_state("networkidle")
        page.locator("[data-quickplay]").press("Enter")
        first = page.locator("[data-opt='0']")
        first.wait_for()
        first.press("Enter")
        page.locator("[data-next]").wait_for()
        assert focused(page, "[data-next]"), "focus is lost after answering"
        said = page.locator("#sr-live")
        expect(said).to_contain_text("The answer is")
        page.keyboard.press("Enter")
        page.locator("[data-next]").wait_for(state="detached")
        assert focused(page, ".game"), "focus is lost on the next question"
        page.close()

        # The queue of finished games, and deleting an account, with Firebase stubbed out.
        page = browser.new_page(service_workers="block")
        page.route("**/*gstatic.com/**", lambda r: r.abort())
        page.add_init_script("localStorage.setItem('tidbits.onboarded', '1')")
        page.goto(base + "#/records")
        page.wait_for_load_state("networkidle")
        check_queue(page)
        check_delete(page)
        page.close()

        # A first visit, then offline: the whole import graph has to come from the cache.
        context = browser.new_context()
        page = context.new_page()
        page.goto(base)
        page.evaluate("navigator.serviceWorker.ready.then(() => true)")
        page.wait_for_selector("[data-quickplay]")
        context.set_offline(True)
        server.shutdown()
        server.server_close()
        page.reload()
        page.wait_for_selector("[data-quickplay]", timeout=15000)
        browser.close()
    print("web: skip link, keyboard play, announcements, and offline start work")


if __name__ == "__main__":
    main()
