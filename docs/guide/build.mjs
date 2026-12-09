// Builds the guide: fills the <!-- gen:x --> blocks in the chapters from the engine itself, draws the charts from the
// engine's values, renders every Mermaid figure to SVG + PNG, and prints the two PDFs. Run: npm run build.
// The engine is imported straight from packages/engine/src (Node runs the .ts files), so nothing here can drift.
import { readFileSync, writeFileSync, readdirSync, mkdirSync, existsSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { dirname, join, relative } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { marked } from 'marked';
import puppeteer from 'puppeteer';
import * as E from '../../packages/engine/src/index.ts';

const DIR = dirname(fileURLToPath(import.meta.url)), ROOT = join(DIR, '..', '..');
const CHAPTERS = { business: ['01-game-rules', '02-modes-and-decks', '03-mvp-and-rating', '04-social-and-history'],
  technical: ['05-architecture', '06-play-transports', '07-data-model', '08-rating-pipeline', '09-delivery'] };
const EDGE = ['C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe', 'C:/Program Files/Microsoft/Edge/Application/msedge.exe',
  'C:/Program Files/Google/Chrome/Application/chrome.exe'].find(existsSync);
const read = p => readFileSync(join(DIR, p), 'utf8').replace(/\r\n/g, '\n');  // a Windows checkout may have CRLF
const write = (p, s) => { mkdirSync(dirname(join(DIR, p)), { recursive: true }); writeFileSync(join(DIR, p), s); };
const esc = s => String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');

// ---------------------------------------------------------------- names (as the app shows them)
const ROLE = { mafia: 'Mafia', godfather: 'Godfather', framer: 'Framer', silencer: 'Silencer', citizen: 'Citizen', doctor: 'Doctor',
  detective: 'Detective', sniper: 'Sniper', jester: 'Jester', bodyguard: 'Bodyguard', hunter: 'Hunter', mayor: 'Mayor',
  watcher: 'Watcher', killer: 'Serial Killer', cupid: 'Cupid' };
const MODE = { classic: 'Classic', sniper: 'Sniper', jester: 'Jester', bodyguard: 'Bodyguard', all: 'All roles', avenger: 'Avenger',
  shadows: 'Shadows', lovers: 'Lovers', lonewolves: 'Lone Wolves' };
const MODE_WHAT = { classic: 'The table picks the Mafia count and whether there is a Detective.', sniper: 'Adds the Sniper (the Bodyguard is an option).',
  jester: 'Adds the Jester (the Bodyguard is an option).', bodyguard: 'Adds the Bodyguard.', all: 'Every role, more of them as the table grows.',
  avenger: 'The Hunter (never the Sniper), then the Mayor, the Jester, the Bodyguard.', shadows: 'The Watcher, the Sniper and the Framer.',
  lovers: 'Cupid and his Lovers.', lonewolves: 'The Serial Killer and the Bodyguard; the Silencer and the Framer in big games.' };
const SPECIAL = ['sniper', 'jester', 'bodyguard', 'hunter', 'mayor', 'watcher', 'killer', 'cupid'];
const N = Array.from({ length: E.MAX_PLAYERS - E.MIN_PLAYERS + 1 }, (_, i) => i + E.MIN_PLAYERS);
const deckOf = (mode, n) => {
  const range = E.mafiaRange(mode, n, E.DEFAULT_RULES), c = E.modeCounts(mode, n, { mafia: E.recMafia(n), doctor: 1, detective: 1 }, false, E.DEFAULT_RULES);
  const all16 = mode === 'all';
  return { range, c, framer: E.hasFramer(mode, n, all16), silencer: E.hasSilencer(mode, n, all16) };
};
const table = (head, rows) => [`| ${head.join(' | ')} |`, `| ${head.map(() => '---').join(' | ')} |`, ...rows.map(r => `| ${r.join(' | ')} |`)].join('\n');

// ---------------------------------------------------------------- generated blocks
const RULE_TEXT = {
  skip: 'The Mafia may skip their kill once a game', norep: 'The Mafia can\'t target the same player two nights running',
  saverev: 'Reveal saves: the morning names who the Doctor saved', decoy: 'Citizens tap a player at night too (it does nothing), so nobody can tell powers by who taps',
  self: 'The Doctor may protect himself', rep: 'The Doctor can\'t protect the same player two nights running',
  reveal: 'Reveal roles: an eliminated player\'s role is shown', timer: 'Discussion timer (seconds)',
  nightT: 'Night timer (seconds, 0 = none): unfinished turns are skipped', ghost: 'Dead players see every role',
  skipVote: '"No one" votes count (off: the most-voted player is out)', tieSkip: 'A tied Mafia vote with no Godfather pick kills nobody (old records only)',
};
const fmt = v => (typeof v === 'boolean' ? (v ? 'on' : 'off') : String(v));
const PERF_TEXT = [
  ['Town (not the Mayor)', 'citizenVote', 'Each day vote for a Mafia who was voted out'], ['Town (not the Mayor)', 'citizenAlive', 'Alive at the end'],
  ['Detective', 'check', 'Each check that found a Mafia'], ['Detective', 'badCheck', 'Each check of a non-Mafia (a framed check or the Godfather is no fault)'],
  ['Doctor', 'save', 'Each save'], ['Mayor', 'mayorVote', 'Each vote, after revealing, for a Mafia who was voted out'],
  ['Bodyguard', 'guard', 'Each time he took a hit meant for the town'], ['Hunter', 'hunt', 'His shot'],
  ['Cupid', 'couple', 'His Lovers both on the winning side'], ['Mafia', 'mafiaKill', 'Each kill he voted for that landed'],
  ['Mafia', 'mafiaAlive', 'Alive at the end'], ['Godfather', 'godfatherKill', 'Each kill he voted for that landed'],
  ['Godfather', 'decisive', 'Each night his pick broke a split vote'], ['Framer', 'framedOut', 'The player he framed was voted out next day, not Mafia'],
  ['Silencer', 'silenceKey', 'Each silence of a Detective, Doctor or Mayor'], ['Silencer', 'silence', 'Each silence of anyone else'],
  ['Jester', 'jesterVote', `Each vote he got (capped at ${E.PERF.jesterVoteCap} points)`], ['Jester', 'jesterOut', 'Voted out: his win'],
  ['Serial Killer', 'skKill', 'Each kill'],
];
function gen() {
  const g = {};
  g.rules = table(['Rule', 'What it does', 'Default'], Object.entries(RULE_TEXT).map(([k, t]) => [`\`${k}\``, t, fmt(E.DEFAULT_RULES[k])]))
    + `\n| \`voteT\` | Vote timer (seconds, 0 = none): who hasn't voted abstains | ${E.ROOM_VOTE_T} in a new online or Wi-Fi room |`
    + `\n\nNight timer choices: ${E.NIGHT_TIMES.join(', ')} s. Vote timer choices: ${E.VOTE_TIMES.join(', ')} s.`;
  g.modes = table(['Mode', 'Fewest players', 'What it deals', 'Roles it can add', 'Mafia with a power'], E.MODES.map(m => {
    const roles = SPECIAL.filter(r => N.some(n => (deckOf(m, n).c[r] ?? 0) > 0)).map(r => ROLE[r]);
    const pow = ['Godfather', ...(N.some(n => deckOf(m, n).framer) ? ['Framer'] : []), ...(N.some(n => deckOf(m, n).silencer) ? ['Silencer'] : [])];
    return [`**${MODE[m]}**`, E.MODE_MIN[m], MODE_WHAT[m], roles.join(', ') || '—', pow.join(', ')];
  }));
  g.decks = E.MODES.map(m => {
    if (m === 'classic') return `### ${MODE.classic}\n\nThe table picks. The setup suggests about one Mafia in four and stops at the limit:\n\n`
      + table(['Players', ...N.map(String)], [['Suggested Mafia', ...N.map(E.recMafia)], ['Most Mafia', ...N.map(E.maxMafia)]]);
    const rows = N.filter(n => n >= E.MODE_MIN[m]).map(n => {
      const { range, c, framer, silencer } = deckOf(m, n);
      const mafia = range ? (range.min === range.max ? `${range.max}` : `${range.min}–${range.max} (default ${range.def})`) : `${c.mafia}`;
      const pw = [framer && 'Framer', silencer && 'Silencer'].filter(Boolean);
      const town = ['doctor', 'detective', ...SPECIAL].filter(r => (c[r] ?? 0) > 0).map(r => ROLE[r]);
      const used = Object.values(c).reduce((a, x) => a + (x ?? 0), 0);
      return [n, mafia + (pw.length ? ` (incl. ${pw.join(', ')})` : ''), town.join(', '), Math.max(0, n - used)];
    });
    return `### ${MODE[m]}\n\n` + table(['Players', 'Mafia (one is the Godfather)', 'Other roles', 'Citizens'], rows);
  }).join('\n\n');
  g.perf = table(['Role', 'For', 'Points'], PERF_TEXT.map(([r, k, t]) => [r, t, (E.PERF[k] > 0 ? '+' : '') + E.PERF[k]]));
  g.base = table(['Role', 'Win', 'Loss'], Object.entries(E.BASE).map(([r, v]) => [ROLE[r], '+' + v.win, v.loss]));
  const ex = [['detective', 'win', 8, true, true, 'A Detective wins an 8-player game, in placement, and is the MVP'],
    ['mafia', 'loss', 12, false, false, 'A Mafia loses a 12-player game'], ['citizen', 'win', 5, false, false, 'A Citizen wins a 5-player game'],
    ['killer', 'win', 16, false, true, 'The Serial Killer wins a 16-player game (MVP)'], ['godfather', 'loss', 9, true, false, 'The Godfather loses a 9-player game, in placement'],
    ['citizen', 'left', 10, false, false, 'A player leaves a 10-player game in progress']];
  g.examples = table(['Case', 'Base', '× size', '× placement', 'MVP', 'Change'], ex.map(([r, res, n, pl, mvp, t]) => {
    const c = E.ratingChange(r, res, n, pl, mvp);
    return [t, c.base, c.size, c.place, c.mvp ? '+' + c.mvp : '—', `**${c.change > 0 ? '+' : ''}${c.change}**`];
  }));
  g.tiers = table(['Tier', 'From rating'], E.TIERS.map((t, i) => [t.tier[0].toUpperCase() + t.tier.slice(1),
    t.from === -Infinity ? 'below ' + E.TIERS[i + 1].from : t.from])) + `\n\nEveryone starts at ${E.RATING.start} (Silver).`;
  const files = readdirSync(join(ROOT, 'server', 'migrations')).filter(f => f.endsWith('.sql')).sort();
  g.migrations = table(['Migration', 'Added', 'What it did'], files.map(f => {
    const p = `server/migrations/${f}`, head = readFileSync(join(ROOT, p), 'utf8').split('\n').filter(l => l.startsWith('--')).map(l => l.slice(2).trim()).join(' ');
    let date = ''; try { date = execFileSync('git', ['log', '--diff-filter=A', '--format=%ad', '--date=short', '--', p], { cwd: ROOT, encoding: 'utf8' }).trim().split('\n').at(-1); } catch { /* not in git */ }
    const what = head.replace(/Rollback:.*$/i, '').split(/(?<=\.)\s/)[0].replace(/\|/g, '/');
    return [`\`${f}\``, date || '—', what];
  }));
  return g;
}

// ---------------------------------------------------------------- charts (light, print; reference palette of the dataviz method)
const C = { ink: '#191919', ink2: '#666666', grid: '#e6e2da', surface: '#ffffff', win: '#257de0', loss: '#ec4647', na: '#f1eee8',
  seq: ['#cce3fd', '#9dc8f7', '#6aabf1', '#338ced', '#2370cd', '#1757ac', '#0e3d7e'] };
const FONT = `font-family="Segoe UI, Inter, Helvetica, Arial, sans-serif"`;
const svg = (w, h, title, body) => `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${w} ${h}" width="${w}" height="${h}" ${FONT} role="img" aria-label="${esc(title)}">
<rect width="${w}" height="${h}" fill="${C.surface}"/>
<text x="24" y="32" font-size="17" font-weight="600" fill="${C.ink}">${esc(title)}</text>
${body}</svg>`;
const txt = (x, y, s, o = {}) => `<text x="${x}" y="${y}" font-size="${o.size ?? 12}" fill="${o.fill ?? C.ink}" text-anchor="${o.anchor ?? 'start'}"${o.weight ? ` font-weight="${o.weight}"` : ''}>${esc(s)}</text>`;
/** A bar with 4px rounded ends away from the baseline (x0 = baseline). */
function hbar(x0, x1, y, h, fill, tip) {
  const r = Math.min(4, Math.abs(x1 - x0)), right = x1 >= x0, a = Math.min(x0, x1), w = Math.abs(x1 - x0);
  const d = right ? `M${a},${y} h${w - r} q${r},0 ${r},${r} v${h - 2 * r} q0,${r} -${r},${r} h-${w - r} z`
    : `M${a + w},${y} v${h} h-${w - r} q-${r},0 -${r},-${r} v-${h - 2 * r} q0,-${r} ${r},-${r} z`;
  return `<path d="${d}" fill="${fill}"><title>${esc(tip)}</title></path>`;
}
function vbar(x, y0, y1, w, fill, tip) {
  const r = Math.min(4, y0 - y1), h = y0 - y1;
  return `<path d="M${x},${y0} v-${h - r} q0,-${r} ${r},-${r} h${w - 2 * r} q${r},0 ${r},${r} v${h - r} z" fill="${fill}"><title>${esc(tip)}</title></path>`;
}
const seqColor = (v, lo, hi) => C.seq[Math.round(((v - lo) / Math.max(1, hi - lo)) * (C.seq.length - 1))];
const inkOn = fill => (C.seq.indexOf(fill) >= 3 ? '#ffffff' : C.ink);

function chartBase() {
  const rows = Object.entries(E.BASE), W = 760, top = 76, rh = 26, H = top + rows.length * rh + 40, zero = 430, k = 6.5;
  let b = txt(24, 54, 'Rating points for a win (right) and a loss (left), per role, before the multipliers', { fill: C.ink2, size: 12 });
  b += `<rect x="${W - 210}" y="44" width="12" height="12" rx="2" fill="${C.win}"/>` + txt(W - 192, 54, 'Win') + `<rect x="${W - 140}" y="44" width="12" height="12" rx="2" fill="${C.loss}"/>` + txt(W - 122, 54, 'Loss');
  for (const v of [-20, -10, 0, 10, 20, 30, 40]) b += `<line x1="${zero + v * k}" x2="${zero + v * k}" y1="${top - 6}" y2="${H - 30}" stroke="${v ? C.grid : '#b9b2a6'}"/>` + txt(zero + v * k, H - 14, v > 0 ? '+' + v : v, { anchor: 'middle', fill: C.ink2, size: 11 });
  rows.forEach(([r, v], i) => {
    const y = top + i * rh;
    b += txt(zero - 20 * k - 44, y + 15, ROLE[r], { anchor: 'end' });
    b += hbar(zero - 1, zero - 1 + v.loss * k, y + 3, 18, C.loss, `${ROLE[r]}: loss ${v.loss}`) + hbar(zero + 1, zero + 1 + v.win * k, y + 3, 18, C.win, `${ROLE[r]}: win +${v.win}`);
    b += txt(zero + v.loss * k - 6, y + 15, v.loss, { anchor: 'end', fill: C.ink2, size: 11 }) + txt(zero + v.win * k + 6, y + 15, '+' + v.win, { fill: C.ink2, size: 11 });
  });
  return svg(W, H, 'Win and loss points per role', b);
}
function chartSize() {
  const W = 760, H = 300, l = 60, bot = 250, k = 90, bw = (W - l - 30) / N.length;
  let b = txt(24, 54, 'The lobby-size multiplier applied to a win or a loss, by players in the game', { fill: C.ink2, size: 12 });
  for (const v of [0, 0.5, 1, 1.5, 2]) b += `<line x1="${l}" x2="${W - 24}" y1="${bot - v * k}" y2="${bot - v * k}" stroke="${v ? C.grid : '#b9b2a6'}"/>` + txt(l - 8, bot - v * k + 4, '×' + v, { anchor: 'end', fill: C.ink2, size: 11 });
  N.forEach((n, i) => { b += vbar(l + i * bw + 2, bot, bot - E.sizeX(n) * k, bw - 4, C.win, `${n} players: ×${E.sizeX(n)}`) + txt(l + i * bw + bw / 2, bot + 16, n, { anchor: 'middle', fill: C.ink2, size: 11 }); });
  let from = E.MIN_PLAYERS;
  for (const s of E.RATING.size) { const i0 = from - E.MIN_PLAYERS, i1 = s.upTo - E.MIN_PLAYERS; b += txt(l + ((i0 + i1 + 1) / 2) * bw, bot - s.x * k - 8, '×' + s.x, { anchor: 'middle', weight: 600 }); from = s.upTo + 1; }
  b += txt(W / 2, bot + 36, 'Players in the game', { anchor: 'middle', fill: C.ink2, size: 11 });
  return svg(W, H, 'Lobby size multiplier', b);
}
function chartPerf() {
  const rows = PERF_TEXT, W = 760, top = 70, rh = 24, H = top + rows.length * rh + 40, l = 400, k = 14;
  let b = txt(24, 54, 'Performance points per action (Jester votes: 2 each, capped at 10)', { fill: C.ink2, size: 12 });
  const zero = l + 50;
  for (const v of [0, 5, 10, 15, 20]) b += `<line x1="${zero + v * k}" x2="${zero + v * k}" y1="${top - 6}" y2="${H - 30}" stroke="${v ? C.grid : '#b9b2a6'}"/>` + txt(zero + v * k, H - 14, v, { anchor: 'middle', fill: C.ink2, size: 11 });
  rows.forEach(([r, key, t], i) => {
    const y = top + i * rh, v = E.PERF[key], short = t.replace(/ \(.*\)$/, '');
    b += txt(l - 10, y + 14, `${r}: ${short.length > 44 ? short.slice(0, 43) + '…' : short}`, { anchor: 'end', size: 11.5 });
    b += hbar(zero, zero + v * k, y + 3, 16, v < 0 ? C.loss : C.win, `${r}, ${t}: ${v}`) + txt(zero + v * k + (v < 0 ? -6 : 6), y + 15, (v > 0 ? '+' : '') + v, { anchor: v < 0 ? 'end' : 'start', fill: C.ink2, size: 11 });
  });
  return svg(W, H, 'Performance points', b);
}
function chartTiers() {
  const W = 760, H = 170, l = 40, r = W - 40, lo = 800, hi = 1800, x = v => l + ((v - lo) / (hi - lo)) * (r - l), fills = [C.seq[1], C.seq[2], C.seq[3], C.seq[4], C.seq[6]];
  let b = txt(24, 54, `Everyone starts at ${E.RATING.start}; the tier is the band the rating is in`, { fill: C.ink2, size: 12 });
  E.TIERS.forEach((t, i) => {
    const a = x(Math.max(lo, t.from)), z = x(E.TIERS[i + 1]?.from ?? hi), name = t.tier[0].toUpperCase() + t.tier.slice(1);
    b += `<rect x="${a + 1}" y="74" width="${z - a - 2}" height="40" rx="4" fill="${fills[i]}"><title>${name}: ${t.from === -Infinity ? 'below ' + E.TIERS[1].from : 'from ' + t.from}</title></rect>`;
    b += txt((a + z) / 2, 99, name, { anchor: 'middle', fill: inkOn(fills[i]), weight: 600 });
  });
  for (const v of [800, 1000, 1200, 1400, 1600, 1800]) b += txt(x(v), 134, v === 1800 ? '…' : v, { anchor: 'middle', fill: C.ink2, size: 11 });
  b += `<line x1="${x(E.RATING.start)}" x2="${x(E.RATING.start)}" y1="66" y2="120" stroke="${C.ink}" stroke-dasharray="3 3"/>` + txt(x(E.RATING.start) + 4, 152, 'start', { size: 11, fill: C.ink2 });
  return svg(W, H, 'Tiers', b);
}
function heat(title, sub, cell, legend) {
  const W = 820, l = 110, top = 84, cw = (W - l - 24) / N.length, rh = 30, H = top + E.MODES.length * rh + 70;
  let b = txt(24, 54, sub, { fill: C.ink2, size: 12 });
  N.forEach((n, i) => { b += txt(l + i * cw + cw / 2, top - 8, n, { anchor: 'middle', fill: C.ink2, size: 11 }); });
  E.MODES.forEach((m, j) => {
    b += txt(l - 10, top + j * rh + 19, MODE[m], { anchor: 'end' });
    N.forEach((n, i) => {
      const c = cell(m, n), x = l + i * cw + 1, y = top + j * rh + 1;
      b += `<rect x="${x}" y="${y}" width="${cw - 2}" height="${rh - 2}" rx="3" fill="${c ? c.fill : C.na}"><title>${esc(`${MODE[m]}, ${n} players: ${c ? c.tip : 'not playable'}`)}</title></rect>`;
      if (c) b += txt(x + cw / 2 - 1, y + 18, c.label, { anchor: 'middle', size: 10.5, fill: inkOn(c.fill) });
    });
  });
  b += txt(l + (W - l) / 2, top + E.MODES.length * rh + 22, 'Players in the game', { anchor: 'middle', fill: C.ink2, size: 11 });
  b += legend(24, top + E.MODES.length * rh + 46);
  return svg(W, H, title, b);
}
const seqLegend = (lo, hi, what) => (x, y) => txt(x, y + 10, `${what}:`, { fill: C.ink2, size: 11 })
  + Array.from({ length: hi - lo + 1 }, (_, i) => { const f = seqColor(lo + i, lo, hi); return `<rect x="${x + 130 + i * 46}" y="${y}" width="44" height="14" rx="2" fill="${f}"/>` + txt(x + 152 + i * 46, y + 11, lo + i, { anchor: 'middle', size: 10, fill: inkOn(f) }); }).join('')
  + `<rect x="${x + 150 + (hi - lo + 1) * 46}" y="${y}" width="14" height="14" rx="2" fill="${C.na}"/>` + txt(x + 170 + (hi - lo + 1) * 46, y + 11, 'too few players', { size: 11, fill: C.ink2 });
function chartMafiaRange() {
  return heat('Mafia count per mode', 'Mafia the table may pick (colour: the default). Classic: the suggestion, up to the limit', (m, n) => {
    if (n < E.MODE_MIN[m]) return null;
    if (m === 'classic') return { fill: seqColor(E.recMafia(n), 1, 5), label: E.recMafia(n) === E.maxMafia(n) ? `${E.recMafia(n)}` : `${E.recMafia(n)}–${E.maxMafia(n)}`, tip: `suggested ${E.recMafia(n)}, at most ${E.maxMafia(n)}` };
    const { range, c } = deckOf(m, n);
    const lo = range?.min ?? c.mafia, hi = range?.max ?? c.mafia, def = range?.def ?? c.mafia;
    return { fill: seqColor(def, 1, 5), label: lo === hi ? `${hi}` : `${lo}–${hi}`, tip: lo === hi ? `${hi} Mafia` : `${lo} to ${hi} Mafia, default ${def}` };
  }, seqLegend(1, 5, 'Default Mafia count'));
}
function chartRolesPerMode() {
  const max = Math.max(...E.MODES.flatMap(m => N.filter(n => n >= E.MODE_MIN[m]).map(n => SPECIAL.filter(r => deckOf(m, n).c[r]).length)));
  return heat('Special roles per mode', 'How many roles beyond the Mafia, the Doctor, the Detective and the Citizens each mode deals', (m, n) => {
    if (n < E.MODE_MIN[m]) return null;
    const rs = SPECIAL.filter(r => deckOf(m, n).c[r]);
    return { fill: seqColor(rs.length, 0, max), label: rs.length, tip: rs.map(r => ROLE[r]).join(', ') || 'none' };
  }, seqLegend(0, max, 'Special roles'));
}
const CHARTS = { base: chartBase, size: chartSize, perf: chartPerf, tiers: chartTiers, 'mafia-range': chartMafiaRange, 'roles-per-mode': chartRolesPerMode };

// ---------------------------------------------------------------- chapters: fill gen blocks, collect figures
const g = gen(), figures = [], chapters = {};
for (const [book, list] of Object.entries(CHAPTERS)) for (const name of list) {
  const path = `${book}/${name}.md`;
  let md = read(path).replace(/<!-- gen:([\w-]+) -->[\s\S]*?<!-- \/gen -->/g, (all, k) => (k in g ? `<!-- gen:${k} -->\n${g[k]}\n<!-- /gen -->` : all));
  for (const m of md.matchAll(/<!-- fig: ([\w/-]+) \| (.+?) -->\s*```mermaid\n([\s\S]*?)```/g)) figures.push({ id: m[1], title: m[2], code: m[3], chapter: path });
  for (const m of md.matchAll(/<!-- chart: ([\w-]+) -->/g)) figures.push({ id: `charts/${m[1]}`, title: CHARTS[m[1]] ? m[1] : '?', chart: m[1], chapter: path });
  chapters[path] = md;
}
const titleOf = md => md.match(/^# (.+)$/m)[1];
g.figures = table(['Figure', 'Kind', 'Chapter', 'Files'], figures.map(f => [f.chart ? chartTitle(f.chart) : f.title, f.id.split('/')[0],
  `[${titleOf(chapters[f.chapter])}](${f.chapter})`, `[svg](${f.id}.svg) · [png](${f.id}.png)`]));
function chartTitle(k) { return CHARTS[k]().match(/aria-label="([^"]+)"/)[1]; }
for (const [p, md] of Object.entries(chapters)) write(p, md);
write('README.md', read('README.md').replace(/<!-- gen:figures -->[\s\S]*?<!-- \/gen -->/, `<!-- gen:figures -->\n${g.figures}\n<!-- /gen -->`));

// ---------------------------------------------------------------- render: Mermaid + charts to SVG/PNG, then the PDFs
const MERMAID = { startOnLoad: false, theme: 'base', securityLevel: 'loose', fontFamily: 'Segoe UI, Inter, Helvetica, Arial, sans-serif',
  themeVariables: { primaryColor: '#f6f1e7', primaryBorderColor: '#8a7b66', primaryTextColor: '#1c1915', lineColor: '#5a5248', secondaryColor: '#efe6d6',
    tertiaryColor: '#fbf8f2', clusterBkg: '#fbf8f2', clusterBorder: '#b9ad99', noteBkgColor: '#fff6d8', noteBorderColor: '#c9b27a',
    actorBkg: '#f6f1e7', actorBorder: '#8a7b66', signalColor: '#3a332b', signalTextColor: '#1c1915', labelBoxBkgColor: '#efe6d6', fontSize: '14px' },
  flowchart: { curve: 'basis', padding: 12 }, sequence: { mirrorActors: false }, er: { layoutDirection: 'TB' } };
const browser = await puppeteer.launch({ executablePath: EDGE, headless: true, args: ['--no-sandbox'] });
const page = await browser.newPage();
await page.setViewport({ width: 1400, height: 1000, deviceScaleFactor: 2 });
await page.setContent('<!doctype html><html><body style="margin:0;background:#fff"><div id="out"></div></body></html>');
await page.addScriptTag({ path: join(DIR, 'node_modules/mermaid/dist/mermaid.min.js') });
await page.evaluate(cfg => window.mermaid.initialize(cfg), MERMAID);
const svgs = {}, failed = [];
async function png(id, markup) {
  await page.evaluate(s => { const o = document.getElementById('out'); o.innerHTML = s; o.style.display = 'inline-block'; o.style.padding = '16px'; o.style.background = '#fff'; }, markup);
  await (await page.$('#out')).screenshot({ path: join(DIR, id + '.png') });
}
for (const [i, f] of figures.entries()) {
  if (f.chart) { svgs[f.id] = CHARTS[f.chart](); }
  else {
    try { svgs[f.id] = await page.evaluate(async (id, code) => (await window.mermaid.render(id, code)).svg, 'fig' + i, f.code); }
    catch (e) { failed.push(`${f.id} (${f.chapter}): ${String(e.message ?? e).split('\n')[0]}`); continue; }
  }
  write(f.id + '.svg', svgs[f.id]);
  await png(f.id, svgs[f.id]);
}
if (failed.length) { console.error('Mermaid failed:\n  ' + failed.join('\n  ')); await browser.close(); process.exit(1); }

const CSS = `
@page { size: A4; margin: 18mm 16mm 20mm 16mm; }
@page :first { margin: 0; }
body { margin: 0; font: 10.5pt/1.5 "Segoe UI", Inter, Helvetica, Arial, sans-serif; color: #1c1915; }
h1 { font-size: 22pt; margin: 0 0 10pt; padding-bottom: 6pt; border-bottom: 3px solid #b3241f; page-break-before: always; }
h2 { font-size: 14pt; margin: 18pt 0 6pt; color: #1c1915; page-break-after: avoid; }
h3 { font-size: 11.5pt; margin: 14pt 0 4pt; page-break-after: avoid; }
p, li { orphans: 3; widows: 3; }
code { font: 9pt Consolas, "Cascadia Mono", monospace; background: #f3eee4; padding: 0 3px; border-radius: 3px; }
pre { background: #f3eee4; padding: 8pt; border-radius: 4px; white-space: pre-wrap; }
table { border-collapse: collapse; width: 100%; margin: 8pt 0; font-size: 9pt; page-break-inside: auto; }
tr { page-break-inside: avoid; }
th { background: #1c1915; color: #f6efe2; text-align: left; font-weight: 600; }
th, td { padding: 4pt 6pt; border-bottom: 1px solid #e3dccf; vertical-align: top; }
tr:nth-child(even) td { background: #faf7f1; }
em { color: #5a5248; font-size: 9pt; }
figure { margin: 10pt 0 4pt; text-align: center; page-break-inside: avoid; }
figure svg { max-width: 100%; height: auto; max-height: 215mm; }
figcaption { font-size: 9pt; font-weight: 600; color: #8a1d19; margin-top: 4pt; }
a { color: #8a1d19; text-decoration: none; }
.cover { height: 296mm; overflow: hidden; box-sizing: border-box; display: flex; flex-direction: column; justify-content: center; page-break-after: always;
  background: #0d0c0b; color: #ece4d4; margin: 0; padding: 0 24mm; }
.cover .k { color: #d4b483; letter-spacing: .25em; font-size: 10pt; text-transform: uppercase; }
.cover h1 { border: 0; font-size: 34pt; color: #f6efe2; page-break-before: avoid; margin: 8pt 0; }
.cover .bar { width: 60mm; height: 4px; background: #b3241f; margin: 10pt 0 16pt; }
.cover p { color: #a39a8b; font-size: 11pt; max-width: 130mm; }
.toc h2 { margin-top: 0; } .toc ol { padding-left: 16pt; } .toc li { margin: 3pt 0; } .toc ul { color: #5a5248; font-size: 9.5pt; }
`;
const TITLES = { business: ['Business Guide', 'The game, its modes, the MVP and the points rating, friends, history and the old app.'],
  technical: ['Technical Guide', 'The system, the two engines, rooms and sockets, the database, how ratings are written, CI/CD and releases.'] };
const today = new Date().toISOString().slice(0, 10), commit = (() => { try { return execFileSync('git', ['rev-parse', '--short', 'HEAD'], { cwd: ROOT, encoding: 'utf8' }).trim(); } catch { return ''; } })();
for (const [book, list] of Object.entries(CHAPTERS)) {
  const body = list.map(name => {
    const path = `${book}/${name}.md`;
    let md = chapters[path]
      .replace(/<!-- fig: ([\w/-]+) \| (.+?) -->\s*```mermaid\n[\s\S]*?```/g, (_, id, t) => `\n<figure>${svgs[id]}<figcaption>${esc(t)}</figcaption></figure>\n`)
      .replace(/<!-- chart: ([\w-]+) -->\s*!\[([^\]]*)\]\([^)]*\)/g, (_, k, alt) => `\n<figure>${svgs['charts/' + k]}<figcaption>${esc(alt)}</figcaption></figure>\n`)
      .replace(/\]\((?!https?:)([^)#]+\.md)\)/g, '](#)');
    return `<section>${marked.parse(md)}</section>`;
  }).join('\n');
  const toc = list.map(name => { const md = chapters[`${book}/${name}.md`]; return `<li>${esc(titleOf(md).replace(/^\d+\.\s*/, ''))}<ul>${[...md.matchAll(/^## (.+)$/gm)].map(h => `<li>${esc(h[1])}</li>`).join('')}</ul></li>`; }).join('');
  const html = `<!doctype html><html><head><meta charset="utf-8"><title>Mafia Dealer: ${TITLES[book][0]}</title><style>${CSS}</style></head><body>
<div class="cover"><div class="k">Mafia Dealer: Party Game</div><h1>${TITLES[book][0]}</h1><div class="bar"></div><p>${TITLES[book][1]}</p>
<p style="margin-top:24pt;font-size:9pt">Built ${today}${commit ? ` from commit ${commit}` : ''}. Every figure names the files it was drawn from.</p></div>
<div class="toc"><h2>Contents</h2><ol start="${book === 'business' ? 1 : 5}">${toc}</ol></div>
${body}</body></html>`;
  await page.setContent(html, { waitUntil: 'load' });
  mkdirSync(join(DIR, 'pdf'), { recursive: true });
  const file = `pdf/Mafia-Dealer-${TITLES[book][0].replace(' ', '-')}.pdf`;
  await page.pdf({ path: join(DIR, file), format: 'A4', printBackground: true, displayHeaderFooter: true, headerTemplate: '<span></span>',
    footerTemplate: `<div style="width:100%;font:8px Segoe UI,Arial;color:#8a7b66;padding:0 16mm;display:flex;justify-content:space-between"><span>Mafia Dealer · ${TITLES[book][0]}</span><span><span class="pageNumber"></span> / <span class="totalPages"></span></span></div>`,
    preferCSSPageSize: true });
  console.log('wrote ' + file);
}
await browser.close();
console.log(`${figures.length} figures (${figures.filter(f => f.chart).length} charts), ${Object.keys(chapters).length} chapters.`);
