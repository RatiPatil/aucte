import 'package:aucte/core/services/shared_preferences_service.dart';
import 'package:aucte/core/theme/app_theme.dart';
import 'package:aucte/features/authentication/screens/login_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final size in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets('Login validates email and fits at ${size.width}px', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      await SharedPreferencesService.instance.initialize();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        MaterialApp(theme: AppTheme.light, home: const LoginScreen()),
      );
      await tester.pumpAndSettle();

      final signIn = find.widgetWithText(FilledButton, 'Sign in');
      await tester.ensureVisible(signIn);
      await tester.tap(signIn);
      await tester.pumpAndSettle();
      expect(find.text('Enter a valid email address.'), findsOneWidget);
      final password = find.byType(EditableText).last;
      expect(tester.widget<EditableText>(password).obscureText, isTrue);
      final toggle = find.byTooltip('Show password');
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(tester.widget<EditableText>(password).obscureText, isFalse);
      expect(tester.takeException(), isNull);
    });
  }
}
