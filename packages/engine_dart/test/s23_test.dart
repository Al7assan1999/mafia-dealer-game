// 1.6.0 (Sprint 23): All with every role, the Serial Killer meets Cupid, the vote timer and the "Mafia can win tonight"
// line. The TypeScript engine's scripted games (fixtures/records-s23.json, s23.test.ts) replay here byte-identical, and
// this engine's views must say the same at each step. The 1.5 random games (records-1.5.json: the old All) still replay.
import 'dart:convert';
import 'dart:io';

import 'package:mafia_engine/mafia_engine.dart';
import 'package:test/test.dart';

final games = jsonDecode(File('../engine/fixtures/records-s23.json').readAsStringSync()) as List;

/// Every state of a saved game, the deal first.
List<GameState> states(Map rec) {
  var s = replay({...rec, 'actions': [], 'winner': null, 'log': []}).state!;
  final out = [s];
  for (final x in rec['actions'] as List) {
    final draws = [...(x['r'] as List? ?? const [])];
    final r = apply(s, Action.fromJson(Map<String, Object?>.from(x['a'] as Map)), Ctx(() => (draws.removeAt(0) as num).toDouble(), x['at'] as int));
    expect(r.ok, isTrue, reason: r.error);
    s = r.state!;
    out.add(s);
  }
  return out;
}

void main() {
  test('the scripted 1.6.0 games replay, byte-identical', () {
    expect(games, hasLength(18));
    for (final (i, r) in games.indexed) {
      expect(replay(r).error, isNull, reason: 'game ${i + 1}');
      expect(jsJson(recordFromJson(Map<String, Object?>.from(r as Map)).toJson()), jsJson(r), reason: 'game ${i + 1} reads back byte-identical');
    }
    final all = Map<String, Object?>.from(games.firstWhere((r) => r['mode'] == 'all') as Map);
    expect(replay({...all, 'rv': 3}).error, 'roles', reason: 'the new deck needs rv 4');
    expect(replay({...Map<String, Object?>.from(games.firstWhere((r) => r['mode'] == 'jester') as Map), 'rv': 4}).error, 'format');
  });

  test('records from 1.5 (the old All) still replay', () {
    final old = jsonDecode(File('../engine/fixtures/records-1.5.json').readAsStringSync()) as List;
    expect(old, hasLength(60));
    expect(old.any((r) => r['mode'] == 'all'), isTrue);
    for (final (i, r) in old.indexed) {
      expect(replay(r).error, isNull, reason: 'game ${i + 1}');
    }
  });

  test('B1: the All table, as s23.test.ts', () {
    final r0 = defaultRules.merge({'reveal': false});
    expect(modeCounts('all', 13, const Counts(4, 1, 1), false, r0),
        const Counts(4, 1, 1, bodyguard: 1, hunter: 1, jester: 1, mayor: 1, cupid: 1, watcher: 1, killer: 1));
    expect(modeCounts('all', 17, const Counts(5, 1, 1), false, r0).sniper, 1);
    expect(modeCounts('all', 17, const Counts(5, 1, 1), false, r0).hunter, 0);
    expect(modeCounts('all', 12, const Counts(1, 1, 0), false, r0, false, true), const Counts(3, 1, 1, sniper: 1, jester: 1, bodyguard: 1), reason: 'the old All');
    expect([mafiaRange('all', 9, r0), mafiaRange('all', 13, r0), mafiaRange('all', 12, r0, false, true)], [(min: 2, max: 3, def: 3), (min: 3, max: 4, def: 4), null]);
    expect([hasFramer('all', 9, true), hasSilencer('all', 11, true), hasSilencer('all', 10, true), hasFramer('all', 9)], [true, true, false, false]);
    final names = [for (var i = 0; i < 13; i++) 'N$i'];
    final g = createGame(Setup(names, const Counts(4, 1, 1), r0, 'all'), () => 0.5).state!;
    expect([g.rv, g.framer != null, g.silencer != null, g.roles.where((r) => r == Role.citizen).length], [4, true, true, 0]);
    final o = createGame(Setup(names, const Counts(4, 1, 1), r0, 'all', false, false, true), () => 0.5).state!;
    expect([o.rv == 4, o.framer, o.roles.contains(Role.sniper)], [false, null, true]);
  });

  test('E-B1: a lover sees "Serial Killer"; E-B2: he and a town lover as the last two win as the Lovers', () {
    final r = Map<String, Object?>.from(games[1] as Map), ss = states(r), after1 = ss.firstWhere((s) => s.phase == Phase.morning);
    expect(viewFor(after1, 9, 0).lover, (seat: 12, side: 'killer'));
    expect(viewFor(after1, 12, 0).lover, (seat: 9, side: 'town'));
    expect(ss.last.winner, Winner.lovers);
  });

  test('C1: the vote timer\'s end is on every screen; with no timer, none', () {
    final ss = states(Map<String, Object?>.from(games[5] as Map)), v = ss.firstWhere((s) => s.phase == Phase.vote);
    expect(v.vote!.endsAt, isNotNull);
    expect(viewFor(v, null, 0).timerEnd, v.vote!.endsAt);
    expect(viewFor(v, 4, 0).timerEnd, v.vote!.endsAt);
    final none = states(Map<String, Object?>.from(games[6] as Map)).firstWhere((s) => s.phase == Phase.vote);
    expect([none.vote!.endsAt, viewFor(none, null, 0).timerEnd], [null, null]);
  });

  test('C2: what stops the line, as s23.test.ts (E-L2, E-L3, E-L5, any Sniper, a Hunter, a possible couple)', () {
    final base = states(Map<String, Object?>.from(games[7] as Map)).firstWhere((s) => s.day == 2 && s.phase == Phase.morning);
    bool at(void Function(GameState) f) { final s = base.copy(); f(s); return mafiaCanWinTonight(s); }
    expect(at((_) {}), isTrue);
    expect(at((s) => s.roles[2] = Role.killer), isFalse);
    expect(at((s) => s.roles[2] = Role.hunter), isFalse);
    expect(at((s) => s..roles[2] = Role.sniper..shotUsed = true), isFalse);
    expect(at((s) => s.lovers = (2, 5)), isFalse);
    expect(at((s) => s.roles[1] = Role.cupid), isFalse);
    expect(at((s) => s..roles[1] = Role.cupid..stats.hearts.add(3)), isTrue);
  });

  test('C2: the "Mafia can win tonight" line at the same steps as the TypeScript engine', () {
    // games[7]: Reveal roles on, a Mafia, the Jester and a Citizen left; [8]: Reveal roles off; [9]: a Doctor alive; [10]: a removal
    bool any(int g) => states(Map<String, Object?>.from(games[g] as Map)).any((s) => viewFor(s, null, 0).mafiaTonight);
    expect([any(7), any(8), any(9), any(10)], [true, false, false, false]);
    final on = states(Map<String, Object?>.from(games[7] as Map));
    expect(on.where((s) => viewFor(s, null, 0).mafiaTonight).map((s) => s.phase).toSet(), {Phase.morning, Phase.day});
  });
}
