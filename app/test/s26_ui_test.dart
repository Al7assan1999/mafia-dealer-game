// 1.7.2 (small release, testers' notes): who was who for a player who is out is one tap away (hold, then Got it) and
// never on show; the "ready" waiting screen shows the same lock as every other waiting screen (it showed your role's
// icon); a reaction in the chat says who made it; the friends tab says how many friends there are.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mafia_dealer/core/auth.dart';
import 'package:mafia_dealer/core/ui.dart' show roleIcon, roleOf;

import 'driver.dart';
import 'fake_server.dart';
import 'harness.dart';
import 'online_test.dart' show frames, member, openRoom, roomMsg, view;
import 'sprint5_test.dart' show chatMsg, lobbyWithChat;

void main() {
  setUpAll(setUpHarness);

  group('who was who for a player who is out (Dareer)', () {
    const roles = ['mafia', 'doctor', 'citizen', 'citizen'];

    testWidgets('not on the out screen; one tap away: hold to see, then Got it', (t) async {
      final r = (await openRoom(t, narrate: false)).room;
      r.last.push(roomMsg(1, status: 'game'));
      r.last.push(view(1, 'night', ph: 'dead', extra: {'alive': false, 'roles': roles}));
      await frames(t);
      expect(find.byKey(const Key('rolesBtn')), findsOneWidget);
      expect(find.text('Mafia'), findsNothing, reason: 'the list is not on show for the phone next to this one');
      await tapKey(t, 'rolesBtn');
      await frames(t);
      expect(find.byKey(const Key('rolesCard')), findsOneWidget);
      expect(find.byKey(const Key('rolesList')), findsNothing);
      final g = await t.startGesture(t.getCenter(find.byKey(const Key('rolesCard'))));
      await t.pump();
      expect(find.byKey(const Key('rolesList')), findsOneWidget);
      expect(find.text('Mafia'), findsOneWidget);
      expect(find.text('Doctor'), findsOneWidget);
      await g.up();
      await t.pump();
      expect(find.byKey(const Key('rolesList')), findsNothing, reason: 'hidden again on release');
      await tapKey(t, 'rolesGotIt');
      await frames(t);
      expect(find.byKey(const Key('rolesCard')), findsNothing);
      expect(find.byKey(const Key('rolesBtn')), findsOneWidget, reason: 'back on the out screen');
    });

    testWidgets('also in the morning and by day (the app bar), and not for a player who is still in', (t) async {
      final r = (await openRoom(t, narrate: false)).room;
      r.last.push(roomMsg(1, status: 'game'));
      r.last.push(view(1, 'day', extra: {'timer': {'left': 180}, 'alive': false, 'roles': roles}));
      await frames(t);
      expect(find.byKey(const Key('allRoles')), findsOneWidget);
      await tapKey(t, 'allRoles');
      await frames(t);
      expect(find.byKey(const Key('rolesCard')), findsOneWidget);
      r.last.push(view(2, 'night', ph: 'night', extra: {'night': {'key': 'doctor', 'opts': [for (var i = 0; i < 4; i++) {'seat': i, 'disabled': false}], 'skip': null}}));
      await frames(t, 8);
      expect(find.byKey(const Key('rolesCard')), findsNothing, reason: 'closes with the step, like the role page');
      r.last.push(view(3, 'day', extra: {'timer': {'left': 180}}));
      await frames(t);
      expect(find.byKey(const Key('allRoles')), findsNothing, reason: 'no list for a player who is in');
    });
  });

  testWidgets('the "ready" waiting screen shows the same lock for every role', (t) async {
    final r = (await openRoom(t, narrate: false)).room;
    for (final role in ['mafia', 'doctor', 'citizen']) {
      r.last.push(roomMsg(1, status: 'game', members: [member(0, host: true, ready: true, seat: 0), member(1, seat: 1), member(2, seat: 2), member(3, seat: 3)]));
      r.last.push(view(1, 'deal', extra: {'role': role}));
      await frames(t);
      expect(find.byIcon(Icons.lock_outline), findsOneWidget, reason: role);
      expect(find.byIcon(roleIcon(roleOf(role)!)), findsNothing, reason: '$role: the role is not shown');
    }
  });

  testWidgets('a reaction says who made it (Ali)', (t) async {
    await lobbyWithChat(t, history: [
      chatMsg(1, 2, 'hey', extra: {'rx': {'0': [3, 1], '4': [3]}}),
      chatMsg(2, 3, 'many', extra: {'rx': {'2': [1, 2, 3, 4]}}),
    ]);
    await tapKey(t, 'chat');
    await frames(t);
    expect(find.text('👍 P3, you'), findsOneWidget);
    expect(find.text('🔪 P3'), findsOneWidget);
    expect(find.text('😂 P2, P3 +2'), findsOneWidget, reason: 'four or more: the first two, then the count');
  });

  testWidgets('the friends tab says online out of all friends', (t) async {
    final s = FakeServer(), tok = s.user('Sami');
    for (final h in ['Dareer', 'Hokan']) { s.user(h); }
    final me = s.idOf('Sami'), d = s.idOf('Dareer'), h = s.idOf('Hokan');
    s.friends.add(me.compareTo(d) < 0 ? (me, d) : (d, me));
    s.friends.add(me.compareTo(h) < 0 ? (me, h) : (h, me));
    await launch(t, server: s, tokens: MemoryTokens()..t = tok, stored: {'guideSeen': true});
    await frames(t);
    final tab = find.byKey(const Key('onlineCount')).evaluate().isNotEmpty ? find.byKey(const Key('onlineCount')) : find.byKey(const Key('friendsTotal'));
    expect(tab, findsOneWidget);
    expect((t.widget<Text>(tab).textSpan! as TextSpan).toPlainText(), matches(RegExp(r'^(\d/)?2$')), reason: 'the total is there: "1/2" or "2"');
  });
}
