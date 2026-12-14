
import 'package:flutter_test/flutter_test.dart';
import 'package:intentos/main.dart';

void main() {
  testWidgets('IntentOS app loads successfully', (tester) async {
    await tester.pumpWidget(const IntentOSApp());

    expect(find.byType(IntentOSApp), findsOneWidget);
  });
}
