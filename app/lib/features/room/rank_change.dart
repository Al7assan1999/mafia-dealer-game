import 'package:flutter/material.dart';
import 'package:mafia_dealer/core/prefs.dart';
import 'package:mafia_dealer/core/ui.dart';
import 'package:mafia_dealer/features/stats/stats_common.dart';
import 'package:mafia_dealer/l10n/app_localizations.dart';
import 'package:mafia_dealer/state/account.dart';

/// [S24, P1] my points from an online game, on its end screen: "+18 · Gold 1,214" (the server rated it as it saved it).
/// Nothing for a game that isn't rated (casual, unfinished, or the server can't be read).
class RankChange extends StatefulWidget {
  const RankChange({super.key, required this.account, required this.prefs, required this.gameId});
  final Account account;
  final Prefs prefs;
  final String gameId; // a new game asks again
  @override
  State<RankChange> createState() => _RankChangeState();
}

class _RankChangeState extends State<RankChange> {
  Map<String, Object?>? _r;

  @override
  void initState() {
    super.initState();
    _read();
  }

  @override
  void didUpdateWidget(RankChange old) {
    super.didUpdateWidget(old);
    if (old.gameId != widget.gameId) _read();
  }

  Future<void> _read() async {
    try {
      final r = await widget.account.rankGame(widget.gameId);
      if (mounted) setState(() => _r = r);
    } catch (_) { /* not rated: nothing to say */ }
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context), r = _r;
    if (r == null) return const SizedBox.shrink();
    final c = r['change'] as int, tier = tierName(l, r['tier'] as String);
    final t = [l.rkChange(c > 0 ? '+$c' : '$c', tier, r['rating'] as int), if (r['result'] == 'left') l.rkLeft, if (r['placement'] == true) l.rkPlacement];
    // [Quin Q10] the tier's icon here too
    return Padding(padding: const EdgeInsets.only(top: 6), child: Text.rich(TextSpan(children: [
      WidgetSpan(alignment: PlaceholderAlignment.middle, child: Padding(padding: const EdgeInsetsDirectional.only(end: 4),
          child: Icon(tierIcon(r['tier'] as String), size: 16, color: tierColor(r['tier'] as String)))),
      TextSpan(text: t.join(' · ')),
    ]), key: const Key('rankChange'), textAlign: TextAlign.center, style: TextStyle(color: c >= 0 ? C.gold : C.red2)));
  }
}
