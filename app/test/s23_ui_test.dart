// [S23] 1.6.0 on the screens: the morning never says "the Mafia killed" when a lone death may be the Sniper's or the
// Serial Killer's (E-B14); a Serial Killer lover (E-B1) and the couple's rule for every lover (P2); the vote timer (C1:
// the setting online and Wi-Fi only, the countdown, the Wi-Fi host closing the vote); "the Mafia can win tonight" (C2);
// the 1.6.0 gate for All over Wi-Fi (E-B12); Arabic on a small phone at large text.
// ignore_for_file: constant_identifier_names
import 'package:flutter/material.dart' hide Action;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mafia_dealer/core/audio.dart';
import 'package:mafia_dealer/core/prefs.dart';
import 'package:mafia_dealer/core/ui.dart';
import 'package:mafia_dealer/core/version.dart';
import 'package:mafia_dealer/features/offline/game_screen.dart';
import 'package:mafia_dealer/features/offline/offline_game.dart';
import 'package:mafia_dealer/features/offline/rules_card.dart';
import 'package:mafia_dealer/l10n/app_localizations.dart';
import 'package:mafia_engine/mafia_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'harness.dart';
import 'lan_room_test.dart' as lan show clock;
import 'lan_room_test.dart' show Phone, id, newRoom, send;
import 'online_test.dart' show frames, member, openRoom, roomMsg, view;

const M = Role.mafia, D = Role.doctor, T = Role.detective, C0 = Role.citizen, B = Role.bodyguard, J = Role.jester, K = Role.killer;
// Lone Wolves, 9: 0-1 Mafia, 2 Doctor, 3 Detective, 4 Bodyguard, 5 Serial Killer, 6-8 Citizens
const LW9 = [M, M, D, T, B, K, C0, C0, C0];
// Jester mode, 6 (1 Mafia): 0 Mafia, 1 Doctor, 2 Jester, 3-5 Citizens
const JS6 = [M, D, J, C0, C0, C0];

/// A saved game with exactly these roles and rules, after `actions`, open on `screen` for seat `who`.
Future<OfflineGame> resumed(WidgetTester t, List<Role> roles, String mode, Rules rules, List<Action> actions, String screen, int who,
    {String lang = 'en', Size size = const Size(393, 851), double text = 1}) async {
  final names = [for (var i = 0; i < roles.length; i++) 'P${i + 1}'];
  final c = createGame(Setup(names, Counts(roles.where((r) => r == M).length, 1, 0), rules, mode), seeded(1));
  expect(c.error, isNull);
  var s = c.state!..roles = [...roles]..sheikh = 0..framer = null..silencer = null;
  final rec = startRecord(s);
  var now = fakeNow;
  for (final a in [const Action.begin(), ...actions]) {
    final r = step(rec, s, a, Ctx(seeded(1), now += 1000));
    expect(r.error, isNull, reason: '${a.t} ${a.seat}');
    s = r.state!;
  }
  SharedPreferences.setMockInitialValues({'lang': lang});
  final prefs = await Prefs.load();
  prefs.game = {'rec': rec.toJson(), 'screen': screen, 'who': who, 'day': s.day};
  final audio = Audio(prefs), g = OfflineGame.resume(prefs, audio)!;
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(() { t.view.reset(); t.platformDispatcher.clearTextScaleFactorTestValue(); });
  await t.pumpWidget(const SizedBox());
  await t.pumpWidget(MaterialApp(theme: noir(), locale: Locale(lang), supportedLocales: L.supportedLocales,
      localizationsDelegates: const [L.delegate, GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
      home: GameScreen(game: g, prefs: prefs, audio: audio)));
  await t.pump();
  addTearDown(() async { await t.pumpWidget(const SizedBox()); });
  return g;
}

List<Action> night(Map<int, Object?> picks) => [for (final e in picks.entries) Action.night(e.key, e.value)];
final off = defaultRules.merge({'reveal': false});
/// Reveal roles on, the lean kept at 0 (the Doctor may not protect himself, nor the same player twice): 1 Mafia at 6
final reveal = defaultRules.merge({'reveal': true, 'self': false, 'rep': true});
/// JS6 down to a Mafia, the Jester and a Citizen, on the second morning (the Doctor killed, a Citizen out, another killed)
final lastThree = [...night({0: 1, 1: 3, 2: 0, 3: 0, 4: 0, 5: 0}), const Action.startDay(), const Action.decide(3), const Action.nextNight(),
  ...night({0: 4, 2: 0, 4: 0, 5: 0})];

Map<String, Object?> room(String mode, int rev, {bool? oldAll}) {
  final m = roomMsg(rev, status: 'game');
  (m['room'] as Map)['mode'] = mode;
  if (oldAll != null) (m['room'] as Map)['oldAll'] = oldAll;
  return m;
}

void main() {
  setUpAll(setUpHarness);

  testWidgets('E-B14 online: a lone death in Lone Wolves says "this player died"; in Classic still "the Mafia killed"', (t) async {
    final r = (await openRoom(t, narrate: false)).room;
    r.last.push(room('lonewolves', 1));
    r.last.push(view(1, 'morning', extra: {'seat': 0, 'role': 'doctor', 'result': {'k': 'killed', 'seat': 2, 'role': null}}));
    await frames(t);
    expect(find.text('Last night, this player died'), findsOneWidget);
    expect(find.text('Last night, the Mafia killed'), findsNothing);
    // [Quin Q5] a lone Sniper kill: Shadows says "this player died"; Lovers below 17 has no Sniper; [Quin Q15] nor the new All below 13
    for (final (i, mode, oldAll, mafia) in [(2, 'classic', null, true), (3, 'shadows', null, false), (4, 'lovers', null, true), (5, 'all', false, true), (6, 'all', true, false), (7, 'all', null, false)]) {
      r.last.push(room(mode, i, oldAll: oldAll));
      r.last.push(view(i, 'morning', extra: {'seat': 0, 'role': 'doctor', 'result': {'k': 'killed', 'seat': 2, 'role': null}}));
      await frames(t);
      expect(find.text('Last night, the Mafia killed'), mafia ? findsOneWidget : findsNothing, reason: '$mode, oldAll $oldAll');
      expect(find.text('Last night, this player died'), mafia ? findsNothing : findsOneWidget, reason: '$mode, oldAll $oldAll');
    }
  });

  testWidgets('E-B14 pass-and-play: the Serial Killer\'s lone kill says "this player died"', (t) async {
    // the Mafia hit P7, the Doctor saves him; the Serial Killer kills P8
    await resumed(t, LW9, 'lonewolves', off, night({0: 6, 1: 6, 2: 6, 3: 0, 4: 2, 5: 7, 6: 0, 7: 0, 8: 0}), 'morning', 0);
    expect(find.text('Last night, this player died'), findsOneWidget);
    expect(find.text('P8'), findsOneWidget);
  });

  testWidgets('E-B1, P2 online: a lover of the Serial Killer reads "the Serial Killer", and every lover the couple\'s rule', (t) async {
    final r = (await openRoom(t, narrate: false)).room;
    r.last.push(room('all', 1));
    r.last.push(view(1, 'day', extra: {'seat': 0, 'role': 'doctor', 'lover': {'seat': 2, 'side': 'killer'}, 'timer': {'left': 60}}));
    await frames(t);
    expect(t.widget<Text>(find.byKey(const Key('loverNews'))).data, 'Your lover: P3 (the Serial Killer) · If you two are the last alive, you win together');
    r.last.push(view(2, 'day', extra: {'seat': 0, 'role': 'doctor', 'lover': {'seat': 2, 'side': 'town'}, 'timer': {'left': 60}}));
    await frames(t);
    expect(t.widget<Text>(find.byKey(const Key('loverNews'))).data, 'Your lover: P3 (town side)', reason: '[Quin Q2] a same-side couple: no promise (a Jester + town couple does not win together)');
  });

  testWidgets('C1 online: the vote screen and the "voted" screen count down; no timer, no line', (t) async {
    final r = (await openRoom(t, narrate: false)).room;
    r.last.push(room('classic', 1));
    final end = DateTime.now().millisecondsSinceEpoch + 30000, opts = [for (var i = 0; i < 4; i++) {'seat': i, 'disabled': i == 0}];
    r.last.push(view(1, 'vote', ph: 'vote', extra: {'seat': 0, 'voteId': 5, 'voteOpts': opts, 'timer': {'end': end}}));
    await frames(t);
    expect(t.widget<Text>(find.byKey(const Key('voteClock'))).data, matches(RegExp(r'^The vote ends in (29|30) s$')));
    r.last.push(view(2, 'vote', ph: 'voted', extra: {'seat': 0, 'voteId': 5, 'timer': {'end': end}}));
    await frames(t);
    expect(find.textContaining('The vote ends in'), findsOneWidget);
    r.last.push(view(3, 'vote', ph: 'vote', extra: {'seat': 0, 'voteId': 6, 'voteOpts': opts}));
    await frames(t);
    expect(find.byKey(const Key('voteClock')), findsNothing);
  });

  testWidgets('[Quin Q1] the lobby shows the All deck the room will deal: the old one when its setup came from a phone before 1.6.0', (t) async {
    final r = (await openRoom(t, narrate: false, size: const Size(393, 3000))).room;
    for (final (rev, old) in [(1, true), (2, false)]) {
      final m = roomMsg(rev, host: false, members: [for (var i = 0; i < 9; i++) member(i, host: i == 1)]);
      (m['room'] as Map)..['mode'] = 'all'..['oldAll'] = old..['counts'] = {'mafia': 3, 'doctor': 1, 'detective': 1};
      r.last.push(m);
      await frames(t);
      expect(find.textContaining('one of them is the Framer'), old ? findsNothing : findsOneWidget, reason: 'oldAll $old');
      // the fake room has Reveal roles on: the new All at 9 leans to the town and keeps 3 Mafia (said in words); the old All has no range
      expect(find.textContaining('Mafia'), findsWidgets);
      expect(find.text(L.of(t.element(find.byType(Scaffold).first)).leanTown(2)), old ? findsNothing : findsOneWidget, reason: 'oldAll $old');
    }
  });

  testWidgets('C1: the Vote timer is a setting online and over Wi-Fi only (Q11), starting at 60 s for a room (Q10)', (t) async {
    t.view.physicalSize = const Size(393, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    Future<void> show(bool online, Rules rules) async {
      await t.pumpWidget(const SizedBox()); // a fresh, folded card
      await t.pumpWidget(MaterialApp(theme: noir(), supportedLocales: L.supportedLocales,
          localizationsDelegates: const [L.delegate, GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
          home: Scaffold(body: SingleChildScrollView(child: RulesEditor(rules: rules, online: online, onChanged: (_) {})))));
      await t.tap(find.byKey(const Key('rulesToggle')));
      await t.pumpAndSettle();
    }
    await show(true, defaultRules.merge({'voteT': roomVoteT}));
    expect(find.text('Vote timer'), findsOneWidget);
    expect(roomVoteT, 60);
    await show(false, defaultRules);
    expect(find.text('Vote timer'), findsNothing);
    expect(find.text('Night timer'), findsOneWidget);
  });

  test('C1 Wi-Fi: the host\'s phone closes the vote when the timer runs out (who hasn\'t voted abstains); E-B12: All needs 1.6.0', () {
    final r = newRoom(), ps = [for (var i = 0; i < 9; i++) Phone('p$i')];
    for (var i = 0; i < 9; i++) { expect(r.join(ps[i], id(i), build: i == 8 ? roles14Build : roles16Build), isNull); }
    send(r, ps[0], {'t': 'setup', 'rules': off.merge({'voteT': 30}).toJson(), 'counts': {'mafia': 2, 'detective': 1}, 'buzzMax': 3, 'mode': 'all'});
    expect(r.rules.voteT, 30);
    send(r, ps[0], {'t': 'deal'});
    expect(ps[0].last('err')?['error'], 'old_app', reason: 'E-B12: a 1.4 phone in a 1.6.0 host\'s All');
    send(r, ps[0], {'t': 'setup', 'rules': off.merge({'voteT': 45}).toJson(), 'counts': {'mafia': 2, 'detective': 1}, 'buzzMax': 3, 'mode': 'classic'});
    expect(ps[0].last('err')?['error'], 'bad_request', reason: 'only the offered lengths');
    expect(r.rules.voteT, 30, reason: '[Quin Q8] nothing of a refused setup is kept');
    expect(r.info()['oldAll'], false, reason: '[Quin Q1] the All of this phone has every role');
    send(r, ps[0], {'t': 'setup', 'rules': off.merge({'voteT': 30}).toJson(), 'counts': {'mafia': 2, 'detective': 1}, 'buzzMax': 3, 'mode': 'classic'});
    send(r, ps[0], {'t': 'deal'});
    expect(r.game, isNotNull);
    // play to a vote: everyone takes their first option at night, then the day and the vote
    var s = r.game!;
    Ctx at() => Ctx(seeded(1), lan.clock);
    if (s.phase == Phase.deal) s = apply(s, const Action.begin(), at()).state!;
    for (final i in aliveSeats(s)) {
      final o = nightOptions(s, i);
      s = apply(s, Action.night(i, o.key == 'none' ? null : o.opts.firstWhere((x) => !x.disabled).seat), at()).state!;
    }
    s = apply(apply(s, const Action.startDay(), at()).state!, const Action.startVote(false), at()).state!;
    final voter = aliveSeats(s).first;
    s = apply(s, Action.vote(voter, 'none'), at()).state!;
    expect(s.vote!.endsAt, lan.clock + 30000);
    r.game = s;
    r.tick();
    expect(r.game!.phase, Phase.vote, reason: 'not yet');
    lan.clock += 30001;
    r.tick();
    expect(r.game!.phase, isNot(Phase.vote));
    expect(r.game!.verdict?.out, isNull, reason: 'one "no one" and the rest abstained');
    // [Quin Q7] a vote after the end, before the next tick: the vote closes first, the late vote doesn't count
    var s2 = apply(r.game!, const Action.nextNight(), at()).state!;
    for (final i in aliveSeats(s2)) {
      final o = nightOptions(s2, i);
      s2 = apply(s2, Action.night(i, o.key == 'none' ? null : o.opts.firstWhere((x) => !x.disabled).seat), at()).state!;
    }
    if (s2.phase != Phase.end) {
      s2 = apply(apply(s2, const Action.startDay(), at()).state!, const Action.startVote(false), at()).state!;
      r.game = s2;
      lan.clock += 30001;
      final uid = r.seats[aliveSeats(s2).first];
      send(r, ps.firstWhere((p) => p.uid == uid), {'t': 'vote', 'choice': 'none', 'id': s2.vote!.id});
      expect(r.game!.phase, isNot(Phase.vote));
      expect(r.game!.vote!.votes.values.every((v) => v == 'abstain'), isTrue, reason: 'the late vote did not count');
    }
  });

  testWidgets('C2 pass-and-play: the line on the morning and the day with Reveal roles on; never with it off (Q13)', (t) async {
    await resumed(t, JS6, 'jester', reveal, lastThree, 'morning', 0);
    expect(find.text('If nobody goes out today, the Mafia can win tonight.'), findsOneWidget);
    await resumed(t, JS6, 'jester', reveal, [...lastThree, const Action.startDay()], 'day', 0);
    expect(find.byKey(const Key('mafiaTonight')), findsOneWidget);
    await resumed(t, JS6, 'jester', defaultRules.merge({'reveal': false, 'self': false, 'rep': true}), lastThree, 'morning', 0);
    expect(find.byKey(const Key('mafiaTonight')), findsNothing);
  });

  testWidgets('C2 online: the line from the view, on the morning and the day', (t) async {
    final r = (await openRoom(t, narrate: false)).room;
    r.last.push(room('jester', 1));
    r.last.push(view(1, 'day', extra: {'seat': 0, 'role': 'citizen', 'mafiaTonight': true, 'timer': {'left': 60}}));
    await frames(t);
    expect(find.byKey(const Key('mafiaTonight')), findsOneWidget);
    r.last.push(view(2, 'morning', extra: {'seat': 0, 'role': 'citizen', 'mafiaTonight': true, 'result': {'k': 'nobody'}}));
    await frames(t);
    expect(find.byKey(const Key('mafiaTonight')), findsOneWidget);
    r.last.push(view(3, 'day', extra: {'seat': 0, 'role': 'citizen', 'timer': {'left': 60}}));
    await frames(t);
    expect(find.byKey(const Key('mafiaTonight')), findsNothing);
  });

  testWidgets('S23-3 AC2, S23-4 AC4: Arabic, a small phone, large text: the line, the lover, the vote clock fit', (t) async {
    const small = Size(320, 568);
    await resumed(t, JS6, 'jester', reveal, [...lastThree, const Action.startDay()], 'day', 0, lang: 'ar', size: small, text: 1.3);
    expect(find.text('إذا لم يخرج أحد اليوم، قد تفوز المافيا الليلة.'), findsOneWidget);
    final r = (await openRoom(t, narrate: false, lang: 'ar', size: small, text: 1.3)).room;
    r.last.push(room('all', 1));
    final end = DateTime.now().millisecondsSinceEpoch + 60000, opts = [for (var i = 0; i < 4; i++) {'seat': i, 'disabled': i == 0}];
    r.last.push(view(1, 'vote', ph: 'vote', extra: {'seat': 0, 'voteId': 5, 'voteOpts': opts, 'timer': {'end': end}}));
    await frames(t);
    expect(find.textContaining('ينتهي التصويت بعد'), findsOneWidget);
    r.last.push(view(2, 'day', extra: {'seat': 0, 'role': 'doctor', 'lover': {'seat': 2, 'side': 'killer'}, 'mafiaTonight': true, 'timer': {'left': 60}}));
    await frames(t);
    expect(find.textContaining('القاتل المتسلسل'), findsOneWidget);
  });
}
