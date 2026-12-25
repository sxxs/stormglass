// Builds the website into dist.noindex/site: node website/build.mjs
import { cp, mkdir, readFile, rm, stat, writeFile } from 'node:fs/promises';
import { execFileSync } from 'node:child_process';
import { texts } from './texts.mjs';
import { legal } from './legal.mjs';

const root = new URL('..', import.meta.url).pathname, here = root + 'website/', out = root + 'dist.noindex/site/';
const site = 'https://getstormglass.com/';
const esc = s => String(s).replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]);

// The same list the app uses.
const swift = await readFile(root + 'Sources/SamplerCore/SystemServices.swift', 'utf8');
const services = [...swift.matchAll(/"([^"]+)": Entry\(\s*title: "([^"]+)",\s*purpose: "([^"]+)",\s*trigger: (?:"([^"]+)"|nil)\)/g)]
  .map(([, name, title, purpose, trigger]) => [name, title, purpose, trigger || '']);
if (services.length < 250) throw new Error('SystemServices.swift has changed its form, found only ' + services.length);

const icons = {
  CPU: '<rect x="6" y="6" width="12" height="12" rx="2"/><rect x="9.5" y="9.5" width="5" height="5"/><path d="M9 3v3M12 3v3M15 3v3M9 18v3M12 18v3M15 18v3M3 9h3M3 12h3M3 15h3M18 9h3M18 12h3M18 15h3"/>',
  GPU: '<path d="M12 3l8 4.5v9L12 21l-8-4.500v-9zM4 7.500l8 4.500 8-4.500M12 12v9"/>',
  Memory: '<rect x="3" y="7" width="18" height="10" rx="2"/><path d="M6.500 4.500V7M10 4.500V7M14 4.500V7M17.500 4.500V7M6.500 17v2.500M10 17v2.500M14 17v2.500M17.500 17v2.500"/>',
  Disk: '<path d="M6 6h12l3 8v3a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-3zM3 14h18M17 16.700h.01M14 16.700h.01"/>',
  Network: '<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3c3 3 3.500 6 3.500 9s-.5 6-3.500 9c-3-3-3.500-6-3.500-9S9 6 12 3z"/>',
  Power: '<path d="M13 3L5 13.500h6L10 21l8-10.500h-6z"/>',
  stuck: '<path d="M7 3h10M7 21h10M8 3c0 5 8 5 8 9s-8 4-8 9M16 3c0 5-8 5-8 9s8 4 8 9"/>',
};
const icon = name => `<svg viewBox="0 0 24 24" aria-hidden="true">${icons[name]}</svg>`;

/** The app's panel. Rows: metric, total, lit segments, app, detail, hot, hint, others. */
function panel(rows, { label, stuck, expanded } = {}) {
  const row = ([metric, total, lit, app, detail, hot, hint, others]) => `<li${hot ? ' class="hot"' : ''}><span class="badge">${icon(metric)}</span>
<span class="gauge"><span class="figures"><span>${metric}</span><b>${total}</b></span><span class="meter" aria-hidden="true">${'<i class="on"></i>'.repeat(lit)}${'<i></i>'.repeat(8 - lit)}</span>${expanded && hint ? `<small>${hint}</small>` : ''}</span>
<span class="who"><strong>${app}</strong><span>${detail || '&nbsp;'}</span>${expanded && others ? others.map(([a, v]) => `<small><b>${a}</b> ${v}</small>`).join('') : ''}</span></li>`;
  return `<ul class="panel${expanded ? ' expanded' : ''}" lang="en" aria-label="${esc(label)}">${rows.map(row).join('')}${stuck ? `<li class="hot"><span class="badge">${icon('stuck')}</span><span class="gauge"><b>Not responding</b><span>for 23 s</span></span><span class="who"><strong>Preview</strong><span>⌥⌘Esc to force quit</span></span></li>` : ''}</ul>`;
}

const busy = [
  ['CPU', '87%', 7, 'ffmpeg', '9.6 cores · Terminal', true], ['GPU', '31%', 4, 'Screen drawing', '18% · likely Safari'],
  ['Memory', '21.4 GB', 3, 'Safari', '5.2 GB'], ['Disk', '212 MB/s', 6, 'ffmpeg', '188 MB/s · Terminal'],
  ['Network', '4.2 MB/s', 5, 'Photos', '3.8 MB/s'], ['Power', '46 W', 5, 'ffmpeg', '≈ 24 W · Terminal'],
];
const update = [
  ['CPU', '44%', 5, 'Spotlight index', '3.1 cores · mds_stores', false, 'Often: Many new or changed files, or after a macOS update', [['Photo analysis', '1.2 cores'], ['macOS kernel', '0.4 cores']]],
  ['GPU', '12%', 2, 'Photo analysis', '9% · photoanalysisd', false, 'Often: New photos, usually while the Mac is idle', [['Screen drawing', '3%']]],
  ['Disk', '38 MB/s', 5, 'Spotlight index', '31 MB/s · mds_stores', false, 'Often: Many new or changed files, or after a macOS update', [['Photo analysis', '6.0 MB/s']]],
];
const calm = [
  ['CPU', '5%', 1, 'Safari', '0.3 cores'], ['GPU', '4%', 1, 'Safari', '3%'], ['Memory', '14.2 GB', 2, 'Safari', '3.6 GB'],
  ['Disk', '0 KB/s', 0, 'Idle', ''], ['Network', '40 KB/s', 1, 'Music', '30 KB/s'], ['Power', '8.0 W', 2, 'Safari', '≈ 0.6 W'],
];

const shell = (t, { title, description, path, body, scripts = '', cls = '', head = '' }) => `<!DOCTYPE html>
<html lang="${t.lang}">
<head>
<meta charset="utf-8">
<title>${title}</title>
<meta name="description" content="${esc(description)}">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="color-scheme" content="only light">
${head}<link rel="icon" href="${path}icon.png" type="image/png">
<link rel="preload" href="${path}fonts/jost-latin.woff2" as="font" type="font/woff2" crossorigin>
<link rel="stylesheet" href="${path}site.css">
</head>
<body${cls && ` class="${cls}"`}>
${body}
${scripts}
</body>
</html>
`;

// The download works as soon as the notarized file of this version lies in dist.noindex/release-<version>/.
const version = execFileSync('plutil', ['-extract', 'CFBundleShortVersionString', 'raw', root + 'Resources/Info.plist'], { encoding: 'utf8' }).trim();
const zip = `Stormglass-${version}.zip`, zipFile = `${root}dist.noindex/release-${version}/${zip}`;
const size = await stat(zipFile).then(s => s.size, () => 0);
const button = (t, path) => size ? `<a class="download" href="${path}${zip}" download>${t.download}<span>${version} · ${(size / 1e6).toLocaleString(t.lang, { maximumFractionDigits: 1 })} MB</span></a>` : `<button class="download" type="button" disabled>${t.download}<span>${t.notYet}</span></button>`;

function home(t) {
  const path = t.lang === 'de' ? '../' : '';
  const first = ['mds_stores', 'WindowServer', 'lsd', 'photoanalysisd', 'cloudd', 'trustd'].map(n => services.find(s => s[0] === n)).filter(Boolean);
  return shell(t, { title: t.title, description: t.description, path, head: `<link rel="canonical" href="${site}${t.lang === 'de' ? 'de/' : ''}">
<link rel="alternate" hreflang="en" href="${site}">
<link rel="alternate" hreflang="de" href="${site}de/">
`, scripts: `<script src="${path}services.js" defer></script>\n<script src="${path}sea.js" defer></script>\n<script src="${path}site.js" defer></script>`, body: `
<a class="skip" href="#main">${t.skip}</a>
<header><a class="name" href="index.html"><img src="${path}icon.png" alt="" width="36" height="36">Stormglass</a>
<nav aria-label="${t.navLabel}">${t.nav.map(([h, l]) => `<a href="${h}">${l}</a>`).join('')}<a href="${t.lang === 'de' ? '../index.html' : 'de/index.html'}" lang="${t.other.lang}" hreflang="${t.other.lang}">${t.other.label}</a></nav></header>
<main id="main">
<section class="hero"><canvas id="sea" aria-hidden="true"></canvas>
<div class="low"><div class="slot" id="slot">${panel(busy, { label: t.panelLabel })}</div>
<button class="keys" id="keys" type="button" aria-label="${esc(t.keysLabel)}"><kbd>⌃</kbd><kbd>⌥</kbd><kbd>⌘</kbd><kbd>M</kbd></button>
<p class="try" id="try" role="status" data-hold="${esc(t.tryHold)}" data-gone="${esc(t.tryGone)}" data-open="${esc(t.tryOpen)}">${t.try}</p></div>
<div class="words"><h1>${t.h1}</h1><p>${t.lead}</p>${button(t, path)}<p class="needs">${t.needs}</p></div>
<button class="pause" id="pause" type="button" hidden data-play="${esc(t.play)}">${t.pause}</button>
</section>
<section class="situations" id="situations"><div class="why"><h2>${t.why.title}</h2><p class="intro">${t.why.text}</p></div><h2>${t.situations.title}</h2><p class="intro">${t.situations.intro}</p>
<div class="map">${t.situations.items.map((s, i) => `<article>${panel([update, calm, calm][i].slice(0, i === 1 ? 3 : 6), { label: s.panel, stuck: i === 1, expanded: i === 0 })}<h3>${s.title}</h3><p>${s.text}</p></article>`).join('')}</div>
<canvas id="rows" aria-hidden="true"></canvas></section>
<section class="names" id="names"><h2>${t.names.title}</h2><p class="intro">${t.names.intro.replace('{n}', services.length)}</p>
<form role="search" id="lookup" hidden><label for="q">${t.names.label}</label><input id="q" type="search" autocomplete="off" autocapitalize="off" spellcheck="false" placeholder="bluetoothd"></form>
<p class="count" id="count" role="status" data-one="${esc(t.names.one)}" data-many="${esc(t.names.many)}" data-none="${esc(t.names.none)}"></p>
<ul class="gazetteer" id="results" lang="en" data-often="Often: ">${first.map(([n, a, p, w]) => `<li><code>${esc(n)}</code><strong>${esc(a)}</strong><span>${esc(p)}${w ? `<em>Often: ${esc(w)}</em>` : ''}</span></li>`).join('')}</ul></section>
<section class="plain"><div><h2>${t.quiet.title}</h2>${t.quiet.text.map(p => `<p>${p}</p>`).join('')}</div>
<div><h2>${t.limits.title}</h2><ul>${t.limits.items.map(p => `<li>${p}</li>`).join('')}</ul></div></section>
<section class="get" id="get"><canvas id="calm" aria-hidden="true"></canvas><h2>${t.get.title}</h2><dl>${t.get.keys.map(([k, v]) => `<div><dt>${k}</dt><dd>${v}</dd></div>`).join('')}</dl>
<div class="take"><p>${t.get.text}</p>${button(t, path)}<p class="needs">${t.needs}</p></div>
<aside><img src="${path}icon.png" alt="${esc(t.nemo.alt)}" width="180" height="180" loading="lazy"><div><h3>${t.nemo.title}</h3><p>${t.nemo.text}</p><h3>${t.nemo.made}</h3><p>${t.nemo.madeText}</p></div></aside></section>
</main>
<footer><p>${t.footer}</p><nav aria-label="${t.legalLabel}"><a href="https://github.com/sxxs/stormglass">${t.source}</a><a href="${path}${t.legal[0]}">${t.legal[1]}</a><a href="${path}${t.legal[2]}">${t.legal[3]}</a></nav></footer>` });
}

await rm(out, { recursive: true, force: true });
await mkdir(out + 'de', { recursive: true });
await cp(here + 'fonts', out + 'fonts', { recursive: true });
for (const f of ['site.css', 'site.js', 'sea.js']) await cp(here + f, out + f);
await cp(here + 'server/htaccess', out + '.htaccess');
if (size) {
  await cp(zipFile, out + zip);
  // Read by the app, see Updater.swift.
  const changes = (await readFile(root + 'CHANGELOG.md', 'utf8')).split(/^## /m).find(s => s.startsWith(version + '\n'));
  if (!changes) throw new Error('CHANGELOG.md says nothing about ' + version);
  await writeFile(out + 'latest.json', JSON.stringify({ version, notes: [...changes.matchAll(/^- (.+)$/gm)].map(m => m[1]) }) + '\n');
}
execFileSync('sips', ['-s', 'format', 'png', '-Z', '360', root + 'Resources/AppIcon.icns', '--out', out + 'icon.png'], { stdio: 'ignore' });
await writeFile(out + 'services.js', '// Made by build.mjs from the list in the app.\nconst SERVICES = ' + JSON.stringify(services) + ';\n');
await writeFile(out + 'index.html', home(texts.en));
await writeFile(out + 'de/index.html', home(texts.de));
for (const [file, page] of Object.entries(legal)) {
  await writeFile(out + file, shell(texts.de, { title: page.title + ' · Stormglass', description: page.title, path: '', cls: 'document', body: `
<header><a class="name" href="index.html"><img src="icon.png" alt="" width="36" height="36">Stormglass</a><nav aria-label="Seiten"><a href="impressum.html">Impressum</a><a href="datenschutz.html">Datenschutz</a><a href="#english" lang="en">English</a></nav></header>
<main class="legal">${page.html}</main>` }));
}
const open = Object.values(legal).flatMap(p => p.html.match(/\[OFFEN[^\]]*\]/g) || []);
if (open.length) console.warn('Before going online: ' + open.join(', '));
if (!size) console.warn('No download: ' + zipFile + ' is missing');
console.log('Built ' + out + ' with ' + services.length + ' names');
