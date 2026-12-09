// 1.7.3: the Play build updates through Google Play's in-app updates (on a cold start, on Home only); the GitHub build
// never asks Play.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mafia_dealer/core/api.dart';
import 'package:mafia_dealer/core/prefs.dart';
import 'package:mafia_dealer/features/update/updater.dart';
import 'package:mafia_dealer/state/active_room.dart';
import 'package:mafia_dealer/state/room_conn.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'sprint8_test.dart' show FakeInstaller;

class FakePlay implements PlayUpdates {
  FakePlay({this.has = false, this.fails = false, this.accept = true});
  final bool has, fails, accept;
  int asked = 0, installs = 0;
  @override
  Future<bool> available() async { asked++; if (fails) throw Exception('not installed from Play'); return has; }
  @override
  Future<bool> install() async { installs++; return accept; }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var t = 1_800_000_000_000;
  Future<Updater> updater(FakePlay play, {required bool playBuild, bool Function()? free}) async {
    SharedPreferences.setMockInitialValues({});
    return Updater(await Prefs.load(), client: MockClient((_) async => http.Response('', 404)), installer: FakeInstaller(), play: play,
        free: free ?? () => true, clock: () => t)
      ..playBuild = playBuild
      ..homeWait = Duration.zero;
  }

  test('Play build, Play has a newer version: Google\'s update screen opens', () async {
    final p = FakePlay(has: true), u = await updater(p, playBuild: true);
    await u.playCheck();
    expect((p.asked, p.installs), (1, 1));
  });

  test('Play build, nothing newer: nothing opens', () async {
    final p = FakePlay(), u = await updater(p, playBuild: true);
    await u.playCheck();
    expect((p.asked, p.installs), (1, 0));
  });

  test('Play build not installed from Play (Play answers with an error): no crash, nothing opens', () async {
    final p = FakePlay(fails: true), u = await updater(p, playBuild: true);
    await u.playCheck();
    expect((p.asked, p.installs), (1, 0));
  });

  test('GitHub build: never asks Play (it updates itself)', () async {
    final p = FakePlay(has: true), u = await updater(p, playBuild: false);
    await u.playCheck();
    expect((p.asked, p.installs), (0, 0));
  });

  test('[Quin Q1] a room stays open (back to a game after Android killed the app): never an update over it', () async {
    var looks = 0;
    final p = FakePlay(has: true), u = await updater(p, playBuild: true, free: () { looks++; return false; });
    await u.playCheck();
    expect((p.asked, p.installs), (1, 0));
    expect(looks, greaterThan(100)); // it waited for Home (10 minutes at 5 s), then left it to the next start
  });

  test('[Quin Q10] off Home when Play answers (the intro at start): the update waits, and opens once Home is back', () async {
    var looks = 0;
    final p = FakePlay(has: true), u = await updater(p, playBuild: true, free: () => ++looks > 3);
    await u.playCheck();
    expect((looks, p.installs), (4, 1));
  });

  testWidgets('[Quin Q11] onHomeOnly(): Home on top yes; a pushed screen, a room screen or a kept room no', (tester) async {
    await tester.pumpWidget(MaterialApp(navigatorKey: ActiveRoom.navigatorKey, home: const Text('home')));
    expect(onHomeOnly(), isTrue);
    ActiveRoom.navigatorKey.currentState!.push(MaterialPageRoute<void>(builder: (_) => const Text('intro')));
    await tester.pumpAndSettle();
    expect(onHomeOnly(), isFalse);
    ActiveRoom.navigatorKey.currentState!.pop();
    await tester.pumpAndSettle();
    expect(onHomeOnly(), isTrue);
    openRoomConn = RoomConn(Api(), '123456');
    expect(onHomeOnly(), isFalse);
    openRoomConn = null;
    ActiveRoom.instance.conn = RoomConn(Api(), '123456'); // a room kept while on Home (minimized)
    expect(onHomeOnly(), isFalse);
    ActiveRoom.instance.conn = null;
    expect(onHomeOnly(), isTrue);
  });

  test('[Quin Q4] "not now": not asked again for a day, then asked', () async {
    final p = FakePlay(has: true, accept: false), u = await updater(p, playBuild: true);
    await u.playCheck();
    t += 3600e3.toInt(); await u.playCheck();
    expect(p.installs, 1);
    t += Updater.playWait; await u.playCheck();
    expect(p.installs, 2);
  });

  group('[Quin Q2] Play\'s answer, through the plugin\'s own channel', () {
    const ch = MethodChannel('de.ffuf.in_app_update/methods');
    Future<bool> answer(int availability, bool immediate, {int status = 0}) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(ch, (c) async => {
        'updateAvailability': availability, 'immediateAllowed': immediate, 'flexibleAllowed': true, 'availableVersionCode': 105040,
        'installStatus': status, 'packageName': 'app.mafiadealer', 'clientVersionStalenessDays': null, 'updatePriority': 0});
      return GooglePlayUpdates().available();
    }
    tearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(ch, null));
    test('available and allowed: yes', () async => expect(await answer(2, true), isTrue));
    test('an update the player started and left: yes (resumed)', () async => expect(await answer(3, true, status: 2), isTrue));
    test('available but the full-screen update not allowed: no', () async => expect(await answer(2, false), isFalse));
    test('nothing newer, or Play doesn\'t know: no', () async { expect(await answer(1, true), isFalse); expect(await answer(0, true), isFalse); });
  });
}
