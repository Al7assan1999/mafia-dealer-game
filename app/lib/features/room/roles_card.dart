import 'package:flutter/material.dart';
import 'package:mafia_engine/mafia_engine.dart';
import 'package:mafia_dealer/core/ui.dart';
import 'package:mafia_dealer/l10n/app_localizations.dart';

/// 1.7.2 (a tester's request): who was who, for a player who is out. As the role card: hidden until pressed and held,
/// hidden again on release or when the app goes to the background, and "Got it" waits for one look. So the list is
/// always one tap away, and never on show for the phone next to it.
class RolesCard extends StatefulWidget {
  const RolesCard({super.key, required this.names, required this.roles, required this.onDone});
  final List<String> names;
  final List<Role?> roles; // a role this app doesn't know is null (and not listed)
  final VoidCallback onDone;
  @override
  State<RolesCard> createState() => _RolesCardState();
}

class _RolesCardState extends State<RolesCard> with WidgetsBindingObserver {
  bool show = false, seen = false;

  @override
  void initState() { super.initState(); WidgetsBinding.instance.addObserver(this); }
  @override
  void dispose() { WidgetsBinding.instance.removeObserver(this); super.dispose(); }
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) { if (s != AppLifecycleState.resumed && show) setState(() => show = false); }

  void _hold(bool on) => setState(() { show = on; if (on) seen = true; });

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    return Stage(card: true, bottom: [
      Btn(l.gotIt, key: const Key('rolesGotIt'), ghost: true, onTap: seen && !show ? widget.onDone : null),
    ], children: [
      Text(l.roles.toUpperCase(), textAlign: TextAlign.center, style: capStyle.copyWith(fontSize: 14)),
      const SizedBox(height: 16),
      Semantics(button: true, label: l.holdHint, onLongPress: () => _hold(!show), child: Listener(
        key: const Key('rolesCard'),
        onPointerDown: (_) => _hold(true),
        onPointerUp: (_) => _hold(false),
        onPointerCancel: (_) => _hold(false),
        child: Container(
          constraints: const BoxConstraints(minHeight: 180),
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: show ? C.card2 : Color.lerp(C.bg, C.card, .5), border: Border.all(color: C.line2), borderRadius: BorderRadius.circular(C.neon ? 18 : 3)),
          child: show
              ? Column(key: const Key('rolesList'), children: [
                  for (var i = 0; i < widget.names.length; i++)
                    if (widget.roles[i] case final r?)
                      Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Row(children: [
                        Expanded(child: Text(widget.names[i])),
                        Text(roleName(l, r), style: TextStyle(color: roleColor(r))),
                      ])),
                ])
              : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const SizedBox(height: 30),
                  Icon(Icons.visibility_outlined, size: 40, color: C.mute),
                  const SizedBox(height: 12),
                  Text(l.holdHint, textAlign: TextAlign.center, style: TextStyle(color: C.mute, fontSize: 16, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 30),
                ]),
        ),
      )),
    ]);
  }
}
