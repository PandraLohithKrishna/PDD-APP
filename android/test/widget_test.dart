// This is a basic Flutter widget test for BorderPass.

import 'package:flutter_test/flutter_test.dart';
import 'package:bpass/main.dart';

void main() {
  testWidgets('BPassApp initial render test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const BPassApp());

    // Verify that the title 'BorderPass' is rendered.
    expect(find.text('BorderPass'), findsOneWidget);
    expect(find.text('Unified Transit Clearance'), findsOneWidget);
  });
}
