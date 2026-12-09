import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hisuesl/core/constants/app_colors.dart';
import 'package:hisuesl/core/models/cefr_level.dart';
import 'package:hisuesl/core/theme/app_theme.dart';
import 'package:hisuesl/features/auth/screens/login_screen.dart';
import 'package:hisuesl/features/auth/screens/onboarding_screen.dart';

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('AppTheme.light exposes HisuESL colors and crisp white dialogs',
      (tester) async {
    final theme = AppTheme.light;
    expect(theme.useMaterial3, isTrue);
    expect(theme.colorScheme.primary, AppColors.primary);
    expect(theme.dialogTheme.backgroundColor, Colors.white);
    expect(theme.dialogTheme.surfaceTintColor, Colors.transparent);
  });

  testWidgets('LoginScreen renders core auth controls under AppTheme.light',
      (tester) async {
    tester.view.physicalSize = const Size(420, 880);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const LoginScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Đăng nhập'), findsOneWidget);
    expect(find.text('Chào mừng trở lại!'), findsOneWidget);
    expect(find.text('Quên mật khẩu?'), findsOneWidget);
    expect(find.text('Đăng ký ngay'), findsOneWidget);
  });

  testWidgets('OnboardingScreen renders all 4 CEFR levels with descriptions',
      (tester) async {
    tester.view.physicalSize = const Size(420, 920);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const OnboardingScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Chọn trình độ'), findsOneWidget);

    for (final code in CefrLevel.codes) {
      final labelFinder = find.text(CefrLevel.labels[code]!);
      await tester.scrollUntilVisible(labelFinder, 160);
      expect(find.text(code), findsOneWidget);
      expect(labelFinder, findsOneWidget);
    }

    await tester.tap(find.text('Trung cấp (B1)'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check), findsOneWidget);
  });
}
