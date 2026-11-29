// Sprint 22 (Part C, his ruling of 2026-11-27): the engine tested by roles and small tables instead of 50 games for
// every setup. C1 deals every setup; C2 plays a 3-wise sample of them; C3 plays every pair of roles in decks no mode
// deals; C4 tries every possible game at 5 players; C5 plays random setups on a time budget and shrinks a failure to
// the smallest setup that still fails. BUDGET (ms) sets C5's time: CI 180000, locally 15000.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { DEFAULT_RULES, mafiaRange, maxMafia, MODE_MIN, MODES, replay, seeded, validateSetup, createGame, type Mode, type Role, type Rules } from '../src/index.ts';
import { explore, mix, walk } from './explore.ts';
import { play } from './play.ts';

const KEYS = ['self', 'rep', 'decoy', 'reveal', 'saverev', 'norep'] as const;
const rulesOf = (bits: number) => Object.fromEntries(KEYS.map((k, i) => [k, !!(bits & (1 << i))])) as Partial<Rules>;
interface Setup { mode: Mode; n: number; mafia: number; bits: number }

/** Every setup the app can deal: each mode, size, offered Mafia count and mix of the six rules that count in the lean. */
function setups(): Setup[] {
  const out: Setup[] = [];
  for (let bits = 0; bits < 64; bits++) for (const mode of MODES) for (let n = MODE_MIN[mode]; n <= 20; n++) {
    const range = mafiaRange(mode, n, rulesOf(bits));
    const counts = mode === 'classic' ? Array.from({ length: maxMafia(n) }, (_, i) => i + 1) : range ? Array.from({ length: range.max - range.min + 1 }, (_, i) => range.min + i) : [0];
    for (const mafia of counts) out.push({ mode, n, mafia, bits });
  }
  return out;
}
const ALL = setups();
const fixOf = (x: Setup) => ({ n: x.n, mode: x.mode, mafia: x.mafia, rules: rulesOf(x.bits) });
const label = (x: Setup) => `${x.mode} ${x.n} players, ${x.mafia || 'mode'} Mafia, rules ${JSON.stringify(rulesOf(x.bits))}`;

/** One game of this setup: it plays to the end with every check of play.ts, and its record replays. */
function playOne(x: Setup, seed: number) {
  const g = play(seed, fixOf(x));
  assert.ok(g.state.winner, 'it ended');
  const r = replay(JSON.parse(JSON.stringify(g.rec)));
  assert.ok(r.ok, `${label(x)}: ${!r.ok && r.error}`);
  return g.steps;
}

test('C1: every setup deals a valid deck (inside its range, never the Sniper with the Hunter)', () => {
  for (const x of ALL) {
    const names = Array.from({ length: x.n }, (_, i) => 'P' + i), rules = rulesOf(x.bits);
    const v = validateSetup(names, { mafia: x.mafia, doctor: 1, detective: 1 }, x.mode, false, rules);
    assert.equal(v.error, null, label(x));
    assert.ok(!(v.counts.sniper && v.counts.hunter), label(x));
    if (mafiaRange(x.mode, x.n, rules)) assert.equal(v.counts.mafia, x.mafia, `${label(x)}: the offered count is the dealt count`);
    assert.ok(createGame({ names, counts: { mafia: x.mafia, doctor: 1, detective: 1 }, mode: x.mode, rules: { ...DEFAULT_RULES, ...rules } }, seeded(x.n)).ok, label(x));
  }
  assert.ok(ALL.length > 15_000);
});

test('C2: a 3-wise sample of the setups plays and replays (every triple of mode, size, count and rule values at least once)', () => {
  // the factors of a setup: mode, size, Mafia count, and each of the six rules
  const factors = (x: Setup) => [`m${x.mode}`, `n${x.n}`, `k${x.mafia}`, ...KEYS.map((k, i) => `${k}${(x.bits >> i) & 1}`)];
  const triples = (x: Setup) => { const f = factors(x), out: string[] = [];
    for (let a = 0; a < f.length; a++) for (let b = a + 1; b < f.length; b++) for (let c = b + 1; c < f.length; c++) out.push(`${f[a]}|${f[b]}|${f[c]}`);
    return out; };
  const open = new Set(ALL.flatMap(triples)), r = seeded(22), order = ALL.map(x => ({ x, k: r() })).sort((a, b) => a.k - b.k).map(o => o.x);
  const sample: Setup[] = [];
  for (const x of order) { const t = triples(x).filter(y => open.has(y)); if (t.length) { sample.push(x); t.forEach(y => open.delete(y)); } }
  assert.equal(open.size, 0, 'every triple is covered');
  let seed = 1;
  for (const x of sample) for (let k = 0; k < 3; k++) playOne(x, seed++);
  console.log(`C2: ${sample.length} of ${ALL.length} setups cover every triple; ${seed - 1} games`);
});

// the roles that change what happens (the Mafia's powers are seats, asked for with framer / silencer)
const SPECIAL: Role[] = ['doctor', 'detective', 'sniper', 'hunter', 'jester', 'bodyguard', 'mayor', 'watcher', 'killer', 'cupid'];

test('C3: every pair of roles, in decks no mode deals (5-9 players, 1-3 Mafia, the Framer and the Silencer at times)', () => {
  const r = seeded(3);
  let games = 0;
  for (let a = 0; a < SPECIAL.length; a++) for (let b = a + 1; b < SPECIAL.length; b++) {
    const pair = [SPECIAL[a], SPECIAL[b]];
    if (pair.includes('sniper') && pair.includes('hunter')) continue;
    for (let n = 5; n <= 9; n++) for (let k = 0; k < 4; k++) {
      const m = 1 + Math.floor(r() * Math.min(3, maxMafia(n))), extra = SPECIAL.filter(x => !pair.includes(x) && !(x === 'sniper' && pair.includes('hunter')) && !(x === 'hunter' && pair.includes('sniper')));
      const deck: Role[] = [...Array(m).fill('mafia'), ...pair];
      while (deck.length < n - 1 && r() < .4) { const x = extra.splice(Math.floor(r() * extra.length), 1)[0]; if (x && !(x === 'sniper' && deck.includes('hunter')) && !(x === 'hunter' && deck.includes('sniper'))) deck.push(x); }
      while (deck.length < n) deck.push('citizen');
      const seats = { framer: m >= 2 && r() < .5, silencer: m >= 2 && r() < .5 }, rules = rulesOf(Math.floor(r() * 64));
      walk(mix(deck, { ...rules, skip: r() < .5 }, seats), games + 1, `${deck.join(',')} ${JSON.stringify(seats)}`);
      games++;
    }
  }
  console.log(`C3: ${games} role-mix games`);
});

// C4: decks chosen to put every role, and the pairs that have bitten before, at a 5-player table
const SMALL: [Role[], Partial<Rules>, { framer?: boolean; silencer?: boolean }][] = [
  [['mafia', 'doctor', 'detective', 'citizen', 'citizen'], {}, {}],
  [['mafia', 'mafia', 'killer', 'doctor', 'citizen'], { norep: true, skip: false }, {}],     // Sprint 21's empty Mafia pick
  [['mafia', 'mayor', 'doctor', 'citizen', 'citizen'], { self: false, rep: true }, {}],      // Sprint 20's Doctor hang
  [['mafia', 'killer', 'cupid', 'citizen', 'citizen'], {}, {}],                              // the Serial Killer with Cupid
  [['mafia', 'cupid', 'doctor', 'jester', 'citizen'], {}, {}],
  [['mafia', 'mafia', 'detective', 'watcher', 'citizen'], {}, { framer: true }],
  [['mafia', 'mafia', 'doctor', 'detective', 'citizen'], {}, { silencer: true }],
  [['mafia', 'hunter', 'jester', 'doctor', 'citizen'], {}, {}],
  [['mafia', 'sniper', 'bodyguard', 'doctor', 'citizen'], {}, {}],
  [['mafia', 'killer', 'hunter', 'doctor', 'citizen'], {}, {}],
  [['mafia', 'killer', 'bodyguard', 'detective', 'citizen'], { decoy: false, saverev: true }, {}],
  [['mafia', 'mayor', 'cupid', 'detective', 'citizen'], { reveal: false }, {}],
];

// the restrictive rules all on: where "nothing left to pick" lives (both old bugs were of that kind)
const STRICT: Partial<Rules> = { norep: true, rep: true, self: false, skip: false };

test('C4: every possible game at a 5-player table: every pair of roles with 1 and 2 Mafia, default and strict rules (two days), and the chosen decks (three days)', () => {
  let states = 0, ends = 0, tables = 0;
  const run = (roles: Role[], rules: Partial<Rules>, seats: { framer?: boolean; silencer?: boolean }, days: number) => {
    const r = explore(mix(roles, rules, seats), { days, where: `${roles.join(',')} ${JSON.stringify(rules)} ${JSON.stringify(seats)}` });
    states += r.states; ends += r.ends; tables++;
  };
  for (let a = 0; a < SPECIAL.length; a++) for (let b = a + 1; b < SPECIAL.length; b++) {
    const pair = [SPECIAL[a], SPECIAL[b]];
    if (pair.includes('sniper') && pair.includes('hunter')) continue;
    for (const m of [1, 2]) for (const rules of [{}, STRICT]) {
      const deck: Role[] = [...Array(m).fill('mafia'), ...pair];
      while (deck.length < 5) deck.push('citizen');
      run(deck, rules, {}, 2);
    }
  }
  for (const [roles, rules, seats] of SMALL) run(roles, rules, seats, 3);
  console.log(`C4: ${tables} tables, ${states} states, ${ends} endings`);
});

/** One step at a time while the setup still fails: a player fewer, a Mafia fewer, or one rule off. */
function shrink(x: Setup, failsAt: (y: Setup) => boolean): Setup {
  const has = (y: Setup) => ALL.find(z => z.mode === y.mode && z.n === y.n && z.mafia === y.mafia && z.bits === y.bits);
  let best = x;
  for (let moved = true; moved;) {
    moved = false;
    const steps = [{ ...best, n: best.n - 1 }, { ...best, n: best.n - 1, mafia: best.mafia - 1 }, { ...best, mafia: best.mafia - 1 },
      ...KEYS.map((_, i) => ({ ...best, bits: best.bits & ~(1 << i) })).filter(y => y.bits !== best.bits)];
    for (const y of steps) { const z = has(y); if (z && failsAt(z)) { best = z; moved = true; break; } }
  }
  return best;
}

test('C5 shrinks: a planted failure (7+ players with "not twice" on) shrinks to exactly 7 players and only that rule', () => {
  const NOREP = 1 << KEYS.indexOf('norep'), planted = (y: Setup) => y.n >= 7 && (y.bits & NOREP) !== 0;
  for (const x of ALL.filter(y => y.mode === 'classic' && y.n === 18 && y.bits === 63)) {
    const best = shrink(x, planted);
    assert.deepEqual([best.n, best.bits, best.mafia], [7, NOREP, 1], `from ${label(x)}`);
  }
});

test('C5: random setups on a time budget; a failure is shrunk to the smallest setup that still fails', () => {
  const budget = Number(process.env.BUDGET ?? 15_000), until = Date.now() + budget, r = seeded(Date.now() % 1e9);
  const fails = (x: Setup, seed: number) => { try { playOne(x, seed); return null; } catch (e) { return e as Error; } };
  let games = 0;
  while (Date.now() < until) {
    const x = ALL[Math.floor(r() * ALL.length)], seed = 1 + Math.floor(r() * 1e9);
    games++;
    if (!fails(x, seed)) continue;
    const best = shrink(x, y => Array.from({ length: 40 }, (_, i) => i + 1).some(s => fails(y, s)));
    const s1 = Array.from({ length: 40 }, (_, i) => i + 1).find(s => fails(best, s)) ?? seed;
    assert.fail(`C5 found a failure, shrunk to: ${label(best)}, seed ${s1} (first found at ${label(x)}, seed ${seed}): ${fails(best, s1)?.message}`);
  }
  console.log(`C5: ${games} random games in ${budget / 1000} s`);
});
