import 'package:flutter/material.dart';
import 'package:mafia_dealer/core/ui.dart';
import 'package:mafia_dealer/l10n/app_localizations.dart';
import 'package:mafia_engine/mafia_engine.dart' show Role;

String pct(num w, num g) => g == 0 ? '–' : '${(w / g * 100).round()}%';

/// Tiles two per row, each row as tall as its tallest tile ([QA] S8 #1: a fixed-ratio grid cut the text off).
Widget pairs(List<Widget> tiles) => Column(children: [
      for (var i = 0; i < tiles.length; i += 2)
        Padding(padding: const EdgeInsets.only(bottom: 8), child: IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: tiles[i]),
          const SizedBox(width: 8),
          Expanded(child: i + 1 < tiles.length ? tiles[i + 1] : const SizedBox.shrink()),
        ]))),
    ]);

/// The filters every stats view shares (S13-1: no more "Mine": one board for everyone).
class StatsFilter {
  const StatsFilter({this.source = 'all', this.days = 0});
  final String source;
  final int days;
  StatsFilter copy({String? source, int? days}) => StatsFilter(source: source ?? this.source, days: days ?? this.days);
}

/// [S24] a rank tier's name (the server sends bronze, silver, gold, platinum, master) and its colour
String tierName(L l, String t) => switch (t) {
      'bronze' => l.tierBronze, 'silver' => l.tierSilver, 'gold' => l.tierGold, 'platinum' => l.tierPlatinum, _ => l.tierMaster };
Color tierColor(String t) => switch (t) {
      'bronze' => const Color(0xFFB87333), 'silver' => const Color(0xFFB8BEC6), 'gold' => C.gold, 'platinum' => const Color(0xFF7FD6D0), _ => const Color(0xFFC89BFF) };
/// 1.7.4: the tiers, highest first, with the rating each starts at (as TIERS in packages/engine/src/rating.ts; a test
/// reads that file and holds the two equal). Bronze is everything below Silver.
const tierLadder = [('master', 1600), ('platinum', 1400), ('gold', 1200), ('silver', 1000), ('bronze', 0)];
IconData tierIcon(String t) => switch (t) {
      'bronze' => Icons.shield_outlined, 'silver' => Icons.shield, 'gold' => Icons.workspace_premium, 'platinum' => Icons.diamond, _ => Icons.emoji_events };

/// 1.7.4: a tier as players see it: its icon and its name, in its colour.
Widget tierBadge(L l, String t, {double size = 12, Key? key}) => Row(key: key, mainAxisSize: MainAxisSize.min, children: [
      Icon(tierIcon(t), size: size + 4, color: tierColor(t)),
      const SizedBox(width: 4),
      Text(tierName(l, t), style: TextStyle(color: tierColor(t), fontSize: size, fontWeight: FontWeight.w700)),
    ]);

/// 1.7.4 (Alhassan: which rank is higher wasn't clear): every tier, highest first, with the points it takes; mine marked.
void showTierLadder(BuildContext context, {String? mine}) {
  final l = L.of(context);
  showModalBottomSheet<void>(context: context, backgroundColor: C.card, isScrollControlled: true, builder: (ctx) => SafeArea(child: SingleChildScrollView(
    key: const Key('tierLadder'), padding: const EdgeInsets.fromLTRB(16, 16, 16, 8), // [Quin Q14] scrolls at large text
    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(l.rkLadderT, style: head.copyWith(fontSize: 20)),
      const SizedBox(height: 4),
      Text(l.rkLadderD, style: TextStyle(color: C.mute, fontSize: 13, height: 1.4)),
      const SizedBox(height: 10),
      for (final (i, (t, from)) in tierLadder.indexed) Container(
        key: Key('ladder_$t'), margin: const EdgeInsets.only(bottom: 6), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: t == mine ? C.card2 : null, border: Border.all(color: t == mine ? tierColor(t) : C.line), borderRadius: BorderRadius.circular(C.p.radius)),
        child: Row(children: [
          Icon(tierIcon(t), color: tierColor(t), size: 30),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tierName(l, t), style: TextStyle(color: tierColor(t), fontWeight: FontWeight.w700, fontSize: 16)),
            Text(i == 0 ? l.rkFrom(from) : from == 0 ? l.rkBelow(tierLadder[i - 1].$2) : l.rkBetween(from, tierLadder[i - 1].$2 - 1), style: TextStyle(color: C.dim, fontSize: 12)),
          ])),
          if (t == mine) Text(l.rkYouHere, style: TextStyle(color: tierColor(t), fontWeight: FontWeight.w700, fontSize: 12)),
        ])),
    ]))));
}

/// [S24] a rating role's name (the Mafia with a power are their own roles)
String rateRoleName(L l, String r) => switch (r) {
      'godfather' => l.sheikh, 'framer' => l.framer, 'silencer' => l.silencer, _ => roleName(l, Role.values.byName(r)) };
