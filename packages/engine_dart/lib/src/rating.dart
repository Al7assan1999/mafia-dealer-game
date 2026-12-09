// 1.7.0 (Sprint 24): the performance points, as packages/engine/src/rating.ts (perf, PERF, winners, rateRole). The
// server keeps the rating; the phones need the performance points for the MVP. A parity test holds the two equal.
import 'types.dart';

/// Performance points (his §9), as PERF in rating.ts (2026-12-09: every town role but the Mayor gets the vote and
/// alive points, a save 4, a miss −1).
const perfPoints = {
  'citizenVote': 4, 'citizenAlive': 3, 'check': 5, 'badCheck': -1, 'save': 4, 'mayorVote': 4, 'guard': 7, 'hunt': 7, 'couple': 6,
  'mafiaKill': 5, 'mafiaAlive': 3, 'godfatherKill': 6, 'decisive': 3, 'framedOut': 6, 'silenceKey': 4, 'silence': 2,
  'jesterVote': 2, 'jesterVoteCap': 10, 'jesterOut': 20, 'skKill': 6,
};

typedef PerfPart = ({String k, int n, int pts});

/// Who won: the side the winner names; a Lovers win is the couple's alone; a draw nobody's.
Set<int> winners(Winner? winner, List<Role> roles, (int, int)? lovers) {
  if (winner == null) return {}; // a game still going: nobody has won yet
  bool town(Role r) => r != Role.mafia && r != Role.jester && r != Role.killer;
  if (winner == Winner.lovers) return lovers == null ? {} : {lovers.$1, lovers.$2};
  if (winner == Winner.draw) return {};
  return {
    for (var i = 0; i < roles.length; i++)
      if (winner == Winner.mafia ? roles[i] == Role.mafia : winner == Winner.citizens ? town(roles[i]) : roles[i].name == winner.name) i,
  };
}

/// Each seat's performance points with what they were for (§9). A removed player has none.
List<List<PerfPart>> perf(Winner? winner, List<Role> roles, List<bool> alive, Stats st, [int? sheikh]) {
  final P = perfPoints, won = winners(winner, roles, st.lovers);
  return [
    for (var i = 0; i < roles.length; i++)
      () {
        if (st.removed.contains(i)) return <PerfPart>[];
        final r = roles[i], out = <PerfPart>[];
        void add(String k, int n, int each) { if (n != 0) out.add((k: k, n: n, pts: n * each)); }
        final godfather = r == Role.mafia && i == sheikh;
        if (r != Role.mafia && r != Role.jester && r != Role.killer && r != Role.mayor) { // the town (the Mayor has his own vote points)
          add('votes', st.votes.where((x) => x.$1 == i && roles[x.$2] == Role.mafia).length, P['citizenVote']!);
          add('alive', alive[i] ? 1 : 0, P['citizenAlive']!);
        }
        if (r == Role.detective) {
          add('caught', st.checks.where((x) => x.$1 == i && x.$3 == 'hit').length, P['check']!);
          add('badCheck', st.checks.where((x) => x.$1 == i && x.$3 == 'miss').length, P['badCheck']!); // never a framed check (§9.1)
        }
        if (r == Role.doctor) add('saves', st.saves.where((x) => x == i).length, P['save']!);
        if (r == Role.mayor) add('mayorVotes', st.mayorVotes.where((x) => x.$1 == i && roles[x.$2] == Role.mafia).length, P['mayorVote']!);
        // [Quin Q8] only a hit meant for the town
        if (r == Role.bodyguard) add('guards', st.guards.where((x) => x.$1 == i && roles[x.$2] != Role.mafia && roles[x.$2] != Role.killer).length, P['guard']!);
        if (r == Role.hunter) add('hunt', st.hunts.where((x) => x.$1 == i).length, P['hunt']!);
        if (r == Role.cupid && st.lovers != null && won.contains(st.lovers!.$1) && won.contains(st.lovers!.$2)) add('couple', 1, P['couple']!);
        if (r == Role.mafia && !godfather) {
          add('hits', st.hits.where((x) => x.$1 == i).length, P['mafiaKill']!);
          add('alive', alive[i] ? 1 : 0, P['mafiaAlive']!);
        }
        if (godfather) {
          add('hits', st.hits.where((x) => x.$1 == i).length, P['godfatherKill']!);
          add('decisive', st.decisive.where((x) => x == i).length, P['decisive']!);
        }
        if (r == Role.mafia) {
          add('framed', st.framedOut.where((x) => x.$1 == i).length, P['framedOut']!);
          bool key(int q) => roles[q] == Role.detective || roles[q] == Role.doctor || roles[q] == Role.mayor;
          add('silenceKey', st.silences.where((x) => x.$1 == i && key(x.$2)).length, P['silenceKey']!);
          add('silence', st.silences.where((x) => x.$1 == i && !key(x.$2)).length, P['silence']!);
        }
        if (r == Role.jester) {
          final v = st.jesterVotes.where((x) => x.$1 == i).fold(0, (a, x) => a + x.$2);
          if (v != 0) out.add((k: 'jesterVotes', n: v, pts: (v * P['jesterVote']!).clamp(-1 << 30, P['jesterVoteCap']!)));
          add('votedOut', winner == Winner.jester && won.contains(i) ? 1 : 0, P['jesterOut']!);
        }
        if (r == Role.killer) add('skKills', st.skKills.where((x) => x.$1 == i).length, P['skKill']!);
        return out;
      }(),
  ];
}

int perfTotal(List<PerfPart> parts) => parts.fold(0, (a, x) => a + x.pts);
