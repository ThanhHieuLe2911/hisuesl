# Nhật ký thay đổi — Bước 1B: Kết nối Flutter với Backend mới & Bảo mật Firebase

- **Thời điểm hoàn thành:** 2026-12-07
- **Phạm vi:** Gỡ bỏ toàn bộ bí mật (`GEMINI_API_KEY`, mật khẩu Gmail SMTP) khỏi mã nguồn & APK Flutter; nâng cấp `ApiService` (POST, Bearer Firebase ID Token, SSE Streaming); nối OTP, Hisubot AI, Quiz grading, Upload Avatar, User Sync về PHP Backend; tách collection công khai `leaderboard/{uid}` và tạo file `firestore.rules`.
- **Trạng thái kiểm thử:** **ĐẠT 100%** (**51 / 51** test Flutter trong `test/learn` bao gồm test tích hợp live PHP + MySQL 8; `flutter analyze` **0 error / 0 warning**; kiểm tra regex & cân bằng cú pháp `firestore.rules` **0 lỗi**).

---

## 1. Bảng đối chiếu Trước → Sau & Tác động tới App

| Hạng mục | Trước Bước 1B | Sau Bước 1B | Tác động thực tế lên App |
|---|---|---|---|
| **Bí mật trong APK (`.env`, `main.dart`, `otp_service.dart`)** | Đóng gói `GEMINI_API_KEY` trong `.env` asset của APK; hardcode tài khoản + mật khẩu Gmail SMTP trong `otp_service.dart` | Xóa `GEMINI_API_KEY` khỏi `.env` gốc; gỡ bỏ hoàn toàn `flutter_gemini` & `mailer` khỏi `lib/`. App chỉ còn giữ `API_BASE_URL` công khai | Giải nén/dịch ngược file APK **không thể lấy được API Key hay mật khẩu Gmail** |
| **Gửi & xác thực OTP (`otp_service.dart`, `register_screen.dart`, `otp_screen.dart`)** | Sinh mã ở client, truyền `actualOtp` qua constructor màn hình, không hết hạn, không có nút gửi lại | Nối sang `POST /api/otp/send` & `POST /api/otp/verify` trên PHP Server; bỏ `actualOtp`; thêm đồng hồ đếm ngược 60s + nút **Gửi lại OTP** | Chống bỏ qua OTP phía client; có hạn 5 phút, tối đa 5 lần sai, UX đăng ký chuyên nghiệp hơn |
| **Trợ lý AI Hisubot (`hisubot_screen.dart`, `chat_history_service.dart`, `user_data_service.dart`)** | Gọi thẳng `gemini-1.5-flash` (đã cũ), không có trí nhớ hội thoại, lỗi stream ghi đè tin nhắn người dùng, Drawer không tự cập nhật khi đổi tên/xóa, không đưa `learnedUnits` vào prompt | Nối qua PHP SSE Proxy (`POST /api/chat` → **`gemini-3.6-flash`** + fallback `gemini-3.5-flash-lite`); gửi lịch sử 16 lượt gần nhất (**multi-turn**); tách trạng thái streaming khỏi stream Firestore (hết triệt để lỗi đè bong bóng user); giữ stream Drawer luôn sống; tự đặt tên cuộc trò chuyện mới theo câu đầu; đưa danh sách chủ đề đã học vào system prompt | Hisubot trả lời thông minh hơn, nhớ mạch hội thoại, không còn lỗi mất/đè tin nhắn, đổi tên/xóa cập nhật tức thì |
| **Chấm điểm Quiz (`question_model.dart`, `quiz_service.dart`, `quiz_screen.dart`)** | App đọc `correct_answer` từ `GET /api/questions` và tự chấm; câu `arrange` hiện mảng `[a, b]`; không hiển thị `explanation` và điểm kiếm được | `QuestionModel` chấp nhận payload không có `correct_answer`; nút `KIỂM TRA` gọi `POST /api/quiz/check` hiển thị đáp án chuẩn + **giải thích** ngay; cuối bài gọi `POST /api/quiz/submit` chốt điểm authoritative phía server + lưu `quiz_logs`, `user_mistakes`, `learning_stats`; hiện rõ điểm `+pts` trong hộp thoại kết thúc | Chống soi đáp án & gian lận điểm; hiển thị giải thích chi tiết từng câu; tự động đẩy số liệu thật sang Dashboard & Học viên trên Admin |
| **Ảnh đại diện Avatar (`user_avatar.dart`, `auth_service.dart`, `edit_profile_screen.dart`, `profile_screen.dart`)** | Nén ảnh lưu chuỗi Base64 trực tiếp lên Firestore (nặng cho Leaderboard); Firebase Storage yêu cầu gói trả phí | Upload ảnh nén qua `POST /api/avatar` lên PHP Server, chỉ lưu đường dẫn ngắn `avatarUrl` vào Firestore (`uploads/avatars/...`); tạo widget dùng chung `UserAvatar` hỗ trợ `avatarUrl` + fallback Base64 cũ + chữ cái đầu | Hoàn toàn **miễn phí**, giảm mạnh dung lượng đọc Firestore, Admin xem được avatar học viên, tài khoản cũ không bị mất ảnh |
| **Đồng bộ Học viên & Khóa tài khoản (`auth_service.dart`, `login_screen.dart`, `home_screen.dart`, `onboarding_screen.dart`)** | Admin hoàn toàn không thấy học viên; đăng ký mới thiếu `totalPoints` nên không hiện trên bảng xếp hạng | Đồng bộ hồ sơ sang MySQL qua `POST /api/users/sync` khi đăng ký, đăng nhập, mở app, sửa hồ sơ, chọn trình độ; khởi tạo sẵn `totalPoints: 0`; chặn đăng nhập nếu Admin khóa tài khoản (HTTP `403`) | Danh sách Học viên và biểu đồ thống kê trên Admin có dữ liệu thật ngay khi học viên sử dụng app |
| **Bảng xếp hạng & `firestore.rules` (`leaderboard_service.dart`, `leaderboard_screen.dart`, `firestore.rules`)** | Leaderboard đọc trực tiếp collection `users/` (lộ `email` người khác); repo chưa có `firestore.rules` | Tách collection công khai `leaderboard/{uid}` (chỉ chứa tên, điểm, streak, level, avatar — **cấm tuyệt đối email**); tạo bộ quy tắc bảo mật `firestore.rules` chuẩn hóa xác thực kiểu dữ liệu, kích thước, và cô lập quyền chủ sở hữu | Không lộ email người dùng khác; đủ tiêu chuẩn bảo mật Firestore cho báo cáo đồ án |

---

## 2. Danh sách file đã tạo mới & chỉnh sửa

### Cấu hình & Bảo mật Firebase
- **Sửa:** `.env` — xóa `GEMINI_API_KEY`, chỉ giữ `API_BASE_URL`.
- **Tạo mới:** `firestore.rules` — bộ quy tắc bảo mật Cloud Firestore hoàn chỉnh (cô lập `users/{uid}`, bất biến `quizAttempts`, kiểm tra schema/kiểu dữ liệu/kích thước, mở đọc xác thực không PII cho `leaderboard/{uid}`, cho phép đường dẫn avatar tương đối an toàn `uploads/avatars/...`).

### Lõi & Widget dùng chung
- **Sửa:** `lib/main.dart` — bỏ `flutter_gemini` và `Gemini.init()`.
- **Sửa:** `lib/features/learn/services/api_service.dart` — thêm `post()`, `postSseStream()`, `resolveMediaUrl()`, tự động đính kèm `Authorization: Bearer <Firebase ID Token>`, trả `statusCode` nhất quán.
- **Tạo mới:** `lib/widgets/user_avatar.dart` — widget hiển thị avatar thống nhất (preview → `avatarUrl` → legacy Base64 → chữ cái đầu).

### Auth, Profile, Home & Leaderboard
- **Sửa:** `lib/features/auth/services/otp_service.dart`, `lib/features/auth/screens/register_screen.dart`, `lib/features/auth/screens/otp_screen.dart` — chuyển OTP hoàn toàn sang server + nút gửi lại mã 60s + `dispose()` controller.
- **Sửa:** `lib/features/auth/services/auth_service.dart`, `lib/features/auth/screens/login_screen.dart`, `lib/features/auth/screens/onboarding_screen.dart` — `syncCurrentUserToBackend()`, `syncPublicLeaderboard()`, `loginDetailed()` chặn tài khoản bị khóa, upload avatar qua PHP, bắt mã lỗi `invalid-credential`, thêm `sendPasswordReset()`.
- **Sửa:** `lib/features/home/screens/edit_profile_screen.dart`, `lib/features/home/screens/profile_screen.dart`, `lib/features/home/screens/home_screen.dart`, `lib/features/home/services/achievement_service.dart` — dùng `UserAvatar`, kiểm tra nhập thiếu 1 trong 2 ô mật khẩu, đồng bộ bảng xếp hạng & backend.
- **Sửa:** `lib/features/leaderboard/services/leaderboard_service.dart`, `lib/features/leaderboard/screens/leaderboard_screen.dart` — đọc từ `leaderboard/`, giữ stream không tái tạo mỗi lần build, xử lý trạng thái lỗi.

### Chatbot AI & Quiz
- **Sửa:** `lib/features/chatbot/screens/hisubot_screen.dart`, `lib/features/chatbot/services/chat_history_service.dart`, `lib/features/chatbot/services/user_data_service.dart` — SSE streaming qua PHP Proxy, multi-turn history, sửa lỗi ghi đè bong bóng user, sửa Drawer realtime, xóa batch chia khúc >500 tin nhắn, bổ sung `learnedUnits` vào prompt.
- **Sửa:** `lib/features/learn/models/question_model.dart`, `lib/features/learn/services/topic_service.dart`, `lib/features/learn/services/quiz_service.dart`, `lib/features/learn/screens/quiz_screen.dart` — hỗ trợ câu hỏi ẩn `correct_answer`, chấm từng câu qua `POST /api/quiz/check`, chốt điểm qua `POST /api/quiz/submit`, hiển thị giải thích & điểm số, bảo lưu mốc hồi tim khi trừ tim.

### Kiểm thử Flutter (`test/learn/`)
- **Sửa:** `test/learn/question_model_test.dart`, `test/learn/live_cefr_test.dart`.
- **Tạo mới:** `test/learn/step1b_integration_test.dart` — kiểm thử `resolveMediaUrl`, `OtpService`, `QuizService.checkAnswer` + `finishQuiz` (đảm bảo điểm server ghi đè điểm giả của client & đồng bộ `leaderboard` không lộ email), `ApiService.postSseStream` đa lượt, `UserData.buildSystemPrompt`.

---

## 3. Kết quả kiểm thử đã xác nhận

1. **Quét bí mật & thư viện cũ trong `lib/`:** 0 kết quả cho `flutter_gemini`, `package:mailer`, `GEMINI_API_KEY` và tài khoản/mật khẩu SMTP cũ.
2. **Kiểm thử tự động Flutter + tích hợp live PHP/MySQL:**
   - Lệnh: `flutter test --no-pub --dart-define=LIVE_CEFR=true test/learn`
   - Kết quả: **`+51: All tests passed!`** (gồm cả test đọc toàn bộ 32 nhóm chủ đề–trình độ từ MySQL thật, xác nhận 100% có IPA, ID chuẩn `v1_A1_01`, ẩn `correct_answer`).
3. **Phân tích tĩnh (`flutter analyze` trên 11 vùng file đã sửa/tạo mới):** **0 error, 0 warning**.
4. **Kiểm tra `firestore.rules`:** 0 lỗi cú pháp/dấu ngoặc, xác minh 9 test case regex cho `avatarUrl`.

---

## 4. Bản vá nhanh sau kiểm thử thực tế trên LDPlayer + Apache
- **Vấn đề gặp phải:** `HisubotScreen` báo `TimeoutException after 0:00:45` do model `gemini-3.6-flash` bị treo ở chế độ Free Tier streaming (`0 bytes received` trong 60s), khiến app Flutter timeout (45s) trước khi PHP kịp chuyển sang model dự phòng.
- **Đã xử lý:**
  - Chuyển model mặc định trong [backend/.env](file:///c:/MyFlutterProjects/hisuesl/backend/.env) & [GeminiProxyService.php](file:///c:/MyFlutterProjects/hisuesl/backend/services/GeminiProxyService.php) sang **`gemini-3.5-flash-lite`** (đo thực tế trả về trong **~1.1 giây**, `HTTP 200`) và dự phòng **`gemini-3.1-flash-lite`**.
  - Bổ sung `CURLOPT_LOW_SPEED_TIME => 12` (treo 12 giây không có byte là lập tức failover sang model dự phòng), đặt `thinkingConfig.thinkingLevel = "minimal"` (`GEMINI_THINKING_LEVEL=minimal`), tắt `output_buffering` PHP và xả gói đệm SSE ban đầu (`: connected` 2KB) để vượt qua bộ đệm 4KB của XAMPP `php.ini` — đo thực tế TTFB giảm từ ~20s/treo 45s xuống còn **`1.05 giây`** (xong toàn câu trong **`1.58 giây`**).
  - Cập nhật [api_service.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/learn/services/api_service.dart) (`postSseStream`): thêm timeout 30s cho cả kết nối lẫn luồng chunk và thông báo tiếng Việt thân thiện khi gặp `TimeoutException`.
  - Kiểm thử lại: `backend/tests/run.php` **`PASS: 1,129 checks`**, gọi live `gemini-3.5-flash-lite` và `gemini-3.1-flash-lite` đều trả về `HTTP 200` trong **~1–2 giây**.
- **Tối ưu hiển thị font phiên âm IPA trên toàn bộ App (fix lỗi ô vuông `▯` của `Dongle`):**
  - *Nguyên nhân:* Font `GoogleFonts.dongle` không chứa bộ ký tự Unicode IPA (`ʃ`, `ɪ`, `ə`, `ŋ`, `θ`, `ð`, `ˈ`, `ˌ`, `ː`...), khiến chuỗi phiên âm như `/ʃeɪk hændz/` bị hiển thị thành `/▯e▯k hændz/` trong bảng giải thích Quiz.
  - *Giải pháp:* Tạo widget tái sử dụng [ipa_text.dart](file:///c:/MyFlutterProjects/hisuesl/lib/widgets/ipa_text.dart) dùng **`GoogleFonts.notoSans`** (hỗ trợ 100% bảng ký tự IPA quốc tế):
    - `IpaText.rich`: tự động tách các đoạn `/.../` trong câu giải thích sang `Noto Sans` (tỷ lệ cỡ chữ `0.66x` để cân chiều cao với `Dongle`), giữ nguyên văn bản tiếng Việt/Anh bằng `Dongle` và gắn `fontFamilyFallback` (`Noto Sans`, `Roboto`).
    - `IpaText.pure`: hiển thị phiên âm IPA đứng riêng (Flashcard, Từ yêu thích).
    - `IpaText.withIpaFallback`: gắn font dự phòng IPA cho Markdown của Hisubot.
  - *Các file áp dụng:* `quiz_screen.dart` (bảng kết quả, ôn lỗi sai, tiêu đề câu hỏi), `flashcard_screen.dart` (+ bổ sung `dispose()`), `favorite_detail_screen.dart` (hiển thị thêm phiên âm IPA + chống tràn dòng + `dispose()`), `hisubot_screen.dart`, `app_typography.dart`.
  - *Kiểm thử:* Thêm [ipa_text_test.dart](file:///c:/MyFlutterProjects/hisuesl/test/learn/ipa_text_test.dart) — kiểm thử tách IPA, không bắt nhầm `C/F`, `9/10`, `A/B/C`, và xác minh style `NotoSans`.
- **Xác nhận thực tế trên LDPlayer + Admin Panel:** Người dùng đã test thành công nộp bài Quiz B1, đồng bộ điểm/streak/lịch sử Quiz (`9/10`, `90%`, `+250`, `Đạt`) và ghi nhận câu hay sai vào lịch ôn SRS (`reliable`, chu kỳ 1 ngày) lên trang Chi tiết Học viên của Admin Panel.

---

## 5. Lưu ý triển khai & Bước tiếp theo

- **Cập nhật Firestore Rules lên Firebase Console:** Copy nội dung file [firestore.rules](file:///c:/MyFlutterProjects/hisuesl/firestore.rules) dán vào mục *Firestore Database → Rules → Publish* trên Firebase Console để kích hoạt bảo mật thật cho cả `unitProgress`, `quizAttempts` và collection công khai mới `leaderboard`.
- **Đồng bộ Apache XAMPP:** Nhớ copy thư mục `backend/` mới nhất vào `C:\xampp\htdocs\hisuesl_backend\` trước khi chạy thử App trên LDPlayer/điện thoại (và chạy lại `adb reverse tcp:8080 tcp:80` nếu dùng LDPlayer).
- **Bước tiếp theo (Bước 1C):** Thêm mô tả chi tiết CEFR ở `OnboardingScreen` + chặn kẹt `Chưa chọn`, kích hoạt **Hộp quà cuối lộ trình** mở rương lên cấp CEFR + chọn lại trình độ trong Hồ sơ, sửa sạch luồng **Quiz hết tim** (chặn chạm ngoài, 2 nút rõ ràng: *Vào shop mua tim* trồi lên rồi tiếp tục làm bài nếu đã mua, hoặc *Thoát bài làm* về hẳn màn trước) + `PopScope`, thêm **Quên mật khẩu**, sửa kiểm tra Thành tựu và nút bật/tắt thông báo nhắc học.
