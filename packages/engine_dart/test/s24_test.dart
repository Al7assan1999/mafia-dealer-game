// 1.7.0 (Sprint 24): the performance points. The TypeScript engine's scripted games (fixtures/records-s24.json,
// s24.test.ts) replay here, and every seat must score the same performance points.
import 'dart:convert';
import 'dart:io';

import 'package:mafia_engine/mafia_engine.dart';
import 'package:test/test.dart';

void main() {
  test('the Sprint 24 games replay, and every seat scores the same performance points as TypeScript', () {
    final games = jsonDecode(File('../engine/fixtures/records-s24.json').readAsStringSync()) as List;
    expect(games, hasLength(2));
    for (final (i, g) in games.indexed) {
      final r = replay(g['rec']);
      expect(r.error, isNull, reason: 'game ${i + 1}');
      final s = r.state!;
      expect([for (final p in perf(s.winner, s.roles, s.alive, s.stats, s.sheikh)) perfTotal(p)], g['perf'], reason: 'game ${i + 1}');
      // the stats as the server keeps them, read back on the phone (History)
      final back = Stats.fromJson(jsonDecode(jsonEncode(s.stats.toJson())) as Map);
      expect('${perf(s.winner, s.roles, s.alive, back, s.sheikh)}', '${perf(s.winner, s.roles, s.alive, s.stats, s.sheikh)}');
    }
  });

  test('§9 rules, as s24.test.ts: the Jester capped at +10, +20 voted out; the Silencer +4 / +2; the Framer exception', () {
    const m = Role.mafia, j = Role.jester, c = Role.citizen, d = Role.doctor, k = Role.killer, t = Role.detective;
    expect(perf(Winner.mafia, [m, j, c, c], [true, false, false, true], Stats(jesterVotes: [(1, 3), (1, 4)]))[1], [(k: 'jesterVotes', n: 7, pts: 10)]);
    expect(perfTotal(perf(Winner.jester, [m, j, c, c], [true, false, true, true], Stats(jesterVotes: [(1, 2)]))[1]), 24);
    final q = perf(Winner.killer, [m, m, d, k, c], [false, false, false, true, false], Stats(silences: [(1, 2), (1, 4)], skKills: [(3, 4)]), 0);
    expect([perfTotal(q[1]), perfTotal(q[3])], [6, 6]);
    expect(perfTotal(perf(Winner.citizens, [t, m, c], [true, false, true], Stats(checks: [(0, 2, 'framed'), (0, 2, 'miss'), (0, 1, 'hit')]))[0]), 3 + 5 - 1); // alive, a find, a miss (the framed check costs nothing)
  });
}
