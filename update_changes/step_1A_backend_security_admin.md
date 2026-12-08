# Nhật ký thay đổi — Bước 1A: Nâng cấp Backend PHP, Bảo mật & Admin Panel

- **Thời điểm hoàn thành:** 2026-12-07
- **Phạm vi:** Cơ sở dữ liệu MySQL, cấu hình bí mật phía Server, xác thực Firebase ID Token, REST API mới (OTP, Gemini AI Proxy, Chấm điểm Quiz, Đồng bộ học viên, Upload Avatar), và nâng cấp Web Admin Panel.
- **Trạng thái kiểm thử:** **ĐẠT 100%** (1.125 kiểm tra `backend/tests/run.php` + 1.154 kiểm tra `backend/tests/migrate_cefr.php` + kiểm tra live MySQL 8.0.44 & Gemini `gemini-3.6-flash`).

---

## 1. Bảng đối chiếu Trước → Sau (Thay đổi chính)

| Hạng mục | Trước Bước 1A | Sau Bước 1A |
|---|---|---|
| **Lưu trữ API Key & SMTP** | `GEMINI_API_KEY` nằm trong `.env` gốc (đóng gói vào APK); mật khẩu Gmail SMTP hardcode trong `otp_service.dart` | Toàn bộ bí mật (`GEMINI_API_KEY`, `SMTP_USER`, `SMTP_PASS`, `FIREBASE_PROJECT_ID`, `GEMINI_MODEL`) đã chuyển sang `backend/.env` phía Server (được `.htaccess` & `.gitignore` bảo vệ). |
| **Xác thực API ghi dữ liệu** | API hoàn toàn công khai, chỉ có `GET`, không kiểm tra danh tính người dùng | Bổ sung `FirebaseAuthService` xác thực chữ ký RS256 của **Firebase ID Token** (`Authorization: Bearer`) bằng chứng thư công khai của Google (cache đĩa), kiểm tra khóa tài khoản `app_users.is_locked`. |
| **Chống lộ đáp án & Chấm Quiz** | `GET /api/questions` trả thẳng `correct_answer` và trả luôn bản nháp `NULL` nếu thiếu `level`; client tự chấm điểm | `GET /api/questions` **ẩn hoàn toàn `correct_answer`** và loại trừ bản nháp `cefr_level IS NULL`. Chấm điểm chuyển về server qua `POST /api/quiz/check` (tức thời từng câu kèm giải thích) và `POST /api/quiz/submit` (chấm tổng kết chống gian lận, chống nộp trùng theo `attempt_id`, ghi `quiz_logs`, `user_mistakes`, `learning_stats`). |
| **Gửi & xác thực OTP** | Client tự sinh bằng `Random()`, gửi trực tiếp qua SMTP và tự so sánh `actualOtp` không có hạn dùng | Chuyển hoàn toàn lên Server: `POST /api/otp/send` & `POST /api/otp/verify` dùng `random_int`, lưu bcrypt hash trong `otp_codes`, hạn 5 phút, chờ gửi lại 60 giây, tối đa 5 lần nhập sai, rate limit theo IP & email. |
| **Trợ lý AI Hisubot** | App gọi thẳng `gemini-1.5-flash` (đã cũ), không có bộ nhớ hội thoại đa lượt | Tạo proxy `POST /api/chat` (`GeminiProxyService`) gọi **`gemini-3.6-flash`** (Free Tier) với dự phòng tự động **`gemini-3.5-flash-lite`**, hỗ trợ đa lượt (`history`), tự lồng ghép top 5 câu học viên hay sai, hỗ trợ cả **SSE streaming** và JSON, giới hạn 40 lượt/giờ/người dùng. |
| **Lưu ảnh đại diện (Avatar)** | Nén Base64 lưu trực tiếp lên Firestore (nặng cho Leaderboard, Firebase Storage cần trả phí) | Tạo `POST /api/avatar` lưu file ảnh thực trên PHP Server (`backend/uploads/avatars/`, tối đa 512KB, kiểm tra MIME bằng `finfo`, chặn thực thi PHP bằng `uploads/.htaccess`), trả về `avatar_url` ngắn. |
| **Đồng bộ người dùng & Thống kê Admin** | Admin không thấy học viên; bảng `learning_stats` bị bỏ không (0 dòng) | Bổ sung `POST /api/users/sync`, `GET /api/users/mistakes` và các bảng `app_users`, `quiz_logs`, `user_mistakes`. Dashboard Admin đọc trực tiếp từ MySQL (< 50ms) hiển thị KPI học viên, biểu đồ Chart.js 14 ngày từ `learning_stats`, top câu hay sai. |
| **Quản trị & Bảo mật Admin** | Không chống brute-force login, logout bằng `GET`, không có đổi mật khẩu/RBAC, không lọc được bản nháp `unclassified`, không có tìm kiếm câu hỏi | Chống brute-force đăng nhập (khóa 15 phút sau 5 lần sai), logout bằng `POST + CSRF`, session idle timeout 2 giờ + security headers, trang **Quản lý Học viên** (`users/`), trang **Tài khoản Admin & RBAC** (`account.php`), lọc `unclassified`, ô tìm kiếm Questions, thêm trường `explanation` cho câu hỏi. |

---

## 2. Danh sách file đã tạo mới & chỉnh sửa

### Cấu hình & Cơ sở dữ liệu
- **Sửa:** `backend/.env`, `backend/.env.example` — bổ sung cấu hình `FIREBASE_PROJECT_ID`, `GEMINI_*`, `SMTP_*`.
- **Sửa:** `backend/sql/content_schema.sql` — thêm cột `questions.explanation TEXT NULL`.
- **Sửa:** `backend/sql/admin_schema.sql` — thêm `role`, `is_active`, `last_login_at` cho `admin_users` và `UNIQUE KEY uniq_stat_date` cho `learning_stats`.
- **Tạo mới:** `backend/sql/level1_schema.sql` — định nghĩa 6 bảng mới: `app_users`, `quiz_logs`, `user_mistakes`, `otp_codes`, `admin_login_attempts`, `api_rate_limits`.
- **Tạo mới:** `backend/scripts/migrate_level1.php` — script migration idempotent (đã chạy áp dụng thành công lên `hisuesl_db`).

### Dịch vụ Backend (`backend/services/`)
- **Tạo mới:** `backend/services/FirebaseAuthService.php` — xác thực JWT RS256 của Firebase ID Token + kiểm tra khóa tài khoản.
- **Tạo mới:** `backend/services/RateLimiter.php` — giới hạn tần suất theo MySQL dùng đồng hồ server `NOW()`.
- **Tạo mới:** `backend/services/SmtpMailer.php` — client SMTP thuần PHP (SSL/STARTTLS) + hỗ trợ chế độ log cho test tự động.
- **Tạo mới:** `backend/services/OtpService.php` — sinh/băm/xác thực OTP phía server.
- **Tạo mới:** `backend/services/GeminiProxyService.php` — proxy gọi Gemini (`gemini-3.6-flash` → fallback `gemini-3.5-flash-lite`), hỗ trợ multi-turn & SSE streaming.
- **Tạo mới:** `backend/services/QuizGradingService.php` — chấm đáp án 4 dạng câu hỏi, tính điểm streak multiplier, cập nhật `quiz_logs`, `user_mistakes` (nền tảng SM-2/Leitner cho Cấp độ 2), `learning_stats`.
- **Sửa:** `backend/services/ContentRules.php` — hỗ trợ trường `explanation` tùy chọn và thêm `questionForPublicApi()` ẩn `correct_answer`.

### Router, Models & Controllers
- **Sửa:** `backend/config/api.php`, `backend/index.php`, `backend/dev_router.php`, `backend/.htaccess` — định tuyến các API `GET`/`POST` mới, chuyển tiếp header `Authorization` trên Apache, phục vụ an toàn `/uploads/avatars/...`.
- **Tạo mới:** `backend/uploads/.htaccess`, `backend/uploads/.gitignore`, `backend/uploads/avatars/.gitkeep` — tắt thực thi PHP trong thư mục ảnh upload.
- **Sửa:** `backend/models/Question.php`, `backend/controllers/QuestionController.php` — ẩn `correct_answer` và bản nháp `NULL` ở API công khai.
- **Sửa:** `backend/models/Vocabulary.php`, `backend/controllers/VocabularyController.php` — bổ sung tra cứu hàng loạt `?ids=...` cho kho từ yêu thích.
- **Tạo mới:** `backend/controllers/OtpController.php`, `backend/controllers/ChatController.php`, `backend/controllers/QuizController.php`, `backend/controllers/UserController.php`, `backend/controllers/AvatarController.php`.

### Web Admin Panel (`backend/admin/`)
- **Sửa:** `backend/admin/includes/session.php`, `backend/admin/login.php`, `backend/admin/logout.php`, `backend/admin/partials/header.php`, `backend/admin/partials/sidebar.php` — security headers, session timeout, brute-force lockout, logout POST+CSRF, menu Học viên & Tài khoản Admin.
- **Sửa:** `backend/admin/index.php` — KPI học viên/quiz, biểu đồ Chart.js 14 ngày từ `learning_stats`, top câu hỏi hay sai, sửa badge 4 loại câu hỏi, link trực tiếp mục `unclassified`.
- **Sửa:** `backend/admin/partials/cefr_filter.php`, `backend/admin/vocabularies/index.php`, `backend/admin/questions/index.php`, `backend/admin/questions/create.php`, `backend/admin/questions/edit.php` — lọc `unclassified`, ô tìm kiếm Questions, trường nhập `explanation`, bỏ code thừa & JS confirm trùng.
- **Tạo mới:** `backend/admin/users/index.php`, `backend/admin/users/detail.php` — danh sách, lọc, xem lịch sử làm bài/lỗi sai và khóa/mở khóa tài khoản học viên.
- **Tạo mới:** `backend/admin/account.php` — đổi mật khẩu quản trị và quản lý tài khoản Admin theo vai trò (`super_admin` / `content_editor`).

### Kiểm thử (`backend/tests/`)
- **Sửa:** `backend/tests/run.php`, `backend/tests/question_types.php`.
- **Tạo mới:** `backend/tests/level1_api.php` — bộ kiểm thử HTTP tự động cho toàn bộ API & Admin mới.

---

## 3. Kết quả kiểm thử đã xác nhận

1. **Migration DB thật (`hisuesl_db`, MySQL 8.0.44):**
   - Lệnh: `php backend/scripts/migrate_level1.php` → Thành công, đủ 12 bảng (`admin_login_attempts`, `admin_users`, `api_rate_limits`, `app_users`, `cefr_levels`, `learning_stats`, `otp_codes`, `questions`, `quiz_logs`, `topics`, `user_mistakes`, `vocabularies`).
   - Đã kiểm tra thực tế tình trạng IPA trong `hisuesl_db` (chuẩn bị cho Bước 1D): còn **446 / 566 từ** CEFR mới thiếu `pronunciation` (A1: 132, A2: 99, B1: 110, B2: 105; nhóm `NULL` cũ thiếu 0).
2. **Kiểm thử tích hợp & bảo mật Backend (`backend/tests/run.php`):**
   - Kết quả: **`PASS: 1125 checks`** (bao gồm toàn bộ test cũ + kiểm tra ẩn `correct_answer`, OTP send/verify/chống dùng lại, Bearer auth 401/403, user sync + `learning_stats`, upload/serve avatar an toàn, quiz check/submit/idempotency/mistakes, batch vocab, chat JSON & SSE streaming, Admin learners/lock/account/RBAC/CSRF logout).
3. **Kiểm thử hồi quy CEFR Migration (`backend/tests/migrate_cefr.php`):**
   - Kết quả: **`PASS: 1154 migration checks`**.
4. **Kiểm thử live Gemini Proxy (`GeminiProxyService` với key trong `backend/.env`):**
   - Kết quả: Gọi thành công **`gemini-3.6-flash`** (Free Tier) với hội thoại nhiều lượt và trả về tiếng Việt tự nhiên.

---

## 4. Bổ sung theo phản hồi kiểm thử Bước 1A

1. **Phân loại 100% học liệu `NULL` theo chuẩn Oxford / Cambridge (0 bản ghi `NULL`):**
   - Đã chạy script [normalize_curriculum.php](file:///c:/MyFlutterProjects/hisuesl/backend/scripts/normalize_curriculum.php) (có backup tự động trước khi ghi vào `backend/storage/backups/normalize_curriculum_20261207_092746.json`).
   - Phân loại đầy đủ toàn bộ **34 từ vựng** và **24 câu hỏi** trước đây để `NULL` sang đúng trình độ `A1`–`B2` (hiện tại: 566 từ gồm `A1: 165, A2: 132, B1: 137, B2: 132`; 400 câu gồm `A1: 103, A2: 98, B1: 101, B2: 98`).
   - Gỡ bỏ lựa chọn `"Chờ đối chiếu (NULL)"` khỏi bộ lọc (`cefr_filter.php`), form nhập (`cefr_field.php`) và Dashboard (`admin/index.php`).
2. **Loại bỏ từ loại `interj` khó hiểu:**
   - Chuyển 3 từ chào hỏi (`hello`, `goodbye`, `welcome`) từ `interj` sang **`phrase`** (`Cụm từ / Lời chào (phrase)`), đồng thời chuẩn hóa `ContentRules::vocabulary()` tự quy đổi `interj`/`interjection` → `phrase`.
   - Hiển thị nhãn từ loại đầy đủ tiếng Việt + tiếng Anh (`Danh từ (noun)`, `Động từ (verb)`, `Tính từ (adj)`, `Cụm từ / Lời chào (phrase)`...) trên bảng Vocabularies của Admin.
3. **Chuẩn hóa quy tắc ID theo thứ tự có hệ thống:**
   - Đổi toàn bộ **566 từ vựng** sang định dạng **`v{unit_id}_{cefr_level}_{01..NN}`** (VD: `v1_A1_01`, `v1_A1_02`, ..., `v8_B2_17`) và **400 câu hỏi** sang **`q{unit_id}_{cefr_level}_{01..NN}`** (VD: `q1_A1_01`, `q1_A1_02`, ...).
   - Bổ sung bảng `id_sequences` và nâng cấp `ContentService.php` để mọi từ vựng/câu hỏi thêm mới từ Admin đều tự cấp ID tăng dần theo đúng quy tắc và không tái sử dụng ID đã xóa.
   - Sắp xếp bảng Vocabularies và Questions trên Admin theo thứ tự chuẩn: `unit_id ASC → CEFR (A1 → A2 → B1 → B2) → id ASC`.
4. **Bổ sung đầy đủ 446/446 phiên âm IPA chuẩn từ từ điển mở `open-dict-data/ipa-dict` (`en_UK`):**
   - Khớp chính xác **446 / 446** từ vựng CEFR còn thiếu (0 từ thiếu), lưu bảng tra cứu chuẩn vào [cefr_ipa.json](file:///c:/MyFlutterProjects/hisuesl/backend/data/cefr_ipa.json) và script áp dụng tái sử dụng [fill_ipa.php](file:///c:/MyFlutterProjects/hisuesl/backend/scripts/fill_ipa.php).
   - Hiện tại **566 / 566 từ vựng (100%)** trong `hisuesl_db` đều đã có đầy đủ phiên âm IPA.
5. **Kiểm thử lại sau bổ sung:**
   - `php backend/tests/run.php`: **`PASS: 1,129 checks`** (tăng thêm 4 test xác minh quy tắc ID tuần tự và chuẩn hóa `interj → phrase`).
   - `php backend/tests/migrate_cefr.php`: **`PASS: 1,154 migration checks`**.

---

## 5. Lưu ý vận hành & Bước tiếp theo

- **Lưu ý Apache XAMPP:** Nếu bạn đang chạy bằng Apache tại `http://localhost/hisuesl_backend/`, hãy nhớ **copy cập nhật thư mục `backend/`** vào `C:\xampp\htdocs\hisuesl_backend\` (hoặc F5 lại trình duyệt vì dữ liệu IPA nằm trực tiếp trong MySQL `hisuesl_db` nên sẽ hiện ngay lập tức!).
- **Bước tiếp theo (Bước 1B):** Kết nối ứng dụng Flutter (`lib/`) sang toàn bộ API mới ở Bước 1A (gỡ mật khẩu SMTP & `GEMINI_API_KEY` khỏi APK, nối OTP/Hisubot/Quiz/Avatar/User Sync, sửa lỗi streaming & Drawer của Hisubot, viết `firestore.rules` và tách bảng xếp hạng công khai).
