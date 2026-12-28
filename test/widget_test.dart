import 'package:diacare/auth/login.dart';
import 'package:diacare/main.dart';
import 'package:diacare/services/token_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() {
    TokenStorage.instance.enableMemoryFallbackForTesting();
  });

  testWidgets('App launches Splashscreen and navigates cleanly to DiaCare Login',
      (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: MyApp()));
    expect(find.text('DiaCare'), findsOneWidget);

    // Advance past the Splashscreen 1200ms display duration
    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pumpAndSettle();

    expect(find.byType(Login), findsOneWidget);
    expect(find.text('DiaCare'), findsOneWidget);
    expect(find.text('Sign In'), findsOneWidget);
  });
}
