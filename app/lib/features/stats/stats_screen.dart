import 'dart:async';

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

class _StatsState extends State<StatsScreen> with SingleTickerProviderStateMixin {
  String season = 'current', scope = 'global', mode = '*';
  Map<String, Object?>? data, roles, me; // [S29] me: the last I know, so the ladder stays while a filter reloads
  String? error;
  final _meKey = GlobalKey();
  final _flash = ValueNotifier(false); // [Quin Q2] only my row listens: the other 99 aren't rebuilt
  Timer? _timer;
  late final _tabs = TabController(length: 2, vsync: this)..addListener(() { if (mounted) setState(() {}); });

  @override
  void initState() {
    super.initState();
    _load();
    _loadRoles();
  }

  @override
  void dispose() { _timer?.cancel(); _flash.dispose(); _tabs.dispose(); super.dispose(); }

  Future<void> _load() async {
    setState(() { data = null; error = null; });
    final want = (season, scope, mode);
    try {
      final d = await widget.account.ranks(mode: mode, scope: scope, season: season);
      if (mounted && want == (season, scope, mode)) setState(() { data = d; error = null; me = Map<String, Object?>.from(d['me'] as Map); });
    } catch (e) { if (mounted && want == (season, scope, mode)) setState(() => error = errText(L.of(context), e)); } // [Quin Q8] not an old one's error
  }
  // [Quin Q15] a pull to refresh reloads the roles too (a failed first fetch isn't final)
  Future<void> _loadRoles() => widget.account.rankRoles().then((r) { if (mounted) setState(() => roles = r); }).catchError((Object _) {});

  /// [S29] AC1: a segmented control (48 dp, no check mark so the labels fit)
  Widget _seg(List<(String, String)> opts, String now, void Function(String) set, String key) => SegmentedButton<String>(
        showSelectedIcon: false, selected: {now}, onSelectionChanged: (v) { set(v.first); _load(); },
        style: ButtonStyle(minimumSize: const WidgetStatePropertyAll(Size(0, 48)), padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 6)),
            foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? C.text : C.mute),
            backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? C.card2 : null),
            side: WidgetStatePropertyAll(BorderSide(color: C.line))),
        segments: [for (final (k, t) in opts) ButtonSegment(value: k, label: Text(t, key: Key('${key}_$k'), maxLines: 1, overflow: TextOverflow.ellipsis))],
      );

  @override
  Widget build(BuildContext context) {
    final l = L.of(context), m = me, d = data, board = _tabs.index == 0;
    return Scaffold(
      appBar: AppBar(title: Text(l.statsT, style: head.copyWith(fontSize: 20)), actions: [
        IconButton(key: const Key('ladder'), tooltip: l.rkLadderT, icon: Icon(Icons.military_tech_outlined, color: C.gold),
            onPressed: () => showTierLadder(context, centre: m?['tier'] as String? ?? 'silver', rating: m?['rating'] as int?)),
      ]),
      body: Column(children: [
        // [Quin Q1] one scroll: the ladder and the filters scroll away, the tabs stay on top, so the board has the screen
        Expanded(child: RefreshIndicator(onRefresh: () => Future.wait([_load(), _loadRoles()]), color: C.red2, child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(), slivers: [
            // [S29] AC3: the ladder, centred on my tier ([Quin Q10] before the first answer: the ladder alone, on Silver)
            SliverToBoxAdapter(child: m == null ? const TierLadder(key: Key('tierLadder'), centre: 'silver')
                : TierLadder(key: const Key('tierLadder'), centre: m['tier'] as String, rating: m['rating'] as int)),
            SliverToBoxAdapter(child: _filters(l)),
            SliverPersistentHeader(pinned: true, delegate: _Tabs(TabBar(controller: _tabs, indicatorColor: C.red2, labelColor: C.text, unselectedLabelColor: C.mute, tabs: [
              Tab(key: const Key('tab_board'), text: l.rkLeaderboard), Tab(key: const Key('tab_roles'), text: l.rkBestByRole)]))),
            SliverPadding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 12), sliver: SliverToBoxAdapter(child: GestureDetector(
              // a swipe across the list changes the tab (the ladder above keeps its own swipe)
              onHorizontalDragEnd: (e) {
                final v = e.primaryVelocity ?? 0;
                if (v.abs() < 200) return;
                final fwd = (v < 0) != (Directionality.of(context) == TextDirection.rtl);
                _tabs.animateTo((_tabs.index + (fwd ? 1 : -1)).clamp(0, 1));
              },
              child: board ? _board(l, d) : _rolesTab(l)))),
          ]))),
        if (board && d != null && error == null) _pinned(l, d),
      ]),
    );
  }

  /// [S29] AC1: This season | All time; Global | Friends and the mode
  Widget _filters(L l) => Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 4), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _seg([('current', l.rkSeason), ('all', l.rkAllTime)], season, (k) => season = k, 'season'),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(flex: 6, child: _seg([('global', l.rkGlobal), ('friends', l.rkFriends)], scope, (k) => scope = k, 'scope')),
          const SizedBox(width: 8),
          Expanded(flex: 5, child: Semantics(label: l.rkMode, child: Container(
            height: 48, padding: const EdgeInsets.symmetric(horizontal: 12),
            foregroundDecoration: BoxDecoration(border: Border.all(color: C.line), borderRadius: BorderRadius.circular(C.p.radius)), // drawn over, so the 48 dp stay
            child: DropdownButtonHideUnderline(child: DropdownButton<String>(
              key: const Key('modeMenu'), isExpanded: true, value: mode, dropdownColor: C.card,
              items: [for (final (k, t) in [('*', l.rkAllModes), for (final x in modes) (x, modeName(l, x))])
                DropdownMenuItem(value: k, key: Key('mode_$k'), child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis))],
              onChanged: (k) { if (k == null || k == mode) return; setState(() => mode = k); _load(); },
            )),
          ))),
        ]),
      ]));

  Widget _board(L l, Map<String, Object?>? d) {
    if (error != null) {
      return Padding(padding: const EdgeInsets.symmetric(vertical: 32), child: Column(children: [
        Text(error!, textAlign: TextAlign.center, style: TextStyle(color: C.red2)),
        TextButton.icon(key: const Key('statsRetry'), onPressed: _load, icon: Icon(Icons.refresh, color: C.text), label: Text(l.retry, style: TextStyle(color: C.text))),
      ]));
    }
    if (d == null) return Padding(padding: const EdgeInsets.symmetric(vertical: 32), child: Center(child: CircularProgressIndicator(color: C.red2)));
    final rows = (d['rows'] as List).cast<Map>(), me = Map<String, Object?>.from(d['me'] as Map), toGo = me['toGo'] as int;
    final min = d['boardGames'] as int? ?? 10; // [Quin Q18] the server's rule
    // a column, not a lazy list, so my row always exists to scroll to (100 rows at most); [Quin Q2] its own layer: a scroll moves it, never repaints it
    return RepaintBoundary(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(l.rkNote(min), key: const Key('boardNote'), style: TextStyle(color: C.dim, fontSize: 12, height: 1.4)),
      const SizedBox(height: 8),
      if (toGo > 0) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(l.moreToRank(toGo), key: const Key('myToGo'), style: TextStyle(color: C.gold))),
      if (rows.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 24), child: Text(l.rkEmpty(min), key: const Key('noStats'), textAlign: TextAlign.center, style: TextStyle(color: C.mute))),
      for (final (i, p) in rows.indexed) _row(l, p, i + 1),
    ]));
  }

  /// [S29] AC2: "You" pinned under the list: my place, rating and tier; a tap scrolls to my row and lights it for a moment.
  Widget _pinned(L l, Map<String, Object?> d) {
    final rows = (d['rows'] as List).cast<Map>(), me = Map<String, Object?>.from(d['me'] as Map), toGo = me['toGo'] as int;
    final at = rows.indexWhere((p) => p['me'] == true);
    final pos = at >= 0 ? at + 1 : me['pos'] as int?; // [Quin Q4] on the rows: my row's own number (an older server sends no pos)
    return Material(color: C.card, child: InkWell(key: const Key('pinnedMe'), onTap: at < 0 ? null : _jump, child: Container(
      constraints: const BoxConstraints(minHeight: 56), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: C.line))),
      child: Row(children: [
        SizedBox(width: 56, child: Text(pos == null ? '–' : '#$pos', key: const Key('myPos'), style: head.copyWith(fontSize: 18, color: C.gold))),
        TierEmblem(me['tier'] as String, size: 30), // [Quin Q6] TalkBack reads its tier
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(l.rkYouHere, style: const TextStyle(fontWeight: FontWeight.w700)),
          if (pos == null) Text(toGo > 0 ? l.moreToRank(toGo) : l.rkNotOnBoard, key: const Key('pinNote'), style: TextStyle(color: C.gold, fontSize: 12)),
        ])),
        Text('${me['rating']}', key: const Key('myRating'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
      ]),
    )));
  }

  Future<void> _jump() async {
    final ctx = _meKey.currentContext;
    if (ctx == null) return;
    await Scrollable.ensureVisible(ctx, alignment: .5, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
    if (!mounted) return;
    _flash.value = true;
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 1500), () { if (mounted) _flash.value = false; });
  }

  Widget _row(L l, Map p, int rank) {
    final mine = p['me'] == true, g = p['games'] as int, w = p['wins'] as int, tier = p['tier'] as String;
    return InkWell(
      key: Key('row_${p['uid']}'), onTap: () => _open(p['uid'] as String),
      child: ValueListenableBuilder(valueListenable: _flash, builder: (_, flash, child) => Container(
        key: mine ? _meKey : null, margin: const EdgeInsets.only(bottom: 6), padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(color: mine ? C.card2 : C.card, border: Border.all(color: mine ? (flash ? C.gold : C.red) : C.line, width: mine && flash ? 2.5 : 1), borderRadius: BorderRadius.circular(C.p.radius)),
        child: child), child: Row(children: [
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
  Widget _rolesTab(L l) {
    final by = (roles?['roles'] as Map?)?.cast<String, Object?>();
    if (by == null || by.values.every((v) => (v as List).isEmpty)) return Padding(padding: const EdgeInsets.symmetric(vertical: 32), child: Center(child: Text(l.rkRolesEmpty, key: const Key('noRoles'), style: TextStyle(color: C.mute))));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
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

/// [Quin Q1] the tabs, pinned under the app bar while the ladder and the filters scroll away
class _Tabs extends SliverPersistentHeaderDelegate {
  _Tabs(this.tabs);
  final TabBar tabs;
  @override
  double get minExtent => tabs.preferredSize.height;
  @override
  double get maxExtent => tabs.preferredSize.height;
  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) => Material(color: C.bg, child: tabs);
  @override
  bool shouldRebuild(_Tabs old) => true;
}
