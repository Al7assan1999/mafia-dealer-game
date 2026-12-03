// Google Play: the privacy policy is linked inside the app (Settings → More), in both languages.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mafia_dealer/features/settings/settings_sheet.dart';

import 'driver.dart';
import 'harness.dart';
import 'online_test.dart' show frames;

void main() {
  for (final (lang, label) in [('en', 'Privacy policy'), ('ar', 'سياسة الخصوصية')]) {
    testWidgets('Settings links the privacy policy ($lang)', (t) async {
      String? opened;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('mafia/keep'), (c) async {
        if (c.method == 'openUrl') opened = (c.arguments as Map)['url'] as String;
        return true;
      });
      await launch(t, lang: lang, stored: {'guideSeen': true});
      await tapKey(t, 'settings');
      await frames(t);
      expect(find.text(label, skipOffstage: false), findsOneWidget);
      await tapKey(t, 'privacy');
      expect(opened, privacyUrl);
    });
  }
}
