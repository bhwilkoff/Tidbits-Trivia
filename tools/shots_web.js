// What a picture of the web app starts from (tools/shots.json). Storage is emptied by the capture engine before this runs.
// A returning player by default: the first-visit walkthrough is a dialog of its own. `?shot=` names the made-up
// history a screen needs: `new` (first visit), `played` (games and today's Daily done), `marathon` (a run half played).
(() => {
  const shot = new URLSearchParams(location.search).get('shot') || '';
  const put = (k, v) => localStorage.setItem(k, typeof v === 'string' ? v : JSON.stringify(v));
  if (shot === 'new') return;
  put('tidbits.onboarded', '1');
  if (!shot) return;
  const now = Date.now();
  const day = (ago) => {
    const d = new Date(now - ago * 86400000);
    return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
  };
  const answers = [
    { qid: 'made-1', prompt: 'Which planet has the shortest day?', answer: 'Jupiter', cat: 'science', correct: true },
    { qid: 'made-2', prompt: 'Which river runs through Vienna?', answer: 'The Danube', cat: 'geography', correct: true },
    { qid: 'made-3', prompt: 'Who wrote the novel Middlemarch?', answer: 'George Eliot', cat: 'arts', correct: false },
  ];
  const game = (mode, cat, score, ago) => ({ mode, categoryID: cat, score, correct: 2, total: 3, maxStreak: 2, date: day(ago), at: now - ago * 86400000, answers });
  put('tidbits.records', [game('classic', 'mixed', 1240, 0), game('survival', 'history', 860, 1), game('classic', 'science', 990, 3), game('stake', 'arts', 14, 5)]);
  put('tidbits.streak', { current: 3, best: 9, lastDay: day(0) });
  put('tidbits.daily.results', { [day(0)]: 5, [day(1)]: 6 });
  if (shot === 'marathon') {
    put('tidbitsClubDebug', '1');
    const ids = Array.from({ length: 200 }, (_, i) => `made-${i}`);
    put('tidbits.marathonRun', { seed: 'made', ids, currentIndex: 42, results: [], startedAt: now - 86400000, lastPlayedAt: now - 3600000 });
  }
})();
