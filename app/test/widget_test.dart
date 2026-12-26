import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/main.dart';

void main() {
  testWidgets('MoneyManagerApp renders dashboard', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: MoneyManagerApp()));
    await tester.pumpAndSettle();

    expect(find.text('Dashboard'), findsWidgets);
  });
}
