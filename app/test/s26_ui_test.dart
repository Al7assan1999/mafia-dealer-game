// 1.7.2 (small release, testers' notes): who was who for a player who is out is one tap away (hold, then Got it) and
// never on show; the "ready" waiting screen shows the same lock as every other waiting screen (it showed your role's
// icon); a reaction in the chat says who made it; the friends tab says how many friends there are.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:mafia_dealer/features/chat/chat_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mafia_dealer/core/auth.dart';
import 'package:mafia_dealer/core/ui.dart' show roleIcon, roleOf;

import 'driver.dart';
import 'fake_server.dart';
import 'harness.dart';
import 'online_test.dart' show connOf, frames, member, openRoom, roomMsg, view;
import 'sprint5_test.dart' show chatMsg, lobbyWithChat, sentOf;

/// A clip as the phone makes them: an MP4 file (its "ftyp" box at bytes 4–8).
final clip = Uint8List.fromList([0, 0, 0, 24, ...utf8.encode('ftypM4A '), 9, 9, 9]);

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

  testWidgets('reactions: a pill per emoji with its count; a tap lists who reacted with what, me first (Ali)', (t) async {
    await lobbyWithChat(t, history: [
      chatMsg(1, 2, 'hey', extra: {'rx': {'0': [3, 1], '4': [2]}}),
      chatMsg(2, 3, 'many', extra: {'rx': {'2': [1, 2, 3, 4]}}),
    ]);
    await tapKey(t, 'chat');
    await frames(t);
    expect(find.text('👍 2'), findsOneWidget);
    expect(find.text('🔪 1'), findsOneWidget);
    expect(find.text('😂 4'), findsOneWidget, reason: 'no row of names, however many react');
    await tapKey(t, 'rxOf_1');
    await frames(t);
    final sheet = find.byKey(const Key('whoReacted'));
    expect(find.descendant(of: sheet, matching: find.byType(ListTile)), findsNWidgets(3));
    expect(t.widget<Text>(find.descendant(of: find.descendant(of: sheet, matching: find.byType(ListTile)).first, matching: find.byType(Text)).first).data, 'you');
    expect(find.descendant(of: sheet, matching: find.text('P3')), findsOneWidget);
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

  testWidgets('1.7.4: voice messages: the mic records, Send sends the clip; a voice message plays its clip from the room', (t) async {
    final r = await lobbyWithChat(t, history: [chatMsg(1, 2, '🎤', extra: {'voice': 12000})]);
    await tapKey(t, 'chat');
    await frames(t);
    expect(find.text('0:12'), findsOneWidget, reason: 'a voice message shows its length, not its text');
    expect(find.text('🎤'), findsNothing);
    await tapKey(t, 'play_1');
    await frames(t);
    expect(sentOf(r, 'voiceGet').last, {'t': 'voiceGet', 'id': 1});
    r.last.push({'t': 'voiceData', 'id': 1, 'data': base64Encode([1, 2, 3])});
    await frames(t);
    expect(connOf(t).voices[1], [1, 2, 3]);
    ChatScreen.testClip = clip;
    addTearDown(() => ChatScreen.testClip = null);
    await tapKey(t, 'chatMic');
    await frames(t, 12); // 1.2 s
    expect(find.byKey(const Key('recording')), findsOneWidget);
    await tapKey(t, 'voiceSend');
    await frames(t);
    final v = sentOf(r, 'voice').single;
    expect([v['to'], base64Decode(v['data'] as String), (v['ms'] as int) >= 1000], [-1, clip, true]);
    expect(find.byKey(const Key('recording')), findsNothing);
    // a tap by mistake (under half a second) and the bin send nothing
    await tapKey(t, 'chatMic');
    await tapKey(t, 'voiceSend');
    await tapKey(t, 'chatMic');
    await frames(t, 10);
    await tapKey(t, 'voiceCancel');
    await frames(t);
    expect(sentOf(r, 'voice'), hasLength(1));
  });

  testWidgets('1.7.4: a tap anywhere on a message\'s line opens its menu; I can delete my own message for everyone', (t) async {
    final r = await lobbyWithChat(t, history: [chatMsg(1, 2, 'theirs'), chatMsg(2, 1, 'mine')]);
    await tapKey(t, 'chat');
    await frames(t);
    final row = t.getRect(find.byKey(const Key('row_2'))), bubble = t.getRect(find.byKey(const Key('msg_2')));
    expect(bubble.left - row.left, greaterThan(100), reason: 'my message sits at the end: room on its line to tap');
    await t.tapAt(Offset(row.left + 20, row.center.dy)); // the empty side of the line, not the bubble
    await frames(t);
    expect(find.byKey(const Key('menuDelete')), findsOneWidget);
    await t.tap(find.byKey(const Key('menuDelete')));
    await frames(t);
    await t.tap(find.text('Delete for everyone').last); // the confirmation
    await frames(t);
    expect(sentOf(r, 'del').single, {'t': 'del', 'id': 2});
    r.last.push({'t': 'chat', 'msg': chatMsg(2, 1, '🚫', extra: {'deleted': true})});
    await frames(t);
    expect(find.text('This message was deleted'), findsOneWidget);
    await t.tap(find.byKey(const Key('msg_2')));
    await frames(t);
    expect(find.byKey(const Key('menuReply')), findsNothing, reason: 'a deleted message has no menu');
    await t.longPressAt(Offset(t.getRect(find.byKey(const Key('row_1'))).right - 20, t.getRect(find.byKey(const Key('row_1'))).center.dy));
    await frames(t);
    expect(find.byKey(const Key('menuReply')), findsOneWidget, reason: 'a long press on the line works too');
    expect(find.byKey(const Key('menuDelete')), findsNothing, reason: 'not someone else\'s');
  });

  testWidgets('[Quin Q3, Q4] a recording goes where it was started, even after switching conversations; a double tap starts it once', (t) async {
    final r = await lobbyWithChat(t);
    await tapKey(t, 'chat');
    await frames(t);
    await tapKey(t, 'conv_2');
    await frames(t);
    ChatScreen.testClip = clip;
    addTearDown(() => ChatScreen.testClip = null);
    await t.tap(find.byKey(const Key('chatMic')));
    await t.tap(find.byKey(const Key('chatMic')), warnIfMissed: false);
    await frames(t, 20); // 2 s
    expect(t.widget<Text>(find.byKey(const Key('recTime'))).data, '0:02', reason: 'one clock, not two');
    await tapKey(t, 'conv_all');
    await frames(t);
    await tapKey(t, 'voiceSend');
    await frames(t);
    expect(sentOf(r, 'voice').single['to'], 2, reason: 'not to Everyone');
  });
}
