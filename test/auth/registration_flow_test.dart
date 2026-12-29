import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hisuesl/features/auth/screens/complete_registration_screen.dart';
import 'package:hisuesl/features/auth/screens/onboarding_screen.dart';
import 'package:hisuesl/features/auth/screens/otp_screen.dart';
import 'package:hisuesl/features/auth/screens/register_screen.dart';
import 'package:hisuesl/features/auth/services/auth_service.dart';
import 'package:hisuesl/features/auth/services/otp_service.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets(
    '3-step registration flow works end-to-end without overflow at 360x720',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final fakeFirestore = FakeFirebaseFirestore();
      final mockAuth = MockFirebaseAuth();
      final authService = AuthService(
        auth: mockAuth,
        firestore: fakeFirestore,
      );

      String? sentEmail;
      String? verifiedEmail;
      String? verifiedCode;

      await tester.pumpWidget(
        MaterialApp(
          home: RegisterScreen(
            sendOtpFn: (email) async {
              sentEmail = email;
              return const OtpResult(
                success: true,
                message: 'Mã OTP đã được gửi tới email của bạn.',
                resendCooldown: 60,
              );
            },
            verifyOtpFn: (email, code) async {
              verifiedEmail = email;
              verifiedCode = code;
              if (code == '123456') {
                return const OtpResult(
                  success: true,
                  message: 'Xác thực OTP thành công.',
                );
              }
              return const OtpResult(
                success: false,
                message: 'Mã OTP không chính xác.',
              );
            },
            authService: authService,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Step 1: Only email field is shown (no Name or Password yet)
      expect(find.text('EMAIL'), findsOneWidget);
      expect(find.text('TÊN HIỂN THỊ'), findsNothing);
      expect(find.text('MẬT KHẨU'), findsNothing);

      // Rejects invalid email
      await tester.enterText(find.byType(TextField), 'not-an-email');
      await tester.tap(find.text('TIẾP TỤC'));
      await tester.pump();
      expect(sentEmail, isNull);
      expect(find.byType(OtpScreen), findsNothing);

      // Accepts valid email -> Step 2 (OTP)
      await tester.enterText(find.byType(TextField), 'Genos2911@gmail.com');
      await tester.tap(find.text('TIẾP TỤC'));
      await tester.pumpAndSettle();

      expect(sentEmail, 'genos2911@gmail.com');
      expect(find.byType(OtpScreen), findsOneWidget);
      expect(find.text('genos2911@gmail.com'), findsOneWidget);

      // Clear SnackBar so it doesn't intercept taps on short 720px viewport
      ScaffoldMessenger.of(tester.element(find.byType(OtpScreen)))
          .clearSnackBars();
      await tester.pumpAndSettle();

      // Step 2: Rejects non-6-digit OTP
      await tester.enterText(find.byType(TextField), '123');
      await tester.ensureVisible(find.text('XÁC NHẬN OTP'));
      await tester.tap(find.text('XÁC NHẬN OTP'));
      await tester.pump();
      expect(verifiedCode, isNull);
      expect(find.byType(CompleteRegistrationScreen), findsNothing);

      ScaffoldMessenger.of(tester.element(find.byType(OtpScreen)))
          .clearSnackBars();
      await tester.pumpAndSettle();

      // Step 2: Rejects wrong 6-digit OTP
      await tester.enterText(find.byType(TextField), '999999');
      await tester.ensureVisible(find.text('XÁC NHẬN OTP'));
      await tester.tap(find.text('XÁC NHẬN OTP'));
      await tester.pumpAndSettle();
      expect(verifiedCode, '999999');
      expect(find.byType(CompleteRegistrationScreen), findsNothing);

      ScaffoldMessenger.of(tester.element(find.byType(OtpScreen)))
          .clearSnackBars();
      await tester.pumpAndSettle();

      // Step 2: Valid OTP -> Step 3 (Name + Password + Confirm Password)
      await tester.enterText(find.byType(TextField), '123456');
      await tester.ensureVisible(find.text('XÁC NHẬN OTP'));
      await tester.tap(find.text('XÁC NHẬN OTP'));
      await tester.pumpAndSettle();

      expect(verifiedEmail, 'genos2911@gmail.com');
      expect(find.byType(CompleteRegistrationScreen), findsOneWidget);
      expect(find.text('TÊN HIỂN THỊ'), findsOneWidget);
      expect(find.text('MẬT KHẨU'), findsOneWidget);
      expect(find.text('NHẬP LẠI MẬT KHẨU'), findsOneWidget);

      ScaffoldMessenger.of(
        tester.element(find.byType(CompleteRegistrationScreen)),
      ).clearSnackBars();
      await tester.pumpAndSettle();

      // Step 3: Validation checks (mismatch password)
      final step3Fields = find.byType(TextField);
      expect(step3Fields, findsNWidgets(3));

      await tester.enterText(step3Fields.at(0), 'HisuLee');
      await tester.enterText(step3Fields.at(1), 'secret123');
      await tester.enterText(step3Fields.at(2), 'different');
      await tester.ensureVisible(find.text('HOÀN TẤT ĐĂNG KÝ'));
      await tester.tap(find.text('HOÀN TẤT ĐĂNG KÝ'));
      await tester.pump();
      expect(find.byType(OnboardingScreen), findsNothing);

      ScaffoldMessenger.of(
        tester.element(find.byType(CompleteRegistrationScreen)),
      ).clearSnackBars();
      await tester.pumpAndSettle();

      // Step 3: Valid name + matching passwords -> creates account & navigates to OnboardingScreen
      await tester.enterText(step3Fields.at(2), 'secret123');
      await tester.ensureVisible(find.text('HOÀN TẤT ĐĂNG KÝ'));
      await tester.tap(find.text('HOÀN TẤT ĐĂNG KÝ'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pumpAndSettle();

      expect(find.byType(OnboardingScreen), findsOneWidget);

      final uid = mockAuth.currentUser?.uid;
      expect(uid, isNotNull);
      final userSnap = await fakeFirestore.collection('users').doc(uid).get();
      expect(userSnap.exists, isTrue);
      expect(userSnap.data()?['name'], 'HisuLee');
      expect(userSnap.data()?['email'], 'genos2911@gmail.com');
      expect(userSnap.data()?['hearts'], 5);
    },
  );
}
