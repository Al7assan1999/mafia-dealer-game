// 1.5.0 (Sprint 22): the MVP by points. The TypeScript engine's scripted games (fixtures/records-s22.json) replay here
// to the same state, and this engine must name the same MVP, with the same reason.
import 'dart:convert';
import 'dart:io';

import 'package:mafia_engine/mafia_engine.dart';
import 'package:test/test.dart';

void main() {
  test('the Sprint 22 games replay, and each names the same MVP as the TypeScript engine', () {
    final games = jsonDecode(File('../engine/fixtures/records-s22.json').readAsStringSync()) as List;
    expect(games, hasLength(4));
    for (final (i, g) in games.indexed) {
      final r = replay(g['rec']);
      expect(r.error, isNull, reason: 'game ${i + 1}');
      final s = r.state!, b = mvp(s.winner!, s.roles, s.alive, s.stats, s.sheikh), want = g['mvp'] as Map;
      expect(b?.seat, want['seat'], reason: 'game ${i + 1}');
      expect(b?.why, want['why'], reason: 'game ${i + 1}');
      expect(b?.n, want['n'], reason: 'game ${i + 1}');
      expect([for (final p in b?.parts ?? const <MvpPart>[]) {'k': p.k, 'n': p.n, 'pts': p.pts}], want['parts'] ?? [], reason: 'game ${i + 1}');
      // the stats as the server keeps them, and the phone reads them back (History, the online end screen)
      final back = Stats.fromJson(jsonDecode(jsonEncode(s.stats.toJson())) as Map);
      expect('${mvp(s.winner!, s.roles, s.alive, back, s.sheikh)}', '$b', reason: 'game ${i + 1}: the same MVP from JSON');
    }
  });

  test('[Quin Q5] every saved test game names the same MVP as the TypeScript engine (fixtures/mvp.json)', () {
    final all = jsonDecode(File('../engine/fixtures/mvp.json').readAsStringSync()) as List, cache = <String, List>{};
    expect(all.length, greaterThan(100));
    for (final x in all) {
      final f = x['f'] as String, i = x['i'] as int, recs = cache[f] ??= jsonDecode(File('../engine/fixtures/$f').readAsStringSync()) as List;
      final r = replay(recs[i]);
      expect(r.error, isNull, reason: '$f $i');
      final s = r.state!, b = s.winner == null ? null : mvp(s.winner!, s.roles, s.alive, s.stats, s.sheikh), want = x['mvp'] as Map?;
      final got = b == null ? null : {'seat': b.seat, 'why': b.why, if (b.n != null) 'n': b.n, if (b.parts != null) 'parts': [for (final p in b.parts!) {'k': p.k, 'n': p.n, 'pts': p.pts}]};
      expect(jsonEncode(got), jsonEncode(want), reason: '$f game $i');
    }
  });

  test('the tie-breaks: points, then fewer wrong votes, then who stayed longest; a removed player is never the MVP', () {
    final m = Role.mafia, c = Role.citizen;
    expect(mvp(Winner.citizens, [m, c, c, c], [false, true, true, true], Stats(votes: [(3, 0)]))?.seat, 3);
    expect(mvp(Winner.citizens, [m, c, c, c], [false, true, true, false], Stats(votes: [(1, 3)]))?.seat, 2); // 1.7.0 (§9): equal points, a wrong vote loses
    final last = mvp(Winner.citizens, [m, c, c], [false, false, false], Stats(order: [1, 2, 0]));
    expect([last?.seat, last?.why], [2, 'last']);
    final hits = [(1, 2), (1, 3), (0, 3)];
    expect(mvp(Winner.mafia, [m, m, c, c], [true, false, false, false], Stats(hits: hits))?.seat, 1);
    expect(mvp(Winner.mafia, [m, m, c, c], [true, false, false, false], Stats(hits: hits, removed: [1]))?.seat, 0);
  });
}
