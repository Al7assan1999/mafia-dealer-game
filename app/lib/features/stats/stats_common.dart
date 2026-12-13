import 'dart:math' as math;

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
/// [S29] a tier's emblem, drawn in code (sharp at any size): one hexagon family that gains a chevron, wings, laurels, a gem
/// and a crown as the tier climbs. Outline and ornaments in the tier colour, the hexagon filled with a dark tint of it.
class TierEmblem extends StatelessWidget {
  const TierEmblem(this.tier, {super.key, this.size = 24});
  final String tier;
  final double size;
  @override
  Widget build(BuildContext context) {
    final l = Localizations.of<L>(context, L);
    return Semantics(label: l == null ? null : tierName(l, tier), image: true, // [Quin Q6]
        child: SizedBox.square(dimension: size, child: CustomPaint(painter: _EmblemPainter(tier, tierColor(tier), C.neon))));
  }
}

class _EmblemPainter extends CustomPainter {
  _EmblemPainter(this.tier, this.color, this.neon);
  final String tier;
  final Color color;
  final bool neon;

  @override
  bool shouldRepaint(_EmblemPainter o) => o.tier != tier || o.color != color || o.neon != neon;

  @override
  void paint(Canvas c, Size s) {
    c.scale(s.width / 100); // everything below is on a 100 x 100 grid
    final n = const ['bronze', 'silver', 'gold', 'platinum', 'master'].indexOf(tier);
    Paint stroke(double w) => Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = w..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
    final dark = Color.lerp(const Color(0xFF0B0B10), color, .22)!, fill = Paint()..color = color;
    final hex = Path();
    for (var k = 0; k < 6; k++) {
      final a = (-90 + 60 * k) * math.pi / 180, x = 50 + 44 * math.cos(a), y = 50 + 44 * math.sin(a);
      k == 0 ? hex.moveTo(x, y) : hex.lineTo(x, y);
    }
    hex.close();
    if (neon) c.drawPath(hex, stroke(8)..color = color.withValues(alpha: .45)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
    c.drawPath(hex, Paint()..color = dark);
    c.drawPath(hex, stroke(5));
    void both(void Function() draw) { // the right half, then its mirror image
      draw();
      c.save(); c.translate(100, 0); c.scale(-1, 1); draw(); c.restore();
    }
    if (n == 1 || n == 3) { // wings: feathers fanning up from the hexagon's sides (small on Silver)
      both(() { for (var k = 0; k < (n == 1 ? 2 : 3); k++) { c.drawLine(Offset(88, 46 + k * 6), Offset(97, 34 + k * 7 - (n == 1 ? 0 : 3)), stroke(3.5)); } });
    }
    if (n >= 2) { // laurels: a curved stem with a pair of leaves at each step
      both(() {
        const p0 = Offset(70, 74), p1 = Offset(87, 52), p2 = Offset(72, 28);
        c.drawPath(Path()..moveTo(p0.dx, p0.dy)..quadraticBezierTo(p1.dx, p1.dy, p2.dx, p2.dy), stroke(2.6));
        for (var i = 1; i <= 4; i++) {
          final t = i / 5, u = 1 - t, q = p0 * (u * u) + p1 * (2 * u * t) + p2 * (t * t), d = (p1 - p0) * (2 * u) + (p2 - p1) * (2 * t), ang = math.atan2(d.dy, d.dx);
          for (final side in [-1, 1]) {
            c.save(); c.translate(q.dx, q.dy); c.rotate(ang + side * .75);
            c.drawOval(Rect.fromCenter(center: const Offset(4.5, 0), width: 9, height: 4.4), fill);
            c.restore();
          }
        }
      });
    }
    final nc = n + 1;
    if (n <= 2) { // chevrons: one, two, three
      for (var i = 0; i < nc; i++) {
        final y = 50 + ((nc - 1) / 2 - i) * 14;
        c.drawPath(Path()..moveTo(36, y + 6)..lineTo(50, y - 5)..lineTo(64, y + 6), stroke(6));
      }
    } else { // a faceted gem in the centre (lower on Master, under the crown)
      final y = n == 4 ? 60.0 : 50.0;
      c.drawPath(Path()..moveTo(38, y - 6)..lineTo(44, y - 16)..lineTo(56, y - 16)..lineTo(62, y - 6)..lineTo(50, y + 16)..close(), fill);
      c.drawPath(Path()..moveTo(38, y - 6)..lineTo(44, y - 16)..lineTo(56, y - 16)..lineTo(62, y - 6)..close(), Paint()..color = Color.lerp(color, Colors.white, .5)!);
      final cut = Paint()..color = dark..style = PaintingStyle.stroke..strokeWidth = 1.8..strokeCap = StrokeCap.round;
      c.drawLine(Offset(38, y - 6), Offset(62, y - 6), cut);
      c.drawLine(Offset(44, y - 6), Offset(50, y + 16), cut);
      c.drawLine(Offset(56, y - 6), Offset(50, y + 16), cut);
    }
    if (n == 4) { // the crown
      c.drawPath(Path()..moveTo(37, 32)..lineTo(35, 16)..lineTo(43, 23)..lineTo(50, 12)..lineTo(57, 23)..lineTo(65, 16)..lineTo(63, 32)..close(), fill);
    }
  }
}

/// 1.7.4: a tier as players see it: its emblem and its name, in its colour.
Widget tierBadge(L l, String t, {double size = 12, Key? key}) => Row(key: key, mainAxisSize: MainAxisSize.min, children: [
      ExcludeSemantics(child: TierEmblem(t, size: size + 8)), // its name is read from the text beside it
      const SizedBox(width: 4),
      Flexible(child: Text(tierName(l, t), maxLines: 1, overflow: TextOverflow.ellipsis, // [Quin Q7] text 2x at 320 wide
          style: TextStyle(color: tierColor(t), fontSize: size, fontWeight: FontWeight.w700))),
    ]);

/// [S29] the rank ladder as a carousel, bronze to master in reading order, opening on [centre] (a player's tier): the
/// centred card full size, its neighbours smaller and dimmed (from the controller, no setState); it snaps tier by tier.
/// With [rating] (mine): the card says "You" and under it the points to the next tier.
class TierLadder extends StatefulWidget {
  const TierLadder({super.key, required this.centre, this.rating});
  final String centre;
  final int? rating;
  @override
  State<TierLadder> createState() => _TierLadderState();
}

const ladderHeight = 150.0;

class _TierLadderState extends State<TierLadder> {
  static final _order = tierLadder.reversed.toList();
  late final _pc = PageController(initialPage: _order.indexWhere((x) => x.$1 == widget.centre).clamp(0, 4).toInt(), viewportFraction: .42);

  @override
  void didUpdateWidget(TierLadder old) {
    super.didUpdateWidget(old);
    final busy = _pc.hasClients && _pc.position.isScrollingNotifier.value; // [Quin Q18] not out of a finger's drag
    if (old.centre != widget.centre && !busy) _pc.jumpToPage(_order.indexWhere((x) => x.$1 == widget.centre).clamp(0, 4).toInt()); // another mode, another tier
  }

  @override
  void dispose() { _pc.dispose(); super.dispose(); }

  Widget _card(L l, int i) {
    final (t, from) = _order[i];
    final hi = i + 1 < _order.length ? _order[i + 1].$2 : null, you = widget.rating != null && t == widget.centre;
    final card = RepaintBoundary(child: Container(
      margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 4), padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(color: you ? C.card2 : C.card, border: Border.all(color: you ? tierColor(t) : C.line), borderRadius: BorderRadius.circular(C.p.radius)),
      child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: Column(mainAxisSize: MainAxisSize.min, children: [
        TierEmblem(t, size: 56),
        const SizedBox(height: 4),
        Text(tierName(l, t), style: TextStyle(color: tierColor(t), fontWeight: FontWeight.w700, fontSize: 16)),
        Text(hi == null ? l.rkFrom(from) : from == 0 ? l.rkBelow(hi) : l.rkBetween(from, hi - 1), textAlign: TextAlign.center, style: TextStyle(color: C.dim, fontSize: 12)),
        if (you) Text(l.rkYouHere, style: TextStyle(color: tierColor(t), fontWeight: FontWeight.w700, fontSize: 12)),
      ]))),
    ));
    return KeyedSubtree(key: Key('ladder_$t'), child: AnimatedBuilder(animation: _pc, child: card, builder: (_, child) {
      final page = _pc.hasClients && _pc.position.haveDimensions ? _pc.page! : _pc.initialPage.toDouble(), d = (page - i).abs().clamp(0.0, 1.0);
      return Transform.scale(scale: 1 - .2 * d, child: Opacity(opacity: 1 - .5 * d, child: child));
    }));
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context), r = widget.rating, ti = tierLadder.indexWhere((x) => x.$1 == widget.centre);
    final next = ti > 0 ? tierLadder[ti - 1] : null;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      SizedBox(height: ladderHeight, child: PageView.builder(controller: _pc, physics: const PageScrollPhysics(), itemCount: _order.length, itemBuilder: (_, i) => _card(l, i))),
      if (r != null && ti >= 0) Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 4), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Text('$r', key: const Key('ladderRating'), style: head.copyWith(fontSize: 18)),
          const SizedBox(width: 12),
          Expanded(child: Text(next == null ? l.rkTopTier : l.rkToNext(next.$2 - r, tierName(l, next.$1)), key: const Key('ladderNext'), textAlign: TextAlign.end,
              style: TextStyle(color: tierColor(next?.$1 ?? widget.centre), fontWeight: FontWeight.w700, fontSize: 13))),
        ]),
        const SizedBox(height: 4),
        LinearProgressIndicator(minHeight: 6, borderRadius: BorderRadius.circular(3), backgroundColor: C.line, color: tierColor(next?.$1 ?? widget.centre),
            value: next == null ? 1 : ((r - tierLadder[ti].$2) / (next.$2 - tierLadder[ti].$2)).clamp(0.0, 1.0)),
      ])),
    ]);
  }
}

/// 1.7.4 (Alhassan: which rank is higher wasn't clear), S29: the same carousel in a sheet (a profile's rank card, the medal).
void showTierLadder(BuildContext context, {required String centre, int? rating}) {
  final l = L.of(context);
  showModalBottomSheet<void>(context: context, backgroundColor: C.card, isScrollControlled: true, builder: (ctx) => SafeArea(child: SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(0, 16, 0, 8), // [Quin Q14] scrolls at large text
    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Text(l.rkLadderT, style: head.copyWith(fontSize: 20))),
      const SizedBox(height: 4),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Text(l.rkLadderD, style: TextStyle(color: C.mute, fontSize: 13, height: 1.4))),
      const SizedBox(height: 10),
      TierLadder(key: const Key('tierLadder'), centre: centre, rating: rating),
    ]))));
}

/// [S24] a rating role's name (the Mafia with a power are their own roles)
String rateRoleName(L l, String r) => switch (r) {
      'godfather' => l.sheikh, 'framer' => l.framer, 'silencer' => l.silencer, _ => roleName(l, Role.values.byName(r)) };
