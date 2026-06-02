import 'package:flutter_test/flutter_test.dart';
import 'package:safercity/main.dart';

void main() {
  testWidgets('App launches and shows welcome screen', (WidgetTester tester) async {
    await tester.pumpWidget(const SaferCityApp());
    await tester.pump();

    expect(find.text('SAFER'), findsOneWidget);
    expect(find.text('Get Started'), findsOneWidget);
  });
}
