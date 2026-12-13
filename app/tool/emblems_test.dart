// [S29] AC4's review picture: the five tier emblems at 96 dp, noir (top) and neon (bottom), into docs/qa/s29/emblems.png.
// Not part of the normal test run (no assertions, just a picture for Ben). Run:
//   flutter test tool/emblems_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mafia_dealer/core/ui.dart';
import 'package:mafia_dealer/features/stats/stats_common.dart';

void main() {
  testWidgets('draw the emblems', (t) async {
    addTearDown(() => C.p = noirPalette);
    final images = <ui.Image>[];
    for (final p in [noirPalette, neonPalette]) {
      C.p = p;
      final key = GlobalKey();
      await t.pumpWidget(Directionality(textDirection: TextDirection.ltr, child: Center(child: RepaintBoundary(key: key, child: Container(
        color: p.bg, padding: const EdgeInsets.all(24),
        child: Row(mainAxisSize: MainAxisSize.min, children: [for (final tier in ['bronze', 'silver', 'gold', 'platinum', 'master']) Padding(padding: const EdgeInsets.all(8), child: TierEmblem(tier, size: 96))]))))));
      await t.runAsync(() async => images.add(await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2)));
    }
    final png = await t.runAsync(() async {
      final rec = ui.PictureRecorder(), c = Canvas(rec);
      var y = 0.0;
      for (final i in images) { c.drawImage(i, Offset(0, y), Paint()); y += i.height; }
      final all = await rec.endRecording().toImage(images.first.width, y.toInt());
      return (await all.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
    });
    File('../docs/qa/s29/emblems.png').writeAsBytesSync(png!);
  });
}
