# Nhật ký cập nhật — Bước 2D: Kiến trúc kết nối Backend 3 tầng (Đa máy Local + Sẵn sàng Hosting) & Kiểm thử chốt Cấp độ 2

- **Ngày thực hiện:** 2026-12-10
- **Mục tiêu:** Triển khai kiến trúc kết nối **3 tầng** trong `ApiService` giúp ứng dụng tự động hoạt động mượt mà trên **mọi thiết bị Local** (điện thoại thật cắm USB, điện thoại qua Wi-Fi LAN, LDPlayer, Android Studio AVD, Desktop) mà không cần sửa `.env` liên tục, đồng thời sẵn sàng **Tầng 1 Production HTTPS** cho giai đoạn up Hosting ở cuối lộ trình; kèm kiểm thử hồi quy toàn hệ thống chốt hoàn chỉnh **Cấp độ 2 (`2A → 2B → 2C → 2D`)**.

---

## 1. Bảng đối chiếu Trước → Sau (Before → After)

| Hạng mục | Trước Bước 2D | Sau Bước 2D |
|---|---|---|
| **Chuyển đổi giữa điện thoại thật & LDPlayer** | Gắn cứng 1 IP duy nhất `172.16.0.1` trong `.env` → chạy trên điện thoại thật cắm USB bị `TimeoutException` 10–20 giây ở mọi API học liệu | **Tầng 2 (Auto-Discovery Local)** trong [api_service.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/learn/services/api_service.dart): khởi động cùng lúc với Firebase trong [main.dart](file:///c:/MyFlutterProjects/hisuesl/lib/main.dart), ping song song `/api/health` (`127.0.0.1:8080`, `172.16.0.1`, `10.0.2.2`, `localhost`, URL `.env` & URL đã lưu) và khóa ngay endpoint đầu tiên trả `{"status":"ok","database":"connected"}` trong vài chục mili-giây |
| **Sẵn sàng lên Hosting Production** | Chưa tách biệt rõ luồng Production vs Local | **Tầng 1 (Production HTTPS):** Hàm `isProductionHttpsUrl()` tự nhận diện URL `https://` công khai (loại trừ `localhost` & dải IP nội bộ) và bỏ qua hoàn toàn bước dò local (`0ms` overhead) |
| **Đổi nhanh máy chủ khi đổi mạng Wi-Fi / Tunnel** | Mất kết nối phải tắt app, sửa `.env` rồi build lại APK | **Tầng 3 ([server_config_dialog.dart](file:///c:/MyFlutterProjects/hisuesl/lib/widgets/server_config_dialog.dart)):** Hộp thoại *"Cấu hình máy chủ"* gắn ngay tại màn hình lỗi [level_topics_view.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/learn/widgets/level_topics_view.dart) và mục *"Kết nối máy chủ"* trong [profile_screen.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/home/screens/profile_screen.dart) (chỉ hiện ở chế độ Local/Debug). Cho phép gõ gọn IP LAN (vd `192.168.1.118`), chọn preset `USB (8080)` / `LDPlayer` / `AVD`, bấm *"Tự động dò máy chủ Local"*, xác minh `/api/health` rồi lưu bền vững vào `SharedPreferences` |
| **Lộ trình Up Hosting & QA Speaking** | Chưa tách riêng bước triển khai Hosting | Đã ghi nhận rõ **Giai đoạn cuối — Triển khai Hosting Production** và checklist **QA Speaking (Bước 2B) trên thiết bị thật** trong [danh_gia_va_nang_cap_do_an.md](file:///c:/MyFlutterProjects/hisuesl/plan/danh_gia_va_nang_cap_do_an.md) |

---

## 2. Danh sách file đã tạo mới & chỉnh sửa

### Tạo mới
- [lib/widgets/server_config_dialog.dart](file:///c:/MyFlutterProjects/hisuesl/lib/widgets/server_config_dialog.dart): Hộp thoại cấu hình & kiểm tra `/api/health` máy chủ (chuẩn 360px, tự `dispose()` controller an toàn).
- [test/learn/step2d_connection_test.dart](file:///c:/MyFlutterProjects/hisuesl/test/learn/step2d_connection_test.dart): 7 bài kiểm thử unit + HTTP thực + widget 360px cho cả 3 tầng kết nối và hộp thoại cấu hình máy chủ.

### Chỉnh sửa
- [lib/features/learn/services/api_service.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/learn/services/api_service.dart): Bổ sung `isProductionHttpsUrl`, `normalizeUserInputUrl`, `localCandidateUrls`, `probeHealth`, `initializeConnection`, `discoverLocalBackend`, `saveCustomBaseUrl`, `clearCustomBaseUrl`.
- [lib/main.dart](file:///c:/MyFlutterProjects/hisuesl/lib/main.dart): Gọi song song `ApiService.initializeConnection()` cùng `Firebase.initializeApp()` và `NotificationService().init()` lúc khởi động.
- [lib/features/learn/widgets/level_topics_view.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/learn/widgets/level_topics_view.dart): Khi bấm *"Thử lại"* tự chạy lại `discoverLocalBackend()` (ở chế độ Local), kèm nút *"Cấu hình máy chủ"* ngay trên màn hình lỗi.
- [lib/features/home/screens/profile_screen.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/home/screens/profile_screen.dart): Thêm mục *"Kết nối máy chủ"* (hiển thị URL đang kết nối và mở nhanh `ServerConfigDialog` ở chế độ Local/Debug).
- [plan/danh_gia_va_nang_cap_do_an.md](file:///c:/MyFlutterProjects/hisuesl/plan/danh_gia_va_nang_cap_do_an.md): Đánh dấu hoàn tất mục `2.4`, thêm checklist QA Speaking 2B trên thiết bị thật và tách riêng **Giai đoạn cuối — Triển khai Hosting Production**.

---

## 3. Kết quả kiểm thử hồi quy tổng thể (Full Regression — Chốt Cấp độ 2)

| Bộ kiểm thử | Lệnh thực thi | Kết quả |
|---|---|---|
| **Backend PHP API, Security, SRS & Hisubot 3-tier** | `C:\xampp\php\php.exe backend/tests/run.php` | **`PASS: 1,158 checks`** |
| **Backend CEFR Migration** | `C:\xampp\php\php.exe backend/tests/migrate_cefr.php` | **`PASS: 1,154 migration checks`** |
| **Phân tích tĩnh các file Bước 2D** | `flutter analyze --no-pub lib/features/learn/services/api_service.dart ...` | **`No issues found!`** (`0 error, 0 warning, 0 info`) |
| **Toàn bộ Flutter Test + Live MySQL** | `flutter test --no-pub --dart-define=LIVE_CEFR=true` | **`+98: All tests passed!`** (đầy đủ `1B`, `1C`, `1D`, `2A`, `2B`, `2C`, `2D`, `live_cefr`, `widget_test`) |
| **Biên dịch Android Debug APK** | `flutter build apk --debug --no-pub` | **`√ Built build\app\outputs\flutter-apk\app-debug.apk`** (49.6s, exit code 0) |

---

## 4. Trạng thái tổng thể
- **Cấp độ 1 (`1A–1D`) & Cấp độ 2 (`2A–2D`) đã hoàn tất 100% và vượt qua toàn bộ kiểm thử tự động!**
- **Bước tiếp theo (chờ test thực tế & trao đổi với người dùng):**
  1. Test trực tiếp trên **điện thoại thật cắm USB** (đã mở sẵn cầu nối `adb reverse tcp:8080 tcp:80`): kiểm tra tải học liệu tự động, **Speaking 2B** (Flashcard + Quiz với Micro thật), **Hisubot 2C** (3 chế độ + trình độ CEFR thật), **SRS 2A** (*Ôn lại câu sai*).
  2. Chốt phương án & thực hiện **Giai đoạn cuối — Triển khai Hosting Production** (cùng tuỳ chọn mục tiêu mở rộng nếu còn quỹ thời gian).

---

## 5. Tinh chỉnh bảo mật UX máy con (2026-12-11)
- **Gỡ bỏ hoàn toàn giao diện *"Cấu hình máy chủ"* / *"Kết nối máy chủ"* khỏi ứng dụng khách (`lib/widgets/server_config_dialog.dart`, [level_topics_view.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/learn/widgets/level_topics_view.dart), [profile_screen.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/home/screens/profile_screen.dart)):** Thiết bị người học (máy con) không hiển thị IP hay cho sửa địa chỉ máy chủ. Khi mất kết nối, màn hình chỉ hiện thông báo gọn **`Không tải được học liệu. Nhấn để thử lại.`** và âm thầm dò lại máy chủ ở nền khi người dùng bấm thử lại.
- Đã cập nhật test trong [step2d_connection_test.dart](file:///c:/MyFlutterProjects/hisuesl/test/learn/step2d_connection_test.dart) khóa chặt không để lộ nút cấu hình máy chủ trên UI lỗi.
