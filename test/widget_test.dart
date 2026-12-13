import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingotone_mobile/app.dart';

void main() {
  testWidgets('LingoToneApp boots with ProviderScope and GoRouter splash', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(child: LingoToneApp(autoRestoreSession: false)),
    );
    await tester.pump();

    expect(find.textContaining('LingoTone AI'), findsOneWidget);
  });
}
