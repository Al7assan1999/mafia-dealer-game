// Sprint 25 small release: the Play build has no "Check for updates" and leaves the update topics; the Wi-Fi room
// shows the Wi-Fi / hotspot address, not a VPN's.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mafia_dealer/core/prefs.dart';
import 'package:mafia_dealer/features/home/home_footer.dart';
import 'package:mafia_dealer/features/update/updater.dart';
import 'package:mafia_dealer/features/wifi/lan.dart';
import 'package:mafia_dealer/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'sprint7_test.dart' show FakePush;
import 'sprint8_test.dart' show FakeInstaller;

void main() {
  Future<Updater> updater() async {
    SharedPreferences.setMockInitialValues({});
    return Updater(await Prefs.load(), client: MockClient((_) async => http.Response('', 404)), installer: FakeInstaller());
  }

  for (final (can, shown) in [(true, 1), (false, 0)]) {
    testWidgets('Home footer: "Check for updates" is ${can ? 'there' : 'hidden in the Play build'}', (t) async {
      final u = await updater();
      await t.pumpWidget(MaterialApp(localizationsDelegates: L.localizationsDelegates, home: Scaffold(body: HomeFooter(updater: u, canCheck: can))));
      expect(find.byKey(const Key('homeCheck')), findsNWidgets(shown));
      expect(find.byKey(const Key('whatsNew')), findsOneWidget);
      expect(find.byKey(const Key('homeVersion')), findsOneWidget);
    });
  }

  test('Play build: leaves updates_en and updates_ar (a phone that moved over from the GitHub APK)', () async {
    final u = await updater(), push = FakePush()..topics.addAll({'updates_en': true});
    u.playBuild = true;
    u.push = push;
    await Future<void>.delayed(Duration.zero);
    expect(push.topics, {'updates_en': false, 'updates_ar': false});
  });

  test('GitHub build: still follows its language topic', () async {
    final u = await updater(), push = FakePush();
    u.push = push;
    await Future<void>.delayed(Duration.zero);
    expect(push.topics, {'updates_en': true, 'updates_ar': false});
  });

  test('Host address: Wi-Fi first, hotspot next, the VPN (Proton 10.2.0.2) never', () {
    expect(rankAddresses([('tun0', '10.2.0.2'), ('rmnet_data1', '10.64.1.5'), ('wlan0', '192.168.1.20')]), ['192.168.1.20', '10.64.1.5']);
    expect(rankAddresses([('wg0', '10.2.0.2'), ('ap0', '192.168.43.1')]), ['192.168.43.1']);
    expect(rankAddresses([('tun0', '10.2.0.2'), ('wlan0', '8.8.8.8')]), isEmpty); // no VPN, no public address
    expect(isVpnInterface('tun0'), isTrue);
    expect(isVpnInterface('wlan0'), isFalse);
  });
}
