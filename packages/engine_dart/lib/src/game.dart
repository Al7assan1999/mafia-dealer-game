// The game as a state machine: apply(state, action) -> new state + events (packages/engine/src/game.ts).
// Where the TypeScript iterates object keys, this iterates the same way: seat keys ascending (JavaScript orders
// integer keys first, ascending), then other keys ('skip', 'none') in insertion order; sorts are stable.
import 'dart:math' as math;

import 'types.dart';

List<int> aliveSeats(GameState s) => [for (var i = 0; i < s.alive.length; i++) if (s.alive[i]) i];
bool _seatOk(GameState s, Object? i) => i is int && i >= 0 && i < s.names.length;

/// Keys of a count map in JavaScript's order: integer keys ascending, then the rest in insertion order.
List<String> _jsKeys(Map<String, int> c) {
  final ints = c.keys.where((k) => int.tryParse(k) != null).map(int.parse).toList()..sort();
  return [...ints.map((x) => '$x'), ...c.keys.where((k) => int.tryParse(k) == null)];
}

/// What seat p may pick tonight (the target buttons).
NightOptions nightOptions(GameState s, int p) {
  final r = s.roles[p], R = s.rules, rv = s.rv != null;
  // the Jester, and the Sniper once his bullet is spent (1.1.0: or on night 1), pick like a Citizen; 1.3.0: the Hunter
  // and the Mayor too
  // 1.4.0: Cupid links his couple on night 1 only, then picks like a Citizen
  final k0 = r == Role.jester || r == Role.hunter || r == Role.mayor || (r == Role.cupid && s.day != 1) ||
          (r == Role.sniper && (s.shotUsed || (rv && s.day == 1))) ? 'citizen' : r.name,
      key = k0 == 'citizen' && !R.decoy ? 'none' : k0;
  final res = NightOptions(key);
  if (r == Role.mayor && !s.mayors.contains(p)) res.reveal = true; // pass-and-play: reveal himself in the morning
  if (key == 'none') return res;
  int mates(bool Function(Object v) pred) => s.night.mafia.entries.where((e) => e.key != p && pred(e.value)).length;
  final past = rv && r == Role.detective ? readsOf(s) : null; // 1.1.0: never the same player twice
  final sh = s.sheikh, shPick = r == Role.mafia && sh != null && sh != p && s.alive[sh] ? s.night.mafia[sh] : null;
  for (final j in aliveSeats(s)) {
    final o = NightOption(j, j == p)..sheikh = shPick == j;
    if (r == Role.mafia && s.roles[j] == Role.mafia) { o.disabled = true; o.teammate = j != p; }
    if (r == Role.mafia && R.norep && s.lastTarget == j) { o.disabled = true; o.lastTarget = true; }
    if (r == Role.doctor) {
      if (j == p && !R.self) o.disabled = true;
      if (R.rep && s.lastProt[p] == j) { o.disabled = true; o.lastNight = true; }
    }
    if (r == Role.doctor && s.mayors.contains(j)) { o.disabled = true; o.mayor = true; } // 1.3.0: a revealed Mayor
    if ((key == 'detective' || key == 'sniper' || key == 'bodyguard' || key == 'watcher' || key == 'killer') && j == p) o.disabled = true;
    if (key == 'bodyguard' && s.lastGuard[p] == j) { o.disabled = true; o.lastNight = true; }
    if (past != null && past.containsKey(j)) { o.disabled = true; o.check = past[j]; }
    if (r == Role.mafia) o.mateVotes = mates((v) => v == j);
    res.opts.add(o);
  }
  if (r == Role.mafia && R.skip && !s.skipUsed) {
    res.skipMateVotes = mates((v) => v == 'skip');
    res.skipSheikh = shPick == 'skip';
  }
  if (key == 'sniper') res.skipMateVotes = 0; // keep the bullet
  if (r == Role.mafia && p == s.framer) res.frame = [for (final j in aliveSeats(s)) if (s.roles[j] != Role.mafia) j]; // 1.3.0: never a teammate
  // 1.4.0: the Silencer: anyone but himself and his last pick (teammates too, R8)
  if (r == Role.mafia && p == s.silencer) res.silence = [for (final j in aliveSeats(s)) if (j != p && j != s.lastSilence) j];
  // everyone else is already checked: nothing to pick tonight. 1.3.0: the same for any power left with no target, so a
  // night can never wait for a pick that can't be made
  if ((past != null || rv) && res.opts.every((o) => o.disabled) && !res.canSkip) return NightOptions('none')..reveal = res.reveal;
  return res;
}

/// 1.1.0: the players the Detectives checked on earlier nights (in the order first checked).
Set<int> checkedBefore(GameState s) => {for (final e in s.log) if (e is NightLog) ...e.checked};

/// 1.3.0: what each check read (seat → Mafia?), in the order first checked. A Framer's game keeps the reads in the log;
/// older games work them out from the roles, as before.
Map<int, bool> readsOf(GameState s) {
  final m = <int, bool>{};
  for (final e in s.log) {
    if (e is! NightLog) continue;
    for (var k = 0; k < e.checked.length; k++) {
      final q = e.checked[k];
      m[q] = e.read != null ? e.read![k] : s.roles[q] == Role.mafia && q != s.sheikh;
    }
  }
  return m;
}

/// A lover's side (what the partner learns, and what makes a couple mixed). 1.6.0 (E-B1, E-B2): the Serial Killer is his
/// own side; the Jester counts as town (E-B5, E-B15).
String sideOf(Role r) => r == Role.mafia ? 'mafia' : r == Role.killer ? 'killer' : 'town';

/// 1.6.0 (docs/sprint-23-prd.md C2): with "Reveal roles" on, in the morning or the day, one more night kill gives the
/// Mafia as many players as everyone else, and nobody alive could stop or undo it (a Doctor, a Bodyguard, the Serial
/// Killer, a Hunter, a Sniper: [Quin Q3] whether his bullet is spent is secret), and nobody was removed (their roles stay
/// secret). [Quin Q13] With Cupid in the deck and no broken heart yet a couple may live (a skipped link is secret): no line.
bool mafiaCanWinTonight(GameState s) {
  if (!s.rules.reveal || s.hunt != null || (s.phase != Phase.morning && s.phase != Phase.day)) return false;
  final a = aliveSeats(s), m = a.where((i) => s.roles[i] == Role.mafia).length, l = s.lovers;
  // a removed player's role is never shown, so after a removal the count isn't public: no line
  if (m == 0 || (l != null && s.alive[l.$1] && s.alive[l.$2]) || s.stats.removed.isNotEmpty || (s.roles.contains(Role.cupid) && s.stats.hearts.isEmpty)) return false;
  const stop = [Role.doctor, Role.bodyguard, Role.killer, Role.hunter, Role.sniper];
  if (a.any((i) => stop.contains(s.roles[i]))) return false;
  return m == a.length - m - 1;
}

/// Winner when the Mafia are all gone, or as many as everyone else. 1.4.0 (R3): a mixed couple who are the last two win;
/// while the Serial Killer lives nobody else wins: he wins alone or as one of two with a non-Mafia, and he with one
/// Mafia is a draw; nobody left is a draw.
Winner? winnerOf(GameState s) {
  final a = aliveSeats(s), m = a.where((i) => s.roles[i] == Role.mafia).length, k = a.where((i) => s.roles[i] == Role.killer).length, l = s.lovers;
  if (a.isEmpty) return Winner.draw;
  if (l != null && a.length == 2 && a.contains(l.$1) && a.contains(l.$2) && sideOf(s.roles[l.$1]) != sideOf(s.roles[l.$2])) return Winner.lovers;
  if (k > 0) return a.length == k ? Winner.killer : a.length == 2 ? (m > 0 ? Winner.draw : Winner.killer) : null;
  return m == 0 ? Winner.citizens : m >= a.length - m ? Winner.mafia : null;
}

/// Seconds left on the discussion timer at `now`.
int timerLeft(GameState s, int now) {
  final t = s.timer;
  return t.running ? math.max(0, t.left - ((now - t.at) / 1000).floor()) : t.left;
}

/// Applies an action. Never changes the given state.
Applied apply(GameState prev, Action a, Ctx ctx) {
  final r = _apply(prev, a, ctx), s = r.state;
  // 1.5.0: who left the game, in order (for the MVP's "longest survivor")
  if (s != null) { for (var i = 0; i < s.alive.length; i++) { if (!s.alive[i] && prev.alive[i]) s.stats.order.add(i); } }
  return r;
}

Applied _apply(GameState prev, Action a, Ctx ctx) {
  final s = prev.copy(), ev = <GameEvent>[];
  Applied fail(String e) => Applied.fail(e);
  void phase(Phase p) { s.phase = p; ev.add(PhaseEvent(p, s.day)); }
  void log(GameEvent e) { s.log.add(e); ev.add(e); }
  void pauseTimer() { s.timer = DayTimer(false, timerLeft(s, ctx.now), 0); }
  void startNight() {
    s.night = Night(endsAt: s.rules.nightT != 0 ? ctx.now + s.rules.nightT * 1000 : 0);
    s.morning = null; s.verdict = null; s.vote = null;
    s.silenced = null; // 1.4.0: a silence lasts one day
    phase(Phase.night);
  }
  bool checkWin(Lead? lead, [Winner? forced]) {
    final w = forced ?? winnerOf(s);
    if (w == null) return false;
    if (w != Winner.citizens && forced == null && s.hunt != null) return false; // 1.3.0: the Hunter shoots first (E-H1); 1.4.0: before any win but the town's
    s.hunt = null;
    pauseTimer(); s.winner = w; log(WinLog(w, lead)); phase(Phase.end);
    return true;
  }
  /// 1.3.0: a Hunter who just died takes aim before the game goes on, unless the town has already won (E-H2).
  void takeAim(List<int> seats, String from) {
    final h = seats.where((x) => s.roles[x] == Role.hunter).firstOrNull;
    if (h != null && winnerOf(s) != Winner.citizens) s.hunt = (seat: h, from: from, endsAt: s.rules.nightT != 0 ? ctx.now + s.rules.nightT * 1000 : 0);
  }
  /// 1.4.0: a lover just died: the other dies too ("of a broken heart"), once. Returns who did.
  List<int> heartbreak(List<int> dead) {
    final l = s.lovers, out = <int>[];
    if (l != null) {
      for (final (x, y) in [(l.$1, l.$2), (l.$2, l.$1)]) {
        if (dead.contains(x) && s.alive[y]) { s.alive[y] = false; out.add(y); s.stats.hearts.add(y); }
      }
    }
    return out;
  }
  void shoot(int? target) {
    final h = s.hunt!;
    s.hunt = null;
    if (target != null) { s.alive[target] = false; s.stats.hunts.add((h.seat, target)); }
    final hearts = target != null ? heartbreak([target]) : <int>[];
    log(HuntLog(s.day, h.seat, target, h.from, hearts.isNotEmpty ? hearts : null));
    checkWin(target != null ? Lead('killed', target) : Lead(h.from == 'night' ? 'killed' : 'votedOut', h.seat));
  }

  void resolveNight() {
    // the Mafia's decision: the most votes among the living Mafia. A tie (1.0.0) goes to the Sheikh's pick, even one
    // nobody else made; with no pick from him (out, or didn't vote) to the lowest seat that voted for a tied pick.
    // Older games: a tie kills nobody (tieSkip, without spending the skip) or, before Sprint 7, a random pick.
    // 1.0.0: only the living count (a Mafia or the Sniper removed mid-night after choosing has no say)
    bool live(MapEntry<int, Object> e) => s.sheikh == null || s.alive[e.key];
    final votes = s.night.mafia.entries.where(live).toList(); // seats ascending
    int? target;
    var skip = false;
    if (votes.isNotEmpty) {
      final c = <String, int>{};
      for (final e in votes) { c['${e.value}'] = (c['${e.value}'] ?? 0) + 1; }
      final max = c.values.reduce(math.max), top = _jsKeys(c).where((k) => c[k] == max).toList();
      String? w;
      final sh = s.sheikh;
      if (sh == null) {
        w = top.length > 1 && s.rules.tieSkip ? null : top[(ctx.rng() * top.length).floor()];
      } else if (top.length == 1) {
        w = top[0];
      } else {
        final sv = s.alive[sh] ? s.night.mafia[sh] : null;
        if (sv != null) s.stats.decisive.add(sh); // 1.7.0: his pick broke the split
        w = sv != null ? '$sv' : '${votes.firstWhere((e) => top.contains('${e.value}')).value}';
      }
      if (w == 'skip') { skip = true; s.skipUsed = true; } else if (w != null) { target = int.parse(w); }
    }
    // the Sniper's one bullet: nothing stops it, not even the Doctor
    final sn = s.night.sniper.entries.where(live).where((e) => e.value != 'skip').firstOrNull, aim = sn?.value as int?;
    // 1.1.0, the Bodyguard: a kill or a shot at the player he guards goes to him instead (then the Doctor's save is
    // looked at for him; a bullet nobody stops)
    final bg = s.rv != null && s.roles.contains(Role.bodyguard);
    final guards = bg ? s.night.bodyguard.entries.where((e) => s.sheikh == null || s.alive[e.key]).toList() : <MapEntry<int, int?>>[];
    final took = s.stats.guards.length;
    int? cover(int? t) {
      final g = t == null || !s.alive[t] ? null : guards.where((e) => e.value == t && e.key != t).firstOrNull; // [Quin Q3] not for a removed player
      if (g == null) return t;
      final gs = s.stats.guards;
      var dup = false;
      for (var i = took; i < gs.length; i++) { if (gs[i].$1 == g.key && gs[i].$2 == t) dup = true; }
      if (!dup) gs.add((g.key, t!));
      return g.key;
    }
    // 1.4.0: the Serial Killer's kill: the Bodyguard covers it and the Doctor saves it, as the Mafia's (R2)
    final kp = s.night.killer.entries.where((e) => s.sheikh == null || s.alive[e.key]).where((e) => e.value != null).firstOrNull, kaim = kp?.value;
    final victim = cover(target), shot = cover(aim), kvictim = cover(kaim);
    final doc = s.night.doctor.entries.where((e) => e.value != null).map((e) => (e.key, e.value!)).toList();
    final prot = doc.map((d) => d.$2).toSet();
    s.lastProt = s.night.copy().doctor;
    if (bg) s.lastGuard = s.night.copy().bodyguard;
    final saved = victim != null && prot.contains(victim), dead = victim != null && !saved ? victim : null;
    final kept = saved && shot != victim; // a save the Sniper didn't undo
    final ksaved = kvictim != null && prot.contains(kvictim), kdead = kvictim != null && !ksaved ? kvictim : null, kkept = ksaved && shot != kvictim && kvictim != victim;
    // 1.4.0: Cupid's couple (night 1; not if the host removed him) and the Silencer's pick, before anyone dies
    final cu = s.day == 1 ? s.night.cupid.entries.where((e) => s.alive[e.key]).firstOrNull : null, link = cu?.value;
    if (link != null) { s.lovers = link; s.stats.lovers = link; }
    final sil = s.silencer != null && s.alive[s.silencer!] ? s.night.silence[s.silencer!] : null;
    // 1.3.0, before anyone dies (the night is one moment): the Framer's frame (not if the host removed him), what the
    // checks read, and who visited whom for the Watcher. One Mafia goes to the victim: the Sheikh if he voted for him,
    // else the lowest seat that did (E-W1).
    final fr = s.framer, framed = fr != null && s.alive[fr] ? s.night.frame[fr] : null;
    final checks = s.night.detective.values.whereType<int>().toList();
    final reads = [for (final q in checks) (s.roles[q] == Role.mafia && q != s.sheikh) || q == framed];
    // 1.7.0: each check, for the performance points (a framed check and the Godfather's are nobody's fault)
    for (final e in s.night.detective.entries) {
      final q = e.value;
      if (q != null && s.alive[e.key]) {
        s.stats.checks.add((e.key, q, q == framed && s.roles[q] != Role.mafia ? 'framed' : s.roles[q] != Role.mafia ? 'miss' : q == s.sheikh ? 'gf' : 'hit'));
      }
    }
    if (sil != null) s.stats.silences.add((s.silencer!, sil));
    final voters = target == null ? <int>[] : [for (final e in votes) if (e.value == target) e.key];
    final visits = <(int, int)>[
      for (final d in doc) (d.$1, d.$2),
      for (final g in guards) if (g.value != null) (g.key, g.value!),
      for (final e in s.night.detective.entries) if (e.value != null) (e.key, e.value!),
      if (framed != null) (fr!, framed),
      if (aim != null) (sn!.key, aim),
      if (voters.isNotEmpty) (s.sheikh != null && voters.contains(s.sheikh) ? s.sheikh! : voters.reduce(math.min), target!),
      if (kaim != null) (kp!.key, kaim),
      if (cu != null) ...[(cu.key, cu.value.$1), (cu.key, cu.value.$2)],
      if (sil != null) (s.silencer!, sil),
    ];
    final watch = [
      for (final e in s.night.watch.entries)
        if ((s.sheikh == null || s.alive[e.key]) && e.value != null)
          (e.key, e.value!, ({for (final v in visits) if (v.$2 == e.value && v.$1 != e.key) v.$1}.toList()..sort())),
    ];
    if (dead != null) s.alive[dead] = false;
    if (kdead != null) { s.alive[kdead] = false; s.stats.skKills.add((kp!.key, kdead)); }
    if (shot != null) { s.alive[shot] = false; s.shotUsed = true; s.stats.shots.add((sn!.key, shot)); }
    if (shot != null && aim != null && shot != aim) s.stats.aims.add((sn!.key, aim)); // 1.5.0 [Quin Q14] a Bodyguard took it
    final hearts = heartbreak([?dead, ?kdead, ?shot]);
    if (s.silencer != null) { s.silenced = sil != null && s.alive[sil] ? sil : null; s.lastSilence = sil; }
    final newRoles = s.roles.contains(Role.killer) || s.roles.contains(Role.cupid);
    log(NightLog(s.day, skip ? 'skip' : victim == null ? 'none' : saved ? 'saved' : 'kill', skip ? null : victim,
        doc.map((d) => d.$2).toList(), checks, shot,
        bg ? guards.map((e) => e.value).whereType<int>().toList() : null,
        fr != null ? reads : null, fr != null && framed != null ? (seat: framed, hit: checks.contains(framed)) : null,
        s.roles.contains(Role.watcher) ? watch : null,
        s.roles.contains(Role.killer) ? (k: kvictim == null ? 'none' : ksaved ? 'saved' : 'kill', seat: kvictim) : null,
        link, hearts.isNotEmpty ? hearts : null, sil, s.silencer != null, target != null && target != victim ? target : null));
    s.lastTarget = target;
    if (kept) { for (final d in doc) { if (d.$2 == victim) s.stats.saves.add(d.$1); } }
    if (kkept) { for (final d in doc) { if (d.$2 == kvictim) s.stats.saves.add(d.$1); } }
    if (dead != null) { s.stats.first ??= dead; s.stats.kills.add(dead); }
    // 1.5.0: each Mafia who voted for the kill that landed (the MVP's points)
    if (dead != null) { for (final e in votes) { if (e.value == target) s.stats.hits.add((e.key, dead)); } }
    if (kdead != null && kdead != dead) { s.stats.first ??= kdead; s.stats.kills.add(kdead); }
    for (final e in s.night.detective.entries) {
      final p = e.key, q = e.value;
      if (q != null && s.roles[q] == Role.mafia && q != s.sheikh && !s.stats.caught.any((x) => x.$1 == p && x.$2 == q)) s.stats.caught.add((p, q));
    }
    // the morning names the dead in seat order: nobody can tell which death was the Sniper's
    final deaths = {?dead, ?kdead, ?shot}.toList()..sort();
    s.morning = Morning(deaths.firstOrNull, kept && s.rules.saverev ? target : null, deaths.length > 1 ? deaths[1] : null, // [Quin Q2, B15]
        newRoles ? deaths : null, newRoles ? hearts : null);
    // the death that decides the game leads its announcement: a Mafia shot by the Sniper when the town wins
    final lead = deaths.where((x) => s.roles[x] == Role.mafia && !aliveSeats(s).any((i) => s.roles[i] == Role.mafia)).firstOrNull ?? dead ?? kdead ?? shot;
    // 1.3.0, pass-and-play: a Mayor who chose to reveal himself on his turn, if he lived
    for (final m in s.night.reveal) {
      if (s.alive[m]) { s.mayors.add(m); s.stats.mayors.add(m); log(RevealLog(s.day, m)); }
    }
    takeAim([...deaths, ...hearts], 'night');
    if (checkWin(lead != null ? Lead('killed', lead) : hearts.isNotEmpty ? Lead('killed', hearts.first) : null)) return;
    phase(Phase.morning);
  }

  void verdict(int? out, String kind, List<TallyLine>? tally) {
    pauseTimer();
    if (out != null) { s.alive[out] = false; s.stats.outs.add(out); }
    // 1.5.0: who voted for him (the MVP's points)
    if (out != null && s.vote != null) {
      for (final e in s.vote!.votes.entries) {
        if (e.value != out) continue;
        s.stats.votes.add((e.key, out));
        if (s.mayors.contains(e.key)) s.stats.mayorVotes.add((e.key, out)); // 1.7.0: after he revealed
      }
    }
    // 1.7.0: the Jester's votes that day; the player the Framer framed last night, voted out and not Mafia
    for (final line in tally ?? const <TallyLine>[]) {
      if (line.k is int && s.roles[line.k as int] == Role.jester) s.stats.jesterVotes.add((line.k as int, line.n));
    }
    final lastFrame = s.log.whereType<NightLog>().lastOrNull?.frame;
    if (out != null && s.framer != null && lastFrame?.seat == out && s.roles[out] != Role.mafia) s.stats.framedOut.add((s.framer!, out));
    s.verdict = Verdict(out, kind, tally);
    final hearts = out != null ? heartbreak([out]) : <int>[]; // 1.4.0: a lover voted out takes the other with him
    log(DayLog(s.day, out, kind, tally, hearts.isNotEmpty ? hearts : null));
    if (out != null) takeAim([out, ...hearts], 'day');
    // the Jester wins alone when the day vote puts him out
    if (checkWin(out != null ? Lead('votedOut', out) : null, out != null && s.roles[out] == Role.jester ? Winner.jester : null)) return;
    phase(Phase.verdict);
  }

  void tally() {
    final c = <String, int>{};
    for (final e in s.vote!.votes.entries) { // 1.3.0: a revealed Mayor's vote counts twice
      final v = e.value;
      if (v != 'abstain' && (s.rules.skipVote || v != 'none')) c['$v'] = (c['$v'] ?? 0) + (s.mayors.contains(e.key) ? 2 : 1);
    }
    if (c.isEmpty) return verdict(null, 'skipped', []);
    final max = c.values.reduce(math.max), keys = _jsKeys(c), top = keys.where((k) => c[k] == max).toList();
    final order = [for (var i = 0; i < keys.length; i++) i]..sort((x, y) => c[keys[y]]! - c[keys[x]]! != 0 ? c[keys[y]]! - c[keys[x]]! : x - y);
    final lines = order.map((i) => TallyLine(keys[i] == 'none' ? 'none' : int.parse(keys[i]), c[keys[i]]!)).toList();
    if (top.length > 1) {
      verdict(null, 'tie', lines);
    } else if (top[0] == 'none') {
      verdict(null, 'skipped', lines);
    } else {
      verdict(int.parse(top[0]), 'out', lines);
    }
  }

  /// Moves on once everyone alive has acted or voted.
  void settle() {
    if (s.phase == Phase.night && aliveSeats(s).every(s.night.done.contains)) {
      resolveNight();
    } else if (s.phase == Phase.vote && aliveSeats(s).every(s.vote!.votes.containsKey)) {
      tally();
    }
  }

  switch (a.t) {
    case 'begin':
      if (s.phase != Phase.deal) return fail('phase');
      startNight();

    case 'night':
      if (s.phase != Phase.night) return fail('phase');
      if (a.day != null && a.day != s.day) return fail('stale');
      if (!_seatOk(s, a.seat)) return fail('seat');
      final seat = a.seat!;
      if (!s.alive[seat]) return fail('dead');
      if (s.night.done.contains(seat)) return fail('done');
      final no = nightOptions(s, seat);
      // [Quin Q1] 1.1.0: "nothing to pick" takes no pick (older records sent anything there)
      final ok = no.key == 'none' ? s.rv == null || a.choice == null : a.choice == 'skip' ? no.canSkip : no.opts.any((o) => o.seat == a.choice && !o.disabled);
      if (!ok) return fail('choice');
      // 1.3.0: the Framer's frame (null = none) and a Mayor's "reveal me in the morning" (pass-and-play)
      if (a.hasFrame && !(no.frame != null && (a.frame == null || no.frame!.contains(a.frame)))) return fail('choice');
      if (a.reveal != null && !(a.reveal == false || no.reveal)) return fail('choice');
      // 1.4.0: Cupid's second lover (another living player), the Silencer's pick (null = nobody)
      if (no.key == 'cupid' ? !(a.hasPair && _seatOk(s, a.pair) && s.alive[a.pair!] && a.pair != a.choice) : a.hasPair) return fail('choice');
      if (a.hasSilence && !(no.silence != null && (a.silence == null || no.silence!.contains(a.silence)))) return fail('choice');
      final r = s.roles[seat];
      if (no.key == 'killer') s.night.killer[seat] = a.choice as int?;
      if (no.key == 'cupid') s.night.cupid[seat] = (a.choice as int, a.pair!);
      if (a.silence != null) s.night.silence[seat] = a.silence;
      if (r == Role.watcher) s.night.watch[seat] = a.choice as int?;
      if (a.frame != null) s.night.frame[seat] = a.frame;
      if (a.reveal == true) s.night.reveal.add(seat);
      // 1.4.0 (found by the every-combination test): a Mafia with no target left (only the Serial Killer they hit last,
      // under "not twice") picks nothing, and nothing is no vote
      if (r == Role.mafia && a.choice != null) s.night.mafia[seat] = a.choice!;
      // [S22, found by the small-table test] a Doctor with nobody he may protect picks nothing (it crashed here, on the phone)
      if (r == Role.doctor) s.night.doctor[seat] = a.choice as int?;
      if (r == Role.detective) s.night.detective[seat] = a.choice as int?; // 1.1.0: null when everyone is checked
      if (no.key == 'sniper') s.night.sniper[seat] = a.choice!;
      if (r == Role.bodyguard) s.night.bodyguard[seat] = a.choice as int?;
      s.night.done.add(seat);
      settle();

    case 'skipPending': // "Continue anyway" for offline players, or the night timer ran out (no seats = everyone pending)
      final h = s.hunt;
      if (h != null) { // 1.3.0: the Hunter holds fire
        if (a.seats != null && !a.seats!.contains(h.seat)) return fail('seat');
        shoot(null);
        return Applied(s, ev);
      }
      if (s.phase != Phase.night && s.phase != Phase.vote) return fail('phase');
      final seats = a.seats ?? aliveSeats(s);
      if (!seats.every((i) => _seatOk(s, i))) return fail('seat');
      for (final i in seats) {
        if (!s.alive[i]) continue;
        if (s.phase == Phase.night) {
          s.night.done.add(i);
        } else {
          s.vote!.votes.putIfAbsent(i, () => 'abstain');
        }
      }
      if (s.phase == Phase.night && a.seats == null) s.night.endsAt = 0;
      settle();

    case 'hunt': // 1.3.0: the dead Hunter's shot
      final h = s.hunt;
      if (h == null) return fail('phase');
      if (a.seat != h.seat) return fail('seat');
      final ch = a.choice;
      if (!a.hasChoice || !(ch == null || (_seatOk(s, ch) && s.alive[ch as int] && ch != a.seat))) return fail('choice');
      shoot(ch as int?);

    case 'reveal': // 1.3.0: a Mayor reveals himself, before the vote
      if (s.phase != Phase.morning && s.phase != Phase.day) return fail('phase');
      if (!_seatOk(s, a.seat)) return fail('seat');
      final seat = a.seat!;
      if (!s.alive[seat]) return fail('dead');
      if (s.roles[seat] != Role.mayor || s.mayors.contains(seat)) return fail('choice');
      s.mayors.add(seat);
      s.stats.mayors.add(seat); // 1.5.0: the MVP's points
      log(RevealLog(s.day, seat));

    case 'startDay':
      if (s.hunt != null) return fail('hunt');
      if (s.phase != Phase.morning) return fail('phase');
      s.timer = DayTimer(false, s.rules.timer, 0);
      phase(Phase.day);

    case 'timer':
      if (s.phase != Phase.day) return fail('phase');
      if (a.op == 'start') {
        if (!s.timer.running) s.timer = DayTimer(true, s.timer.left, ctx.now);
      } else if (a.op == 'pause') {
        pauseTimer();
      } else if (a.op == 'reset') {
        s.timer = DayTimer(false, s.rules.timer, 0);
      } else if (a.op == 'add') {
        final sec = a.sec;
        if (sec == null || sec <= 0 || sec > 3600) return fail('choice');
        s.timer = DayTimer(s.timer.running, timerLeft(s, ctx.now) + sec, s.timer.running ? ctx.now : 0);
      } else {
        return fail('unknown');
      }

    case 'startVote':
      if (s.phase != Phase.day) return fail('phase');
      pauseTimer();
      s.vote = Vote(ctx.now, a.open == true, null, s.rules.voteT != 0 ? ctx.now + s.rules.voteT * 1000 : null); // 1.6.0: the vote timer
      // 1.4.0 (D7): the silenced player can't vote: he abstains from the start
      final sd = s.silenced;
      if (sd != null && s.alive[sd]) s.vote!.votes[sd] = 'abstain';
      phase(Phase.vote);

    case 'vote':
      if (s.phase != Phase.vote) return fail('phase');
      if (a.id != null && a.id != s.vote!.id) return fail('stale');
      if (!_seatOk(s, a.seat)) return fail('seat');
      final seat = a.seat!;
      if (!s.alive[seat]) return fail('dead');
      if (s.vote!.votes.containsKey(seat)) return fail('done');
      final ch = a.choice;
      if (!(ch == 'none' || (_seatOk(s, ch) && s.alive[ch as int] && ch != seat))) return fail('choice');
      s.vote!.votes[seat] = ch!;
      settle();

    case 'decide': // the table decides together (one phone)
      if (s.phase != Phase.day) return fail('phase');
      final ch = a.choice;
      if (!(ch == 'none' || (_seatOk(s, ch) && s.alive[ch as int]))) return fail('choice');
      verdict(ch == 'none' ? null : ch as int, ch == 'none' ? 'skipped' : 'out', null);

    case 'nextNight':
      if (s.hunt != null) return fail('hunt');
      if (s.phase != Phase.verdict) return fail('phase');
      s.day++;
      startNight();

    case 'remove': // the host removes a player mid-game: counts as an elimination
      if (s.phase == Phase.deal || s.phase == Phase.end) return fail('phase');
      if (!_seatOk(s, a.seat)) return fail('seat');
      final seat = a.seat!;
      if (s.hunt?.seat == seat) { shoot(null); return Applied(s, ev); } // 1.3.0: removing the Hunter while he aims = he holds fire
      if (!s.alive[seat]) return fail('dead');
      s.alive[seat] = false;
      s.stats.removed.add(seat); // 1.5.0: a removed player can't be the MVP
      s.vote?.votes.remove(seat);
      s.night.done.add(seat);
      log(RemovedLog(seat));
      // a removal can decide the game (the last Mafia, or the Mafia reach parity): it ends at once
      if (!checkWin(null)) settle();

    default:
      return fail('unknown');
  }
  return Applied(s, ev);
}
