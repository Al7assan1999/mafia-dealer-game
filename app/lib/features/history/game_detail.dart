import 'package:flutter/material.dart';
import 'package:mafia_dealer/features/feedback/feedback_screen.dart';
import 'package:mafia_dealer/core/feedback.dart';
import 'package:mafia_dealer/core/prefs.dart';
import 'package:mafia_engine/mafia_engine.dart';
import 'package:mafia_dealer/core/ui.dart';
import 'package:mafia_dealer/features/stats/player_screen.dart';
import 'package:mafia_dealer/state/account.dart';
import 'package:mafia_dealer/l10n/app_localizations.dart';

class GameDetail extends StatefulWidget {
  const GameDetail({super.key, required this.account, required this.id, this.local, this.prefs});
  final Prefs? prefs; // [S13 P1] hiding the game from my history (online games)
  final Account account;
  final String id;
  final Map<String, Object?>? local; // a Wi-Fi game from this phone (no server)
  @override
  State<GameDetail> createState() => _GameDetailState();
}

class _GameDetailState extends State<GameDetail> {
  /// The player of the game, from the saved stats (as on the end screen).
  static ({int seat, String why, int? n, List<MvpPart>? parts})? _mvp(Map<String, Object?> game) {
    final st = game['stats'] as Map?, ps = (game['players'] as List).cast<Map>();
    if (st == null || game['winner'] == null) return null;
    var stats = Stats.fromJson(st); // [S22] the MVP by points, recomputed for old games too (T8)
    int? sheikh = game['sheikh'] as int?;
    // [Quin Q3] an older game kept fewer facts: its record replays them. [S24, Quin Q6] always when there is one: the
    // Godfather (his kills count +6) and the 1.7.0 facts, so History names the MVP the rating paid
    final rec = game['record'];
    if (rec is Map) { final r = replay(rec); if (r.error == null) { stats = r.state!.stats; sheikh = r.state!.sheikh; } }
    return mvp(Winner.values.asNameMap()[winnerIn(game)] ?? Winner.citizens, [for (final p in ps) roleIn(p)], [for (final p in ps) p['alive'] == true], stats, sheikh);
  }

  Map<String, Object?>? g;
  @override
  void initState() {
    super.initState();
    if (widget.local != null) { g = widget.local; return; }
    widget.account.game(widget.id).then((x) { if (mounted) setState(() => g = x); }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context), game = g;
    if (game == null) return Scaffold(appBar: AppBar(), body: Center(child: CircularProgressIndicator(color: C.red2)));
    final ps = (game['players'] as List).cast<Map>(), name = {for (final p in ps) p['seat'] as int: p['name'] as String};
    String line(Map e) => switch (e['t']) {
          'night' => l.hNight(e['day'] as int) + switch ((e['mafia'] as Map)['k']) {
              'kill' => (e['mafia'] as Map)['aim'] is int ? l.hCoverKill(name[(e['mafia'] as Map)['aim']] ?? '?', name[(e['mafia'] as Map)['seat']] ?? '?') : l.hKill(name[(e['mafia'] as Map)['seat']] ?? '?'),
              'saved' => (e['mafia'] as Map)['aim'] is int ? l.hCoverSaved(name[(e['mafia'] as Map)['aim']] ?? '?', name[(e['mafia'] as Map)['seat']] ?? '?') : l.hSaved(name[(e['mafia'] as Map)['seat']] ?? '?'),
              'skip' => l.hSkip, _ => l.hNoMafia } + (e['shot'] is int ? l.hShot(name[e['shot']] ?? '?') : '') +
              // [S18 P2] whom the Bodyguard guarded
              [for (final q in (e['guard'] as List? ?? const [])) if (q != (e['mafia'] as Map)['aim']) l.hGuard(name[q] ?? '?')].join() +
              // [S21] the Serial Killer's kill, broken hearts
              ((e['sk'] as Map?)?['k'] == 'kill' ? l.hSk(name[(e['sk'] as Map)['seat']] ?? '?') : '') +
              [for (final q in (e['hearts'] as List? ?? const [])) ' · ${l.heartDied(name[q] ?? '?')}'].join(),
          'day' => l.hDay(e['day'] as int) + (e['out'] != null ? l.hOut(name[e['out']] ?? '?') : l.hNone) +
              [for (final q in (e['hearts'] as List? ?? const [])) ' · ${l.heartDied(name[q] ?? '?')}'].join(),
          'removed' => l.hRemoved(name[e['seat']] ?? '?'),
          // [S20] the Hunter's shot, a Mayor's reveal
          'hunt' => (e['target'] is int ? l.huntShot(name[e['seat']] ?? '?', name[e['target']] ?? '?') : l.huntHeld(name[e['seat']] ?? '?')) +
              [for (final q in (e['hearts'] as List? ?? const [])) ' · ${l.heartDied(name[q] ?? '?')}'].join(),
          'reveal' => l.mayorIs(name[e['seat']] ?? '?'),
          _ => '',
        };
    final sheikh = (game['sheikh'] ?? (game['record'] as Map?)?['sheikh']) as int?;
    final framer = (game['framer'] ?? (game['record'] as Map?)?['framer']) as int?;
    final silencer = (game['silencer'] ?? (game['record'] as Map?)?['silencer']) as int?; // [Quin Q9]
    return Scaffold(
      appBar: AppBar(title: Text(winText(l, winnerIn(game)), style: head.copyWith(fontSize: 20)), actions: [
        // [Quin Q7] only a player of this game (the admin also opens others' games from the box)
        if (widget.local == null && widget.account.signedIn && (game['players'] as List).any((p) => (p as Map)['userId'] == widget.account.me?['id'])) IconButton(key: const Key('reportGame'), tooltip: l.fbReportGame, icon: Icon(Icons.bug_report_outlined, color: C.mute),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => FeedbackScreen(account: widget.account, gameId: widget.id)))),
        if (widget.prefs case final p?) ListenableBuilder(listenable: p, builder: (context, _) {
          final hidden = p.hiddenGames.contains(widget.id);
          return IconButton(key: const Key('hideGame'), tooltip: hidden ? l.unhideGame : l.hideGame,
              icon: Icon(hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined, color: C.mute),
              onPressed: () { p.hideGame(widget.id, !hidden); toast(context, hidden ? l.unhiddenToast : l.hiddenToast); });
        }),
      ]),
      body: Stage(center: false, bottom: [
        if (game['host'] == true) Row(children: [
          Expanded(child: Btn(l.valid, ghost: game['valid'] != true, onTap: () async { await widget.account.markGame(widget.id, true).catchError((_) {}); setState(() => game['valid'] = true); })),
          const SizedBox(width: 10),
          Expanded(child: Btn(l.invalid, ghost: game['valid'] != false, onTap: () async { await widget.account.markGame(widget.id, false).catchError((_) {}); setState(() => game['valid'] = false); })),
        ]),
      ], children: [
        if (_mvp(game) case final best?)
          Sec(title: l.mvpT, child: Row(children: [
            Icon(roleIcon(roleIn(ps[best.seat])), color: roleColor(roleIn(ps[best.seat]))), const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(ps[best.seat]['name'] as String, key: const Key('detailMvp'), style: head.copyWith(fontSize: 20)),
              Text(mvpWhy(l, best), style: TextStyle(color: C.mute)),
            ])),
          ])),
        Sec(title: l.roles, child: Column(children: [
          for (final p in ps)
            InkWell(
              key: Key('player_${p['seat']}'),
              // every player's profile, from the one board (S13-1)
              onTap: widget.account.signedIn ? () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PlayerScreen(account: widget.account,
                  playerKey: p['userId'] != null ? 'u:${p['userId']}' : 'n:${p['name']}'))) : null,
              child: Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Row(children: [
                Icon(roleIcon(roleIn(p)), size: 18, color: roleColor(roleIn(p))), const SizedBox(width: 8),
                Expanded(child: Text(p['name'] as String, style: TextStyle(decoration: p['alive'] == true ? null : TextDecoration.lineThrough))),
                Text(seatRole(l, roleIn(p), p['seat'] == sheikh, framer: p['seat'] == framer, silencer: p['seat'] == silencer)),
              ])),
            ),
        ])),
        Sec(title: l.history, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final e in (game['log'] as List).cast<Map>()) if (line(e).isNotEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Text(line(e), style: TextStyle(color: C.mute))),
        ])),
      ]),
    );
  }
}
