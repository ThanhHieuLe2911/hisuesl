# Nhật ký cập nhật — Giai đoạn cuối: Triển khai Hosting Production (`https://hisuesl.io.vn`)

- **Ngày thực hiện:** 2026-12-11
- **Mục tiêu:** Đưa toàn bộ Backend PHP + Admin Panel + Cơ sở dữ liệu MySQL của **HisuESL** lên hạ tầng đám mây Production miễn phí (0đ) có chứng chỉ **HTTPS chính chủ (`https://hisuesl.io.vn`)**, hỗ trợ App Flutter kết nối trực tiếp qua mạng 4G/Wi-Fi trên mọi thiết bị Android mà không cần chạy XAMPP hay cắm dây USB `adb reverse`.

---

## 1. Kiến trúc hạ tầng Production (0đ — Chuẩn Đồ án Tốt nghiệp)

| Thành phần | Dịch vụ triển khai | Vai trò & Thông số chính |
|---|---|---|
| **Tên miền chính chủ** | **P.A. Việt Nam** (`hisuesl.io.vn`) | Bản ghi `A @ → 216.24.57.1` & `CNAME www → hisuesl.onrender.com`; cả `hisuesl.io.vn` và `www.hisuesl.io.vn` đều tự chuyển hướng vào `https://hisuesl.io.vn/admin/`. |
| **Web & REST API Server** | **Render Free** (Docker, Singapore) | Đóng gói [Dockerfile](file:///c:/MyFlutterProjects/hisuesl/Dockerfile) (`php:8.2-apache`, `pdo_mysql`, `mbstring`, `mod_rewrite`, tắt `output_buffering` để **Hisubot SSE streaming** chạy thời gian thực, múi giờ `Asia/Ho_Chi_Minh`, Health Check `/api/health`, SSL Let's Encrypt tự động, CI/CD tự deploy từ GitHub). |
| **Cơ sở dữ liệu MySQL** | **TiDB Cloud Serverless** (Free, Singapore) | Tương thích MySQL 8, kết nối bảo mật **SSL/TLS** (`DB_SSL=1`), lưu trọn vẹn 13 bảng, 4 trình độ CEFR, 8 chủ đề, 566 từ vựng (100% IPA), 400 câu hỏi và dữ liệu học viên/thống kê. |
| **Lưu trữ ảnh đại diện** | **Cloudinary Free** (25GB CDN) | Nâng cấp [AvatarController.php](file:///c:/MyFlutterProjects/hisuesl/backend/controllers/AvatarController.php) đẩy ảnh Avatar lên Cloudinary CDN khi cấu hình `CLOUDINARY_*`, tránh mất ảnh khi container Render khởi động lại (vẫn giữ fallback lưu đĩa khi chạy Local XAMPP). |
| **Chống ngủ đông 24/7** | **cron-job.org** (Free) | Gọi `GET https://hisuesl.io.vn/api/health` mỗi **10 phút** (`*/10 * * * *`), giữ Render Free luôn hoạt động trong hạn mức 750 giờ/tháng. |
| **Xác thực & Real-time Mobile** | **Firebase Spark** (Auth + Firestore) | Lưu hồ sơ, bảng xếp hạng công khai `leaderboard/{uid}`, lịch sử chat Hisubot và xác thực **Firebase ID Token** với PHP Server. |

---

## 2. Bảng đối chiếu Trước → Sau (Before → After)

| Hạng mục | Trước triển khai | Sau triển khai |
|---|---|---|
| **Kết nối App Flutter** | Chỉ chạy ở máy tính Local (XAMPP + LDPlayer `172.16.0.1` hoặc dây USB `adb reverse`) | Trỏ thẳng Tầng 1 Production HTTPS `API_BASE_URL=https://hisuesl.io.vn/api/` trong [.env](file:///c:/MyFlutterProjects/hisuesl/.env) — chạy mượt trên mọi điện thoại qua 4G/Wi-Fi, không lộ cấu hình máy chủ trên UI lỗi máy con. |
| **Trang Quản trị Admin** | Chỉ truy cập được từ `http://localhost/hisuesl_backend/admin` | Truy cập trực tuyến qua **`https://hisuesl.io.vn`** (tự chuyển về `/admin/`), đã đổi mật khẩu tài khoản `admin` mạnh, bật cookie `Secure` nhận diện `HTTP_X_FORWARDED_PROTO` trong [session.php](file:///c:/MyFlutterProjects/hisuesl/backend/admin/includes/session.php). |
| **Chuẩn hóa SQL & Đồng bộ dữ liệu** | Dump cũ chứa ràng buộc `CHECK (json_valid(options))` đặc thù MariaDB | Chuẩn hóa [export_clean_sql.php](file:///c:/MyFlutterProjects/hisuesl/backend/scripts/export_clean_sql.php) sang `options json DEFAULT NULL` & `utf8mb4_unicode_ci`; bổ sung 2 công cụ CLI an toàn qua TLS: [import_to_tidb.php](file:///c:/MyFlutterProjects/hisuesl/backend/scripts/import_to_tidb.php) và [sync_learner_data_to_tidb.php](file:///c:/MyFlutterProjects/hisuesl/backend/scripts/sync_learner_data_to_tidb.php). |

---

## 3. Danh sách file đã tạo mới & chỉnh sửa
- **Tạo mới:**
  - [Dockerfile](file:///c:/MyFlutterProjects/hisuesl/Dockerfile) & [.dockerignore](file:///c:/MyFlutterProjects/hisuesl/.dockerignore)
  - [backend/scripts/import_to_tidb.php](file:///c:/MyFlutterProjects/hisuesl/backend/scripts/import_to_tidb.php)
  - [backend/scripts/sync_learner_data_to_tidb.php](file:///c:/MyFlutterProjects/hisuesl/backend/scripts/sync_learner_data_to_tidb.php)
- **Chỉnh sửa:**
  - [backend/config/environment.php](file:///c:/MyFlutterProjects/hisuesl/backend/config/environment.php): Hỗ trợ kết nối MySQL TLS (`DB_SSL=1` / `DB_SSL_CA`).
  - [backend/controllers/AvatarController.php](file:///c:/MyFlutterProjects/hisuesl/backend/controllers/AvatarController.php): Hỗ trợ upload Avatar lên Cloudinary CDN có chữ ký SHA-1.
  - [backend/admin/includes/session.php](file:///c:/MyFlutterProjects/hisuesl/backend/admin/includes/session.php): Nhận diện HTTPS sau reverse proxy (`HTTP_X_FORWARDED_PROTO`).
  - [backend/index.php](file:///c:/MyFlutterProjects/hisuesl/backend/index.php): Chuyển hướng `/` sang `/admin/` (`302`).
  - [backend/scripts/export_clean_sql.php](file:///c:/MyFlutterProjects/hisuesl/backend/scripts/export_clean_sql.php) & [backend/.env.example](file:///c:/MyFlutterProjects/hisuesl/backend/.env.example).
  - [.env](file:///c:/MyFlutterProjects/hisuesl/.env): Chuyển `API_BASE_URL=https://hisuesl.io.vn/api/`.
  - [plan/danh_gia_va_nang_cap_do_an.md](file:///c:/MyFlutterProjects/hisuesl/plan/danh_gia_va_nang_cap_do_an.md): Đánh dấu hoàn tất Giai đoạn cuối.

---

## 4. Xác minh hoạt động thực tế (Live Verification)
- `GET https://hisuesl.io.vn/api/health` → `200 OK` (`{"status":"ok","database":"connected"}`).
- `GET https://hisuesl.io.vn/api/topics?level=B1` → `200 OK` (8 chủ đề chuẩn CEFR từ TiDB Cloud).
- `GET https://hisuesl.io.vn/` & `https://www.hisuesl.io.vn/` → chuyển hướng tự động tới `https://hisuesl.io.vn/admin/`.
- Bộ kiểm thử PHP backend `backend/tests/run.php` → **`PASS: 1,171 checks`**.
- `cron-job.org` đã kích hoạt ping `/api/health` mỗi 10 phút.

---

## 5. Tối ưu hiệu năng Cloud Production (2026-12-14)
- **Sửa quyền ghi cache chứng chỉ Firebase trên Docker ([Dockerfile](file:///c:/MyFlutterProjects/hisuesl/Dockerfile), [FirebaseAuthService.php](file:///c:/MyFlutterProjects/hisuesl/backend/services/FirebaseAuthService.php)):** Cấp quyền `www-data` cho `/var/www/html/storage/cache`, thêm cache RAM trong tiến trình + fallback `/tmp` → loại bỏ việc tải lại chứng chỉ Google trên mỗi API có đăng nhập (~300–500ms/request).
- **Bật Persistent TLS PDO ([environment.php](file:///c:/MyFlutterProjects/hisuesl/backend/config/environment.php)):** Tái sử dụng kết nối TLS đã bắt tay với TiDB Cloud trên Apache Production kèm kiểm tra `SELECT 1` tự nối lại nếu phiên hết hạn (~150–300ms/request).
- **Gộp truy vấn Batch SQL khi nộp Quiz ([QuizGradingService.php](file:///c:/MyFlutterProjects/hisuesl/backend/services/QuizGradingService.php)):** Nạp trước danh sách từ vựng của Unit 1 lần, gộp lỗi sai/câu nói bỏ qua vào multi-row `INSERT ... ON DUPLICATE KEY UPDATE`, dùng 1 câu `SELECT ... WHERE question_id IN (...)` cho các câu đúng → giảm từ **~30 lượt SQL xuống ~6 lượt** mỗi lần nộp Quiz.
- **Gộp 9 HTTP request thành 1 request & bộ nhớ đệm 3 phút ([Topic.php](file:///c:/MyFlutterProjects/hisuesl/backend/models/Topic.php), [TopicController.php](file:///c:/MyFlutterProjects/hisuesl/backend/controllers/TopicController.php), [topic_service.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/learn/services/topic_service.dart)):** Bổ sung `GET /api/topics?level=...&include_vocab=1` kèm cache 3 phút (và preload cache từ vựng từng Unit cho Quiz/Flashcard), vẫn giữ fallback tương thích ngược nếu server không trả `vocabularies`.
- **Nộp Quiz mượt trên Flutter ([quiz_service.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/learn/services/quiz_service.dart), [quiz_screen.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/learn/screens/quiz_screen.dart)):** Tải song song câu hỏi & từ vựng khi vào Quiz, đẩy `_syncProfileToBackend()` chạy nền (`unawaited`) cắt giảm ~1.3s chờ thừa và hiển thị lớp phủ *"Đang lưu kết quả..."* tức thì.
- **Kiểm thử hồi quy sau tối ưu:**
  - PHP Backend (`backend/tests/run.php`): **`PASS: 1,171 checks`** (bao gồm endpoint `GET /api/topics?level=A1&include_vocab=1` và nộp Quiz batch SQL).
  - Flutter (`flutter test --dart-define=LIVE_CEFR=true`): **`+102: All tests passed!`** (cập nhật [step1b_integration_test.dart](file:///c:/MyFlutterProjects/hisuesl/test/learn/step1b_integration_test.dart) xác minh `users/sync` chạy bất đồng bộ thành công).
  - `flutter analyze` trên các file Dart chỉnh sửa: **0 errors, 0 warnings**.

---

## 6. Chuẩn hóa nghiệp vụ Chuỗi ngày học (Streak) chuẩn Duolingo (2026-12-14)
- **Tạo `StreakService` tập trung ([streak_service.dart](file:///c:/MyFlutterProjects/hisuesl/lib/core/services/streak_service.dart)):** Chuẩn hóa tính Streak theo **ngày lịch 00:00 – 23:59** dùng chung cho cả **3 hoạt động học tập** ([quiz_service.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/learn/services/quiz_service.dart), [progress_service.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/learn/services/progress_service.dart) — Flashcard từ vựng, và [srs_service.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/srs/services/srs_service.dart) — Ôn câu sai), mỗi ngày lịch chỉ cộng tối đa 1 lần.
- **Tự động phát hiện mất chuỗi & Reset về `0` khi mở app ([home_screen.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/home/screens/home_screen.dart), [profile_screen.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/home/screens/profile_screen.dart), [streak_dialogs.dart](file:///c:/MyFlutterProjects/hisuesl/lib/widgets/streak_dialogs.dart)):**
  - Khi mở/quay lại app (`initState` & `AppLifecycleState.resumed`), nếu bỏ lỡ ≥ 1 ngày trọn vẹn (`diff >= 2`), tự động reset `dayStreak` về **`0`** đồng bộ trên Firestore, `leaderboard` và MySQL Admin (chấm dứt "Streak ma"), đồng thời mở **Hộp thoại thông báo mất chuỗi** (`Chuỗi X ngày đã kết thúc!`). Ngay khi hoàn thành bài học đầu tiên hôm nay, Streak tự động bùng lên **`1`**.
  - Hiển thị **3 trạng thái ngọn lửa `🔥`** trên [app_stat_pill.dart](file:///c:/MyFlutterProjects/hisuesl/lib/widgets/app_stat_pill.dart) (Xám = 0 / đã reset; Cam nhạt có chấm nhắc = hôm nay chưa học; Cam rực = đã giữ chuỗi hôm nay) và mở hộp thoại chi tiết + đếm ngược trước 00:00 khi chạm vào `🔥`.
- **Kiểm thử hồi quy cuối cùng:** [streak_service_test.dart](file:///c:/MyFlutterProjects/hisuesl/test/learn/streak_service_test.dart) & toàn bộ suite → **`+114: All tests passed!`** (`flutter analyze`: `No issues found!`), không cần sửa `firestore.rules` hay Database.

---

## 7. Khắc phục lỗi Hisubot tự ngắt câu trả lời giữa chừng (2026-12-14)
- **Nâng hạn mức token phù hợp thinking model ([HisubotPromptService.php](file:///c:/MyFlutterProjects/hisuesl/backend/services/HisubotPromptService.php)):** Nâng `max_output_tokens` từ `550`/`900` lên **`2048`** (`free`, `roleplay`) và **`3072`** (`writing`), tăng `max_turn_chars` lên `1200`/`1600`, đồng thời bổ sung hướng dẫn trình bày gọn gàng theo đúng chuẩn Google Gemini (tránh token suy luận ngầm chiếm hết trần khiến câu tiếng Việt bị cắt ngang).
- **Gia cố SSE proxy ([GeminiProxyService.php](file:///c:/MyFlutterProjects/hisuesl/backend/services/GeminiProxyService.php)):** Kiểm tra chặt `curl_exec()` & `curl_errno()`, nới timeout (`low_speed_time = 25s`, `timeout = 60s`, `@set_time_limit(90)`), flush nốt phần dư trong `$buffer`, đọc `finishReason` từ Gemini và trả thêm `finish_reason` + `truncated` trong sự kiện `done` (cũng như gắn cờ `partial: true` nếu lỗi xảy ra sau khi đã gửi dữ liệu).
- **Chặn ngắt luồng im lặng & bảo toàn nội dung trên App ([api_service.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/learn/services/api_service.dart), [hisubot_screen.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/chatbot/screens/hisubot_screen.dart)):** Kiểm tra bắt buộc cờ `done: true` ở cuối luồng SSE (nếu kết nối đứt đột ngột sẽ báo rõ thay vì lưu câu cụt), đồng bộ thứ tự lưu tin nhắn học viên → bot (`userPersistFuture`), và giữ nguyên toàn bộ đoạn chữ Hisubot đã viết kèm ghi chú gợi ý nhắn *"Tiếp tục"* nếu bị ngắt hoặc quá dài.
- **Kiểm thử hồi quy:** PHP Backend `backend/tests/run.php` → **`PASS: 1,189 checks`**; Flutter `flutter test --dart-define=LIVE_CEFR=true` → **`+116: All tests passed!`**; `flutter analyze` → **`No issues found!`**.
