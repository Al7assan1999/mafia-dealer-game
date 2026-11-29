// [S22] 1.5.0 on the screens: the fair board (the adjusted rate, "Provisional", the explanation, "N more games to be
// ranked"), the best role that needs 5 games, the MVP's reason by points (end screen and History), "Your rank: #2 (up 1)",
// and the host's "Continue anyway" after 30 s of waiting (the room no longer looks for silent phones by itself).
import 'package:flutter/material.dart' hide Action;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mafia_dealer/core/auth.dart';
import 'package:mafia_dealer/core/ui.dart';
import 'package:mafia_dealer/features/room/rank_change.dart';
import 'package:mafia_dealer/l10n/app_localizations.dart';
import 'package:mafia_dealer/l10n/app_localizations_ar.dart';
import 'package:mafia_dealer/l10n/app_localizations_en.dart';
import 'package:mafia_engine/mafia_engine.dart';

import 'driver.dart' show tapKey;
import 'fake_server.dart';
import 'harness.dart';
import 'online_test.dart' show frames, member, openRoom, roomMsg, view;
import 's21_roles_ui_test.dart' show night, resumed;
import 'sprint8_test.dart' show row, signedIn, statsOf;

void main() {
  setUpAll(setUpHarness);

  testWidgets('the board shows the adjusted rate with its games, "Provisional" for 5-9 games, why, and my games to go', (t) async {
    final s = FakeServer()..statsAnswer = statsOf([
        {...row('u:1', 'Dareer', w: 40, g: 70, rank: 1), 'r': 0.578, 'prov': false},
        {...row('u:2', 'Halawy', w: 4, g: 5, rank: 2), 'r': 0.64, 'prov': true},
        {...row('u:3', 'Sami', w: 3, g: 3, q: false, me: true), 'r': 0.65, 'prov': false},
      ], min: 5);
    await signedIn(t, s);
    await tapKey(t, 'stats');
    await frames(t);
    expect(t.widget<Text>(find.byKey(const Key('rate_u:1'))).data, '58%', reason: 'the adjusted rate, not 57%');
    expect(find.text('40/70 wins'), findsOneWidget, reason: 'the games next to the rate');
    expect(find.byKey(const Key('prov_u:2')), findsOneWidget);
    expect(find.byKey(const Key('prov_u:1')), findsNothing);
    expect(t.widget<Text>(find.byKey(const Key('rate_u:3'))).data, '2 more games to be ranked');
    expect(t.widget<Text>(find.byKey(const Key('boardNote'))).data, contains("a short streak doesn't beat a long record"));
  });

  testWidgets('my own profile under 5 games says how many to go; a best role with under 5 games in it says so', (t) async {
    final s = FakeServer()..statsAnswer = statsOf([{...row('u:3', 'Sami', w: 3, g: 3, q: false, me: true), 'r': 0.65}], min: 5);
    final app = await signedIn(t, s);
    final me = 'u:${app.account.me!['id']}';
    s.playerAnswer = {'key': me, 'name': 'Sami', 'userId': app.account.me!['id'], 'games': 3, 'wins': 3, 'best': 'mafia', 'best1': 'mafia', 'bestOk': false, 'minGames': 5,
      'roles': {'mafia': [3, 3]}, 'mafia': [3, 3], 'side': [0, 0], 'nemesis': null, 'partner': null, 'moments': {'saves': 0, 'caught': 0, 'killed': 0, 'out': 0}, 'form': [true, true, true], 'card': null};
    s.statsAnswer = statsOf([{...row(me, 'Sami', w: 3, g: 3, q: false, me: true), 'r': 0.65}], min: 5);
    await tapKey(t, 'stats');
    await frames(t);
    await tapKey(t, 'row_$me');
    await frames(t);
    expect(t.widget<Text>(find.byKey(const Key('moreToRank'))).data, '2 more games to be ranked');
    expect(find.text('5 games in one role to count'), findsOneWidget, reason: 'Mafia 3 of 3 is not a best role yet');
  });

  testWidgets('the end screen names the MVP by points, with what they were for', (t) async {
    // Classic, 7: 0 the Godfather, 1 Mafia, 2 Doctor, 3 Detective, 4-6 Citizens. The Detective catches P2 on night 1
    final g = await resumed(t, const [Role.mafia, Role.mafia, Role.doctor, Role.detective, Role.citizen, Role.citizen, Role.citizen], 'classic', [
      ...night({0: 6, 1: 6, 2: 2, 3: 1, 4: 0, 5: 0, 6: 0}), const Action.startDay(), const Action.decide(1), const Action.nextNight(),
      ...night({0: 5, 2: 2, 3: 0, 4: 0, 5: 0}), const Action.startDay(), const Action.decide(0)], 'end', 0);
    expect(g.s.winner, Winner.citizens);
    await t.pump();
    expect(find.text('caught 1 Mafia (+3)'), findsOneWidget, reason: 'the Detective: a catch, and alive (+1, left out of the line)');
    final b = mvp(Winner.citizens, [Role.detective, Role.mafia, Role.citizen], [true, false, true], Stats(caught: [(0, 1)], votes: [(0, 1)]))!;
    expect(mvpWhy(LEn(), b), 'caught 1 Mafia (+3), 1 right vote (+2)');
    expect(mvpWhy(LAr(), b), 'كشف واحدًا من المافيا (+3)، تصويت صحيح (+2)');
    expect(mvpWhy(LEn(), (seat: 0, why: 'last', n: null, parts: null)), 'Stayed in the longest');
    // [Quin Q17] Arabic counts: the dual, 3-10, and 11 on
    expect([LAr().moreToRank(1), LAr().moreToRank(2), LAr().moreToRank(3), LAr().moreToRank(11)],
        ['باقي لعبة واحدة لتدخل الترتيب', 'باقي لعبتان لتدخل الترتيب', 'باقي 3 ألعاب لتدخل الترتيب', 'باقي 11 لعبة لتدخل الترتيب']);
    expect(LAr().mpVotes(2), 'تصويتان صحيحان');
  });

  testWidgets('History names each online game\'s MVP and why', (t) async {
    final s = FakeServer()
      ..games = [{'id': 'n1', 'winner': 'citizens', 'days': 2, 'valid': true, 'playedAt': 300, 'seat': 0, 'role': 'doctor', 'alive': true, 'players': 5,
        'names': ['Sami', 'A', 'B', 'C', 'D'], 'mvp': {'seat': 1, 'name': 'A', 'why': 'points', 'n': 6, 'parts': [{'k': 'caught', 'n': 1, 'pts': 3}, {'k': 'votes', 'n': 1, 'pts': 2}]}}];
    await signedIn(t, s);
    await t.scrollUntilVisible(find.byKey(const Key('history')), 200, scrollable: find.byType(Scrollable).first);
    await tapKey(t, 'history');
    await frames(t);
    expect(t.widget<Text>(find.byKey(const Key('mvp_n1'))).data, 'Player of the game: A · caught 1 Mafia (+3), 1 right vote (+2)');
  });
  testWidgets('online: after 30 s of waiting the host may go on, even if everyone still looks connected (E-D1); "everyone is here" if so', (t) async {
    final r = (await openRoom(t, narrate: false)).room;
    r.last.push(roomMsg(1, status: 'game', members: [member(0, host: true, seat: 0), member(1, seat: 1), member(2, seat: 2), member(3, seat: 3)]));
    r.last.push(view(1, 'night', ph: 'done', extra: {'progress': {'done': 2, 'total': 4}}));
    await frames(t);
    expect(find.byKey(const Key('continue')), findsNothing, reason: 'everyone is connected, and the night just began');
    await t.pump(const Duration(seconds: 31));
    expect(find.byKey(const Key('continue')), findsOneWidget);
    await tapKey(t, 'continue');
    expect(r.last.msgs.last, {'t': 'continue'});
    r.last.push({'t': 'err', 'error': 'nothing'});
    await frames(t);
    expect(find.text('Everyone is still connected. Give them a moment.'), findsOneWidget);
  });

  testWidgets('P2: after a game that counts, "Your rank: #2 (up 1)" against the rank this phone saw last', (t) async {
    final s = FakeServer()..statsAnswer = statsOf([{...row('u:1', 'Dareer', w: 9, g: 12, rank: 1), 'r': .6}, {...row('u:2', 'Sami', w: 6, g: 11, rank: 2, me: true), 'r': .55}], min: 5);
    final app = await signedIn(t, s);
    final uid = '${app.account.me!['id']}';
    app.prefs.setLastRank(uid, 3);
    await t.pumpWidget(MaterialApp(theme: noir(), supportedLocales: L.supportedLocales,
        localizationsDelegates: const [L.delegate, GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
        home: Scaffold(body: RankChange(account: app.account, prefs: app.prefs, gameId: 'g1'))));
    await frames(t);
    expect(t.widget<Text>(find.byKey(const Key('rankChange'))).data, 'Your rank: #2 (up 1)');
    expect(app.prefs.lastRank(uid), 2);
    expect(app.prefs.lastRank('someone-else'), isNull, reason: '[Quin Q17] per account, not per phone');
  });

  testWidgets('Arabic, a small phone, large text: the board with "Provisional" and History\'s MVP line fit', (t) async {
    final s = FakeServer()
      ..statsAnswer = statsOf([{...row('u:1', 'دارير', w: 40, g: 70, rank: 1), 'r': .578}, {...row('u:2', 'حلاوي', w: 4, g: 5, rank: 2), 'r': .64, 'prov': true},
        {...row('u:3', 'سامي', w: 3, g: 3, q: false, me: true), 'r': .65}], min: 5)
      ..games = [{'id': 'n1', 'winner': 'citizens', 'days': 2, 'valid': true, 'playedAt': 300, 'seat': 0, 'role': 'doctor', 'alive': true, 'players': 5,
        'names': ['سامي', 'أ', 'ب', 'ج', 'د'], 'mvp': {'seat': 1, 'name': 'أ', 'why': 'points', 'n': 8, 'parts': [{'k': 'caught', 'n': 2, 'pts': 6}, {'k': 'votes', 'n': 1, 'pts': 2}]}}];
    await launch(t, server: s, tokens: MemoryTokens()..t = s.user('Sami'), lang: 'ar', size: const Size(320, 568), text: 1.3);
    await t.scrollUntilVisible(find.byKey(const Key('stats')), 200, scrollable: find.byType(Scrollable).first);
    await tapKey(t, 'stats');
    await frames(t);
    await t.scrollUntilVisible(find.byKey(const Key('rate_u:3')), 200, scrollable: find.byType(Scrollable).last);
    expect(find.byKey(const Key('prov_u:2')), findsOneWidget);
    expect(t.widget<Text>(find.byKey(const Key('rate_u:3'))).data, contains('لتدخل الترتيب'));
    await t.tap(find.byType(BackButton));
    await frames(t);
    await t.scrollUntilVisible(find.byKey(const Key('history')), 200, scrollable: find.byType(Scrollable).first);
    await tapKey(t, 'history');
    await frames(t);
    expect(find.byKey(const Key('mvp_n1')), findsOneWidget);
  });
}
