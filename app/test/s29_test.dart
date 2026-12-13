// [S29] 1.7.6: the Player Stats revamp: one tidy filter bar (AC1), tabs and a pinned "You" row (AC2), the rank ladder as a
// carousel (AC3), and the drawn tier emblems (AC4).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mafia_dealer/core/auth.dart';
import 'package:mafia_dealer/core/ui.dart';
import 'package:mafia_dealer/features/stats/stats_common.dart';

import 'driver.dart' show tapKey;
import 'fake_server.dart';
import 'harness.dart';
import 'online_test.dart' show frames;

Map<String, Object?> rk(String uid, String name, int rating, String tier, {bool me = false}) =>
    {'uid': uid, 'name': name, 'rating': rating, 'tier': tier, 'games': 20, 'wins': 10, 'me': me};
Map<String, Object?> board(List<Map<String, Object?>> rows, Map<String, Object?> me) => {'mode': '*', 'season': '2027-01', 'boardGames': 10, 'rows': rows, 'me': me};
Map<String, Object?> mine(String tier, int rating, {int toGo = 0, Object? pos = 1}) =>
    {'rating': rating, 'tier': tier, 'games': 30, 'wins': 18, 'toGo': toGo, 'pos': pos};

Future<FakeServer> open(WidgetTester t, FakeServer s, {Size size = const Size(393, 851), String lang = 'en', double text = 1}) async {
  await launch(t, server: s, tokens: MemoryTokens()..t = s.user('Sami'), size: size, lang: lang, text: text);
  await tapKey(t, 'stats');
  await frames(t);
  return s;
}

/// The tier whose card is nearest the middle of the screen.
String centred(WidgetTester t) {
  final mid = t.view.physicalSize.width / 2;
  String? best;
  var d = double.infinity;
  for (final x in ['bronze', 'silver', 'gold', 'platinum', 'master']) {
    final f = find.byKey(Key('ladder_$x'));
    if (f.evaluate().isEmpty) continue;
    final e = (t.getCenter(f).dx - mid).abs();
    if (e < d) { d = e; best = x; }
  }
  return best!;
}

void main() {
  setUpAll(setUpHarness);

  testWidgets('AC1 each control sends its query and keeps the others; Arabic 360x640 text 1.3: no overflow, no sideways scroll, 48 dp', (t) async {
    final s = FakeServer()..ranksAnswer = board([rk('a', 'Farouq', 1370, 'gold')], mine('silver', 1000, toGo: 3, pos: null));
    await open(t, s, size: const Size(360, 640), lang: 'ar', text: 1.3);
    expect(s.ranksAsked.last, 'mode=*&scope=global&season=current');
    await tapKey(t, 'season_all');
    await frames(t);
    expect(s.ranksAsked.last, 'mode=*&scope=global&season=all');
    await tapKey(t, 'scope_friends');
    await frames(t);
    expect(s.ranksAsked.last, 'mode=*&scope=friends&season=all');
    await tapKey(t, 'modeMenu');
    await tapKey(t, 'mode_jester');
    await frames(t);
    expect(s.ranksAsked.last, 'mode=jester&scope=friends&season=all');
    await tapKey(t, 'season_current');
    await frames(t);
    expect(s.ranksAsked.last, 'mode=jester&scope=friends&season=current', reason: 'the season changes, mode and scope stay');
    await tapKey(t, 'scope_global');
    await frames(t);
    expect(s.ranksAsked.last, 'mode=jester&scope=global&season=current');
    for (final f in [find.byType(SegmentedButton<String>).first, find.byType(SegmentedButton<String>).last, find.byKey(const Key('modeMenu'))]) {
      expect(t.getSize(f).height, greaterThanOrEqualTo(48));
      expect(t.getTopLeft(f).dx, greaterThanOrEqualTo(0));
      expect(t.getBottomRight(f).dx, lessThanOrEqualTo(360));
    }
    expect(find.byWidgetPredicate((w) => w is SingleChildScrollView && w.scrollDirection == Axis.horizontal), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('AC2 tabs switch by tap and by swipe; my 60th row comes on screen from the pinned row; toGo, not on this board, beyond 100', (t) async {
    final rows = [for (var i = 1; i <= 70; i++) i == 60 ? rk('meid', 'Sami', 1100, 'silver', me: true) : rk('p$i', 'Player $i', 1900 - i, 'master')];
    final s = FakeServer()..ranksAnswer = board(rows, mine('silver', 1100, pos: 60))
      ..rankRolesAnswer = {'roles': {'godfather': [{'uid': 'a', 'name': 'Farouq', 'games': 12, 'wins': 8, 'avg': 7.5}]}};
    await open(t, s, size: const Size(360, 640));
    expect(find.byKey(const Key('best_godfather')), findsNothing);
    await tapKey(t, 'tab_roles');
    await frames(t, 8);
    expect(find.byKey(const Key('best_godfather')), findsOneWidget);
    await t.fling(find.byKey(const Key('best_godfather')), const Offset(500, 0), 1500); // a swipe across the list
    await frames(t, 8);
    expect(find.byKey(const Key('row_p1')), findsOneWidget, reason: 'a swipe back to the leaderboard');
    expect(t.widget<Text>(find.byKey(const Key('myPos'))).data, '#60');
    expect(t.widget<Text>(find.byKey(const Key('myRating'))).data, '1100');
    expect(t.getTopLeft(find.byKey(const Key('row_meid'))).dy, greaterThan(640), reason: 'my row starts off screen');
    await tapKey(t, 'pinnedMe');
    await frames(t, 6); // the 300 ms scroll; the light lasts 1.5 s
    final r = t.getRect(find.byKey(const Key('row_meid')));
    // [Quin Q11] between the pinned tabs and the pinned "You" row, not merely somewhere in the window
    expect(r.top, greaterThanOrEqualTo(t.getBottomLeft(find.byType(TabBar)).dy), reason: 'the tap brought my row on screen');
    expect(r.bottom, lessThanOrEqualTo(t.getTopLeft(find.byKey(const Key('pinnedMe'))).dy));
    final lit = t.widget<Container>(find.descendant(of: find.byKey(const Key('row_meid')), matching: find.byType(Container)).first).decoration as BoxDecoration;
    expect((lit.border as Border).top.color, C.gold, reason: 'and lights it');
    await frames(t, 20); // the highlight fades

    s.ranksAnswer = board([rk('a', 'Farouq', 1370, 'gold')], mine('silver', 1000, toGo: 7, pos: null));
    t.state<ScrollableState>(find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first).position.jumpTo(0); // the filters scrolled away with the jump
    await frames(t);
    await tapKey(t, 'season_all');
    await frames(t);
    expect(t.widget<Text>(find.byKey(const Key('pinNote'))).data, '7 more games to be ranked');
    expect(t.widget<Text>(find.byKey(const Key('myPos'))).data, '–');
    s.ranksAnswer = board([rk('a', 'Farouq', 1370, 'gold')], mine('silver', 1000, pos: null));
    await tapKey(t, 'scope_friends');
    await frames(t);
    expect(t.widget<Text>(find.byKey(const Key('pinNote'))).data, 'You are not on this board');
    s.ranksAnswer = board([for (final r in rows) if (r['me'] != true) r], mine('silver', 1100, pos: 143)); // I'm past the rows
    await tapKey(t, 'scope_global');
    await frames(t);
    expect(t.widget<Text>(find.byKey(const Key('myPos'))).data, '#143');
    await tapKey(t, 'pinnedMe');
    await frames(t, 10); // past the rows the server sends: nothing to scroll to, nothing breaks
    expect(t.takeException(), isNull);
  });

  testWidgets('AC3 the ladder opens centred on my tier (bronze, gold, master) and says how far the next one is', (t) async {
    for (final (tier, rating, next) in [('bronze', 900, '100 points to Silver'), ('gold', 1250, '150 points to Platinum'), ('master', 1700, 'Top tier')]) {
      final s = FakeServer()..ranksAnswer = board([], mine(tier, rating));
      await open(t, s);
      expect(find.byKey(const Key('tierLadder')), findsOneWidget);
      expect(centred(t), tier);
      expect(t.widget<Text>(find.byKey(const Key('ladderNext'))).data, next);
      expect(t.widget<Text>(find.byKey(const Key('ladderRating'))).data, '$rating');
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('AC3 a fling moves one tier and snaps; the neighbours are smaller', (t) async {
    final s = FakeServer()..ranksAnswer = board([], mine('gold', 1250));
    await open(t, s);
    final big = t.getSize(find.byKey(const Key('ladder_gold'))), card = find.descendant(of: find.byKey(const Key('ladder_gold')), matching: find.byType(Transform)).first;
    expect(t.widget<Transform>(card).transform.storage[0], 1.0);
    expect(t.widget<Transform>(find.descendant(of: find.byKey(const Key('ladder_silver')), matching: find.byType(Transform)).first).transform.storage[0], lessThan(.9));
    expect(big.width, greaterThan(100));
    await t.fling(find.byKey(const Key('tierLadder')), const Offset(-60, 0), 900);
    await t.pumpAndSettle();
    expect(centred(t), 'platinum', reason: 'one tier, not two');
    expect((t.getCenter(find.byKey(const Key('ladder_platinum'))).dx - 393 / 2).abs(), lessThan(1), reason: 'snapped to the middle');
    await t.fling(find.byKey(const Key('tierLadder')), const Offset(60, 0), 900);
    await t.pumpAndSettle();
    expect(centred(t), 'gold');
  });

  testWidgets('AC3 Arabic runs right to left: bronze first on the right', (t) async {
    final s = FakeServer()..ranksAnswer = board([], mine('bronze', 900));
    await open(t, s, lang: 'ar');
    expect(centred(t), 'bronze');
    expect(t.getCenter(find.byKey(const Key('ladder_silver'))).dx, lessThan(t.getCenter(find.byKey(const Key('ladder_bronze'))).dx));
    await t.pumpWidget(const SizedBox());
    await open(t, s);
    expect(t.getCenter(find.byKey(const Key('ladder_silver'))).dx, greaterThan(t.getCenter(find.byKey(const Key('ladder_bronze'))).dx));
  });

  testWidgets('AC3 a profile\'s rank card opens the same carousel, centred on that player\'s tier, without my progress line', (t) async {
    final s = FakeServer()..ranksAnswer = board([rk('a', 'Farouq', 1370, 'gold')], mine('silver', 1000))
      ..rankPlayerAnswer = {'all': {'rating': 1370, 'tier': 'gold', 'games': 57, 'wins': 36}, 'season': {'season': '2027-01', 'rating': 1012, 'tier': 'silver', 'games': 2}, 'roles': [], 'bestRole': null}
      ..playerAnswer = {'key': 'u:a', 'name': 'Farouq', 'userId': 'a', 'games': 8, 'wins': 6, 'best': 'detective',
        'roles': {'mafia': [3, 2], 'doctor': [1, 1], 'detective': [2, 2], 'citizen': [2, 1]}, 'mafia': [3, 2], 'side': [5, 4], 'nemesis': null, 'partner': null, 'moments': {'saves': 1, 'caught': 4, 'killed': 2, 'out': 1}, 'form': [true], 'card': null};
    await open(t, s);
    await tapKey(t, 'row_a');
    await frames(t);
    await tapKey(t, 'rankCard');
    await frames(t, 8);
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.byKey(const Key('tierLadder')), findsOneWidget);
    expect(centred(t), 'gold');
    expect(find.byKey(const Key('ladderNext')), findsNothing);
  });

  for (final neon in [false, true]) {
    testWidgets('AC4 every tier paints at 16, 32 and 96 dp (${neon ? 'neon' : 'noir'})', (t) async {
      C.p = neon ? neonPalette : noirPalette;
      addTearDown(() => C.p = noirPalette);
      await t.pumpWidget(MaterialApp(home: Scaffold(body: Column(children: [
        for (final tier in ['bronze', 'silver', 'gold', 'platinum', 'master'])
          Row(children: [for (final z in [16.0, 32.0, 96.0]) TierEmblem(tier, size: z)]),
      ]))));
      expect(find.byType(TierEmblem), findsNWidgets(15));
      expect(t.getSize(find.byType(TierEmblem).last), const Size(96, 96));
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('[Quin Q1] the ladder and filters scroll away and the tabs stay: the board gets the screen (360x640 text 1.3 Arabic; 320x568 text 2)', (t) async {
    for (final (size, text) in [(const Size(360, 640), 1.3), (const Size(320, 568), 2.0)]) {
      final rows = [for (var i = 1; i <= 40; i++) rk('p$i', 'Player $i', 1900 - i, 'master')];
      await open(t, FakeServer()..ranksAnswer = board(rows, mine('silver', 1100, pos: null)), size: size, lang: 'ar', text: text);
      expect(t.takeException(), isNull, reason: 'no overflow at $size, text $text');
      await t.dragFrom(Offset(size.width / 2, size.height / 2), const Offset(0, -700)); // the board may not be built yet at large text
      await frames(t);
      final tabs = t.getRect(find.byType(TabBar)), app = t.getRect(find.byType(AppBar).first), pin = t.getTopLeft(find.byKey(const Key('pinnedMe'))).dy;
      expect(tabs.top, closeTo(app.bottom, 1), reason: 'the tabs stay under the app bar');
      final seen = find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('row_p')).evaluate()
          .where((e) { final r = t.getRect(find.byWidget(e.widget)); return r.top >= tabs.bottom && r.bottom <= pin; }).length;
      expect(seen, greaterThanOrEqualTo(size.height > 600 ? 4 : 2), reason: 'whole rows on screen at $size, text $text');
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    }
  });
}

