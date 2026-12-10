# Nhật ký cập nhật — Bước 2C: Nâng cấp Hisubot thành Gia sư AI đa chế độ & Rào chắn vận hành thực tế

- **Ngày thực hiện:** 2026-12-09
- **Mục tiêu:** Nâng cấp Hisubot từ khung chat hỏi đáp đơn lẻ thành **Gia sư tiếng Anh AI 3 chế độ có cấu trúc** (*Gia sư cá nhân hóa*, *Đóng vai theo 8 chủ đề*, *Sửa bài viết*) kết nối trực tiếp với dữ liệu thật trong MySQL, đồng thời triển khai đầy đủ **6 rào chắn vận hành thực tế** (System Prompt chuẩn phía Server, Rate Limit 3 tầng theo phút/giờ/ngày, kiểm soát ký tự & token theo chế độ, gợi ý mở đầu theo CEFR, khôi phục bài viết khi gửi lỗi, và nút nghe TTS chỉ trích đúng phần tiếng Anh).

---

## 1. Bảng đối chiếu Trước → Sau (Before → After)

| Hạng mục | Trước Bước 2C | Sau Bước 2C |
|---|---|---|
| **Quyền kiểm soát System Prompt** | App Flutter tự lắp ghép `system_prompt` và gửi lên `POST /api/chat` (dễ bị sửa payload/prompt injection nếu kẻ xấu gọi trực tiếp API) | Tạo [HisubotPromptService.php](file:///c:/MyFlutterProjects/hisuesl/backend/services/HisubotPromptService.php) phía Server PHP — hoàn toàn bỏ qua `system_prompt` từ client, thiết lập rào chắn **chỉ hỗ trợ học tiếng Anh**, tự truy vấn MySQL lấy trình độ CEFR, **Top 5 câu hay sai** (chế độ *Gia sư*) và **từ vựng đúng `unit_id + cefr_level`** (chế độ *Đóng vai*) |
| **Giới hạn Request (Rate Limiting) & Minh bạch hạn mức** | Chỉ có 1 lớp `40 lượt/giờ/user` (1 người bấm spam liên tục vẫn có thể làm nổ RPM của Google cho toàn hệ thống) | Triển khai **Rate Limit 3 tầng** trong [ChatController.php](file:///c:/MyFlutterProjects/hisuesl/backend/controllers/ChatController.php) & [RateLimiter.php](file:///c:/MyFlutterProjects/hisuesl/backend/services/RateLimiter.php): **`5 lượt/phút`**, **`25 lượt/giờ`**, **`60 lượt/ngày`** (tùy chỉnh trong `.env`), kiểm tra độ dài hợp lệ **trước** khi trừ lượt, bổ sung `GET /api/chat/quota` và trả kèm `quota` ngay cuối luồng SSE để hiện *"Còn X/60 lượt hôm nay"* |
| **Kiểm soát Token & Độ dài đầu vào/đầu ra** | Mọi chế độ đều cho gửi tới 4.000 ký tự và 20 lượt lịch sử, không giới hạn `maxOutputTokens` | Áp dụng hạn mức hợp lý theo chế độ ở cả App & Server: **Gia sư / Đóng vai ≤ 500 ký tự** (`12` lượt gần nhất, `maxOutputTokens: 550`), **Sửa bài viết ≤ 1.500 ký tự** (`8` lượt gần nhất, `maxOutputTokens: 900`), kèm bộ đếm ký tự trực tiếp khi gõ dài |
| **3 chế độ luyện tập & 8 kịch bản Đóng vai** | Chỉ có 1 khung hỏi đáp tự do | Thanh chọn 3 chế độ ngay đầu [hisubot_screen.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/chatbot/screens/hisubot_screen.dart): **Gia sư**, **Đóng vai** (dải 8 chủ đề thật của app: *Chào hỏi, Thời tiết, Thời gian, Mua sắm, Thể thao, Công việc, Thường ngày, Giáo dục*), và **Sửa bài viết** (chấm 4 mục: *Điểm số → Bản viết đã sửa trong blockquote → Lỗi ngữ pháp → Gợi ý nâng band*), kèm **gợi ý mở đầu nhanh (Quick Prompts)** theo CEFR |
| **Lưu lịch sử & Drawer** | Các cuộc trò chuyện không phân biệt chế độ; hộp thoại Đổi tên tạo `TextEditingController` chưa `dispose()` | Lưu `mode` (`free`, `roleplay:1..8`, `writing`) vào `conversations.mode` (tương thích sẵn với `firestore.rules`, **không cần sửa Rules**); [conversation_list_drawer.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/chatbot/widgets/conversation_list_drawer.dart) hiển thị nhãn màu chế độ rõ ràng và tách `_RenameConversationDialog` `StatefulWidget` tự `dispose()` an toàn |
| **Nghe phát âm tiếng Anh & Khôi phục bài khi lỗi mạng** | Chưa có nút nghe phát âm tin nhắn AI; gửi lỗi làm xóa mất nội dung người dùng vừa gõ và chèn tin lỗi rác vào Firestore | Bổ sung `ChatModeConfig.extractEnglishForTts()` chỉ trích **phần tiếng Anh** (trên đường kẻ `---` ở *Đóng vai* hoặc trích dẫn `>` ở *Sửa bài viết*) cho nút **"Nghe tiếng Anh"**; bổ sung nút **Dừng trả lời** khi đang stream; nếu gửi gặp lỗi trước khi nhận chunk đầu tiên thì **khôi phục nguyên văn bài vào ô nhập** và báo SnackBar gọn gàng |

---

## 2. Danh sách file đã tạo mới & chỉnh sửa

### Backend PHP
- **[Tạo mới]** [backend/services/HisubotPromptService.php](file:///c:/MyFlutterProjects/hisuesl/backend/services/HisubotPromptService.php): System Prompt chuẩn phía server cho 3 chế độ, 8 kịch bản Role-play, truy vấn từ vựng Unit/CEFR & Top 5 lỗi sai từ MySQL, rào chắn phạm vi tiếng Anh & hạn mức ký tự/token từng chế độ.
- **[Chỉnh sửa]** [backend/services/RateLimiter.php](file:///c:/MyFlutterProjects/hisuesl/backend/services/RateLimiter.php): Thêm `RateLimiter::status()` (đọc hạn mức không tăng bộ đếm) và hỗ trợ thông báo lỗi tùy biến theo từng tầng.
- **[Chỉnh sửa]** [backend/services/GeminiProxyService.php](file:///c:/MyFlutterProjects/hisuesl/backend/services/GeminiProxyService.php): Hỗ trợ `max_message_chars`, `max_output_tokens`, `max_history_turns`, `max_turn_chars`, `done_meta` (đính kèm `quota` vào cuối SSE).
- **[Chỉnh sửa]** [backend/controllers/ChatController.php](file:///c:/MyFlutterProjects/hisuesl/backend/controllers/ChatController.php): Thêm `GET /api/chat/quota`, áp dụng Rate Limit 3 tầng (pre-check tránh trừ lượt oan), dùng `HisubotPromptService`.
- **[Chỉnh sửa]** [backend/index.php](file:///c:/MyFlutterProjects/hisuesl/backend/index.php): Đăng ký route `'chat:quota'` (`GET`).
- **[Chỉnh sửa]** [backend/.env.example](file:///c:/MyFlutterProjects/hisuesl/backend/.env.example): Ghi chú 3 biến `CHAT_RATE_LIMIT_PER_MINUTE`, `CHAT_RATE_LIMIT_PER_HOUR`, `CHAT_RATE_LIMIT_PER_DAY`.
- **[Chỉnh sửa]** [backend/tests/level1_api.php](file:///c:/MyFlutterProjects/hisuesl/backend/tests/level1_api.php): Bổ sung 15 check kiểm thử cho `GET /api/chat/quota`, chế độ `roleplay:4`, `writing` (1.500 ký tự), chặn >500 ký tự ở `free` không trừ quota, kiểm tra System Prompt guardrails và chặn burst 6 tin/phút (`429`).

### Ứng dụng Flutter
- **[Tạo mới]** [lib/features/chatbot/models/chat_mode.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/chatbot/models/chat_mode.dart): `HisubotMode`, `RoleplayTopic` (8 chủ đề), `ChatModeConfig` (serialize/parse, Quick Prompts theo CEFR, `extractEnglishForTts`), `ChatQuotaInfo`.
- **[Chỉnh sửa]** [lib/features/chatbot/models/conversation.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/chatbot/models/conversation.dart): Thêm trường `mode` và `modeConfig`.
- **[Chỉnh sửa]** [lib/features/chatbot/services/chat_history_service.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/chatbot/services/chat_history_service.dart) & [lib/features/chatbot/services/user_data_service.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/chatbot/services/user_data_service.dart): Lưu/đọc/cập nhật `mode` trên Firestore và hỗ trợ tiêm dependency kiểm thử.
- **[Chỉnh sửa]** [lib/features/learn/services/api_service.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/learn/services/api_service.dart): Bổ sung callback `onDoneEvent` cho `postSseStream` để nhận `quota` trực tiếp từ sự kiện `done`.
- **[Chỉnh sửa]** [lib/features/chatbot/screens/hisubot_screen.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/chatbot/screens/hisubot_screen.dart): Thanh chọn 3 chế độ, dải 8 chủ đề Đóng vai, dòng hiển thị lượt hỏi còn lại trong ngày, Quick Prompts theo CEFR, nút *"Nghe tiếng Anh"* thông minh, nút *Dừng trả lời*, ô nhập đa dòng + bộ đếm ký tự, và tự khôi phục bài viết khi gửi lỗi.
- **[Chỉnh sửa]** [lib/features/chatbot/widgets/conversation_list_drawer.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/chatbot/widgets/conversation_list_drawer.dart): Gắn nhãn chế độ màu cho từng đoạn chat và chuẩn hóa `_RenameConversationDialog` `dispose()`.
- **[Tạo mới]** [test/learn/step2c_hisubot_test.dart](file:///c:/MyFlutterProjects/hisuesl/test/learn/step2c_hisubot_test.dart): Bộ kiểm thử unit + widget 360px cho chế độ chat, trích xuất TTS tiếng Anh, chuyển chế độ/chủ đề trên `HisubotScreen` và `ConversationListDrawer`.

---

## 3. Kết quả kiểm thử (Verification)

| Bộ kiểm thử | Lệnh thực thi | Kết quả |
|---|---|---|
| **Backend PHP API & Hisubot 3-tier Guardrails** | `C:\xampp\php\php.exe backend/tests/run.php` | **`PASS: 1,158 checks`** (tăng +15 check mới cho Bước 2C) |
| **Phân tích tĩnh module Chatbot & Test 2C** | `flutter analyze --no-pub lib/features/chatbot ...` | **`No issues found!`** (`0 error, 0 warning, 0 info`) |
| **Toàn bộ Flutter Test + Live MySQL** | `flutter test --no-pub --dart-define=LIVE_CEFR=true` | **`+90: All tests passed!`** (+6 bài test mới trong `step2c_hisubot_test.dart`) |

---

## 4. Ghi chú đồng bộ & Sửa lỗi phát hiện khi test thực tế
- **Sửa lỗi nhận diện trình độ CEFR (`FirebaseAuthService.php`):** Khi test thực tế phát hiện `FirebaseAuthService::requireUser()` chỉ `SELECT is_locked` từ bảng `app_users` (thiếu `display_name, cefr_level`) khiến `HisubotPromptService` rơi về mặc định `A1` dù học viên đang ở `B1`. Đã nâng cấp `requireUser()` lấy đồng thời `is_locked, display_name, cefr_level` từ MySQL (kèm fallback `cefr_level` hợp lệ nếu tài khoản mới chưa đồng bộ), và bổ sung kiểm thử hồi quy xác nhận server đọc đúng `cefr_level` thật của học viên.
- **Firestore Security Rules (`firestore.rules`):** Không cần thay đổi (trường `conversations.mode` đã được cấp phép hợp lệ từ 1–50 ký tự).
- **XAMPP Local:** Cần copy thư mục `backend/` (ghi đè, giữ nguyên `uploads\avatars\`) sang `C:\xampp\htdocs\hisuesl_backend\` để kích hoạt `FirebaseAuthService.php`, `HisubotPromptService.php`, Rate Limit 3 tầng và route `GET /api/chat/quota`.
