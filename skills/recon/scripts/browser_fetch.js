#!/usr/bin/env node
// Browser fallback for sites behind a bot challenge (Cloudflare managed challenge, etc.).
// Usage (run inside the recon output dir): node browser_fetch.js <domain>
// Opens a VISIBLE Chrome window (headless is usually challenged forever), loads the home page
// like a visitor, then repeats the script's plain GETs from inside that page:
//   - saves first-party JS the page loads (incl. lazy chunks) to js/, js_map.txt, js_srcs.txt
//   - security.txt, the fixed well-known path list, and a random control path
//   - <bundle>.map for up to 15 bundles
// Prints severity-tagged findings on stdout and writes browser_status.txt.
// Does not click or solve interactive challenges, spoof fingerprints, or retry blocked paths:
// a path that stays challenged is reported as "blocked by WAF, origin unknown".
// Needs Playwright: resolvable via NODE_PATH or a global install. Uses installed Google Chrome
// (BROWSER_CHANNEL=chrome by default; set BROWSER_CHANNEL=chromium for Playwright's build).
const fs = require('fs'), path = require('path'), crypto = require('crypto');
let chromium;
try { ({ chromium } = require('playwright')); } catch {
  fs.writeFileSync('browser_status.txt', 'browser: NOT RUN (playwright not resolvable; set NODE_PATH)\n');
  console.error('playwright not found'); process.exit(3);
}
const D = (process.argv[2] || '').toLowerCase();
if (!/^([a-z0-9-]+\.)+[a-z]{2,}$/.test(D)) { console.error('usage: browser_fetch.js <domain>'); process.exit(1); }
const firstParty = h => h === D || h.endsWith('.' + D);
const CHALLENGE = /^(just a moment|attention required|access denied|performing security verification)/i;
const PATHS = ['.git/HEAD', '.env', 'server-status', 'actuator/health', 'swagger.json', 'openapi.json', 'api-docs'];
const out = [], status = [];
const add = (sev, msg) => out.push(`[${sev}] ${msg}`);

(async () => {
  const b = await chromium.launch({ headless: false, channel: process.env.BROWSER_CHANNEL || 'chrome' });
  const p = await b.newPage();
  fs.mkdirSync('js', { recursive: true });
  const map = [];
  p.on('response', async r => {
    try {
      const u = r.url(), h = new URL(u).hostname;
      if (!firstParty(h) || map.some(l => l.startsWith(u + ' '))) return;
      if (!/javascript/.test(r.headers()['content-type'] || '') && !/\.m?js(\?|$)/.test(u)) return;
      const f = 'js/' + crypto.createHash('md5').update(u).digest('hex').slice(0, 10) + '.js';
      fs.writeFileSync(f, await r.body()); map.push(`${u} ${f}`);
    } catch {}
  });

  await p.goto(`https://${D}/`, { waitUntil: 'domcontentloaded', timeout: 30000 });
  for (let i = 0; i < 25 && CHALLENGE.test(await p.title().catch(() => '')); i++) await p.waitForTimeout(1000);
  const title = await p.title().catch(() => '');
  if (CHALLENGE.test(title)) {
    status.push('browser: NOT RUN (challenge did not clear in a headed browser; interactive challenge or IP reputation)');
    fs.writeFileSync('browser_status.txt', status.join('\n') + '\n'); await b.close(); process.exit(2);
  }
  status.push(`browser: OK (home page ${p.url()} title "${title.slice(0, 80)}")`);
  await p.waitForTimeout(6000);
  await p.mouse.wheel(0, 4000); await p.waitForTimeout(4000);   // trigger lazy chunks
  fs.writeFileSync('js_map.txt', map.join('\n') + (map.length ? '\n' : ''));
  fs.writeFileSync('js_srcs.txt', map.map(l => l.split(' ')[0]).join('\n') + (map.length ? '\n' : ''));
  status.push(`browser_js: OK (${map.length} first-party JS files)`);

  const base = new URL(p.url()).origin;
  const probe = await p.evaluate(async ({ base, paths, jsUrls }) => {
    const get = async (u) => {
      try {
        const r = await fetch(u, { redirect: 'follow', credentials: 'include' }); const t = await r.text();
        return { status: r.status, len: t.length, title: (t.match(/<title>([^<]*)/i) || [])[1] || '',
                 ctype: r.headers.get('content-type') || '', cf: r.headers.get('cf-mitigated') || '', head: t.slice(0, 200) };
      } catch (e) { return { status: 0, err: String(e) }; }
    };
    const res = { sec: await get(base + '/.well-known/security.txt'),
                  control: await get(base + '/recon-control-' + Math.random().toString(36).slice(2, 10)), paths: {}, maps: {} };
    for (const pth of paths) res.paths[pth] = await get(base + '/' + pth);
    for (const u of jsUrls) res.maps[u] = await get(u.split('?')[0] + '.map');
    return res;
  }, { base, paths: PATHS, jsUrls: map.map(l => l.split(' ')[0]).filter(u => u.startsWith(base)).slice(0, 15) });

  const challenged = r => r.cf === 'challenge' || CHALLENGE.test(r.title || '');
  const sameAsControl = r => r.status === probe.control.status && r.title === probe.control.title;

  // security.txt
  if (challenged(probe.sec)) status.push('browser_security_txt: BLOCKED (WAF challenge on this path)');
  else if (/contact:/i.test(probe.sec.head || '')) {
    const full = await p.evaluate(async u => (await fetch(u)).text(), base + '/.well-known/security.txt');
    fs.writeFileSync('security_txt.txt', full);
    if (!/expires:/i.test(full)) add('LOW', 'security.txt has no Expires field (RFC 9116)');
    status.push('browser_security_txt: OK');
  } else { add('LOW', 'No valid /.well-known/security.txt (checked in browser)'); status.push('browser_security_txt: OK (none found)'); }

  // well-known paths, compared with the random control path (catches SPA catch-all 200s)
  for (const pth of PATHS) {
    const r = probe.paths[pth], u = `${base}/${pth}`;
    if (challenged(r)) { add('INFO', `${u}: blocked by WAF challenge even in a cleared browser session; origin response unknown (verify from inside)`); continue; }
    if (r.status !== 200 || sameAsControl(r)) continue;
    const real = pth === '.git/HEAD' ? /^ref:|^[0-9a-f]{40}/.test(r.head)
               : pth === '.env' ? /^[A-Z_][A-Z0-9_]*=/m.test(r.head) : true;
    if (!real) continue;
    if (pth === '.git/HEAD' || pth === '.env') add('HIGH', `${u} is publicly reachable (HTTP 200, content looks real)`);
    else add('INFO', `${u} returns 200; confirm it is meant to be public`);
  }

  // source maps
  let maps = 0;
  for (const [u, r] of Object.entries(probe.maps)) {
    if (challenged(r)) continue;
    if (r.status === 200 && /^\s*\{/.test(r.head || '')) { maps++; add('MED', `Source map publicly reachable: ${u.split('?')[0]}.map (exposes original source)`); }
  }
  status.push(`browser_sourcemaps: OK (${Object.keys(probe.maps).length} checked, ${maps} public)`);

  fs.writeFileSync('browser_status.txt', status.join('\n') + '\n');
  console.log(out.join('\n'));
  await b.close();
})().catch(e => {
  fs.appendFileSync('browser_status.txt', `browser: NOT RUN (${String(e.message).split('\n')[0].slice(0, 120)})\n`);
  console.error(e.message); process.exit(1);
});
