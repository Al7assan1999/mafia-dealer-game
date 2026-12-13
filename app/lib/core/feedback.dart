import 'dart:async';
import 'package:flutter/material.dart';
import 'package:mafia_dealer/core/api.dart';
import 'package:mafia_dealer/core/ui.dart';
import 'package:mafia_dealer/l10n/app_localizations.dart';

/// A server error as the player reads it.
String errText(L l, Object e) => switch (e is ApiError ? e.code : '') {
      'offline' => l.eOffline, 'code' => l.eCode, 'slow_down' => l.eSlow, 'handle_taken' => l.eTaken, 'bad_request' => l.eOther,
      'not_found' => l.eNoUser, 'self' => l.eSelf, 'full' => l.eFull, 'mail' => l.eMail, 'google' => l.eGoogle,
      'too_big' => l.eTooBig, 'auth' => l.eSignedOut, 'banned' => l.eBanned, 'blocked' => l.eBlocked, 'box_full' => l.fbFull, _ => l.eOther,
    };

/// [S28] the toast sits on top (the keyboard and the gesture bar covered the bottom one; the old app's was on top): under
/// the status bar and the screen's top bar, below the invite banner when it is up. 2.5 s; a tap or a swipe puts it away;
/// a new one replaces the old. [topBarH] is Home's account bar (no AppBar); the invite banner uses the same number.
const topBarH = 68.0;
final bannerKey = GlobalKey(); // [S28] the invite banner's box (its bottom edge): a toast goes below it
/// [S28] the app's navigator (appNavigatorKey is this one): a toast with no screen finds the overlay here.
final appNavigatorKey = GlobalKey<NavigatorState>();
VoidCallback? _close; // puts the toast on screen away (once)

/// [S28 Quin Q2, Q3, Q8] the app's page routes, the top one last: the toast measures the screen that is on top now, not
/// the one that called it (a toast, then Back; the minimized room's toasts as its bar goes).
final toastRoutes = _Pages();
class _Pages extends NavigatorObserver {
  final pages = <Route<dynamic>>[];
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) { if (route is PageRoute) pages.add(route); }
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => pages.remove(route);
  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => pages.remove(route);
  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final i = oldRoute == null ? -1 : pages.indexOf(oldRoute);
    if (i >= 0 && newRoute is PageRoute) { pages[i] = newRoute; } else { pages.remove(oldRoute); }
  }
}

void toast(BuildContext context, String text, {bool error = false}) => _show(context, text, error);
/// [S28] a toast with no screen to ask (the minimized room): it measures the screen on top.
void toastNav(String text, {bool error = false}) => _show(null, text, error);

/// The first Scaffold at or under [c] (a screen's own State calls toast with a context above its Scaffold).
ScaffoldState? _scaffoldIn(BuildContext? c) {
  if (c == null || !c.mounted) return null;
  if (c is StatefulElement && c.state is ScaffoldState) return c.state as ScaffoldState;
  ScaffoldState? r;
  void v(Element e) { if (r != null) return; if (e is StatefulElement && e.state is ScaffoldState) { r = e.state as ScaffoldState; return; } e.visitChildren(v); }
  (c as Element).visitChildren(v);
  return r;
}

/// Where the toast's top goes, in the overlay: under the top screen's app bar (the status bar and its tabs included,
/// Quin Q3), under Home's account bar, and under the invite banner when it is up.
double _topIn(OverlayState o, BuildContext? caller) {
  final page = toastRoutes.pages.lastOrNull;
  final s = _scaffoldIn(page is ModalRoute ? page.subtreeContext : null)
      ?? (caller != null && caller.mounted ? Scaffold.maybeOf(caller) ?? _scaffoldIn(caller) : null);
  final pad = MediaQuery.viewPaddingOf(s?.context ?? o.context).top;
  var top = s == null ? pad + kToolbarHeight : s.hasAppBar ? (s.appBarMaxHeight ?? pad + kToolbarHeight) : pad + topBarH;
  final rb = bannerKey.currentContext?.findRenderObject(), ob = o.context.findRenderObject();
  if (rb is RenderBox && rb.attached && rb.hasSize && ob is RenderBox && ob.hasSize) { // [Quin Q14] in the overlay's own frame
    final b = ob.globalToLocal(rb.localToGlobal(Offset(0, rb.size.height))).dy;
    if (b > top) top = b;
  }
  return top;
}

void _show(BuildContext? context, String text, bool error) {
  final ctx = context != null && context.mounted ? context : null;
  final o = appNavigatorKey.currentState?.overlay ?? (ctx == null ? null : Overlay.maybeOf(ctx, rootOverlay: true));
  if (o == null) return;
  _close?.call();
  late final OverlayEntry e;
  var gone = false;
  void done() { if (gone) return; gone = true; if (identical(_close, done)) _close = null; e..remove()..dispose(); }
  final first = _topIn(o, ctx);
  e = OverlayEntry(builder: (_) => _Toast(text: text, error: error, first: first, top: () => _topIn(o, ctx), onDone: done));
  _close = done;
  o.insert(e);
}

class _Toast extends StatefulWidget {
  const _Toast({required this.text, required this.error, required this.first, required this.top, required this.onDone});
  final String text; final bool error; final double first; final double Function() top; final VoidCallback onDone;
  @override
  State<_Toast> createState() => _ToastState();
}

class _ToastState extends State<_Toast> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 200))..forward();
  Timer? _t, _m;
  late double _top = widget.first;
  @override
  void initState() {
    super.initState();
    _t = Timer(const Duration(milliseconds: 2500), () { if (mounted) _c.reverse().whenComplete(widget.onDone); });
    // ponytail: re-measures 10 times a second while it's up (2.5 s): follows Back, the room bar and the banner coming or going
    _m = Timer.periodic(const Duration(milliseconds: 100), (_) { final t = widget.top(); if (mounted && t != _top) setState(() => _top = t); });
  }
  @override
  void dispose() { _t?.cancel(); _m?.cancel(); _c.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => Positioned(top: _top, left: 10, right: 10, child: Semantics(container: true, liveRegion: true, child: SlideTransition( // [Quin Q7] TalkBack reads it
        position: Tween(begin: const Offset(0, -1), end: Offset.zero).animate(CurvedAnimation(parent: _c, curve: Curves.easeOut)),
        child: FadeTransition(opacity: _c, child: Dismissible(
          key: UniqueKey(), direction: DismissDirection.up, onDismissed: (_) => widget.onDone(), child: Dismissible(
          key: UniqueKey(), direction: DismissDirection.horizontal, onDismissed: (_) => widget.onDone(), child: Material(
          key: const Key('toast'), color: C.card2, elevation: 6, borderRadius: BorderRadius.circular(C.neon ? 16 : 6),
          child: InkWell(onTap: widget.onDone, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14), child: Row(children: [
            Icon(widget.error ? Icons.error_outline : Icons.check_circle_outline, color: widget.error ? C.red2 : C.green, size: 20),
            const SizedBox(width: 10),
            Expanded(child: Text(widget.text, style: TextStyle(color: C.text, fontSize: 14))),
          ]))),
        )))))));
}
/// [1.1.1 hotfix] a username someone else has: an alert, not a toast that's gone before it's read. True when shown.
bool takenAlert(BuildContext context, Object e, String handle) {
  if (e is! ApiError || e.code != 'handle_taken') return false;
  final l = L.of(context);
  showDialog<void>(context: context, builder: (c) => AlertDialog(
        key: const Key('handleTaken'),
        title: Text(l.eTaken, style: head.copyWith(fontSize: 20)),
        content: Text(l.eTakenD(handle.replaceFirst('@', '')), style: TextStyle(color: C.mute)),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: Text(l.ok, style: TextStyle(color: C.red2, fontWeight: FontWeight.w700)))],
      ));
  return true;
}

/// A failure: the same message bar with the red mark.
void toastErr(BuildContext context, String text) => toast(context, text, error: true);

final handleRx = RegExp(r'^@?[A-Za-z0-9_.]{3,20}$');
