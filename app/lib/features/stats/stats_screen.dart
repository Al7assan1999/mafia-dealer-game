import 'package:flutter/material.dart';
import 'package:mafia_dealer/core/feedback.dart';
import 'package:mafia_dealer/core/ui.dart';
import 'package:mafia_dealer/features/stats/stats_common.dart';
import 'package:mafia_dealer/features/stats/player_screen.dart';
import 'package:mafia_dealer/state/account.dart';
import 'package:mafia_dealer/l10n/app_localizations.dart';
import 'package:mafia_engine/mafia_engine.dart' show modes;

/// [S24] the board: the points rating (his spec, docs/sprint-24-prd.md §8). Ordered by rating, the win rate beside it;
/// this season or all time; Friends or Everyone; all modes first, each mode one tap away (P6); 10 rated games to appear.
/// Below it, the best player of each role (§10.3).
class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key, required this.account});
  final Account account;
  @override
  State<StatsScreen> createState() => _StatsState();
}

class _StatsState extends State<StatsScreen> {
  String season = 'current', scope = 'global', mode = '*';
  Map<String, Object?>? data, roles;
  String? error;

  @override
  void initState() {
    super.initState();
    _load();
    widget.account.rankRoles().then((r) { if (mounted) setState(() => roles = r); }).catchError((Object _) {});
  }

  Future<void> _load() async {
    setState(() { data = null; error = null; });
    final want = (season, scope, mode);
    try {
      final d = await widget.account.ranks(mode: mode, scope: scope, season: season);
      if (mounted && want == (season, scope, mode)) setState(() => data = d);
    } catch (e) { if (mounted) setState(() => error = errText(L.of(context), e)); }
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context), d = data;
    Widget chips(List<(String, String)> opts, String now, void Function(String) set, String key) => Wrap(spacing: 6, runSpacing: 6, children: [
          for (final (k, t) in opts) ChoiceChip(key: Key('${key}_$k'), label: Text(t), selected: now == k, onSelected: (_) { set(k); _load(); }),
        ]);
    return Scaffold(
      appBar: AppBar(title: Text(l.statsT, style: head.copyWith(fontSize: 20)), actions: [
        IconButton(key: const Key('ladder'), tooltip: l.rkLadderT, icon: Icon(Icons.military_tech_outlined, color: C.gold),
            onPressed: () => showTierLadder(context, mine: (data?['me'] as Map?)?['tier'] as String?)),
      ]),
      body: Column(children: [
        Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 4), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          chips([('current', l.rkSeason), ('all', l.rkAllTime)], season, (k) => season = k, 'season'),
          const SizedBox(height: 6),
          chips([('global', l.rkGlobal), ('friends', l.rkFriends)], scope, (k) => scope = k, 'scope'),
          const SizedBox(height: 6),
          SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
            for (final (k, t) in [('*', l.rkAllModes), for (final m in modes) (m, modeName(l, m))])
              Padding(padding: const EdgeInsetsDirectional.only(end: 6), child: ChoiceChip(key: Key('mode_$k'), label: Text(t), selected: mode == k,
                  onSelected: (_) { setState(() => mode = k); _load(); })),
          ])),
        ])),
        Expanded(child: error != null ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
              Padding(padding: const EdgeInsets.symmetric(horizontal: 24), child: Text(error!, textAlign: TextAlign.center, style: TextStyle(color: C.red2))),
              TextButton.icon(key: const Key('statsRetry'), onPressed: _load, icon: Icon(Icons.refresh, color: C.text), label: Text(l.retry, style: TextStyle(color: C.text))),
            ]))
            : d == null ? Center(child: CircularProgressIndicator(color: C.red2))
            : _body(l, d)),
      ]),
    );
  }

  Widget _body(L l, Map<String, Object?> d) {
    final rows = (d['rows'] as List).cast<Map>(), me = Map<String, Object?>.from(d['me'] as Map), toGo = me['toGo'] as int;
    final min = d['boardGames'] as int? ?? 10; // [Quin Q18] the server's rule
    return RefreshIndicator(onRefresh: _load, color: C.red2, child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
      Text(l.rkNote(min), key: const Key('boardNote'), style: TextStyle(color: C.dim, fontSize: 12, height: 1.4)),
      const SizedBox(height: 8),
      if (toGo > 0) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(l.moreToRank(toGo), key: const Key('myToGo'), style: TextStyle(color: C.gold))),
      if (rows.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 24), child: Text(l.rkEmpty(min), key: const Key('noStats'), textAlign: TextAlign.center, style: TextStyle(color: C.mute))),
      for (final (i, p) in rows.indexed) _row(l, p, i + 1),
      if (_roles(l) case final w?) ...[const SizedBox(height: 18), w],
    ]));
  }

  Widget _row(L l, Map p, int rank) {
    final mine = p['me'] == true, g = p['games'] as int, w = p['wins'] as int, tier = p['tier'] as String;
    return InkWell(
      key: Key('row_${p['uid']}'), onTap: () => _open(p['uid'] as String),
      child: Container(
        margin: const EdgeInsets.only(bottom: 6), padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(color: mine ? C.card2 : C.card, border: Border.all(color: mine ? C.red : C.line), borderRadius: BorderRadius.circular(C.p.radius)),
        child: Row(children: [
          SizedBox(width: 30, child: Text('$rank', style: head.copyWith(fontSize: 17, color: rank == 1 ? C.gold : C.mute))),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p['name'] as String, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
            tierBadge(l, tier, key: Key('tier_${p['uid']}')),
          ])),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${p['rating']}', key: Key('rate_${p['uid']}'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            Text(l.rkRate(g == 0 ? 0 : (w * 100 / g).round(), g), style: TextStyle(color: C.dim, fontSize: 12)),
          ]),
        ]),
      ),
    );
  }

  /// §10.3: the best player of each role (10 games in it), by average performance points.
  Widget? _roles(L l) {
    final by = (roles?['roles'] as Map?)?.cast<String, Object?>();
    if (by == null || by.isEmpty) return null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(l.rkBestByRole.toUpperCase(), style: capStyle),
      const SizedBox(height: 6),
      for (final e in by.entries)
        if ((e.value as List).isNotEmpty) () {
          final top = (e.value as List).first as Map;
          return InkWell(key: Key('best_${e.key}'), onTap: () => _open(top['uid'] as String), child: Container(
            margin: const EdgeInsets.only(bottom: 6), padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: C.card, border: Border.all(color: C.line), borderRadius: BorderRadius.circular(C.p.radius)),
            child: Row(children: [
              Expanded(child: Text(rateRoleName(l, e.key), style: TextStyle(color: C.mute))),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(top['name'] as String, style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(l.rkRoleAvg((top['avg'] as num).toStringAsFixed(1), top['games'] as int), style: TextStyle(color: C.dim, fontSize: 12)),
              ]),
            ]),
          ));
        }(),
    ]);
  }

  void _open(String uid) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PlayerScreen(account: widget.account, playerKey: 'u:$uid')));
}
