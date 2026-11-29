import 'package:flutter/material.dart';
import 'package:mafia_dealer/core/prefs.dart';
import 'package:mafia_dealer/core/ui.dart';
import 'package:mafia_dealer/l10n/app_localizations.dart';
import 'package:mafia_dealer/state/account.dart';

/// [S22, P2] "Your rank: #4 (up 2)" on the end screen of an online game that counts: the board's answer now, against
/// the rank this phone saw last time. Nothing while unranked, or if the board can't be read.
class RankChange extends StatefulWidget {
  const RankChange({super.key, required this.account, required this.prefs, required this.gameId});
  final Account account;
  final Prefs prefs;
  final String gameId; // a new game asks again
  @override
  State<RankChange> createState() => _RankChangeState();
}

class _RankChangeState extends State<RankChange> {
  int? _now, _was;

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
      final me = (await widget.account.stats())['me'] as Map?, r = me?['rank'] as int?, uid = '${widget.account.me?['id']}';
      if (!mounted || r == null) return;
      setState(() { _was = widget.prefs.lastRank(uid); _now = r; });
      widget.prefs.setLastRank(uid, r);
    } catch (_) { /* no board now: nothing to say */ }
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context), r = _now, w = _was;
    if (r == null) return const SizedBox.shrink();
    final t = w == null || w == r ? l.rankNow(r) : w > r ? l.rankUp(w - r, r) : l.rankDown(r - w, r);
    return Padding(padding: const EdgeInsets.only(top: 6), child: Text(t, key: const Key('rankChange'), textAlign: TextAlign.center, style: TextStyle(color: C.gold)));
  }
}
