import 'package:flutter_test/flutter_test.dart';

import 'package:lingotone_mobile/app.dart';

void main() {
  testWidgets('LingoToneApp Phase 0 smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const LingoToneApp());

    expect(find.text('LingoTone AI Mobile'), findsOneWidget);
    expect(find.textContaining('Phase 0'), findsOneWidget);
  });
}
