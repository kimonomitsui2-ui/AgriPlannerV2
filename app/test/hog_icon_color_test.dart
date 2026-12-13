// Purpose: Regression tests for HogIcon renders pink pig, not theme/launcher green.
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:agri_planner/core/constants.dart';
import 'package:agri_planner/widgets/hog_icon.dart';

Future<Uint8List> _renderHogPixels(WidgetTester tester) async {
  await tester.pumpWidget(
    const MaterialApp(
      home: Scaffold(body: Center(child: HogIcon(size: 128))),
    ),
  );
  await tester.pump();

  final paintFinder = find.descendant(
    of: find.byType(HogIcon),
    matching: find.byType(CustomPaint),
  );
  expect(paintFinder, findsOneWidget);
  final customPaint = tester.widget<CustomPaint>(paintFinder);
  final painter = customPaint.painter;
  expect(painter, isNotNull);

  final byteData = await tester.runAsync(() async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    painter!.paint(canvas, const Size(128, 128));
    final image = await recorder.endRecording().toImage(128, 128);
    return image.toByteData(format: ui.ImageByteFormat.rawRgba);
  });
  expect(byteData, isNotNull);
  return byteData!.buffer.asUint8List();
}

bool _containsRgb(Uint8List pixels, int r, int g, int b) {
  for (var i = 0; i + 3 < pixels.length; i += 4) {
    if (pixels[i] == r && pixels[i + 1] == g && pixels[i + 2] == b) {
      return true;
    }
  }
  return false;
}

void main() {
  testWidgets('HogIcon renders pink pig, not theme/launcher green', (
    tester,
  ) async {
    expect(kPinkHogColor, const Color(0xFFF48FB1));
    expect(kPinkHogColor, isNot(kSeedColor));
    expect(kPinkHogSnout, const Color(0xFFFFF0F5));
    expect(kHogDark, const Color(0xFF3E2723));

    final pixels = await _renderHogPixels(tester);
    expect(_containsRgb(pixels, 0xF4, 0x8F, 0xB1), isTrue);
    expect(_containsRgb(pixels, 0xFF, 0xF0, 0xF5), isTrue);
    expect(_containsRgb(pixels, 0x3E, 0x27, 0x23), isTrue);
    expect(
      _containsRgb(pixels, 0x2E, 0x7D, 0x32),
      isFalse,
      reason: 'app green kSeedColor must not paint HogIcon',
    );
    expect(_containsRgb(pixels, 0x4C, 0xAF, 0x50), isFalse);
  });
}
