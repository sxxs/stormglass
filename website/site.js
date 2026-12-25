// The keys on the page behave like the shortcut of the app: hold to look, tap to keep open.
const slot = document.getElementById('slot'), keys = document.getElementById('keys'), note = document.getElementById('try');
const HOLD = 300;
const still = matchMedia('(prefers-reduced-motion: reduce)').matches;
// Where the lamp points: the middle of the panel.
const storm = sea(document.getElementById('sea'), { storm: 1, dawn: 0, moving: !still, lampAt(w, h) {
  const box = slot.getBoundingClientRect(), all = document.getElementById('sea').getBoundingClientRect();
  return [((box.left + box.width / 2 - all.left) * 2 - w) / h, (h - (box.top + box.height / 2 - all.top) * 2) / h];
}, view(w, h) {
  if (w > 820) return [0, 0, 1];
  // The middle of the free space above the panel.
  const free = slot.getBoundingClientRect().top - document.getElementById('sea').getBoundingClientRect().top - 150;
  return [0, 1 - free * 2 / h, .66 * h / w];
} });
const others = [sea(document.getElementById('rows'), { storm: 1, dawn: 2, moving: !still }), sea(document.getElementById('calm'), { storm: .1, dawn: 1, moving: !still, view(w, h) {
  // The canvas reaches up into the section before; the picture is measured in its own section.
  const zoom = h / document.getElementById('get').clientHeight;
  return [0, 1 / zoom - 1, zoom];
} })];
const pause = document.getElementById('pause');
if (storm && !still) {
  let moving = true;
  const labels = [pause.dataset.play, pause.textContent];
  pause.hidden = false;
  pause.addEventListener('click', () => { moving = !moving; for (const water of [storm, ...others]) water?.play(moving); pause.textContent = labels[+moving]; });
}
let open = true, untouched = true, pressedAt = 0, closing = false, settle;

function show(on) {
  open = on;
  slot.classList.toggle('gone', !on);
  storm?.light(on, still);
  slot.classList.remove('measuring');
  clearTimeout(settle);
  if (!on) return;
  void slot.offsetWidth; // restarts the line at the bottom
  slot.classList.add('measuring');
  settle = setTimeout(() => slot.classList.remove('measuring'), 2000);
}
function press() {
  if (pressedAt) return;
  pressedAt = performance.now();
  closing = open && !untouched;
  untouched = false;
  keys.classList.add('down');
  show(!closing);
  note.textContent = closing ? note.dataset.gone : note.dataset.hold;
}
function release() {
  if (!pressedAt) return;
  const held = performance.now() - pressedAt;
  pressedAt = 0;
  keys.classList.remove('down');
  if (closing) return;
  if (held >= HOLD) { show(false); note.textContent = note.dataset.gone; } else note.textContent = note.dataset.open;
}

keys.addEventListener('pointerdown', e => { if (e.button === 0) { keys.setPointerCapture(e.pointerId); press(); } });
for (const type of ['pointerup', 'pointercancel']) keys.addEventListener(type, release);
keys.addEventListener('contextmenu', e => e.preventDefault());
keys.addEventListener('keydown', e => { if (e.key === ' ' || e.key === 'Enter') { e.preventDefault(); press(); } });
keys.addEventListener('keyup', e => { if (e.key === ' ' || e.key === 'Enter') release(); });
keys.addEventListener('blur', release);
addEventListener('keydown', e => {
  if (e.ctrlKey && e.altKey && e.metaKey && (e.code === 'KeyM' || e.key.toLowerCase() === 'm')) { e.preventDefault(); press(); }
});
// Browsers do not report the release of a letter while ⌘ is down, so the first modifier let go ends it.
addEventListener('keyup', e => { if (['Control', 'Alt', 'Meta'].includes(e.key)) release(); });
addEventListener('blur', release);

const form = document.getElementById('lookup'), field = document.getElementById('q');
const list = document.getElementById('results'), count = document.getElementById('count'), start = [...list.children];
const cell = (tag, text) => Object.assign(document.createElement(tag), { textContent: text });
function lookUp() {
  const words = field.value.toLowerCase().split(/\s+/).filter(Boolean);
  if (!words.length) { list.replaceChildren(...start); count.textContent = ''; return; }
  const rank = s => s[0].toLowerCase().startsWith(words[0]) ? 0 : s[0].toLowerCase().includes(words[0]) ? 1 : s[1].toLowerCase().includes(words[0]) ? 2 : 3;
  const found = SERVICES.filter(s => words.every(w => s.join(' ').toLowerCase().includes(w))).sort((a, b) => rank(a) - rank(b));
  list.replaceChildren(...found.map(([name, title, purpose, trigger]) => {
    const li = document.createElement('li'), what = cell('span', purpose);
    if (trigger) what.append(cell('em', list.dataset.often + trigger));
    li.append(cell('code', name), cell('strong', title), what);
    return li;
  }));
  count.textContent = !found.length ? count.dataset.none : found.length === 1 ? count.dataset.one : count.dataset.many.replace('{n}', found.length);
}
form.hidden = false;
form.addEventListener('submit', e => e.preventDefault());
field.addEventListener('input', lookUp);
