// Appearance (DARK-MODE-DESIGN §7, §8.1): System / Light / Dark, default System.
// A classic script loaded synchronously in <head>, so <html data-theme> is set
// before the first paint and a dark-mode reader never sees a cream flash.
// Same key as the Apple apps ("tidbits.appearance").
(function () {
  var KEY = 'tidbits.appearance';
  var COLORS = { light: '#FBF3E4', dark: '#2A2521' };
  var root = document.documentElement;
  var mq = window.matchMedia ? window.matchMedia('(prefers-color-scheme: dark)') : null;

  function choice() {
    var v = null;
    try { v = localStorage.getItem(KEY); } catch (e) { /* storage blocked: System */ }
    // ?appearance=dark|light forces it for one page load (verification hook,
    // the web twin of `-tidbits.appearance dark`); never stored.
    var q = /[?&]appearance=(light|dark|system)\b/.exec(location.search);
    if (q) v = q[1];
    return v === 'light' || v === 'dark' ? v : 'system';
  }
  function resolved(c) { return c === 'system' ? (mq && mq.matches ? 'dark' : 'light') : c; }

  function apply() {
    var c = choice(), t = resolved(c);
    root.setAttribute('data-theme', t);
    root.setAttribute('data-appearance', c);
    // The browser chrome follows the page. With System, the two media-scoped metas
    // already say the right thing; with an override both must name the override.
    var metas = document.querySelectorAll('meta[name="theme-color"]');
    for (var i = 0; i < metas.length; i++) {
      var m = metas[i].getAttribute('media') || '';
      var forScheme = /dark/.test(m) ? 'dark' : /light/.test(m) ? 'light' : t;
      metas[i].setAttribute('content', COLORS[c === 'system' ? forScheme : t]);
    }
  }

  apply();
  if (mq) {
    var onChange = function () { if (choice() === 'system') apply(); };
    if (mq.addEventListener) mq.addEventListener('change', onChange); else if (mq.addListener) mq.addListener(onChange);
  }
  window.addEventListener('storage', function (e) { if (e.key === KEY) apply(); });

  window.TidbitsTheme = {
    choice: choice,
    resolved: function () { return resolved(choice()); },
    set: function (c) {
      try { if (c === 'system') localStorage.removeItem(KEY); else localStorage.setItem(KEY, c); } catch (e) { /* ignore */ }
      apply();
    },
  };
})();
