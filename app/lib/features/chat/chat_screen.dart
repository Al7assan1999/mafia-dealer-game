import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mafia_dealer/core/audio.dart';
import 'package:mafia_dealer/core/feedback.dart' show toastErr;
import 'package:mafia_dealer/core/ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:mafia_dealer/features/safety/safety.dart';
import 'package:mafia_dealer/state/account.dart';
import 'package:mafia_dealer/state/room_conn.dart';
import 'package:mafia_dealer/l10n/app_localizations.dart';

// The room chat: Everyone and 1:1 conversations, sending with "sending / not sent · retry", replies (swipe or long press),
// the old app's 30 reactions (quick six first), edits for 15 minutes, @mentions, and block / report from a message.
// 1.7.4: voice messages (WhatsApp / Telegram): the mic in place of Send while the box is empty; tap to record (up to a
// minute), then send or bin it; a voice message plays with a tap (its clip fetched from the room the first time).

/// The old app's reactions: the quick six (👍 ❤️ 😂 😮 🔪 suspicious, 🤫 lying), then the rest (🐀 = snitch).
const reactions = ['👍', '❤️', '😂', '😮', '🔪', '🤫', '😡', '🤬', '😢', '😭', '💔', '🤨', '🙏', '🔥', '💀', '🤔', '🙄', '😱', '🤡', '👀',
  '👏', '😈', '🥲', '😴', '🤝', '💯', '🎯', '🐀', '🕵️', '🩸'];
const editWindowMs = 15 * 60 * 1000;
/// m:ss
String clock(int ms) => '${ms ~/ 60000}:${'${(ms ~/ 1000) % 60}'.padLeft(2, '0')}';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.conn, required this.account, required this.out, this.safety = true});
  final bool safety; // block / report (online only: Wi-Fi players may have no account)
  final RoomConn conn;
  final Account account;
  final bool out; // I'm out of the running game: Everyone reaches only out players
  /// Tests: what a recording gives (there's no microphone in a widget test).
  static Uint8List? testClip;
  /// [S28] Tests run silent (no player): every player call is noted here, and a test moves the playhead with testPos / testEnd.
  @visibleForTesting
  static final testCalls = <String>[];
  @visibleForTesting
  static void Function(int ms)? testPos;
  @visibleForTesting
  static void Function()? testEnd;
  @override
  State<ChatScreen> createState() => _ChatState();
}

class _ChatState extends State<ChatScreen> {
  RoomConn get c => widget.conn;
  String conv = 'all';
  final text = TextEditingController();
  Map<String, Object?>? replyTo, editing;
  final mentions = <int>{};
  // 1.7.4: recording and playing (one voice message at a time)
  AudioRecorder? _rec;
  int? _recMs; // how long it has recorded: the stopwatch on a phone ([Quin Q9] ticks can be late), the ticks in tests
  final _recSw = Stopwatch();
  int? _recTo, _recReply; // [Quin Q3, N3] who it goes to and what it answers: fixed when recording starts
  bool _starting = false, _stopping = false; // [Quin Q4, N4] a tap while the mic is still opening or closing does nothing
  Timer? _recTick;
  AudioPlayer? _player;
  // [S28] _cur: the voice message being played or paused (its id), _on: playing; _loaded: the clip in the player;
  // _at: where each started message is (ms), kept while the chat is open and gone at its end; _drag: the slider mid-drag
  int? _cur, _loaded;
  bool _on = false;
  final _at = <int, int>{};
  (int, double)? _drag; // [S28 Quin Q4] which message is mid-drag, and where: the others don't move
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    // not during the build: marking it read tells the room screen to rebuild
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) c.openConversation(conv); });
  }
  @override
  void dispose() {
    final conn = c;
    Future.microtask(() => conn.openConversation(null)); // after this screen is gone (the room may be closing too)
    text.dispose();
    _recTick?.cancel();
    _rec?.dispose();
    _player?.dispose();
    super.dispose();
  }

  Future<void> _startRec() async {
    final l = L.of(context);
    if (_starting || _stopping || _recMs != null) return;
    _starting = true;
    try { await _openMic(l); } finally { _starting = false; }
  }

  Future<void> _openMic(L l) async {
    if (ChatScreen.testClip == null) {
      try {
        final r = _rec ??= AudioRecorder();
        if (!await r.hasPermission()) { if (mounted) toastErr(context, l.micDenied); return; }
        await _pause(); // [S28 Quin Q5] a pause keeps the place (stop() reset it to 0:00)
        await r.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 24000, sampleRate: 16000, numChannels: 1),
            path: '${(await getTemporaryDirectory()).path}/voice_${DateTime.now().microsecondsSinceEpoch}.m4a'); // [Quin Q5] one file each
      } catch (_) { if (mounted) toastErr(context, l.micFailed); return; }
    }
    if (!mounted) return;
    HapticFeedback.selectionClick();
    setState(() { _recMs = 0; _recTo = to; _recReply = replyTo?['id'] as int?; });
    await _pause(); // [S28] recording pauses what plays
    _recSw..reset()..start();
    _recTick?.cancel();
    _recTick = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (!mounted || _recMs == null) return;
      setState(() => _recMs = max(_recMs! + 100, _recSw.elapsedMilliseconds));
      if (_recMs! >= voiceMs) _stopRec(send: true); // a minute at most: it goes
    });
  }

  /// Stops recording: sends the clip, or bins it ([send] false, or under half a second: a tap by mistake).
  Future<void> _stopRec({required bool send}) async {
    final ms = _recMs == null ? null : min(max(_recMs!, _recSw.elapsedMilliseconds), voiceMs), dest = _recTo;
    if (ms == null || dest == null) return;
    _recTick?.cancel();
    _recSw.stop();
    setState(() => _recMs = null);
    Uint8List? bytes = ChatScreen.testClip;
    if (bytes == null) {
      _stopping = true;
      try {
        if (!send) { await _rec?.cancel(); return; }
        final path = await _rec?.stop();
        if (path != null) { final f = File(path); bytes = await f.readAsBytes(); f.delete().ignore(); }
      } catch (_) { bytes = null; } finally { _stopping = false; }
    }
    if (!send || ms < 500 || !mounted) return;
    // [Quin Q5, N2] never silent: what the room would refuse is said here (an encoder far above the bitrate asked for)
    if (bytes == null || bytes.isEmpty || bytes.length > voiceBytes || !clipOk(base64Encode(bytes), ms)) return toastErr(context, L.of(context).micFailed);
    c.sendVoice(dest, bytes, ms, reply: _recReply);
    if (replyTo?['id'] == _recReply) setState(() => replyTo = null);
  }

  Future<void> _pause() async {
    _on = false; _gen++; // a clip still being fetched is not started
    if (_loaded == null) return;
    if (Audio.silent) { ChatScreen.testCalls.add('pause'); } else { await _player?.pause(); }
  }
  void _onPos(int ms) { if (mounted && _loaded != null) setState(() => _at[_loaded!] = ms); }
  void _onEnd() { if (mounted) setState(() { _at.remove(_loaded); _on = false; _cur = null; _loaded = null; }); }

  /// [S28] A tap plays, pauses and resumes a voice message; starting another pauses this one where it is. [from]: a drag
  /// on a message that isn't in the player yet starts it from there.
  Future<void> _play(Map<String, Object?> m, {int? from}) async {
    final id = m['id'] as int, l = L.of(context);
    if (_on && _cur == id && from == null) { await _pause(); if (mounted) setState(() {}); return; }
    if (_on) await _pause();
    final gen = ++_gen;
    setState(() { _cur = id; _on = true; _at[id] = from ?? _at[id] ?? 0; });
    if (_loaded == id) { // paused here: carry on from the same place
      if (Audio.silent) { ChatScreen.testCalls.add('resume'); } else { await _player?.resume(); }
      return;
    }
    final b = await c.voiceOf(id);
    if (!mounted) return;
    if (_gen != gen) { // [S28 Quin Q11] paused or left while fetching: it never started, so no place and no speed chip
      if (_loaded != id) setState(() { _at.remove(id); if (_cur == id) _cur = null; });
      return;
    }
    if (b == null) { setState(() { _on = false; _cur = null; _at.remove(id); }); return toastErr(context, l.voiceGone); }
    _loaded = id;
    final ms = _at[id] ?? 0, rate = widget.account.prefs.voiceRate;
    if (Audio.silent) { // tests
      ChatScreen.testCalls..add('play:$id')..addAll([if (ms > 0) 'seek:$ms', 'rate:$rate']);
      ChatScreen.testPos = _onPos; ChatScreen.testEnd = _onEnd;
      return;
    }
    final p = _player ??= AudioPlayer()
      ..onPositionChanged.listen((d) => _onPos(d.inMilliseconds))
      ..onPlayerComplete.listen((_) => _onEnd());
    try {
      await p.setSource(BytesSource(b, mimeType: 'audio/mp4'));
      if (ms > 0) await p.seek(Duration(milliseconds: ms));
      await p.setPlaybackRate(rate); // [S28 Quin Q10] before it starts: no moment at 1x
      await p.resume();
    } catch (_) { if (mounted) setState(() { _on = false; _cur = null; _loaded = null; }); }
  }

  /// [S28] The slider: a drag or a tap moves a message that is in the player; on one that hasn't played, it fetches it and starts from there.
  Future<void> _seek(Map<String, Object?> m, double f) async {
    final id = m['id'] as int, ms = (f.clamp(0.0, 1.0) * (m['voice'] as int)).round();
    setState(() => _drag = null);
    if (_loaded != id) return _play(m, from: ms);
    setState(() => _at[id] = ms);
    if (Audio.silent) { ChatScreen.testCalls.add('seek:$ms'); } else { await _player?.seek(Duration(milliseconds: ms)); }
  }

  /// [S28] 1x, 1.5x, 2x, and back: at once, and the next messages (and the next launch) keep it.
  void _rate() {
    final p = widget.account.prefs, n = p.voiceRate == 1 ? 1.5 : p.voiceRate == 1.5 ? 2.0 : 1.0;
    p.voiceRate = n;
    if (Audio.silent) { ChatScreen.testCalls.add('rate:$n'); } else { _player?.setPlaybackRate(n); }
    setState(() {});
  }

  Map<String, Object?>? memberByCn(int cn) => c.members.where((m) => m['cn'] == cn).firstOrNull;
  String nameOf(int cn) => (memberByCn(cn)?['display'] as String?) ?? '?';
  int get to => conv == 'all' ? -1 : int.parse(conv);

  void _send() {
    final t = text.text.trim();
    if (t.isEmpty) return;
    if (editing != null) {
      c.send({'t': 'edit', 'id': editing!['id'], 'text': t});
    } else {
      c.sendChat(to, t, reply: replyTo?['id'] as int?, mentions: mentions.where((cn) => t.contains('@${nameOf(cn)}')).toList());
    }
    setState(() { text.clear(); replyTo = null; editing = null; mentions.clear(); });
  }

  void _menu(Map<String, Object?> m) {
    final l = L.of(context), mine = m['from'] == c.myCn, sender = memberByCn(m['from'] as int);
    final gone = m['deleted'] == true; // [Quin Q1] someone else's deleted message: only Report and Block
    final canEdit = mine && !gone && m['voice'] == null && c.serverNow - (m['at'] as int) < editWindowMs;
    showModalBottomSheet(context: context, backgroundColor: C.card, builder: (ctx) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
      if (!gone) Padding(padding: const EdgeInsets.all(12), child: Wrap(spacing: 4, runSpacing: 4, alignment: WrapAlignment.center, children: [
        for (var i = 0; i < reactions.length; i++)
          InkWell(key: Key('rx_$i'), onTap: () { Navigator.pop(ctx); c.send({'t': 'react', 'id': m['id'], 'rx': i}); },
              child: Padding(padding: const EdgeInsets.all(6), child: Text(reactions[i], style: const TextStyle(fontSize: 24)))),
      ])),
      if (!gone) ListTile(key: const Key('menuReply'), leading: const Icon(Icons.reply), title: Text(l.replyTo), onTap: () { Navigator.pop(ctx); setState(() => replyTo = m); }),
      if (canEdit) ListTile(key: const Key('menuEdit'), leading: const Icon(Icons.edit_outlined), title: Text(l.editMsg),
          onTap: () { Navigator.pop(ctx); setState(() { editing = m; replyTo = null; text.text = m['text'] as String; }); }),
      if (mine && !gone && c.chat2) ListTile(key: const Key('menuDelete'), leading: Icon(Icons.delete_outline, color: C.red2), title: Text(l.deleteMsg), onTap: () async {
        Navigator.pop(ctx);
        if (await ask(context, l.deleteMsgQ, l.deleteMsgD, l.deleteMsg)) c.send({'t': 'del', 'id': m['id']});
      }),
      if (!mine && sender != null && widget.safety) ...[
        ListTile(key: const Key('menuReport'), leading: Icon(Icons.flag_outlined, color: C.red2), title: Text(l.report), onTap: () {
          Navigator.pop(ctx);
          reportDialog(context, widget.account, sender['uid'] as String, sender['display'] as String, room: c.code, msgId: m['id'] as int, text: m['text'] as String);
        }),
        ListTile(key: const Key('menuBlock'), leading: Icon(Icons.block, color: C.red2), title: Text(l.block), onTap: () async {
          Navigator.pop(ctx);
          if (await confirmBlock(context, widget.account, sender['uid'] as String, sender['display'] as String)) setState(() {});
        }),
      ],
    ])));
  }

  /// [S13-3 / #4] the "@word" being typed at the cursor (null: none), and the players it can still be
  ({int start, String q})? _mentionAt() {
    final sel = text.selection.baseOffset, t = text.text;
    if (sel < 0 || sel > t.length) return null;
    final m = RegExp(r'(^|\s)@([^\s@]*)$').firstMatch(t.substring(0, sel));
    return m == null ? null : (start: m.start + m.group(1)!.length, q: m.group(2)!.toLowerCase());
  }
  List<Map<String, Object?>> _mentionable(String q) => c.members
      .where((m) => m['cn'] != c.myCn && (conv == 'all' || '${m['cn']}' == conv) && ((m['display'] as String?) ?? '').toLowerCase().startsWith(q))
      .take(5).toList();

  /// Puts "@Name " in place of what was typed after the @.
  void _mention(Map<String, Object?> m, int start) {
    final sel = text.selection.baseOffset, name = '@${m['display']} ';
    final t = text.text.replaceRange(start, sel, name);
    mentions.add(m['cn'] as int);
    text.value = TextEditingValue(text: t, selection: TextSelection.collapsed(offset: start + name.length));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: c, builder: (context, _) {
        final l = L.of(context), msgs = c.messages(conv), pending = c.outbox.entries.where((e) => '${e.value['to'] == -1 ? 'all' : e.value['to']}' == conv).toList();
        final others = c.members.where((m) => m['cn'] != c.myCn).toList();
        return Scaffold(
          appBar: AppBar(title: Text(l.chatT, style: head.copyWith(fontSize: 20))),
          body: Column(children: [
            SizedBox(height: 48, child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
              _convChip(l.everyone, 'all'),
              for (final m in others) _convChip(m['display'] as String, '${m['cn']}'),
            ])),
            if (widget.out && conv == 'all') Container(width: double.infinity, color: C.card2, padding: const EdgeInsets.all(8),
                child: Text(l.outOnlyNote, key: const Key('outOnly'), textAlign: TextAlign.center, style: TextStyle(color: C.mute, fontSize: 12))),
            Expanded(child: msgs.isEmpty && pending.isEmpty
                ? Center(child: Text(l.noMessages, style: TextStyle(color: C.mute)))
                : ListView(reverse: true, padding: const EdgeInsets.all(12), children: [
                    for (final e in pending.reversed) _bubble(l, {...e.value, 'from': c.myCn}, cid: e.key),
                    for (final m in msgs.reversed) _bubble(l, m),
                  ])),
            // [S13-3 / #4] the players matching what's typed after "@", right above the box
            ListenableBuilder(listenable: text, builder: (context, _) {
              final at = _mentionAt(), list = at == null ? const <Map<String, Object?>>[] : _mentionable(at.q);
              if (at == null || list.isEmpty) return const SizedBox.shrink();
              return Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Material(key: const Key('mentionList'), color: C.card2,
                shape: RoundedRectangleBorder(side: BorderSide(color: C.line2), borderRadius: BorderRadius.circular(C.p.radius)),
                child: ConstrainedBox(constraints: const BoxConstraints(maxHeight: 220), child: ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
                  for (final m in list) ListTile(key: Key('mention_${m['cn']}'), dense: true, leading: Icon(Icons.alternate_email, color: C.red2, size: 18),
                      title: Text(m['display'] as String), onTap: () => _mention(m, at.start)),
                ]))));
            }),
            SafeArea(top: false, child: Padding(padding: const EdgeInsets.fromLTRB(8, 4, 8, 8), child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              // [S13-3 / #6] the reply (or edit) preview sits on the box itself: the same width, the same corners, no shadow
              Expanded(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (replyTo != null || editing != null)
                  Container(key: const Key('replyBar'), margin: const EdgeInsets.only(bottom: 4), padding: const EdgeInsetsDirectional.fromSTEB(10, 4, 0, 4),
                    decoration: BoxDecoration(color: C.card2, borderRadius: BorderRadius.circular(C.p.radius),
                        border: BorderDirectional(start: BorderSide(color: C.red2, width: 3))),
                    child: Row(children: [
                      Icon(editing != null ? Icons.edit_outlined : Icons.reply, size: 16, color: C.mute),
                      const SizedBox(width: 6),
                      Expanded(child: Text(editing != null ? l.editMsg : '${nameOf(replyTo!['from'] as int)}: ${_snip(replyTo!)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: C.mute, fontSize: 13))),
                      IconButton(key: const Key('replyClose'), visualDensity: VisualDensity.compact, icon: const Icon(Icons.close, size: 16),
                          onPressed: () => setState(() { replyTo = null; if (editing != null) { editing = null; text.clear(); } })),
                    ])),
                if (_recMs case final ms?) Container(key: const Key('recording'), height: 48, padding: const EdgeInsetsDirectional.only(start: 12),
                    decoration: BoxDecoration(color: C.card2, borderRadius: BorderRadius.circular(C.p.radius)),
                    child: Row(children: [
                      Icon(Icons.fiber_manual_record, color: C.red2, size: 14),
                      const SizedBox(width: 8),
                      Text(clock(ms), key: const Key('recTime'), textDirection: TextDirection.ltr, style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()])),
                      const SizedBox(width: 8),
                      Expanded(child: Text(l.recording, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: C.mute, fontSize: 13))),
                      IconButton(key: const Key('voiceCancel'), tooltip: l.voiceBin, icon: Icon(Icons.delete_outline, color: C.mute), onPressed: () => _stopRec(send: false)),
                    ]))
                else TextField(key: const Key('chatText'), controller: text, maxLength: 200, minLines: 1, maxLines: 4,
                    textInputAction: TextInputAction.send, onSubmitted: (_) => _send(),
                    // [S13-3 / #5] no counter line under the box (it pushed Send off centre); it shows only near the limit
                    buildCounter: (_, {required currentLength, required isFocused, maxLength}) => currentLength > 150
                        ? Text('$currentLength/$maxLength', style: TextStyle(color: C.dim, fontSize: 11)) : null,
                    decoration: InputDecoration(hintText: l.typeMsg)),
              ])),
              const SizedBox(width: 4),
              ListenableBuilder(listenable: text, builder: (context, _) => SizedBox(height: 48, child: _recMs != null
                  ? IconButton(key: const Key('voiceSend'), tooltip: l.send, icon: Icon(Icons.send, color: C.red2), onPressed: () => _stopRec(send: true))
                  // 1.7.4: an empty box offers the mic (WhatsApp); [S15] a label for TalkBack
                  : text.text.trim().isEmpty && editing == null && c.chat2
                      ? IconButton(key: const Key('chatMic'), tooltip: l.voiceRecord, icon: Icon(Icons.mic_none, color: C.red2), onPressed: _startRec)
                      : IconButton(key: const Key('chatSend'), tooltip: editing != null ? l.save : l.send, // S12-6: dimmed while empty
                          icon: Icon(editing != null ? Icons.check : Icons.send, color: text.text.trim().isEmpty ? C.dim : C.red2), onPressed: text.text.trim().isEmpty ? null : _send))),
            ]))),
          ]),
        );
      });

  Widget _convChip(String label, String key) {
    final n = c.unread[key] ?? 0;
    return Padding(padding: const EdgeInsetsDirectional.only(end: 6), child: ChoiceChip(
      key: Key('conv_$key'),
      label: Text(n > 0 ? '$label ($n)' : label),
      selected: conv == key,
      onSelected: (_) { setState(() { conv = key; replyTo = null; }); c.openConversation(key); },
    ));
  }

  String _snip(Map<String, Object?> m) => m['deleted'] == true ? L.of(context).msgDeleted : m['voice'] is int ? '🎤 ${clock(m['voice'] as int)}' : '${m['text']}';

  /// A reaction pill shows the emoji and how many; a tap lists who reacted with what (one reaction per player, me first).
  void _whoReacted(L l, List<MapEntry<Object?, Object?>> rx) {
    final rows = [for (final e in rx) for (final cn in (e.value as List).cast<int>()) (cn: cn, emoji: reactions[int.parse('${e.key}')])]
      ..sort((a, b) => a.cn == c.myCn ? -1 : b.cn == c.myCn ? 1 : 0);
    showModalBottomSheet(context: context, backgroundColor: C.card, builder: (ctx) => SafeArea(child: ListView(key: const Key('whoReacted'), shrinkWrap: true, children: [
      for (final r in rows) ListTile(dense: true, title: Text(r.cn == c.myCn ? l.you : nameOf(r.cn)), trailing: Text(r.emoji, style: const TextStyle(fontSize: 22))),
    ])));
  }

  /// A voice message: play / pause, a slider to drag, the time played (or its length), and the speed while it's started.
  Widget _voice(Map<String, Object?> m, {String? cid, required Color color}) {
    final id = m['id'], len = m['voice'] as int, on = cid == null && _on && _cur == id, at = cid == null ? _at[id] : null, can = cid == null && _recMs == null; // [Quin Q14] not into the mic
    final d = _drag, drag = d != null && d.$1 == id ? d.$2 : null; // (a message still sending has no id)
    final v = (drag ?? (at ?? 0) / len).clamp(0.0, 1.0), rate = widget.account.prefs.voiceRate;
    return ConstrainedBox(constraints: const BoxConstraints(maxWidth: 236), child: Row(children: [ // [S28 Quin Q13] narrower on a 320 dp phone
      IconButton(key: Key('play_${id ?? cid}'), visualDensity: VisualDensity.compact, padding: EdgeInsets.zero, tooltip: L.of(context).voicePlay,
          icon: Icon(on ? Icons.pause_circle_outline : Icons.play_circle_outline, color: color, size: 32), onPressed: can ? () => _play(m) : null),
      Expanded(child: SliderTheme(data: SliderTheme.of(context).copyWith(trackHeight: 3, activeTrackColor: color, inactiveTrackColor: color.withValues(alpha: .3), thumbColor: color,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5), overlayShape: const RoundSliderOverlayShape(overlayRadius: 12), disabledActiveTrackColor: color.withValues(alpha: .5), disabledInactiveTrackColor: color.withValues(alpha: .3), disabledThumbColor: color.withValues(alpha: .5)),
          child: Slider(key: Key('voiceSlider_${id ?? cid}'), value: v, semanticFormatterCallback: (x) => clock((x * len).round()), onChanged: can ? (x) => setState(() => _drag = (id as int, x)) : null, onChangeEnd: can ? (x) => _seek(m, x) : null))),
      Text(clock(drag != null ? (drag * len).round() : at ?? len), textDirection: TextDirection.ltr, style: TextStyle(color: color, fontSize: 12)),
      if (at != null) InkWell(key: Key('voiceRate_$id'), onTap: _rate, child: Padding(padding: const EdgeInsets.fromLTRB(8, 12, 4, 12), // [S28 Quin Q12] a bigger target
          child: Text('${rate == rate.truncate() ? rate.toInt() : rate}×', textDirection: TextDirection.ltr, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700)))),
    ]));
  }

  Widget _bubble(L l, Map<String, Object?> m, {String? cid}) {
    final mine = m['from'] == c.myCn;
    final reply = m['reply'] == null ? null : c.chat[m['reply'] as int];
    final rx = ((m['rx'] as Map?) ?? const {}).entries.where((e) => (e.value as List).isNotEmpty).toList();
    final failed = cid != null && c.outbox[cid]?['failed'] == true;
    final bubble = Container(
      constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .78),
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(color: mine ? C.red : C.alt, borderRadius: BorderRadius.circular(C.neon ? 10 : 3),
          boxShadow: const [BoxShadow(color: Colors.black, offset: Offset(2, 2))]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        if (!mine) Text(nameOf(m['from'] as int).toUpperCase(), style: head.copyWith(fontSize: 12, color: C.red, letterSpacing: 1)),
        if (reply != null) Container(margin: const EdgeInsets.only(bottom: 4), padding: const EdgeInsets.all(6), color: Colors.black12,
            child: Text('${nameOf(reply['from'] as int)}: ${_snip(reply)}', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: mine ? C.priText : C.altText))),
        if (m['deleted'] == true) Text(l.msgDeleted, key: Key('deleted_${m['id']}'), style: TextStyle(color: (mine ? C.priText : C.altText).withValues(alpha: .7), fontSize: 14, fontStyle: FontStyle.italic))
        else if (m['voice'] is int) _voice(m, cid: cid, color: mine ? C.priText : C.altText)
        else Text(m['text'] as String, textDirection: dirOf(m['text'] as String), style: TextStyle(color: mine ? C.priText : C.altText, fontSize: 15)),
        if (m['edited'] == true || cid != null)
          Text(cid == null ? l.edited : failed ? l.notSent : l.sending, key: cid == null ? null : Key('state_$cid'),
              style: TextStyle(fontSize: 11, color: failed ? const Color(0xFFFFD0C8) : (mine ? C.priText : C.altText).withValues(alpha: .7))),
        if (rx.isNotEmpty) GestureDetector(key: Key('rxOf_${m['id']}'), behavior: HitTestBehavior.opaque, onTap: () => _whoReacted(l, rx), child: Padding(padding: const EdgeInsets.only(top: 4), child: Wrap(spacing: 4, runSpacing: 4, children: [
          for (final e in rx) Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(10),
                  border: (e.value as List).contains(c.myCn) ? Border.all(color: mine ? C.priText : C.red2) : null),
              child: Text('${reactions[int.parse('${e.key}')]} ${(e.value as List).length}', style: TextStyle(fontSize: 12, color: mine ? C.priText : C.altText))),
        ]))),
      ]),
    );
    final gone = m['deleted'] == true, menu = cid == null && !(gone && (mine || !widget.safety)) ? () => _menu(m) : null;
    // [N3] swipe anywhere on the message's line, either direction, to reply; [R5] the message follows the finger (Telegram).
    // 1.7.4 (Alhassan): a tap or a long press anywhere on the line opens the menu too, not only on the bubble
    return SwipeReply(
      key: Key('row_${m['id'] ?? cid}'),
      onReply: menu == null || gone ? null : () => setState(() => replyTo = m),
      onTap: failed ? () => c.retryChat(cid) : menu, // S12-6: a tap opens the menu (Telegram)
      onLongPress: menu,
      child: Align(alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart, child: KeyedSubtree(key: Key('msg_${m['id'] ?? cid}'), child: bubble)),
    );
  }
}

/// [R5] A message line that slides with a horizontal drag (at most [max] px), a reply arrow fading in behind it; past
/// [at] px it ticks, and letting go there replies. It springs back either way.
class SwipeReply extends StatefulWidget {
  const SwipeReply({super.key, required this.child, this.onReply, this.onTap, this.onLongPress});
  final Widget child;
  final VoidCallback? onReply; // null: not swipeable (a message still sending)
  final VoidCallback? onTap, onLongPress; // anywhere on the line
  static const at = 56.0, max = 72.0;
  @override
  State<SwipeReply> createState() => _SwipeReplyState();
}

class _SwipeReplyState extends State<SwipeReply> {
  double dx = 0;
  bool dragging = false;

  void _end() {
    if (dx.abs() >= SwipeReply.at) widget.onReply?.call();
    setState(() { dx = 0; dragging = false; });
  }

  @override
  Widget build(BuildContext context) {
    final p = (dx.abs() / SwipeReply.at).clamp(0.0, 1.0);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      onHorizontalDragStart: widget.onReply == null ? null : (_) => setState(() => dragging = true),
      onHorizontalDragUpdate: widget.onReply == null ? null : (d) {
        final was = dx.abs() >= SwipeReply.at;
        setState(() => dx = (dx + d.delta.dx).clamp(-SwipeReply.max, SwipeReply.max));
        if (!was && dx.abs() >= SwipeReply.at) HapticFeedback.selectionClick();
      },
      onHorizontalDragEnd: widget.onReply == null ? null : (_) => _end(),
      onHorizontalDragCancel: widget.onReply == null ? null : _end,
      child: Stack(alignment: Alignment.center, children: [
        if (dx != 0) Positioned.fill(child: Align(
          alignment: dx < 0 ? Alignment.centerRight : Alignment.centerLeft,
          child: Opacity(opacity: p, child: Transform.scale(scale: .6 + .4 * p, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12),
              child: CircleAvatar(radius: 15, backgroundColor: C.card2, child: Icon(Icons.reply, size: 18, color: p >= 1 ? C.red2 : C.mute))))))),
        AnimatedContainer(
          duration: dragging ? Duration.zero : const Duration(milliseconds: 180), curve: Curves.easeOutBack,
          transform: Matrix4.translationValues(dx, 0, 0),
          child: SizedBox(width: double.infinity, child: widget.child)),
      ]),
    );
  }
}
