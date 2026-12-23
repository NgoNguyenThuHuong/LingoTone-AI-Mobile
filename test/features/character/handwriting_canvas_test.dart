import 'package:flutter_test/flutter_test.dart';
import 'package:lingotone_mobile/config/theme/app_theme.dart';
import 'package:lingotone_mobile/features/character/presentation/widgets/handwriting_canvas.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('HandwritingCanvas Widget Tests (ISS-12)', () {
    testWidgets(
      'captures smooth touch strokes, supports undo/clear, and toggles guide without overflow',
      (tester) async {
        final controller = HandwritingCanvasController();
        addTearDown(controller.dispose);
        final reportedCounts = <int>[];
        var showGuide = true;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: StatefulBuilder(
              builder: (context, setState) {
                return Scaffold(
                  body: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 260,
                          height: 260,
                          child: HandwritingCanvas(
                            controller: controller,
                            guideCharacter: '永',
                            showGuide: showGuide,
                            onStrokeCountChanged: reportedCounts.add,
                          ),
                        ),
                        TextButton(
                          onPressed: () =>
                              setState(() => showGuide = !showGuide),
                          child: const Text('Toggle Guide'),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        );

        final canvasFinder = find.byType(HandwritingCanvas);
        expect(controller.strokeCount, 0);

        // Stroke 1: horizontal drag
        await tester.drag(canvasFinder, const Offset(80, 0));
        await tester.pump();
        expect(controller.strokeCount, 1);
        expect(controller.strokes.first.length, greaterThanOrEqualTo(2));

        // Stroke 2: vertical drag
        await tester.drag(canvasFinder, const Offset(0, 80));
        await tester.pump();
        expect(controller.strokeCount, 2);

        // Undo removes latest stroke
        controller.undo();
        await tester.pump();
        expect(controller.strokeCount, 1);

        // Clear removes remaining strokes
        controller.clear();
        await tester.pump();
        expect(controller.strokeCount, 0);
        expect(controller.hasStrokes, isFalse);

        // Toggle guide watermark off cleanly
        await tester.tap(find.text('Toggle Guide'));
        await tester.pump();

        expect(reportedCounts, [1, 2, 1, 0]);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
