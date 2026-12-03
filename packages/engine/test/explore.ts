// Sprint 22 (Part C): the checks every reachable state must pass, any role mix dealt directly, and every possible game
// at a small table (C3, C4). The modes are only deck recipes: the rules never read the mode, so a deck no mode deals
// (the Serial Killer with Cupid at 6) is dealt as a Classic game with its roles replaced.
import assert from 'node:assert/strict';
import { apply, aliveSeats, createGame, DEFAULT_RULES, mvp, nightOptions, seeded, viewFor, winnerOf, type Action, type GameState, type Role, type Rules, type SeatView } from '../src/index.ts';

/** A game at the start of night 1 with exactly these roles (seat i gets roles[i]); the Godfather is the first Mafia,
 *  the Framer and the Silencer the next ones when asked for. */
export function mix(roles: Role[], rules: Partial<Rules> = {}, seats: { framer?: boolean; silencer?: boolean } = {}): GameState {
  const names = roles.map((_, i) => 'P' + (i + 1)), mafia = roles.map((r, i) => (r === 'mafia' ? i : -1)).filter(i => i >= 0);
  const c = createGame({ names, counts: { mafia: Math.max(1, Math.min(mafia.length, Math.floor((names.length - 2) / 2))), doctor: 1, detective: 0 },
    rules: { ...DEFAULT_RULES, nightT: 0, ...rules } }, seeded(1));
  assert.ok(c.ok, !c.ok ? c.error : '');
  const s: GameState = { ...c.state, roles: [...roles], sheikh: mafia[0], rv: 3 };
  delete s.framer; delete s.silencer;
  if (seats.framer && mafia.length >= 2) s.framer = mafia[1];
  if (seats.silencer && mafia.length >= (seats.framer ? 3 : 2)) s.silencer = mafia[seats.framer ? 2 : 1];
  const r = apply(s, { t: 'begin' }, { rng: seeded(1), now: 1_000_000 });
  assert.ok(r.ok);
  return r.state;
}

/** What must hold in every state, whatever the mode (play.ts adds the mode's own checks). */
export function invariants(s: GameState, where = '') {
  assert.deepEqual(JSON.parse(JSON.stringify(s)), s, `${where}: plain JSON`);
  const al = aliveSeats(s), m = al.filter(i => s.roles[i] === 'mafia').length, k = al.filter(i => s.roles[i] === 'killer').length;
  assert.equal(s.alive.length, s.roles.length, `${where}: one seat per player`);
  if (s.sheikh !== undefined) assert.equal(s.roles[s.sheikh], 'mafia', `${where}: the Godfather is a Mafia`);
  if (s.framer !== undefined) assert.ok(s.roles[s.framer] === 'mafia' && s.framer !== s.sheikh, `${where}: the Framer`);
  if (s.silencer !== undefined) assert.ok(s.roles[s.silencer] === 'mafia' && s.silencer !== s.sheikh && s.silencer !== s.framer, `${where}: the Silencer`);
  assert.ok(!(s.roles.includes('sniper') && s.roles.includes('hunter')), `${where}: never the Sniper and the Hunter`);
  if (s.phase === 'end') {
    const w = s.winner;
    assert.ok(w, `${where}: an ended game has a winner`);
    assert.equal(s.hunt ?? null, null, `${where}: nobody aims after the end`);
    if (w === 'citizens') assert.ok(m === 0 && k === 0, `${where}: the town wins only with the Mafia and the Serial Killer gone`);
    if (w === 'mafia') assert.ok(k === 0 && m >= al.length - m, `${where}: the Mafia win at parity`);
    if (w === 'killer') assert.ok(k === 1 && al.length <= 2 && m === 0, `${where}: the Serial Killer alone, or with one non-Mafia`);
    if (w === 'draw') assert.ok(al.length === 0 || (k === 1 && m === 1 && al.length === 2), `${where}: a draw`);
    if (w === 'lovers') assert.ok(al.length === 2 && !!s.lovers && s.lovers.every(x => s.alive[x]), `${where}: the Lovers are the last two`);
    mvpOk(s, where);
  } else if (s.hunt) {
    assert.ok(!s.alive[s.hunt.seat] && s.roles[s.hunt.seat] === 'hunter', `${where}: a dead Hunter aims`);
  } else {
    assert.equal(winnerOf(s), null, `${where}: the game should have ended`);
  }
  // a night can never wait for a pick that can't be made (Sprint 20's Doctor hang)
  if (s.phase === 'night' && !s.hunt) for (const i of al) if (!s.night.done[i]) {
    const o = nightOptions(s, i);
    assert.ok(o.key === 'none' || o.opts.some(x => !x.disabled) || o.skip, `${where}: seat ${i} (${s.roles[i]}) has nothing to pick`);
  }
  if (s.phase === 'vote' && s.silenced != null && s.alive[s.silenced]) assert.equal(s.vote!.votes[s.silenced], 'abstain', `${where}: the silenced player can't vote`);
  if (s.lovers) assert.notEqual(s.lovers[0], s.lovers[1], `${where}: two lovers`);
  for (const [d, q] of s.stats.caught) assert.ok(s.roles[d] === 'detective' && s.roles[q] === 'mafia' && q !== s.sheikh, `${where}: a catch is a Detective reading a real Mafia`);
  assert.ok((s.stats.shots ?? []).length <= 1, `${where}: one bullet`);
  for (const [x, q] of [...(s.stats.shots ?? []), ...(s.stats.hunts ?? [])]) assert.ok(x !== q && !s.alive[q], `${where}: a shot kills`);
}

/** [Quin Q5] an ended game's MVP: from the winning side, never a removed player, nobody on a draw. */
export function mvpOk(s: GameState, where = '') {
  const b = mvp({ winner: s.winner!, roles: s.roles, alive: s.alive, stats: s.stats, sheikh: s.sheikh }), r = b ? s.roles[b.seat] : null;
  if (s.winner === 'draw') return assert.equal(b, null, `${where}: no MVP in a draw`);
  if (!b) return;  // nobody on the winning side is left to name (every one of them removed)
  assert.ok(!(s.stats.removed ?? []).includes(b.seat), `${where}: a removed player is never the MVP`);
  const side = s.winner === 'mafia' ? r === 'mafia' : s.winner === 'jester' ? r === 'jester' : s.winner === 'killer' ? r === 'killer'
    : s.winner === 'lovers' ? !!s.lovers?.includes(b.seat) : r !== 'mafia' && r !== 'killer' && r !== 'jester';
  assert.ok(side, `${where}: the MVP (seat ${b.seat}, ${r}) is on the winning side (${s.winner})`);
}

/** Every move that can change what happens next. Citizens' decoy picks and the order of the night's turns change
 *  nothing, so they get one move; the table decides the vote together ('decide'), which covers every verdict. */
export function moves(s: GameState): Action[] {
  if (s.phase === 'end') return [];
  if (s.hunt) {
    const h = s.hunt.seat, v = viewFor(s, h, 1_000_000) as SeatView;
    return [null, ...(v.huntOpts ?? [])].map(choice => ({ t: 'hunt', seat: h, choice }));
  }
  if (s.phase === 'night') {
    const p = aliveSeats(s).find(i => !s.night.done[i]);
    if (p === undefined) return [];
    const o = nightOptions(s, p), free = o.opts.filter(x => !x.disabled).map(x => x.seat);
    let choices: (number | 'skip' | null)[] = o.key === 'none' ? [null] : o.key === 'citizen' ? [free[0] ?? null] : [...free, ...(o.skip ? ['skip' as const] : [])];
    // the second Mafia on: follow the first one's pick, or split from it once (every target and the tie rule are still met)
    const lead = Object.values(s.night.mafia)[0];
    if (o.key === 'mafia' && lead !== undefined && choices.includes(lead)) choices = [lead, ...choices.filter(c => c !== lead).slice(0, 1)];
    // the night timer runs out on the last one still to play (it ends the night for everyone else the same way)
    const out: Action[] = aliveSeats(s).filter(i => !s.night.done[i]).length === 1 ? [{ t: 'skipPending' }] : [];
    for (const choice of choices) for (const frame of o.frame ? [null, ...o.frame] : [undefined]) for (const silence of o.silence ? [null, ...o.silence] : [undefined])
      for (const pair of o.key === 'cupid' ? free.filter(x => typeof choice === 'number' && x > choice) : [undefined])
        out.push({ t: 'night', seat: p, choice, day: s.day, ...(frame !== undefined ? { frame } : {}), ...(silence !== undefined ? { silence } : {}), ...(pair !== undefined ? { pair } : {}) });
    return out;
  }
  if (s.phase === 'morning') {
    const mayors = aliveSeats(s).filter(i => s.roles[i] === 'mayor' && !s.mayors?.includes(i));
    return [{ t: 'startDay' }, ...mayors.map((seat): Action => ({ t: 'reveal', seat }))];
  }
  if (s.phase === 'day') return [...aliveSeats(s), 'none' as const].map((choice): Action => ({ t: 'decide', choice }));
  if (s.phase === 'verdict') return [{ t: 'nextNight' }];
  return [];
}

/** Every game from this state, up to `days` days (a state reached twice is explored once). Each state passes the
 *  invariants, and a game that hasn't ended always has a move. */
export function explore(start: GameState, { days = 3, cap = 400_000, where = '' } = {}) {
  const seen = new Set<string>(), stack = [start];
  let states = 0, ends = 0;
  while (stack.length) {
    const s = stack.pop()!;
    // what the rest of the game depends on: not the log, the stats or the announcements (the rules never read them)
    const key = JSON.stringify({ ...s, log: null, stats: null, morning: null, verdict: null, timer: null });
    if (seen.has(key)) continue;
    seen.add(key); states++;
    assert.ok(states <= cap, `${where}: more than ${cap} states (raise the cap or lower the days)`);
    invariants(s, where);
    if (s.phase === 'end') { ends++; continue; }
    if (s.day > days) continue;
    const next = moves(s);
    assert.ok(next.length, `${where}: day ${s.day} ${s.phase}: no move, and the game hasn't ended`);
    for (const a of next) {
      const r = apply(s, a, { rng: seeded(1), now: 1_000_000 });
      if (r.ok) stack.push(r.state);
      else assert.ok(a.t === 'skipPending' || a.t === 'reveal', `${where}: a move the options offered was refused: ${JSON.stringify(a)} (${r.error})`);
    }
  }
  return { states, ends };
}

/** One random game from this state (C3): any move, the host's removals, and the open or closed vote now and then.
 *  Every state passes the invariants. Returns the final state. */
export function walk(start: GameState, seed: number, where = ''): GameState {
  const r = seeded(seed), pick = <T>(a: T[]) => a[Math.floor(r() * a.length)];
  let s = start, steps = 0;
  const go = (a: Action) => {
    const res = apply(s, a, { rng: r, now: 1_000_000 + steps * 1000 });
    assert.ok(res.ok, `${where} seed ${seed}: ${JSON.stringify(a)} refused (${!res.ok && res.error})`);
    s = res.state; steps++;
    invariants(s, `${where} seed ${seed} step ${steps}`);
  };
  while (s.phase !== 'end') {
    assert.ok(s.day <= 60, `${where} seed ${seed}: too many days`);
    if (s.phase !== 'vote' && !s.hunt && r() < .02) { go({ t: 'remove', seat: pick(aliveSeats(s)) }); continue; }
    if (s.phase === 'day' && r() < .5) {
      go({ t: 'startVote', open: r() < .5 });
      while ((s.phase as string) === 'vote') {  // go() moves the phase on
        const p = aliveSeats(s).find(i => s.vote!.votes[i] === undefined);
        if (p === undefined || r() < .03) { go({ t: 'skipPending' }); continue; }
        go({ t: 'vote', seat: p, choice: r() < .2 ? 'none' : pick(aliveSeats(s).filter(i => i !== p)), id: s.vote!.id });
      }
      continue;
    }
    const next = moves(s);
    assert.ok(next.length, `${where} seed ${seed}: no move on day ${s.day} (${s.phase})`);
    go(pick(next));
  }
  return s;
}
