// Sprint 28 (1.7.5): voice messages you can pause, speed up and drag; toasts on top; one room for many invites; the Home
// Continue card. Voice tests run silent: ChatScreen.testCalls notes every player call, testPos moves the playhead.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mafia_dealer/core/auth.dart';
import 'package:mafia_dealer/core/feedback.dart';
import 'package:mafia_dealer/core/prefs.dart';
import 'package:mafia_dealer/features/chat/chat_screen.dart';
import 'package:mafia_dealer/features/room/room_screen.dart';
import 'package:mafia_dealer/state/active_room.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'driver.dart';
import 'fake_server.dart';
import 'harness.dart';
import 'online_test.dart' show FakeRoom, frames, openRoom, roomMsg;
import 'sprint10_fixes_test.dart' show befriend, noteOf;
import 'sprint5_test.dart' show chatMsg, lobbyWithChat, sentOf;

List<String> get calls => ChatScreen.testCalls;
Future<void> clip(WidgetTester t, FakeRoom r, int id) async {
  r.last.push({'t': 'voiceData', 'id': id, 'data': base64Encode([1, 2, 3])});
  await frames(t, 2);
}

/// The chat open on two voice messages (12 s and 20 s).
Future<FakeRoom> chatWithVoices(WidgetTester t) async {
  calls.clear();
  addTearDown(calls.clear);
  final r = await lobbyWithChat(t, history: [chatMsg(1, 2, '🎤', extra: {'voice': 12000}), chatMsg(2, 2, '🎤', extra: {'voice': 20000})]);
  await tapKey(t, 'chat');
  await frames(t);
  return r;
}

double _toastTop(WidgetTester t) => t.getTopLeft(find.byKey(const Key('toast'))).dy;

void main() {
  setUpAll(setUpHarness);

  group('voice', () {
    testWidgets('AC1 pause at a place and resume from it; another message pauses the first and keeps its place', (t) async {
      final r = await chatWithVoices(t);
      await tapKey(t, 'play_1');
      await clip(t, r, 1);
      expect(calls, ['play:1', 'rate:1.0']);
      ChatScreen.testPos!(4000);
      await frames(t, 1);
      expect(find.text('0:04'), findsOneWidget, reason: 'a message that plays shows the time played');
      expect(find.text('0:20'), findsOneWidget, reason: 'the other one its length');
      await tapKey(t, 'play_1');
      expect(calls.last, 'pause', reason: 'a tap while playing pauses');
      expect(find.byIcon(Icons.play_circle_outline), findsNWidgets(2), reason: 'the icon turns to play');
      expect(find.text('0:04'), findsOneWidget, reason: 'and keeps its place');
      await tapKey(t, 'play_1');
      expect(calls.last, 'resume', reason: 'the next tap carries on');
      expect(find.byIcon(Icons.pause_circle_outline), findsOneWidget);
      ChatScreen.testPos!(5000);
      await frames(t, 1);
      await tapKey(t, 'play_2'); // another one: the first pauses
      await clip(t, r, 2);
      expect(calls.sublist(calls.length - 3), ['pause', 'play:2', 'rate:1.0']);
      expect(find.text('0:05'), findsOneWidget, reason: 'the first keeps its place');
      await tapKey(t, 'play_1');
      expect(calls.sublist(calls.length - 4), ['pause', 'play:1', 'seek:5000', 'rate:1.0'], reason: 'it starts again where it stopped');
      ChatScreen.testEnd!();
      await frames(t, 1);
      expect(find.text('0:12'), findsOneWidget, reason: 'at the end it goes back to its length (the start)');
    });

    testWidgets('AC2 the chip cycles 1 to 1.5 to 2 to 1, the player gets each rate, and the speed is kept', (t) async {
      final r = await chatWithVoices(t);
      expect(find.byKey(const Key('voiceRate_1')), findsNothing, reason: 'only while it plays or is paused');
      await tapKey(t, 'play_1');
      await clip(t, r, 1);
      expect(find.text('1×'), findsOneWidget);
      for (final (label, rate) in [('1.5×', 'rate:1.5'), ('2×', 'rate:2.0'), ('1×', 'rate:1.0'), ('1.5×', 'rate:1.5')]) {
        await tapKey(t, 'voiceRate_1');
        expect(find.text(label), findsOneWidget);
        expect(calls.last, rate);
      }
      expect((await SharedPreferences.getInstance()).getDouble('voiceRate'), 1.5);
      expect((await Prefs.load()).voiceRate, 1.5, reason: 'the next launch has it');
      await tapKey(t, 'play_2'); // the next message starts at the kept speed
      await clip(t, r, 2);
      expect(calls.last, 'rate:1.5');
    });

    testWidgets('AC3 a drag to the middle seeks to half the length; a drag on an unplayed message fetches it once', (t) async {
      final r = await chatWithVoices(t);
      await tapKey(t, 'play_1');
      await clip(t, r, 1);
      final s1 = t.getRect(find.byKey(const Key('voiceSlider_1')));
      await t.dragFrom(Offset(s1.left + 12, s1.center.dy), Offset((s1.width - 24) / 2, 0)); // the thumb sits at the start
      await frames(t, 1);
      final ms = int.parse(calls.last.split(':').last);
      expect(calls.last, startsWith('seek:'));
      expect(ms, closeTo(6000, 600), reason: 'half of 0:12');
      // a message that hasn't played: one fetch, then it starts from that place
      final s2 = t.getRect(find.byKey(const Key('voiceSlider_2')));
      await t.dragFrom(Offset(s2.left + 12, s2.center.dy), Offset((s2.width - 24) / 2, 0));
      await frames(t, 1);
      expect(sentOf(r, 'voiceGet').where((m) => m['id'] == 2), hasLength(1));
      await clip(t, r, 2);
      expect(calls.sublist(calls.length - 4).take(2), ['pause', 'play:2'], reason: 'the first one pauses');
      expect(calls, contains(predicate<String>((c) => c.startsWith('seek:') && (int.parse(c.split(':').last) - 10000).abs() < 1000)));
    });
  });

  group('toasts on top', () {
    for (final lang in ['en', 'ar']) {
      testWidgets('AC4 ($lang) on Home: below the account bar; a swipe up removes it; a new one replaces the old', (t) async {
        await launch(t, lang: lang, stored: {'guideSeen': true});
        final ctx = t.element(find.byKey(const Key('settings')));
        toast(ctx, 'First');
        await frames(t, 3);
        expect(find.byKey(const Key('toast')), findsOneWidget);
        expect(_toastTop(t), greaterThanOrEqualTo(t.getBottomLeft(find.byKey(const Key('settings'))).dy), reason: 'below the account bar');
        toastErr(ctx, 'Second');
        await frames(t, 3);
        expect(find.text('First'), findsNothing);
        expect(find.text('Second'), findsOneWidget);
        expect(find.byKey(const Key('toast')), findsOneWidget, reason: 'one at a time');
        await t.fling(find.byKey(const Key('toast')), const Offset(0, -120), 1500);
        await frames(t, 4);
        expect(find.byKey(const Key('toast')), findsNothing, reason: 'a swipe up puts it away');
        toast(ctx, 'Third');
        await frames(t, 3);
        await t.tap(find.byKey(const Key('toast')));
        await frames(t, 3);
        expect(find.byKey(const Key('toast')), findsNothing, reason: 'a tap too');
        toast(ctx, 'Fourth');
        await frames(t, 3);
        await t.pump(const Duration(milliseconds: 2800));
        await frames(t, 3);
        expect(find.byKey(const Key('toast')), findsNothing, reason: 'and by itself after 2.5 s');
      });
    }

    testWidgets('AC4 on a screen with an app bar: just below the bar', (t) async {
      await launch(t, stored: {'guideSeen': true});
      late BuildContext inner;
      ActiveRoom.navigatorKey.currentState!.push(MaterialPageRoute(builder: (_) => Scaffold(appBar: AppBar(title: const Text('Some screen')), body: Builder(builder: (c) { inner = c; return const SizedBox(); }))));
      await frames(t, 4);
      toast(inner, 'Saved');
      await frames(t, 3);
      expect(_toastTop(t), greaterThanOrEqualTo(t.getBottomLeft(find.byType(AppBar)).dy));
      expect(_toastTop(t), lessThan(t.getBottomLeft(find.byType(AppBar)).dy + 8), reason: 'right under it');
      toast(t.element(find.byType(Scaffold).last), 'Saved again'); // the screen's own context, above its Scaffold
      await frames(t, 3);
      expect(_toastTop(t), greaterThanOrEqualTo(t.getBottomLeft(find.byType(AppBar)).dy));
      expect(find.text('Saved again'), findsOneWidget);
    });

    testWidgets('AC4 in a room: below its bar', (t) async {
      final r = (await openRoom(t, narrate: false)).room;
      r.last.push(roomMsg(1));
      r.last.push({'t': 'view', 'rev': 1, 'view': null});
      await frames(t);
      toast(t.element(find.byType(RoomScreen)), 'Copied');
      await frames(t, 3);
      expect(_toastTop(t), greaterThanOrEqualTo(t.getBottomLeft(find.byType(AppBar).first).dy));
      await t.fling(find.byKey(const Key('toast')), const Offset(120, 0), 1500);
      await frames(t, 4);
      expect(find.byKey(const Key('toast')), findsNothing, reason: 'a swipe sideways too');
    });

    testWidgets('AC4 with the invite banner up, the toast is below the banner', (t) async {
      final s = FakeServer(), tok = s.user('Sami');
      s.user('Dareer');
      final me = s.idOf('Sami'), d = s.idOf('Dareer');
      befriend(s, me, d);
      final a = await launch(t, server: s, tokens: MemoryTokens()..t = tok, stored: {'guideSeen': true});
      a.account.banner.value = noteOf(s, me, d, 'friend_request');
      await frames(t, 3);
      expect(find.byKey(const Key('noteBanner')), findsOneWidget);
      toast(t.element(find.byKey(const Key('settings'))), 'Under the banner');
      await frames(t, 3);
      expect(_toastTop(t), greaterThanOrEqualTo(t.getBottomLeft(find.byKey(const Key('noteBanner'))).dy));
      await t.pump(const Duration(seconds: 7)); // the banner goes by itself
    });
  });

  group('one room for many invites', () {
    Future<FakeServer> three(WidgetTester t) async {
      final s = FakeServer(), tok = s.user('Sami');
      for (final h in ['Dareer', 'Hokan', 'Nour']) { s.user(h); befriend(s, s.idOf('Sami'), s.idOf(h)); }
      await launch(t, server: s, tokens: MemoryTokens()..t = tok, stored: {'guideSeen': true});
      await frames(t);
      await tapKey(t, 'friendsTab');
      await frames(t);
      return s;
    }

    testWidgets('AC5 three taps on three friends before the server answers: one room, all three queued, one error if it fails', (t) async {
      final s = await three(t);
      s.roomGate = Completer<void>();
      s.roomFails = true;
      for (final h in ['Dareer', 'Hokan', 'Nour', 'Dareer']) { // the last: the same friend again
        await tapKey(t, 'dInviteNew_$h');
      }
      expect(s.roomsMade, 1, reason: 'one create');
      expect(find.text('Invited'), findsNWidgets(3), reason: 'the buttons say so at once');
      s.roomGate!.complete();
      await frames(t, 3);
      expect(find.byKey(const Key('toast')), findsOneWidget, reason: 'a failing create: one error');
      expect(find.byType(RoomScreen), findsNothing, reason: 'no room');
      expect(find.text('Invited'), findsNothing, reason: 'the list is cleared');
      expect(s.roomsMade, 1);
    });

    testWidgets('AC5 the one room opens with every friend on the list', (t) async {
      final s = await three(t);
      s.roomGate = Completer<void>();
      for (final h in ['Dareer', 'Hokan', 'Nour', 'Hokan']) { await tapKey(t, 'dInviteNew_$h'); }
      s.roomGate!.complete();
      await frames(t, 3);
      expect(s.roomsMade, 1);
      expect(t.widget<RoomScreen>(find.byType(RoomScreen)).inviteOnJoin, [for (final h in ['Dareer', 'Hokan', 'Nour']) s.idOf(h)], reason: 'each friend once [Quin Q9]');
      expect(t.widget<RoomScreen>(find.byType(RoomScreen)).code, 'ABCDEF');
    });

    testWidgets('AC5 a room opened with three on its list sends three invites to its one code', (t) async {
      final o = await openRoom(t, narrate: false, inviteOnJoin: ['u8', 'u9', 'u10']);
      o.room.last.push(roomMsg(1));
      o.room.last.push({'t': 'view', 'rev': 1, 'view': null});
      await frames(t, 9);
      expect(o.server.invites, [for (final id in ['u8', 'u9', 'u10']) {'userId': id, 'code': '123456'}]);
    });
  });

  group('Home Continue card', () {
    Future<double> scroll(WidgetTester t, Size size, {bool guide = false, bool resume = false, bool wifi = false, double text = 1}) async {
      final r = await launch(t, size: size, text: text, stored: {'introSeen': true, if (!guide) 'guideSeen': true});
      if (resume) r.prefs.game = {'day': 3};
      if (wifi) r.prefs.lanJoin = {'address': '1.2.3.4', 'code': 'ABCD'};
      await t.pumpAndSettle();
      return t.state<ScrollableState>(find.byType(Scrollable).first).position.maxScrollExtent;
    }

    testWidgets('AC6 Home fits without scrolling: 360x640 with nothing extra or any one extra; 393x851 with everything', (t) async {
      const small = Size(360, 640), big = Size(393, 851);
      final got = {
        'small: nothing': await scroll(t, small),
        'small: guide': await scroll(t, small, guide: true),
        'small: resume': await scroll(t, small, resume: true),
        'small: wifi': await scroll(t, small, wifi: true),
        'small: resume+wifi': await scroll(t, small, resume: true, wifi: true),
        'small: everything': await scroll(t, small, guide: true, resume: true, wifi: true),
        'big: everything': await scroll(t, big, guide: true, resume: true, wifi: true),
        'big: nothing': await scroll(t, big),
        'small, text 1.3: nothing': await scroll(t, small, text: 1.3),
      };
      // ignore: avoid_print
      print('HOME SCROLL (px): $got');
      for (final k in ['small: nothing', 'small: guide', 'small: resume', 'small: wifi', 'big: everything', 'big: nothing']) {
        expect(got[k], 0, reason: k);
      }
    });

    testWidgets('AC6 the card: Resume (with Discard), Back to Wi-Fi, in that order, above New game; the logo collapses', (t) async {
      final r = await launch(t, stored: {'introSeen': true, 'guideSeen': true});
      expect(find.byKey(const Key('continueCard')), findsNothing);
      expect(find.byKey(const Key('homeHeader')), findsNothing, reason: 'nothing to continue: the big logo');
      r.prefs.game = {'day': 3};
      r.prefs.lanHost = {'code': 'HOST1'};
      r.prefs.lanJoin = {'address': '1.2.3.4', 'code': 'ABCD'};
      await t.pumpAndSettle();
      expect(find.byKey(const Key('homeHeader')), findsOneWidget, reason: 'the card shows: a small header');
      final ys = [for (final k in ['resume', 'resumeHosting', 'backToWifi', 'newGame']) t.getTopLeft(find.byKey(Key(k))).dy];
      expect(ys, orderedEquals([...ys]..sort()), reason: 'resume, hosting, Wi-Fi, then New game');
      for (final k in ['resume', 'discard', 'resumeHosting', 'backToWifi']) {
        expect(find.descendant(of: find.byKey(const Key('continueCard')), matching: find.byKey(Key(k))), findsOneWidget, reason: k);
      }
      expect(find.text('Resume game · Round 3'), findsOneWidget);
      await tapKey(t, 'discard');
      await frames(t, 3);
      expect(find.byType(AlertDialog), findsOneWidget, reason: 'Discard asks first');
      expect(r.prefs.game, isNotNull);
    });
  });

  group("[Quin] S28 review findings", () {
    testWidgets('Q4 dragging one voice slider moves only that message', (t) async {
      final r = await chatWithVoices(t);
      final s1 = t.getRect(find.byKey(const Key('voiceSlider_1')));
      final g = await t.startGesture(Offset(s1.left + 12, s1.center.dy));
      await g.moveBy(Offset((s1.width - 24) / 2, 0));
      await frames(t, 1);
      expect(find.text('0:20'), findsOneWidget, reason: 'the other message keeps its length mid-drag');
      await g.up();
      await clip(t, r, 1); // the drag fetched it: answer, so nothing waits
    });

    testWidgets('Q3 a screen with tabs under its app bar: the toast is below the tabs', (t) async {
      await launch(t, stored: {'guideSeen': true});
      late BuildContext inner;
      ActiveRoom.navigatorKey.currentState!.push(MaterialPageRoute(builder: (_) => DefaultTabController(length: 2, child: Scaffold(
          appBar: AppBar(title: const Text('Tabs'), bottom: const TabBar(tabs: [Tab(text: 'One'), Tab(text: 'Two')])),
          body: Builder(builder: (c) { inner = c; return const SizedBox(); })))));
      await frames(t, 4);
      toast(inner, 'Saved');
      await frames(t, 3);
      expect(_toastTop(t), greaterThanOrEqualTo(t.getBottomLeft(find.byType(TabBar)).dy));
    });

    testWidgets('Q8 a toast, then Back: it moves below Home\'s account bar; Q2 toastNav on Home is below it too', (t) async {
      await launch(t, stored: {'guideSeen': true});
      late BuildContext inner;
      ActiveRoom.navigatorKey.currentState!.push(MaterialPageRoute(builder: (_) => Scaffold(appBar: AppBar(), body: Builder(builder: (c) { inner = c; return const SizedBox(); }))));
      await frames(t, 4);
      toast(inner, 'Saved');
      await frames(t, 2);
      ActiveRoom.navigatorKey.currentState!.pop();
      await t.pump(const Duration(milliseconds: 600));
      await frames(t, 2);
      final bar = t.getBottomLeft(find.byKey(const Key('settings'))).dy;
      expect(_toastTop(t), greaterThanOrEqualTo(bar), reason: 'it followed the screen back to Home');
      toastNav('Room closed');
      await frames(t, 3);
      expect(_toastTop(t), greaterThanOrEqualTo(bar));
      await t.pump(const Duration(seconds: 3));
    });
  });

  group('[Quin] Q1 the drawer closed while the room is being made', () {
    Future<FakeServer> three(WidgetTester t) async {
      final s = FakeServer(), tok = s.user('Sami');
      s.user('Dareer');
      befriend(s, s.idOf('Sami'), s.idOf('Dareer'));
      await launch(t, server: s, tokens: MemoryTokens()..t = tok, stored: {'guideSeen': true});
      await frames(t);
      await tapKey(t, 'friendsTab');
      await frames(t);
      return s;
    }

    testWidgets('the room opens over Home (Home is not popped)', (t) async {
      final s = await three(t);
      s.roomGate = Completer<void>();
      await tapKey(t, 'dInviteNew_Dareer');
      ActiveRoom.navigatorKey.currentState!.pop(); // Back closes the drawer
      await frames(t, 3);
      s.roomGate!.complete();
      await frames(t, 3);
      expect(find.byType(RoomScreen), findsOneWidget);
      expect(ActiveRoom.navigatorKey.currentState!.canPop(), isTrue, reason: 'Home is still under the room');
    });

    testWidgets('a failing create still says so', (t) async {
      final s = await three(t);
      s.roomGate = Completer<void>();
      s.roomFails = true;
      await tapKey(t, 'dInviteNew_Dareer');
      ActiveRoom.navigatorKey.currentState!.pop();
      await frames(t, 3);
      s.roomGate!.complete();
      await frames(t, 3);
      expect(find.byKey(const Key('toast')), findsOneWidget);
      expect(find.byKey(const Key('newGame')), findsOneWidget, reason: 'still on Home');
      await t.pump(const Duration(seconds: 3));
    });
  });
}
