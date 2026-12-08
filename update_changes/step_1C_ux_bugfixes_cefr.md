# Nhật ký cập nhật — Bước 1C: Sửa lỗi chức năng & Hoàn thiện UX Cấp độ 1

- **Ngày thực hiện:** 2026-12-08
- **Phạm vi:** Tối ưu hiển thị IPA trong Markdown Hisubot, Onboarding mô tả CEFR + chặn kẹt trình độ, Hộp quà cuối lộ trình lên cấp CEFR + đổi trình độ ở Hồ sơ, sửa triệt để luồng Quiz hết tim + `PopScope` + chống mua lố tim, Quên mật khẩu, Thành tựu động (Transaction), Thông báo nhắc học chuẩn Android & dọn rò rỉ tài nguyên.

---

## 1. Bảng đối chiếu Trước → Sau (Before → After)

| Hạng mục | Trước Bước 1C | Sau Bước 1C |
|---|---|---|
| **Phiên âm IPA trong chat Hisubot** | Ký tự IPA (`ɪ`, `ɔ`, `ˈ`) lấy fallback ở cỡ `26px` của `Dongle`, bị cao lệch so với chữ `p, l, e, b, s` đứng cạnh | Tách riêng cụm `/.../` bằng `IpaInlineSyntax` + `IpaMarkdownBuilder` → render đồng bộ 100% `Noto Sans` cỡ `0.66x` trên cùng đường baseline như màn Quiz |
| **Onboarding chọn trình độ** | Chỉ hiện tên mức (`Cơ bản (A1)`...) không có giải thích năng lực; tắt app giữa chừng lúc `level = "Chưa chọn"` khiến vào lại app bị kẹt vĩnh viễn ở màn chính trống | Bổ sung huy hiệu `A1–B2` + mô tả Can-do chuẩn CEFR ngay dưới mỗi thẻ; `main.dart` & `LoginScreen` tự điều hướng về `OnboardingScreen` nếu chưa có trình độ hợp lệ; `LevelTopicsView` có thêm nút **Chọn trình độ ngay** |
| **Hộp quà cuối lộ trình (`_buildChestNode`)** | Widget trang trí chết, bấm vào không có tác dụng | Tương tác đầy đủ: chưa đạt 100% Quiz hiện dialog tiến độ (`X/8 chủ đề` + thanh %); đạt 100% mở rương cộng điểm thưởng (chống nhận trùng qua `claimedLevelChests` trong Transaction) và tự lên cấp `A1 → A2 → B1 → B2` (B2 chúc mừng tốt nghiệp), bảo toàn tiến độ cũ |
| **Huy hiệu trình độ ở Hồ sơ** | Chỉ là nhãn tĩnh `"Level: B1"` không bấm được | Bấm vào `"Trình độ: Trung cấp (B1) ⓘ"` mở bảng **Tham chiếu khung CEFR** (có cuộn, không tràn màn hình): giải thích chi tiết kỹ năng Nghe–Nói–Đọc–Viết, **bảng quy đổi chứng chỉ tương đương (IELTS, TOEIC, TOEFL iBT, Cambridge, VSTEP VN)** và hướng dẫn hoàn thành 100% Quiz để mở Rương lên cấp (không cho tự nhảy cấp gian lận) |
| **Luồng Quiz khi hết tim (`hearts == 0`)** | Vào Quiz lúc `0` tim rồi mua tim xong bị rơi vào màn `"Chủ đề này chưa có câu hỏi"`; mất tim cuối giữa bài làm kẹt nút `"KIỂM TRA"` vô hiệu hóa; thoát vì hết tim mất luôn dữ liệu 5 câu sai | Dialog hết tim chặn chạm ngoài & chặn nút Back (`PopScope(canPop: false)`), có 2 nút rõ ràng: **Vào shop mua tim** (mở `HeartShopSheet`, mua xong tự tải đề hoặc chuyển câu kế mượt mà; không mua thì hiện lại dialog) và **Thoát bài làm** (về thẳng `HomeScreen`, đồng thời gọi `POST /api/quiz/submit` với `forfeit: true` để lưu toàn bộ câu vừa sai vào `user_mistakes` SRS + 1 lượt `Cần ôn thêm (+0 điểm)` lên Admin mà không cộng điểm/streak) |
| **Nút Back hệ thống khi làm Quiz** | Bấm Back cứng của Android thoát thẳng làm mất tiến độ mà không hỏi | Bọc `QuizScreen` & bảng kết quả bằng `PopScope`, bấm Back gọi đúng hộp thoại xác nhận **Dừng làm bài?** |
| **Cửa hàng Tim (`HeartShopSheet` / `buyHearts`)** | Còn 4/5 tim vẫn cho bấm mua gói 5 tim (trừ trọn 4,000đ nhưng chỉ được +1 tim); khi `0/5` tim + thiếu điểm cả 3 nút mờ trơn không giải thích; gọi `showDialog` sau khi đã `Navigator.pop` bottom sheet | Chặn gói vượt quá số tim thiếu (`amount > 5 - currentHearts`) cả trên UI lẫn trong Transaction `QuizService.buyHearts`; gọn tiêu đề chống tràn ngang; bỏ banner thừa lúc đã đầy `5/5`, thêm banner ngắn gọn kèm đồng hồ đếm ngược trực tiếp cho trạng thái **Hết tim/Thiếu tim — Đủ điểm** & **Không đủ điểm** (+ nhãn `Thiếu ... điểm` trên từng gói) |
| **Quên mật khẩu** | Chưa có trên màn hình Đăng nhập | Tách thành `ForgotPasswordDialog` (`StatefulWidget`) quản lý `TextEditingController.dispose()` đúng vòng đời (hết hẳn lỗi màn đỏ `'_dependents.isEmpty'`), dùng đồng bộ font `Dongle` cho ô nhập email và gọi `AuthService().sendPasswordReset(email)` |
| **Thành tựu (`AchievementService` / `ProfileScreen`)** | Chỉ kiểm tra 1 lần duy nhất lúc mở app (`_hasCheckedAchievements`) và update rời rạc có nguy cơ cộng trùng | Tự kiểm tra động mỗi khi điểm/streak/số bài học thay đổi bằng **Firestore Transaction**, tự đồng bộ `leaderboard` và không bao giờ cộng thưởng trùng |
| **Thông báo nhắc học (`NotificationService` / `AndroidManifest.xml`)** | Thiếu `ScheduledNotificationReceiver` trong Manifest; đặt kiểu báo thức (`alarmClock` + `fullScreenIntent`) gây phiền; không có công tắc tắt nhắc học | Bổ sung `ScheduledNotificationReceiver`, chuyển sang `AndroidNotificationCategory.reminder` (`exactAllowWhileIdle` kèm fallback `inexactAllowWhileIdle`), thêm công tắc **Bật/Tắt nhắc nhở học tập** trong Hồ sơ và tự hủy lịch (`cancelAll()`) khi tắt hoặc đăng xuất |
| **Vòng đời Timer & Stream** | `HeartTimer` thiếu kiểm tra `mounted` trước `setState`; `PathView`, `ProfileScreen`, `FavoritesScreen` tạo lại stream mỗi lần `build()` | Lưu cố định stream trên `State`, bổ sung `if (!mounted)` cho `HeartTimer`, xử lý lỗi stream trong `FavoritesScreen` |

---

## 2. Danh sách file đã tạo mới & chỉnh sửa

### Tạo mới
- [lib/widgets/ipa_markdown.dart](file:///c:/MyFlutterProjects/hisuesl/lib/widgets/ipa_markdown.dart): `IpaInlineSyntax`, `IpaMarkdownBuilder`, `hisubotMarkdownExtensionSet()`.
- [lib/features/learn/services/level_progression_service.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/learn/services/level_progression_service.dart): `LevelProgressionService` (`claimChestAndLevelUp`, `switchLevel`) dùng Firestore Transaction.
- [test/learn/step1c_ux_cefr_test.dart](file:///c:/MyFlutterProjects/hisuesl/test/learn/step1c_ux_cefr_test.dart): Bộ kiểm thử đơn vị & widget cho `IpaMarkdownBuilder`, `CefrLevel`, `LevelProgressionService`, `QuizService.buyHearts` và `AchievementService`.

### Chỉnh sửa
- [pubspec.yaml](file:///c:/MyFlutterProjects/hisuesl/pubspec.yaml): Khai báo trực tiếp `markdown: ^7.2.0` (đã có sẵn `7.3.0` trong `pubspec.lock`).
- [lib/features/chatbot/screens/hisubot_screen.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/chatbot/screens/hisubot_screen.dart): Gắn `hisubotMarkdownExtensionSet()` + `IpaMarkdownBuilder` vào `MarkdownBody`.
- [lib/core/models/cefr_level.dart](file:///c:/MyFlutterProjects/hisuesl/lib/core/models/cefr_level.dart): Thêm `descriptions`, `chestBonusPoints`, `labelOf`, `nextLevel`, `bonusForChest`.
- [lib/features/auth/screens/onboarding_screen.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/auth/screens/onboarding_screen.dart): Hiển thị huy hiệu + mô tả CEFR trên từng thẻ 3D.
- [lib/main.dart](file:///c:/MyFlutterProjects/hisuesl/lib/main.dart): Chặn kẹt trạng thái chưa chọn trình độ ngay lúc khởi động.
- [lib/features/learn/widgets/level_topics_view.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/learn/widgets/level_topics_view.dart): Bổ sung nút **Chọn trình độ ngay** khi `profileLevel == null`.
- [lib/features/home/screens/home_screen.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/home/screens/home_screen.dart): Kích hoạt `_buildChestNode` + dialog tiến độ / chúc mừng lên cấp CEFR, cố định `_userStream`, truyền `currentHearts` vào `HeartShopSheet`, sửa `mounted` trong `HeartTimer`.
- [lib/features/learn/screens/quiz_screen.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/learn/screens/quiz_screen.dart): Sửa toàn bộ luồng hết tim (lúc vào & giữa bài), bọc `PopScope` cho Quiz & Result Sheet, sửa context các dialog.
- [lib/features/learn/services/quiz_service.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/learn/services/quiz_service.dart): Bổ sung kiểm tra `amount > 5 - currentHearts` trong `buyHearts`.
- [lib/features/home/widgets/heart_shop_sheet.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/home/widgets/heart_shop_sheet.dart): Hiển thị tim hiện tại `X/5`, vô hiệu hóa gói vượt mức tối đa, sửa lỗi pop context & chống bấm đúp.
- [lib/features/auth/screens/login_screen.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/auth/screens/login_screen.dart): Thêm **Quên mật khẩu?** + kiểm tra trình độ sau đăng nhập.
- [lib/features/home/services/achievement_service.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/home/services/achievement_service.dart): Nâng cấp `checkAndClaimAchievements` sang Firestore Transaction + thêm `hasPendingAchievements`.
- [lib/features/home/screens/profile_screen.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/home/screens/profile_screen.dart): Thêm bảng **Tham chiếu khung CEFR & quy đổi chứng chỉ (IELTS, TOEIC, TOEFL iBT, Cambridge, VSTEP)** (bọc cuộn chống tràn), kiểm tra thành tựu động, công tắc Bật/Tắt nhắc học, hủy thông báo khi đăng xuất, cố định `_userStream`.
- [lib/core/services/notification_service.dart](file:///c:/MyFlutterProjects/hisuesl/lib/core/services/notification_service.dart): Chuyển sang `reminder` chuẩn + fallback `inexactAllowWhileIdle`.
- [android/app/src/main/AndroidManifest.xml](file:///c:/MyFlutterProjects/hisuesl/android/app/src/main/AndroidManifest.xml): Thêm `ScheduledNotificationReceiver`.
- [lib/features/learn/screens/favorites_screen.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/learn/screens/favorites_screen.dart): Cố định `_favIdsStream` và xử lý trạng thái lỗi.

---

## 3. Kết quả kiểm thử đã xác nhận

1. **Kiểm thử tự động Flutter + tích hợp live PHP/MySQL:**
   - Lệnh: `flutter test --no-pub --dart-define=LIVE_CEFR=true test/learn`
   - Kết quả: **`+66: All tests passed!`** (gồm toàn bộ test Bước 1C + 3 trạng thái `HeartShopSheet` ở màn hình hẹp 360px + đóng/hủy `ForgotPasswordDialog` + 32 nhóm CEFR live + IPA + Step 1B).
2. **Kiểm thử Backend PHP:**
   - Lệnh: `C:\xampp\php\php.exe backend/tests/run.php`
   - Kết quả: **`PASS: 1,133 checks`** (gồm kiểm thử `POST /api/quiz/submit` với `forfeit: true` ghi nhận `user_mistakes` và `points_earned = 0`, `passed = false`).
3. **Phân tích tĩnh (`flutter analyze`):**
   - Kết quả: **`No issues found!`** (**0 error, 0 warning, 0 info**).

---

## 4. Lưu ý test thực tế & Bước tiếp theo

- **Lưu ý khi chạy trên LDPlayer:** Vì Bước 1C có thêm `ScheduledNotificationReceiver` trong `AndroidManifest.xml` và khai báo trực tiếp `markdown` trong `pubspec.yaml`, bạn nên **dừng `flutter run` cũ (`q`) rồi chạy lại `flutter run`** (build lại APK) để áp dụng cả Manifest Android lẫn các màn hình mới (không cần copy lại `backend/` vì Bước 1C không sửa PHP).
- **Bước tiếp theo (Bước 1D):** Dọn các file dead code/mock không còn dùng, chuẩn hóa `test/widget_test.dart`, xuất file dump SQL chuẩn `hisuesl_db.sql` từ MySQL hiện tại (đủ 12 bảng, 100% IPA, ID chuẩn, CEFR đầy đủ) và chạy kiểm thử hồi quy tổng thể chốt hoàn toàn **Cấp độ 1** trước khi sang **Cấp độ 2** (SRS thông minh + Speaking trong Quiz + Hisubot Tutor Modes).
