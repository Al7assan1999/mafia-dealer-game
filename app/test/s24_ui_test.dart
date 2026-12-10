// [S24] 1.7.0 on the screens: the points board (rating first, the win rate beside it, tiers, this season or all time,
// Friends or Everyone, each mode; "N more games to be ranked"; the best player of each role), a profile's rating and its
// best role (or "not enough games yet"), "+18 · Gold 1,214" on an online end screen, and the MVP's §9 reasons (EN/AR).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:mafia_dealer/features/room/rank_change.dart';
import 'package:mafia_dealer/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mafia_dealer/core/ui.dart';
import 'package:mafia_dealer/features/stats/stats_common.dart';
import 'package:mafia_dealer/l10n/app_localizations_ar.dart';
import 'package:mafia_dealer/l10n/app_localizations_en.dart';

import 'driver.dart' show tapKey;
import 'fake_server.dart';
import 'harness.dart';
import 'online_test.dart' show frames;
import 'sprint8_test.dart' show signedIn;

Map<String, Object?> rk(String uid, String name, int rating, String tier, int games, int wins, {bool me = false}) =>
    {'uid': uid, 'name': name, 'rating': rating, 'tier': tier, 'games': games, 'wins': wins, 'me': me};

void main() {
  setUpAll(setUpHarness);

  testWidgets('the board: by rating, tier and win rate beside it; my games to go; the filters ask the server', (t) async {
    final s = FakeServer()..ranksAnswer = {'mode': '*', 'season': '2027-01', 'rows': [rk('a', 'Farouq', 1370, 'gold', 57, 36), rk('b', 'Fater', 1042, 'silver', 57, 28)],
        'me': {'rating': 1000, 'tier': 'silver', 'games': 3, 'wins': 1, 'toGo': 7}}
      ..rankRolesAnswer = {'roles': {'godfather': [{'uid': 'a', 'name': 'Farouq', 'games': 12, 'wins': 8, 'avg': 7.5}]}};
    await signedIn(t, s);
    await tapKey(t, 'stats');
    await frames(t);
    expect(t.widget<Text>(find.byKey(const Key('rate_a'))).data, '1370');
    expect(find.descendant(of: find.byKey(const Key('tier_a')), matching: find.text('Gold')), findsOneWidget);
    expect(find.text('63% · 57 games'), findsOneWidget, reason: 'the win rate, second');
    expect(t.widget<Text>(find.byKey(const Key('myToGo'))).data, '7 more games to be ranked');
    expect(find.byKey(const Key('best_godfather')), findsOneWidget);
    expect(find.text('Godfather'), findsOneWidget);
    expect(s.ranksAsked.last, 'mode=*&scope=global&season=current', reason: 'the season, everyone, all modes first (Q12, P6)');
    await tapKey(t, 'scope_friends');
    await frames(t);
    expect(s.ranksAsked.last, 'mode=*&scope=friends&season=current');
    await tapKey(t, 'season_all');
    await frames(t);
    await t.ensureVisible(find.byKey(const Key('mode_jester')));
    await tapKey(t, 'mode_jester');
    await frames(t);
    expect(s.ranksAsked.last, 'mode=jester&scope=friends&season=all');
    s.ranksAnswer = {...s.ranksAnswer, 'rows': []};
    await tapKey(t, 'mode_classic');
    await frames(t);
    expect(find.text('Nobody has 10 rated games here yet.'), findsOneWidget);
  });

  testWidgets('a profile: the rating all time and this season, the tier; the best role, or not enough games yet (§10.2)', (t) async {
    final s = FakeServer()..ranksAnswer = {'mode': '*', 'season': '2027-01', 'rows': [rk('a', 'Farouq', 1370, 'gold', 57, 36)],
        'me': {'rating': 1000, 'tier': 'silver', 'games': 0, 'wins': 0, 'toGo': 10}}
      ..rankPlayerAnswer = {'all': {'rating': 1370, 'tier': 'gold', 'games': 57, 'wins': 36}, 'season': {'season': '2027-01', 'rating': 1012, 'tier': 'silver', 'games': 2},
        'roles': [], 'bestRole': 'framer'}
      ..playerAnswer = {'key': 'u:a', 'name': 'Farouq', 'userId': 'a', 'games': 8, 'wins': 6, 'best': 'detective',
        'roles': {'mafia': [3, 2], 'doctor': [1, 1], 'detective': [2, 2], 'citizen': [2, 1]}, 'mafia': [3, 2], 'side': [5, 4],
        'nemesis': null, 'partner': null, 'moments': {'saves': 1, 'caught': 4, 'killed': 2, 'out': 1}, 'form': [true, false], 'card': null};
    await signedIn(t, s);
    await tapKey(t, 'stats');
    await frames(t);
    await tapKey(t, 'row_a');
    await frames(t);
    expect(t.widget<Text>(find.byKey(const Key('rankAll'))).data, '1370');
    expect(t.widget<Text>(find.byKey(const Key('rankSeason'))).data, '1012');
    expect(t.widget<Text>(find.byKey(const Key('bestRole'))).data, 'Best role: Framer');
    s.rankPlayerAnswer = {...s.rankPlayerAnswer, 'bestRole': null};
    await t.tap(find.byType(BackButton));
    await frames(t);
    await tapKey(t, 'row_a');
    await frames(t);
    expect(t.widget<Text>(find.byKey(const Key('bestRole'))).data, 'Not enough games yet in any role');
  });

  testWidgets('P1: an online end screen says "+18 · Gold 1214"; a placement game and a leave say so; an unrated game says nothing', (t) async {
    final s = FakeServer();
    final app = await signedIn(t, s);
    Future<String?> line() async {
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(MaterialApp(theme: noir(), supportedLocales: L.supportedLocales,
          localizationsDelegates: const [L.delegate, GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
          home: Scaffold(body: RankChange(account: app.account, prefs: app.prefs, gameId: 'g1'))));
      await frames(t);
      final f = find.byKey(const Key('rankChange'));
      if (f.evaluate().isEmpty) return null;
      expect(find.descendant(of: f, matching: find.byType(Icon)), findsOneWidget, reason: '[Quin Q10] the tier icon');
      return t.widget<Text>(f).textSpan!.toPlainText().replaceAll('\uFFFC', ''); // the icon is a placeholder in the text
    }
    s.rankGameAnswer = {'change': 18, 'result': 'win', 'mvp': 0, 'mode': 'classic', 'season': '2027-01', 'rating': 1214, 'tier': 'gold', 'placement': false};
    expect(await line(), '+18 · Gold 1214');
    s.rankGameAnswer = {...s.rankGameAnswer!, 'change': -20, 'result': 'left', 'rating': 980, 'tier': 'bronze', 'placement': true};
    expect(await line(), '-20 · Bronze 980 · left the game · placement game');
    s.rankGameAnswer = null;
    expect(await line(), isNull);
  });

  test('the MVP\'s §9 reasons, in English and Arabic', () {
    final en = LEn(), ar = LAr();
    final b = (seat: 0, why: 'points', n: 19, parts: [(k: 'hits', n: 2, pts: 12), (k: 'decisive', n: 1, pts: 3), (k: 'framed', n: 1, pts: 6), (k: 'jesterVotes', n: 7, pts: 10)]);
    expect(mvpWhy(en, b), '2 kills (+12), decided the Mafia\'s vote once (+3), framed 1 player who was voted out (+6), 7 votes against him (+10)');
    expect(mvpWhy(ar, b), contains('حسم تصويت المافيا مرة (+3)'));
    expect(mvpWhy(en, (seat: 0, why: 'points', n: 7, parts: [(k: 'hunt', n: 1, pts: 7)])), 'took 1 player with him (+7)');
    expect(mvpLine(en, {'name': 'Sara', 'seat': 0, 'why': 'points', 'n': 6, 'parts': [{'k': 'alive', 'n': 1, 'pts': 3}], 'parts2': [{'k': 'framed', 'n': 1, 'pts': 6}]}),
        'Player of the game: Sara · framed 1 player who was voted out (+6)', reason: 'parts2 first (parts is for 1.6.x phones)');
    expect([tierName(en, 'bronze'), tierName(en, 'master'), tierName(ar, 'gold')], ['Bronze', 'Master', 'ذهبي']);
  });

  testWidgets('1.7.4: the rank ladder: every tier highest first with its points and icon, mine marked (Alhassan)', (t) async {
    final s = FakeServer()..ranksAnswer = {'mode': '*', 'season': '2027-01', 'rows': [rk('a', 'Farouq', 1370, 'gold', 57, 36)],
        'me': {'rating': 1250, 'tier': 'gold', 'games': 30, 'wins': 18, 'toGo': 0}}
      ..rankRolesAnswer = {'roles': {}};
    await signedIn(t, s);
    await tapKey(t, 'stats');
    await frames(t);
    expect(find.descendant(of: find.byKey(const Key('tier_a')), matching: find.byIcon(tierIcon('gold'))), findsOneWidget, reason: 'each tier has its icon');
    await tapKey(t, 'ladder');
    await frames(t);
    final ys = [for (final k in ['master', 'platinum', 'gold', 'silver', 'bronze']) t.getTopLeft(find.byKey(Key('ladder_$k'))).dy];
    expect([...ys]..sort(), ys, reason: 'the highest first');
    expect(find.descendant(of: find.byKey(const Key('ladder_master')), matching: find.text('1600+ points')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('ladder_gold')), matching: find.text('1200–1399 points')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('ladder_bronze')), matching: find.text('below 1000 points')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('ladder_gold')), matching: find.text('You')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('ladder_silver')), matching: find.text('You')), findsNothing);
  });

  test('the ladder matches TIERS in the engine', () {
    final ts = File('../packages/engine/src/rating.ts').readAsStringSync();
    final tiers = RegExp(r"tier: '(\w+)', from: (-Infinity|\d+)").allMatches(ts).map((m) => (m[1]!, m[2] == '-Infinity' ? 0 : int.parse(m[2]!))).toList();
    expect(tiers.reversed.toList(), tierLadder);
  });
}
