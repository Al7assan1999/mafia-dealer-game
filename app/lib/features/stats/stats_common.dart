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
/// [S24] a rating role's name (the Mafia with a power are their own roles)
String rateRoleName(L l, String r) => switch (r) {
      'godfather' => l.sheikh, 'framer' => l.framer, 'silencer' => l.silencer, _ => roleName(l, Role.values.byName(r)) };
