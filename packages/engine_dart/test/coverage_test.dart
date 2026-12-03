// Sprint 22 (Part C): the phone's engine gets the same role-mix games (C3) and every possible game at a 5-player
// table (C4) as packages/engine/test/coverage.test.ts. The modes are only deck recipes: a deck no mode deals is dealt
// as a Classic game with its roles replaced.
import 'package:mafia_engine/mafia_engine.dart';
import 'package:test/test.dart';

const special = [Role.doctor, Role.detective, Role.sniper, Role.hunter, Role.jester, Role.bodyguard, Role.mayor, Role.watcher, Role.killer, Role.cupid];
const strict = {'norep': true, 'rep': true, 'self': false, 'skip': false};
const _now = 1000000;

List<int> alive(GameState s) => aliveSeats(s);

/// A game at the start of night 1 with exactly these roles; the Godfather is the first Mafia, the Framer and the
/// Silencer the next ones when asked for.
GameState mix(List<Role> roles, Map<String, Object> rules, {bool framer = false, bool silencer = false}) {
  final names = [for (var i = 0; i < roles.length; i++) 'P${i + 1}'];
  final mafia = [for (var i = 0; i < roles.length; i++) if (roles[i] == Role.mafia) i];
  final m = mafia.length.clamp(1, maxMafia(names.length));
  final c = createGame(Setup(names, Counts(m, 1, 0), defaultRules.merge({'nightT': 0, ...rules})), seeded(1));
  expect(c.error, isNull);
  final s = c.state!
    ..roles = [...roles]
    ..sheikh = mafia.first
    ..framer = framer && mafia.length >= 2 ? mafia[1] : null
    ..rv = 3;
  s.silencer = silencer && mafia.length >= (framer ? 3 : 2) ? mafia[framer ? 2 : 1] : null;
  return apply(s, const Action.begin(), Ctx(seeded(1), _now)).state!;
}

/// What must hold in every state, whatever the mode.
void invariants(GameState s, String where) {
  final al = alive(s), m = al.where((i) => s.roles[i] == Role.mafia).length, k = al.where((i) => s.roles[i] == Role.killer).length;
  if (s.sheikh != null) expect(s.roles[s.sheikh!], Role.mafia, reason: '$where: the Godfather');
  expect(s.roles.contains(Role.sniper) && s.roles.contains(Role.hunter), isFalse, reason: '$where: never the Sniper and the Hunter');
  if (s.phase == Phase.end) {
    final w = s.winner;
    expect(w, isNotNull, reason: '$where: a winner');
    expect(s.hunt, isNull, reason: '$where: nobody aims after the end');
    if (w == Winner.citizens) expect(m == 0 && k == 0, isTrue, reason: '$where: the town wins only with the Mafia and the Serial Killer gone');
    if (w == Winner.mafia) expect(k == 0 && m >= al.length - m, isTrue, reason: '$where: the Mafia at parity');
    if (w == Winner.killer) expect(k == 1 && al.length <= 2 && m == 0, isTrue, reason: '$where: the Serial Killer');
    if (w == Winner.draw) expect(al.isEmpty || (k == 1 && m == 1 && al.length == 2), isTrue, reason: '$where: a draw');
    if (w == Winner.lovers) expect(al.length == 2 && s.lovers != null && s.alive[s.lovers!.$1] && s.alive[s.lovers!.$2], isTrue, reason: '$where: the Lovers');
    // [Quin Q5] the MVP: from the winning side, never a removed player, nobody on a draw
    final b = mvp(w!, s.roles, s.alive, s.stats, s.sheikh), r = b == null ? null : s.roles[b.seat];
    if (w == Winner.draw) expect(b, isNull, reason: '$where: no MVP in a draw');
    if (b != null) {
      expect(s.stats.removed.contains(b.seat), isFalse, reason: '$where: a removed MVP');
      final side = switch (w) { Winner.mafia => r == Role.mafia, Winner.jester => r == Role.jester, Winner.killer => r == Role.killer,
        Winner.lovers => s.lovers!.$1 == b.seat || s.lovers!.$2 == b.seat, _ => r != Role.mafia && r != Role.killer && r != Role.jester };
      expect(side, isTrue, reason: '$where: the MVP is on the winning side');
    }
  } else if (s.hunt != null) {
    expect(!s.alive[s.hunt!.seat] && s.roles[s.hunt!.seat] == Role.hunter, isTrue, reason: '$where: a dead Hunter aims');
  } else {
    expect(winnerOf(s), isNull, reason: '$where: the game should have ended');
  }
  if (s.phase == Phase.night && s.hunt == null) {
    for (final i in al) {
      if (s.night.done.contains(i)) continue;
      final o = nightOptions(s, i);
      expect(o.key == 'none' || o.opts.any((x) => !x.disabled) || o.canSkip, isTrue, reason: '$where: seat $i (${s.roles[i].name}) has nothing to pick');
    }
  }
  if (s.phase == Phase.vote && s.silenced != null && s.alive[s.silenced!]) expect(s.vote!.votes[s.silenced!], 'abstain', reason: '$where: silenced');
  if (s.lovers != null) expect(s.lovers!.$1 != s.lovers!.$2, isTrue, reason: '$where: two lovers');
  for (final (d, q) in s.stats.caught) { expect(s.roles[d] == Role.detective && s.roles[q] == Role.mafia && q != s.sheikh, isTrue, reason: '$where: a catch'); }
  expect(s.stats.shots.length <= 1, isTrue, reason: '$where: one bullet');
}

/// Every move that can change what happens next (as moves() in packages/engine/test/explore.ts).
List<Action> moves(GameState s) {
  if (s.phase == Phase.end) return [];
  if (s.hunt != null) {
    final h = s.hunt!.seat, v = viewFor(s, h, _now);
    return [for (final c in <int?>[null, ...?v.huntOpts]) Action.hunt(h, c)];
  }
  if (s.phase == Phase.night) {
    final p = alive(s).where((i) => !s.night.done.contains(i)).firstOrNull;
    if (p == null) return [];
    final o = nightOptions(s, p), free = [for (final x in o.opts) if (!x.disabled) x.seat];
    var choices = <Object?>[if (o.key == 'none') null else if (o.key == 'citizen') free.firstOrNull else ...[...free, if (o.canSkip) 'skip']];
    final lead = s.night.mafia.values.firstOrNull;
    if (o.key == 'mafia' && lead != null && choices.contains(lead)) choices = [lead, ...choices.where((c) => c != lead).take(1)];
    final out = <Action>[if (alive(s).where((i) => !s.night.done.contains(i)).length == 1) const Action.skipPending()];
    for (final choice in choices) {
      for (final frame in o.frame != null ? <int?>[null, ...o.frame!] : <int?>[-1]) {
        for (final silence in o.silence != null ? <int?>[null, ...o.silence!] : <int?>[-1]) {
          for (final pair in o.key == 'cupid' ? <int?>[for (final x in free) if (choice is int && x > choice) x] : <int?>[-1]) {
            out.add(Action.nightWith(p, choice, day: s.day, frame: frame, hasFrame: frame != -1, silence: silence, hasSilence: silence != -1,
                pair: pair == -1 ? null : pair, hasPair: pair != -1));
          }
        }
      }
    }
    return out;
  }
  if (s.phase == Phase.morning) return [const Action.startDay(), for (final i in alive(s)) if (s.roles[i] == Role.mayor && !s.mayors.contains(i)) Action.reveal(i)];
  if (s.phase == Phase.day) return [for (final i in alive(s)) Action.decide(i), const Action.decide('none')];
  if (s.phase == Phase.verdict) return [const Action.nextNight()];
  return [];
}

/// What the rest of the game depends on (not the log, the stats or the announcements).
String key(GameState s) => [s.alive, s.phase, s.day, s.skipUsed, s.shotUsed, s.lastTarget, s.lastProt, s.lastGuard, s.mayors, s.hunt, s.silenced,
  s.lastSilence, s.lovers, s.winner, s.vote?.votes, s.night.mafia, s.night.doctor, s.night.detective, s.night.sniper, s.night.bodyguard,
  s.night.frame, s.night.watch, s.night.killer, s.night.silence, s.night.cupid, s.night.reveal, (s.night.done.toList()..sort())].join('|');

/// Every game from this state, up to `days` days (a state reached twice is explored once).
({int states, int ends}) explore(GameState start, String where, {int days = 2, int cap = 400000}) {
  final seen = <String>{}, stack = [start];
  var states = 0, ends = 0;
  while (stack.isNotEmpty) {
    final s = stack.removeLast();
    if (!seen.add(key(s))) continue;
    states++;
    expect(states <= cap, isTrue, reason: '$where: more than $cap states');
    invariants(s, where);
    if (s.phase == Phase.end) { ends++; continue; }
    if (s.day > days) continue;
    final next = moves(s);
    expect(next, isNotEmpty, reason: '$where: day ${s.day} ${s.phase.name}: no move, and the game hasn\'t ended');
    for (final a in next) {
      final r = apply(s, a, Ctx(seeded(1), _now));
      if (r.error == null) {
        stack.add(r.state!);
      } else {
        expect(a.t == 'skipPending' || a.t == 'reveal', isTrue, reason: '$where: ${a.toJson()} refused (${r.error})');
      }
    }
  }
  return (states: states, ends: ends);
}

/// One random game from this state: any move, the host's removals, and the vote now and then.
void walk(GameState start, int seed, String where) {
  final r = seeded(seed);
  T pick<T>(List<T> a) => a[(r() * a.length).floor()];
  var s = start, steps = 0;
  void go(Action a) {
    final res = apply(s, a, Ctx(r, _now + steps * 1000));
    expect(res.error, isNull, reason: '$where seed $seed: ${a.toJson()} refused');
    s = res.state!; steps++;
    invariants(s, '$where seed $seed step $steps');
  }
  while (s.phase != Phase.end) {
    expect(s.day <= 60, isTrue, reason: '$where seed $seed: too many days');
    if (s.phase != Phase.vote && s.hunt == null && r() < .02) { go(Action.remove(pick(alive(s)))); continue; }
    if (s.phase == Phase.day && r() < .5) {
      go(Action.startVote(r() < .5));
      while (s.phase == Phase.vote) {
        final p = alive(s).where((i) => !s.vote!.votes.containsKey(i)).firstOrNull;
        if (p == null || r() < .03) { go(const Action.skipPending()); continue; }
        go(Action.vote(p, r() < .2 ? 'none' : pick(alive(s).where((i) => i != p).toList()), id: s.vote!.id));
      }
      continue;
    }
    final next = moves(s);
    expect(next, isNotEmpty, reason: '$where seed $seed: no move');
    go(pick(next));
  }
}

Iterable<List<Role>> pairs() sync* {
  for (var a = 0; a < special.length; a++) {
    for (var b = a + 1; b < special.length; b++) {
      final p = [special[a], special[b]];
      if (p.contains(Role.sniper) && p.contains(Role.hunter)) continue;
      yield p;
    }
  }
}

void main() {
  test('S22: a Doctor with nobody he may protect (next to a revealed Mayor, self off, not twice) picks nothing, and the game goes on', () {
    var s = mix([Role.mafia, Role.doctor, Role.mayor, Role.citizen, Role.citizen], strict);
    GameState go(Action a) { final r = apply(s, a, Ctx(seeded(1), _now)); expect(r.error, isNull, reason: '${a.toJson()}'); return s = r.state!; }
    int? decoy(int i) => nightOptions(s, i).opts.where((o) => !o.disabled).firstOrNull?.seat;
    go(Action.night(0, 3)); go(Action.night(1, 0)); go(Action.night(2, decoy(2))); go(Action.night(3, decoy(3))); go(Action.night(4, decoy(4)));
    go(const Action.startDay()); go(Action.reveal(2)); go(const Action.decide(4)); go(const Action.nextNight());
    expect(nightOptions(s, 1).key, 'none', reason: 'himself: off; the Mayor: revealed; the Mafia he protected: not twice');
    go(Action.night(1, null));
    expect(s.night.done.contains(1), isTrue);
  });

  test('C3: every pair of roles in decks no mode deals plays to an end (5-8 players, the Framer and the Silencer at times)', () {
    var games = 0;
    final r = seeded(3);
    for (final p in pairs()) {
      for (var n = 5; n <= 8; n++) {
        for (var k = 0; k < 2; k++) {
          final m = 1 + (r() * (maxMafia(n) < 3 ? maxMafia(n) : 3)).floor();
          final deck = <Role>[for (var i = 0; i < m; i++) Role.mafia, ...p];
          while (deck.length < n) { deck.add(Role.citizen); }
          final fr = m >= 2 && r() < .5, sl = m >= 2 && r() < .5;
          walk(mix(deck, {'norep': r() < .5, 'rep': r() < .5, 'self': r() < .5, 'skip': r() < .5}, framer: fr, silencer: sl), ++games,
              '${deck.map((x) => x.name).join(',')} framer $fr silencer $sl');
        }
      }
    }
    expect(games, greaterThan(300));
  });

  test('C4: every possible game at a 5-player table: every pair of roles with 1 and 2 Mafia, default and strict rules, two days deep', () {
    var states = 0, tables = 0;
    for (final p in pairs()) {
      for (final m in [1, 2]) {
        for (final rules in [<String, Object>{}, strict]) {
          final deck = <Role>[for (var i = 0; i < m; i++) Role.mafia, ...p];
          while (deck.length < 5) { deck.add(Role.citizen); }
          states += explore(mix(deck, rules), '${deck.map((x) => x.name).join(',')} $rules').states;
          tables++;
        }
      }
    }
    for (final (roles, rules, fr, sl) in [
      ([Role.mafia, Role.mafia, Role.detective, Role.watcher, Role.citizen], <String, Object>{}, true, false),
      ([Role.mafia, Role.mafia, Role.doctor, Role.detective, Role.citizen], <String, Object>{}, false, true),
    ]) {
      states += explore(mix(roles, rules, framer: fr, silencer: sl), '${roles.map((x) => x.name).join(',')} framer $fr silencer $sl', days: 3).states;
      tables++;
    }
    expect(tables, 178);
    expect(states, greaterThan(100000));
  }, timeout: const Timeout(Duration(minutes: 10)));
}
