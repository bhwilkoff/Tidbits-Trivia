// Run with claude-in-chrome javascript_tool on the Gmail tab whose compose
// window holds the draft. Set MARKER to a distinctive phrase from the draft's
// first lines so the right compose box is edited.
const MARKER = 'REPLACE WITH A PHRASE FROM THE DRAFT';
const boxes = [...document.querySelectorAll('div[contenteditable="true"][role="textbox"]')];
const ed = boxes.find(e => e.innerText.includes(MARKER));
if (!ed) {
  'Compose box not found. Open boxes: ' + boxes.length + '. Is the draft open and the marker right?';
} else {
  const fixed = [];
  // Only the owner's own text: stop at the quoted original (gmail_quote / gmail_extra).
  const quoted = ed.querySelector('.gmail_quote, .gmail_extra');
  ed.querySelectorAll('a').forEach(a => {
    if (quoted && quoted.contains(a)) return;
    const h = a.getAttribute('href') || '';
    if (h.startsWith('https://www.google.com/url?') || h.startsWith('http://www.google.com/url?')) {
      const real = new URL(h).searchParams.get('q');
      if (real) {
        a.setAttribute('href', real);
        a.removeAttribute('data-saferedirecturl');
        fixed.push(real);
      }
    }
  });
  ed.dispatchEvent(new Event('input', { bubbles: true }));
  const left = [...ed.querySelectorAll('a')]
    .filter(a => !(quoted && quoted.contains(a)))
    .map(a => a.getAttribute('href'));
  JSON.stringify({ fixed, hrefsNow: left });
}
