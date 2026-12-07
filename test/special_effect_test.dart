import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cardminder/widgets/special_effect.dart';

void main() {
  testWidgets('clown stays on screen after rotating to landscape',
      (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Stack(
          children: [SpecialEffectOverlay(onDismiss: () {})],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));

    final clown = find.text('🤡');
    final gesture = await tester.startGesture(tester.getCenter(clown));
    for (var i = 0; i < 20; i++) {
      await gesture.moveBy(const Offset(0, 30));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await gesture.up();
    await tester.pump(const Duration(seconds: 1));
    expect(tester.getCenter(clown).dy, greaterThan(700));

    tester.view.physicalSize = const Size(800, 400);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final center = tester.getCenter(clown);
    expect(center.dy, lessThan(400));
    expect(center.dx, lessThan(800));

    // Let the speech bubble reset timer finish before the test ends.
    await tester.pump(const Duration(seconds: 5));
  });
}
