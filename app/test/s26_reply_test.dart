// 1.7.2: the admin replies to a suggestion (his request): a box in the item, the reply shown to him, and to the player
// under "My messages".
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mafia_dealer/core/auth.dart';
import 'package:mafia_dealer/features/feedback/feedback_screen.dart';
import 'package:mafia_dealer/state/active_room.dart';

import 'driver.dart';
import 'fake_server.dart';
import 'harness.dart';
import 'online_test.dart' show frames;

Future<void> _open(WidgetTester t, FakeServer s, String tok, Widget Function(Launched a) page, {String lang = 'en'}) async {
  final a = await launch(t, server: s, tokens: MemoryTokens()..t = tok, stored: {'guideSeen': true}, lang: lang);
  ActiveRoom.navigatorKey.currentState!.push(MaterialPageRoute(builder: (_) => page(a)));
  await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
  await frames(t);
}

void main() {
  setUpAll(setUpHarness);

  testWidgets('the admin types a reply and sends it; the player sees it under My messages (English and Arabic)', (t) async {
    final s = FakeServer(), boss = s.user('Boss'), sami = s.user('Sami');
    s.admin = s.idOf('Boss');
    s.feedback.add({'id': 'f1', 'by': s.idOf('Sami'), 'kind': 'idea', 'text': 'A Medium role please', 'status': 'new', 'at': 1795700000001, 'shot': false, 'info': {}});
    await _open(t, s, boss, (a) => FeedbackBoxScreen(account: a.account));
    await t.tap(find.byKey(const Key('fb_f1')));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await frames(t);
    expect(find.byKey(const Key('fbItemReply')), findsNothing);
    await tapKey(t, 'fbReply');
    await frames(t);
    expect(s.feedback.first['reply'], isNull, reason: 'an empty reply sends nothing');
    await t.enterText(find.byKey(const Key('fbReplyText')), 'Good idea, it is on the list.');
    await tapKey(t, 'fbReply');
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await frames(t);
    expect(s.feedback.first['reply'], 'Good idea, it is on the list.');
    expect(s.feedback.first['status'], 'read', reason: '1.7.4: a reply keeps it open');
    expect(find.byKey(const Key('fbMarkDone')), findsOneWidget, reason: 'and Mark done is still there (Alhassan)');
    expect(find.byKey(const Key('fbItemReply')), findsOneWidget);
    expect(find.text('Good idea, it is on the list.'), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
    for (final lang in ['en', 'ar']) {
      await _open(t, s, sami, (a) => FeedbackScreen(account: a.account), lang: lang);
      expect(find.byKey(const Key('reply_f1')), findsOneWidget, reason: lang);
      expect(find.text('Good idea, it is on the list.'), findsOneWidget, reason: lang);
      expect(find.text(lang == 'en' ? 'Reply from the team' : 'ردّ الفريق'), findsOneWidget, reason: lang);
    }
  });

  testWidgets('1.7.4: the player answers the team; the admin sees the conversation and can still mark it done', (t) async {
    final s = FakeServer(), boss = s.user('Boss'), sami = s.user('Sami');
    s.admin = s.idOf('Boss');
    s.feedback.add({'id': 'f1', 'by': s.idOf('Sami'), 'kind': 'problem', 'text': 'The vote timer froze', 'status': 'read', 'at': 1795700000001, 'shot': false, 'info': {},
      'reply': 'Which phone?', 'thread': [{'by': 'team', 'text': 'Which phone?'}]});
    s.feedback.add({'id': 'f2', 'by': s.idOf('Sami'), 'kind': 'idea', 'text': 'More roles please', 'status': 'new', 'at': 1795700000002, 'shot': false, 'info': {}});
    await _open(t, s, sami, (a) => FeedbackScreen(account: a.account));
    expect(find.byKey(const Key('answer_f2')), findsNothing, reason: 'nothing to answer before the team writes');
    await tapKey(t, 'answer_f1');
    await frames(t);
    await t.enterText(find.byKey(const Key('answerText')), 'A Galaxy A15');
    await tapKey(t, 'answerSend');
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await frames(t);
    expect(s.feedback.first['thread'], [{'by': 'team', 'text': 'Which phone?'}, {'by': 'player', 'text': 'A Galaxy A15'}]);
    expect(s.feedback.first['status'], 'new', reason: 'back to new for the admin');
    expect(find.text('A Galaxy A15'), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
    await _open(t, s, boss, (a) => FeedbackBoxScreen(account: a.account));
    await t.tap(find.byKey(const Key('fb_f1')));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await frames(t);
    expect(find.text('A Galaxy A15'), findsOneWidget);
    expect(find.text('The player'), findsOneWidget);
    await tapKey(t, 'fbMarkDone');
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await frames(t);
    expect(s.feedback.first['status'], 'done');
  });
}
