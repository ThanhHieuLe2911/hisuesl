# Nhật ký cập nhật — Bước 1D: Dọn mã nguồn, Chuẩn hóa Theme, Xuất SQL chuẩn & Kiểm thử tổng thể (Chốt Cấp độ 1)

- **Ngày thực hiện:** 2026-12-09
- **Mục tiêu:** Dọn dẹp thư viện/file thừa, áp dụng `AppTheme` thống nhất, sửa bài test mặc định `test/widget_test.dart`, xuất bản dump CSDL chuẩn `hisuesl_db.sql` có kiểm chứng import sạch, và chạy kiểm thử hồi quy toàn diện (PHP + Flutter + APK build) chốt hoàn chỉnh **Cấp độ 1**.

---

## 1. Bảng đối chiếu Trước → Sau (Before → After)

| Hạng mục | Trước Bước 1D | Sau Bước 1D |
|---|---|---|
| **Thư viện trong `pubspec.yaml`** | Vẫn còn `flutter_gemini` (kéo theo `dio`, `dio_web_adapter`) và `mailer` (kéo theo `intl`) dù `lib/` đã chuyển hết sang PHP Proxy | Gỡ sạch `flutter_gemini` và `mailer` (giảm **5 gói** không cần thiết trong `pubspec.lock`), kiến trúc Client–Server minh bạch & APK nhẹ hơn |
| **File dead code trong `lib/`** | Còn tồn tại `mock_data.dart`, `mock_quiz_data.dart` và file rỗng `vocab_detail_screen.dart` không có file nào import | Đã xóa sạch cả 3 file dead code và thư mục rỗng `lib/features/learn/data/` |
| **Theme ứng dụng (`AppTheme` / `AppSpacing`)** | `main.dart` dùng `ThemeData(primarySwatch: Colors.blue)` sơ khai khiến hộp thoại Material 3 bị ám nền tím; `app_theme.dart` có lỗi compile ẩn (`ThemeData.fontFamily`, `DialogTheme`/`CardTheme` cũ); `app_spacing.dart` thiếu `import 'package:flutter/material.dart';` gây >100 lỗi phân tích tĩnh | Sửa sạch `app_theme.dart` (`DialogThemeData`, `CardThemeData`, `isHisuESLTheme`), bổ sung import cho `app_spacing.dart` và gắn `theme: AppTheme.light` vào `main.dart` (hộp thoại/sheet trắng sạch, không ám tím M3, không làm lệch layout màn hình) |
| **Kiểm thử mặc định `test/widget_test.dart`** | Là bài test đếm nút `+` mẫu của Flutter (luôn fail khi chạy `flutter test`) | Viết lại thành smoke test thật cho `AppTheme.light`, `LoginScreen` và `OnboardingScreen` (kiểm tra đủ 4 mức CEFR `A1–B2` & chọn trình độ) |
| **File dump CSDL `hisuesl_db.sql`** | Bản cũ từ 05/2026 (38 KB), thiếu 7 bảng Cấp độ 1, thiếu CEFR A1–B2, thiếu 446 IPA, ID cũ lộn xộn | Tạo script [export_clean_sql.php](file:///c:/MyFlutterProjects/hisuesl/backend/scripts/export_clean_sql.php) xuất bản dump chuẩn **230 KB** tại [hisuesl_db.sql](file:///c:/MyFlutterProjects/hisuesl/hisuesl_db.sql): đủ **13 bảng**, **4 mức `cefr_levels`**, **8 chủ đề**, **566 từ vựng (100% IPA & CEFR, ID `v{unit}_{level}_{seq}`)**, **400 câu hỏi (`q{unit}_{level}_{seq}`)**, `id_sequences` và tài khoản Admin mặc định (`admin / admin`), lọc sạch dữ liệu test rác — đã kiểm chứng import trực tiếp thành công trên CSDL tạm mới |
| **Chất lượng mã toàn dự án (`flutter analyze`)** | Hơn 100 lỗi compile ẩn ở các file theme chưa dùng | **0 error, 0 warning** trên toàn bộ dự án (`lib/` + `test/`) |

---

## 2. Danh sách file đã tạo mới, chỉnh sửa & xóa

### Tạo mới
- [backend/scripts/export_clean_sql.php](file:///c:/MyFlutterProjects/hisuesl/backend/scripts/export_clean_sql.php): Script xuất `hisuesl_db.sql` sạch & tự động kiểm chứng import trên CSDL tạm (`hisuesl_db_verify_tmp`).

### Chỉnh sửa
- [pubspec.yaml](file:///c:/MyFlutterProjects/hisuesl/pubspec.yaml) & `pubspec.lock`: Gỡ `flutter_gemini` và `mailer`.
- [lib/core/theme/app_theme.dart](file:///c:/MyFlutterProjects/hisuesl/lib/core/theme/app_theme.dart): Chuẩn hóa `DialogThemeData`, `CardThemeData`, `AppTheme.light`, sửa `isHisuESLTheme`, bỏ import thừa.
- [lib/core/theme/app_spacing.dart](file:///c:/MyFlutterProjects/hisuesl/lib/core/theme/app_spacing.dart): Bổ sung `import 'package:flutter/material.dart';`.
- [lib/main.dart](file:///c:/MyFlutterProjects/hisuesl/lib/main.dart): Áp dụng `theme: AppTheme.light`.
- [test/widget_test.dart](file:///c:/MyFlutterProjects/hisuesl/test/widget_test.dart): Thay smoke test mặc định bằng smoke test thực tế cho HisuESL.
- [lib/features/learn/services/quiz_service.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/learn/services/quiz_service.dart) & [lib/features/home/services/achievement_service.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/home/services/achievement_service.dart): Gọi `AuthService.syncCurrentUserToBackend()` ngay sau khi hoàn tất giao dịch `finishQuiz`, `buyHearts` và nhận Thành tựu để `day_streak`, `points`, `total_points`, `hearts` trên MySQL Admin Panel cập nhật tức thì (không bị trễ sang lần mở lại app).
- [hisuesl_db.sql](file:///c:/MyFlutterProjects/hisuesl/hisuesl_db.sql): Bản dump SQL chuẩn hoàn chỉnh của Cấp độ 1 (230,130 bytes).

### Đã xóa
- `lib/features/learn/data/mock_data.dart`
- `lib/features/learn/data/mock_quiz_data.dart`
- `lib/features/learn/screens/vocab_detail_screen.dart`

---

## 3. Kết quả kiểm thử hồi quy tổng thể (Full Regression — Chốt Cấp độ 1)

| Bộ kiểm thử | Lệnh thực thi | Kết quả |
|---|---|---|
| **Kiểm chứng import `hisuesl_db.sql`** | `C:\xampp\php\php.exe backend/scripts/export_clean_sql.php` | **PASS** — 13 bảng, `cefr_levels=4`, `topics=8`, `vocabularies=566`, `questions=400`, `admin_users=1`, `nullCefr=0`, `missingIpa=0` |
| **Backend PHP API & Security** | `C:\xampp\php\php.exe backend/tests/run.php` | **`PASS: 1,133 checks`** |
| **Backend CEFR Migration** | `C:\xampp\php\php.exe backend/tests/migrate_cefr.php` | **`PASS: 1,154 migration checks`** |
| **Toàn bộ Flutter Test + Live MySQL** | `flutter test --no-pub --dart-define=LIVE_CEFR=true` | **`+69: All tests passed!`** (gồm `widget_test.dart`, `live_cefr_test.dart`, `step1b`, `step1c`, `ipa_text`, `cefr_progress`, `content_services`, `level_topics_view`) |
| **Phân tích tĩnh toàn dự án** | `flutter analyze --no-pub` | **`0 error, 0 warning`** trên toàn repo |
| **Build Android APK Debug** | `flutter build apk --debug --no-pub` | **`√ Built build\app\outputs\flutter-apk\app-debug.apk`** (51.7s, exit code 0) |

---

## 4. Trạng thái tổng thể & Bước tiếp theo

- **Cấp độ 1 (`1A → 1B → 1C → 1D`) đã hoàn tất 100% và được xác minh cả tự động lẫn thực tế trên LDPlayer + XAMPP + Firebase!**
- **Sẵn sàng bước sang Cấp độ 2 (Nâng tầm nghiệp vụ sư phạm đồ án):**
  1. **Bước 2A — Ôn tập thông minh SRS tự động từ câu sai (`user_mistakes`) + Thông báo nhắc ôn + *"Ôn lỗi sai hồi +1 tim miễn phí"*** (kết nối thẳng với bảng `user_mistakes` đã thu thập sẵn ở Cấp độ 1!).
  2. **Bước 2B — Luyện Nói (Speaking) trong Quiz** (`speech_to_text` miễn phí, chấm khớp từng từ & Levenshtein, tô xanh/đỏ, đạt `>= 75%`, có nút bỏ qua khi không tiện bật mic).
  3. **Bước 2C — Nâng cấp Hisubot thành Gia sư AI đa chế độ** (Gia sư cá nhân hóa + **Role-play theo 8 chủ đề** + **Chấm sửa câu/đoạn văn Writing Feedback**).
  4. **Bước 2D — Kiến trúc cấu hình kết nối Backend 3 tầng (Đa máy Local + Sẵn sàng Hosting Production)** & kiểm thử chốt Cấp độ 2.
