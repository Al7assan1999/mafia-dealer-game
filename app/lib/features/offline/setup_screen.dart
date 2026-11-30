import 'package:flutter/material.dart';
import 'package:mafia_dealer/features/offline/rules_card.dart';
import 'package:mafia_engine/mafia_engine.dart';
import 'package:mafia_dealer/core/audio.dart';
import 'package:mafia_dealer/core/prefs.dart';
import 'package:mafia_dealer/core/ui.dart';
import 'package:mafia_dealer/features/offline/offline_game.dart';
import 'package:mafia_dealer/state/account.dart';
import 'package:mafia_dealer/l10n/app_localizations.dart';

// The setup: players, roles and rules. Limits and messages come from the engine (validateSetup), so the Deal button
// can never start a game the rules don't allow.

class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key, required this.prefs, required this.audio, this.account, this.onDealt});
  final Prefs prefs;
  final Audio audio;
  final Account? account; // signed in: the chips and the last setup come from the account (decision 2)
  final void Function(OfflineGame)? onDealt; // default: the screen closes with the new game
  @override
  State<SetupScreen> createState() => _SetupState();
}

class _SetupState extends State<SetupScreen> {
  late final List<TextEditingController> names;
  late int mafia, detective;
  late Rules rules;
  Mode mode = 'classic';
  bool bodyguard = false; // [S18] the Sniper and Jester modes' optional Bodyguard

  @override
  void initState() {
    super.initState();
    final p = widget.prefs, saved = p.players;
    names = [for (final n in saved.isNotEmpty ? saved : List.filled(6, '')) TextEditingController(text: n)];
    final acc = _acc?.setup, s = p.setup, counts = acc?['counts'] as Map?;
    mafia = (counts?['mafia'] ?? s?['mafia']) as int? ?? 1;
    detective = (counts?['detective'] ?? s?['detective']) as int? ?? 1;
    try { rules = defaultRules.merge(Map<String, Object?>.from(((acc ?? s)?['rules'] as Map?) ?? {})); } catch (_) { rules = defaultRules; }
    final m = acc?['mode'] ?? s?['mode']; // a setup saved before 1.0.0 has none: Classic
    if (modes.contains(m)) mode = m as String;
    // [S21] a setup saved before 1.4.0 kept the Classic count under the Sniper, Jester and Bodyguard modes (they had no
    // range then): start those at the mode's default, not at that count
    // [Quin Q2] the flag lives in this phone's copy only (the account copy keeps counts, rules and mode)
    if (s?['ranged'] != true && (mode == 'sniper' || mode == 'jester' || mode == 'bodyguard')) mafia = mafiaRange(mode, names.length, rules)?.def ?? mafia;
    bodyguard = (acc?['bodyguard'] ?? s?['bodyguard']) == true;
  }

  Account? get _acc => widget.account?.signedIn == true ? widget.account : null;
  List<String> get _roster => _acc?.names ?? widget.prefs.roster;

  @override
  void dispose() { for (final c in names) { c.dispose(); } super.dispose(); }

  /// Empty fields get "Player N" (the narrator knows those names).
  List<String> _names(L l) => [for (var i = 0; i < names.length; i++) names[i].text.trim().isEmpty ? l.playerN(i + 1) : names[i].text.trim()];

  String? _error(L l, SetupCheck v) => switch (v.error) {
        'tooFew' => l.eTooFew, 'tooManyPlayers' => l.eTooMany, 'tooManyRoles' => l.eTooManyRoles,
        'mafiaGap' => l.eMafiaGap(maxMafia(names.length)), 'badName' => l.eBadName, 'dupNames' => l.eDupNames,
        'modeFew' => l.eModeFew(modeMin[mode]!), _ => null,
      };

  void _deal(L l, Counts counts) {
    final ns = _names(l), p = widget.prefs;
    p.players = [for (final c in names) c.text.trim()];
    final roster = [...ns.where((n) => !RegExp(r'^(Player|لاعب) \d+$').hasMatch(n)), ..._roster.where((r) => !ns.map(nameKey).contains(nameKey(r)))].take(30).toList();
    // Classic keeps the table's counts; another mode's deck comes from the player count
    // [S20] Avenger and Shadows keep the Mafia count the table chose inside their range
    // [S21] every mode with a range (the old three too) keeps its count; 'ranged' marks a setup saved by 1.4.0+
    final keep = mode == 'classic' ? counts : mafiaRange(mode, ns.length, rules) != null ? Counts(counts.mafia, 1, detective) : Counts(mafia, 1, detective);
    final saved = {'mafia': keep.mafia, 'detective': keep.detective, 'rules': rules.toJson(), 'mode': mode, 'bodyguard': bodyguard, 'ranged': true};
    if (_acc != null) {
      _acc!.saveNames(roster).catchError((_) {}); // offline: the next deal saves them
      _acc!.saveSetup(saved).catchError((_) {});
    } else {
      p.roster = roster;
    }
    p.setup = saved;
    final r = OfflineGame.start(p, widget.audio, Setup(ns, counts, rules, mode, bodyguard));
    if (r.game == null) return;
    widget.onDealt != null ? widget.onDealt!(r.game!) : Navigator.of(context).pop(r.game);
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context), ns = _names(l), v = validateSetup(ns, Counts(mafia, 1, detective), mode, bodyguard, rules), err = _error(l, v);
    final inList = ns.map(nameKey).toSet(), chips = _roster.where((r) => !inList.contains(nameKey(r))).toList();
    return Scaffold(
      appBar: AppBar(title: Text(l.newGame, style: head.copyWith(fontSize: 20))),
      body: Stage(center: false, bottom: [
        if (err != null) Text(err, key: const Key('setupError'), textAlign: TextAlign.center, style: TextStyle(color: C.red2)),
        Btn(l.deal, key: const Key('deal'), icon: Icons.style_outlined, onTap: err == null ? () => _deal(l, v.counts) : null),
      ], children: [
        Sec(
          title: '${l.players} · ${names.length}',
          // [look] "+ Add" at the title's end, gold, as the old app
          action: TextButton(key: const Key('addPlayer'), onPressed: names.length >= maxPlayers ? null : () => setState(() => names.add(TextEditingController())),
              child: Text(l.addPlayer, style: TextStyle(color: C.gold, fontWeight: FontWeight.w700, fontSize: 15))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var i = 0; i < names.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  NumBox(i + 1, size: 34),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      key: Key('name$i'), controller: names[i], maxLength: maxName, onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(hintText: l.playerN(i + 1), counterText: ''),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SqBtn(Icons.close, key: Key('remove$i'), tooltip: l.remove, size: 44,
                      onTap: names.length <= 1 ? null : () => setState(() => names.removeAt(i).dispose())),
                ]),
              ),
            if (chips.isNotEmpty) ...[
              Text(l.saved, style: TextStyle(color: C.mute, fontSize: 13)),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final c in chips)
                  ActionChip(label: Text(c), onPressed: () => setState(() {
                        final empty = names.indexWhere((x) => x.text.trim().isEmpty);
                        if (empty >= 0) { names[empty].text = c; } else if (names.length < maxPlayers) { names.add(TextEditingController(text: c)); }
                      })),
              ]),
            ],
          ]),
        ),
        // [S20] a mode with a Mafia range starts at its default (not the Classic stepper's count)
        ModePicker(players: ns.length, mode: mode, onChanged: (m) => setState(() { mode = m; mafia = mafiaRange(m, ns.length, rules)?.def ?? mafia; }),
            bodyguard: bodyguard, onBodyguard: (b) => setState(() => bodyguard = b)),
        DeckEditor(players: ns.length, counts: v.counts, mode: mode, rules: rules, onChanged: (c) => setState(() { mafia = c.mafia; detective = c.detective; })),
        RulesEditor(rules: rules, onChanged: (r) => setState(() => rules = r)),
      ]),
    );
  }
}

/// [S17] The modes: one tap picks a fixed set of roles (the offline setup and the lobby). A mode that needs more
/// players is shown but can't be picked; the best one for this many players is marked Suggested. Read-only without
/// onChanged. [1.3.1, his note] Folded to the chosen mode; "Change" opens the list (animated), a pick folds it again.
class ModePicker extends StatefulWidget {
  const ModePicker({super.key, required this.players, required this.mode, this.onChanged, this.bodyguard = false, this.onBodyguard});
  final bool bodyguard; // [S18] the Sniper and Jester modes' optional Bodyguard
  final ValueChanged<bool>? onBodyguard;
  final int players;
  final Mode mode;
  final ValueChanged<Mode>? onChanged;
  @override
  State<ModePicker> createState() => _ModePickerState();
}

class _ModePickerState extends State<ModePicker> {
  bool open = false;

  @override
  Widget build(BuildContext context) {
    final l = L.of(context), w = widget, best = suggestedMode(w.players);
    Widget tile(Mode m, {bool head = false}) {
      final on = m == w.mode, can = w.players >= modeMin[m]!, c = modeColor(m);
      return Padding(padding: const EdgeInsets.only(bottom: 8), child: Semantics(selected: on, button: true, enabled: can, child: InkWell(
        key: Key('mode_$m'),
        borderRadius: BorderRadius.circular(C.p.radius),
        // the folded card opens the list; in the list a tap picks the mode (and folds it)
        onTap: head ? () => setState(() => open = !open)
            : w.onChanged != null && can && !on ? () { w.onChanged!(m); setState(() => open = false); } : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(color: on ? c.withValues(alpha: .10) : null, border: Border.all(color: on ? c : C.line, width: on ? 2 : 1),
              borderRadius: BorderRadius.circular(C.p.radius)),
          child: Row(children: [
            Container(width: 40, height: 40, alignment: Alignment.center,
                decoration: BoxDecoration(color: (can ? c : C.dim).withValues(alpha: .14), borderRadius: BorderRadius.circular(C.neon ? 10 : 2)),
                child: Icon(modeIcon(m), color: can ? c : C.dim, size: 22)),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(modeName(l, m), style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17, color: can ? (on ? c : C.text) : C.dim)),
              Text(modeLine(l, m), style: TextStyle(color: can ? C.mute : C.dim, fontSize: 13, height: 1.35)),
            ])),
            const SizedBox(width: 8),
            if (head) Row(mainAxisSize: MainAxisSize.min, children: [
              Text(open ? l.modesHide : l.modesChange, style: TextStyle(color: C.gold, fontWeight: FontWeight.w700, fontSize: 13)),
              AnimatedRotation(turns: open ? .5 : 0, duration: const Duration(milliseconds: 220), child: Icon(Icons.expand_more, color: C.gold)),
            ])
            else if (!can) Text(l.modeFrom(modeMin[m]!), key: Key('modeFrom_$m'), style: TextStyle(color: C.dim, fontSize: 12))
            else if (m == best && w.players >= minPlayers) Container(key: Key('suggested_$m'), padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(border: Border.all(color: C.gold), borderRadius: BorderRadius.circular(C.neon ? 10 : 2)),
                child: Text(l.suggested, style: TextStyle(color: C.gold, fontSize: 12, fontWeight: FontWeight.w700))),
          ]),
        ),
      )));
    }
    return Sec(title: l.mode, action: Text(l.modesAll(modes.length), style: TextStyle(color: C.dim, fontSize: 12)), child: Column(children: [
      // folded: the chosen mode alone; open: every mode, the chosen one marked
      if (!open) tile(w.mode, head: true),
      AnimatedSize(duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic, alignment: Alignment.topCenter,
          child: open ? Column(key: const Key('modesList'), children: [
            Align(alignment: AlignmentDirectional.centerEnd, child: TextButton.icon(key: const Key('modesToggle'), onPressed: () => setState(() => open = false),
                icon: Icon(Icons.expand_less, color: C.gold), label: Text(l.modesHide, style: TextStyle(color: C.gold, fontWeight: FontWeight.w700)))),
            for (final m in modes) tile(m),
          ]) : const SizedBox(width: double.infinity)),
      // [S18, his ruling] the Sniper and Jester modes may add the Bodyguard: the switch sits under the chosen mode
      if (bodyguardOptional(w.mode))
        Padding(padding: const EdgeInsetsDirectional.only(start: 12, bottom: 8), child: SwitchListTile(key: const Key('withBodyguard'),
            contentPadding: EdgeInsets.zero, value: w.bodyguard, onChanged: w.onBodyguard, activeThumbColor: C.red2,
            secondary: Icon(roleIcon(Role.bodyguard), color: roleColor(Role.bodyguard)),
            title: Text(l.withBodyguard, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(l.withBodyguardD, style: TextStyle(color: C.mute, fontSize: 13)))),
    ]));
  }
}

/// The roles: Mafia and Detective +/- inside the engine's limits for this many players (the offline setup and the
/// online lobby). Read-only without onChanged, and for the fixed modes (their deck comes from the player count).
/// [S20, §8] Avenger and Shadows: the Mafia count inside the mode's range (the rules' lean can narrow it), said in words.
class DeckEditor extends StatelessWidget {
  const DeckEditor({super.key, required this.players, required this.counts, this.onChanged, this.mode = 'classic', this.rules, this.oldAll = false});
  final int players;
  final bool oldAll; // [S23, Quin Q1] a lobby whose All deals the old deck (its setup came from a phone before 1.6.0)
  final Counts counts;
  final Mode mode;
  final Rules? rules;
  final ValueChanged<Counts>? onChanged;

  @override
  Widget build(BuildContext context) {
    final l = L.of(context), n = players, m = counts.mafia, d = counts.detective, classic = mode == 'classic', on = classic ? onChanged : null;
    final range = mafiaRange(mode, n, rules, false, oldAll), base = mafiaRange(mode, n, null, false, oldAll), pickM = range != null && range.min < range.max ? onChanged : null;
    final lean0 = lean(rules);
    void set(int mm, int dd) => on?.call(Counts(mm, 1, dd));
    final note = range != null && base != null && base.min < base.max && range.min == range.max
        ? (lean0 >= 2 ? l.leanMafia(base.max) : l.leanTown(base.min))
        : range != null && range.min < range.max ? l.mafiaChoice(range.min, range.max)
        : lean0 >= 2 ? l.leanFavMafia : lean0 <= -2 ? l.leanFavTown : null;
    return Sec(
      title: l.deck,
      child: Column(children: [
        _count(l.mafia, [l.dMafia, m > 1 ? l.oneSheikh : l.sheikh, if (hasFramer(mode, n, !oldAll)) l.oneFramer, if (hasSilencer(mode, n, !oldAll)) l.oneSilencer].join(' · '), Role.mafia, m,
            on != null && m > 1 ? () => set(m - 1, m - 1 < 2 ? 0 : d) : pickM != null && m > range!.min ? () => pickM(Counts(m - 1, 1, d)) : null,
            on != null && deckOk(n, m + 1, d) ? () => set(m + 1, d) : pickM != null && m < range!.max ? () => pickM(Counts(m + 1, 1, d)) : null,
            steppers: classic || pickM != null),
        _count(l.doctor, '${l.dDoctor} · ${l.docOne}', Role.doctor, 1, null, null),
        _count(l.detective, m < 2 ? '${l.dDetective} · ${l.detNeed2}' : l.dDetective, Role.detective, d,
            on != null && d > 0 ? () => set(m, 0) : null, on != null && d == 0 && m >= 2 && deckOk(n, m, 1) ? () => set(m, 1) : null, steppers: classic),
        if (counts.sniper > 0) _count(l.sniper, l.dSniper, Role.sniper, counts.sniper, null, null),
        if (counts.jester > 0) _count(l.jester, l.dJester, Role.jester, counts.jester, null, null),
        if (counts.bodyguard > 0) _count(l.bodyguard, l.dBodyguard, Role.bodyguard, counts.bodyguard, null, null),
        if (counts.hunter > 0) _count(l.hunter, l.dHunter, Role.hunter, counts.hunter, null, null),
        if (counts.mayor > 0) _count(l.mayor, l.dMayor, Role.mayor, counts.mayor, null, null),
        if (counts.watcher > 0) _count(l.watcher, l.dWatcher, Role.watcher, counts.watcher, null, null),
        if (counts.killer > 0) _count(l.killer, l.dKiller, Role.killer, counts.killer, null, null),
        if (counts.cupid > 0) _count(l.cupid, l.dCupid, Role.cupid, counts.cupid, null, null),
        _count(l.citizen, l.dCitizen, Role.citizen,
            (n - m - 1 - d - counts.sniper - counts.jester - counts.bodyguard - counts.hunter - counts.mayor - counts.watcher - counts.killer - counts.cupid).clamp(0, 99), null, null),
        if (note != null) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(note, key: const Key('mafiaNote'), style: TextStyle(color: C.gold, fontSize: 13))),
        if (!classic) Text(l.modeFixed, key: const Key('modeFixed'), style: TextStyle(color: C.dim, fontSize: 12))
        else if (n >= minPlayers) Text(l.recM(recMafia(n)), style: TextStyle(color: C.dim, fontSize: 12)),
      ]),
    );
  }

  // [look] each role in its own bordered card: a tinted icon box, the name in its colour, − n + in squares
  Widget _count(String name, String desc, Role r, int n, VoidCallback? minus, VoidCallback? plus, {bool steppers = true}) => Container(
        margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(border: Border.all(color: C.line), borderRadius: BorderRadius.circular(C.p.radius)),
        child: Row(children: [
          Container(width: 44, height: 44, alignment: Alignment.center,
              decoration: BoxDecoration(color: roleColor(r).withValues(alpha: .14), borderRadius: BorderRadius.circular(C.neon ? 10 : 2)),
              child: Icon(roleIcon(r), color: roleColor(r), size: 22)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17, color: roleColor(r))),
            Text(desc, style: TextStyle(color: C.mute, fontSize: 13, height: 1.35)),
          ])),
          if (steppers && (r == Role.mafia || r == Role.detective)) SqBtn(Icons.remove, key: Key('minus_${r.name}'), onTap: minus, size: 36),
          SizedBox(width: 32, child: Text('$n', key: Key('count_${r.name}'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700))),
          if (steppers && (r == Role.mafia || r == Role.detective)) SqBtn(Icons.add, key: Key('plus_${r.name}'), onTap: plus, size: 36),
        ]),
      );
}

