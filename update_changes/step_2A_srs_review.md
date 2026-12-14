# Nhật ký cập nhật — Bước 2A: Hệ thống Ôn tập Thông minh SRS (SM-2 / Leitner), Nhắc ôn tự động & Hồi +1 tim miễn phí

- **Ngày thực hiện:** 2026-12-09
- **Mục tiêu:** Khai thác dữ liệu câu hay sai thực tế trong bảng `user_mistakes` để xây dựng hoàn chỉnh hệ thống **Lặp lại ngắt quãng ẩn (Implicit Spaced Repetition System — SM-2/Leitner)** xuyên suốt từ PHP Backend đến ứng dụng Flutter, tích hợp tính năng **"Ôn lỗi sai SRS nhận +1 tim miễn phí"** ngay trong Cửa hàng Tim khi hết tim & thiếu điểm, cùng cơ chế đặt lịch thông báo nhắc ôn tự động tránh giờ nghỉ đêm.

---

## 1. Bảng đối chiếu Trước → Sau (Before → After)

| Hạng mục | Trước Bước 2A | Sau Bước 2A |
|---|---|---|
| **Hàng đợi & Chấm ôn SRS phía Server** | Chỉ có `GET /api/users/mistakes` trả danh sách thô, chưa có thuật toán cập nhật chu kỳ ôn SM-2/Leitner và chưa chấm câu ôn riêng | Thêm [SrsService.php](file:///c:/MyFlutterProjects/hisuesl/backend/services/SrsService.php) & [SrsController.php](file:///c:/MyFlutterProjects/hisuesl/backend/controllers/SrsController.php) với 2 endpoint bảo vệ bằng Firebase ID Token + rate limit `180/10 phút`: `GET /api/srs/queue` (không lộ `correct_answer`, phân tầng `learning / reviewing / mastered`) và `POST /api/srs/review` (chấm bài phía server qua `QuizGradingService`, cập nhật SM-2/Leitner trong giao dịch MySQL: đúng lần 1→3 ngày, lần 2→7 ngày, lần 3+→`min(60, max(14, round(prev*EF)))`, sai→reset về 1 ngày & giảm `EF - 0.20`) |
| **Màn hình Ôn tập thông minh** | Chưa có màn hình ôn tập lại lỗi sai | Tạo [srs_review_screen.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/srs/screens/srs_review_screen.dart) hỗ trợ đủ **4 dạng câu hỏi** (`multipleChoice`, `listening`, `arrange`, `typing`), gắn huy hiệu **"Không mất tim"**, hiển thị phiên âm IPA bằng `IpaText.rich`, hiển thị ngay thẻ phản hồi lịch hẹn SM-2 (`Hẹn ôn lại sau 3 ngày`) sau từng câu, và hộp thoại tổng kết (+5 XP/câu tối đa 50 XP + hồi `+1 tim miễn phí` khi đạt `>= 60%`) |
| **Thẻ SRS trên Hành trình (`HomeScreen`)** | Không có lối vào ôn tập lỗi sai trên màn hình chính | Thêm thẻ SRS gọn gàng phía trên danh sách bài học trong [home_screen.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/home/screens/home_screen.dart) khi người học có ít nhất 1 câu sai (`ÔN NGAY` khi có câu đến hạn, `ÔN SỚM` khi đã xong lượt hôm nay), tự động làm mới sau khi thoát Quiz hoặc SRS Review |
| **Cửa hàng Tim khi `0/5` tim & thiếu điểm** | Chỉ báo thiếu điểm & đếm ngược hồi tim, người học không thể hành động ngay để có tim | Bổ sung nút **"ÔN LỖI SAI SRS NHẬN +1 TIM MIỄN PHÍ"** trong [heart_shop_sheet.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/home/widgets/heart_shop_sheet.dart); khi người học ôn xong đạt `>= 60%`, tự động cộng `+1 tim` (Firestore Transaction + đồng bộ MySQL) và quay thẳng lại `QuizScreen` để làm tiếp |
| **Thông báo nhắc ôn SRS tự động** | Chỉ có 1 thông báo nhắc học cố định hằng ngày (ID `0`) | Bổ sung kênh nhắc ôn SRS riêng (ID `2`, `srs_review_channel_v1`) trong [notification_service.dart](file:///c:/MyFlutterProjects/hisuesl/lib/core/services/notification_service.dart); hàm `SrsService.computeSafeReminderTime` tự động tránh khung giờ ngủ `22:00–07:59` (dời về `08:30` sáng hôm sau) |
| **An toàn layout & âm thanh trên màn 360px** | `SoundService` khởi tạo `AudioPlayer` ngay khi tạo object; layout AppBar/Dialog hẹp dễ chạm mép ở 360px | Chuyển `AudioPlayer` sang khởi tạo lười (lazy) trong [sound_service.dart](file:///c:/MyFlutterProjects/hisuesl/lib/core/services/sound_service.dart); bảo vệ AppBar badge, bottom sheet (`isScrollControlled: true`) và Dialog tổng kết bằng `ConstrainedBox` + `FittedBox` + `Expanded` (0 overflow ở 360×720) |

---

## 2. Danh sách file đã tạo mới & chỉnh sửa

### Backend PHP
- **[Tạo mới]** [backend/services/SrsService.php](file:///c:/MyFlutterProjects/hisuesl/backend/services/SrsService.php): Logic tính tóm tắt SRS (`summary`), phân loại mức thành thạo (`masteryStage`), truy vấn hàng đợi ôn tập an toàn (`queue`) và chấm ôn + cập nhật lịch SM-2/Leitner (`submitReview`).
- **[Tạo mới]** [backend/controllers/SrsController.php](file:///c:/MyFlutterProjects/hisuesl/backend/controllers/SrsController.php): Controller cho `GET /api/srs/queue` và `POST /api/srs/review`.
- **[Chỉnh sửa]** [backend/index.php](file:///c:/MyFlutterProjects/hisuesl/backend/index.php): Đăng ký route `srs:queue` và `srs:review`.
- **[Chỉnh sửa]** [backend/controllers/UserController.php](file:///c:/MyFlutterProjects/hisuesl/backend/controllers/UserController.php): Chuyển `GET /api/users/mistakes` sang dùng chung `SrsService::queue()` trả kèm `summary`.
- **[Chỉnh sửa]** [backend/tests/level1_api.php](file:///c:/MyFlutterProjects/hisuesl/backend/tests/level1_api.php): Bổ sung 10 kiểm thử tự động cho `GET /api/srs/queue` và chuỗi 4 lượt ôn SM-2 (`3 ngày → 7 ngày → >=14 ngày mastered → reset 1 ngày khi sai`).

### Ứng dụng Flutter
- **[Tạo mới]** [lib/features/srs/models/srs_item.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/srs/models/srs_item.dart): Các model `SrsSummary`, `SrsItem`, `SrsQueueResponse`, `SrsReviewResult`, `SrsSessionReward`.
- **[Tạo mới]** [lib/features/srs/services/srs_service.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/srs/services/srs_service.dart): Gọi API SRS, giao dịch thưởng điểm + hồi `+1 tim` trên Firestore + đồng bộ Leaderboard/MySQL, và lập lịch thông báo nhắc ôn an toàn theo giờ ban ngày.
- **[Tạo mới]** [lib/features/srs/screens/srs_review_screen.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/srs/screens/srs_review_screen.dart): Màn hình ôn tập SRS hoàn chỉnh hỗ trợ 4 dạng câu hỏi, `IpaText`, `PopScope`, chế độ ôn sớm & chế độ hồi tim miễn phí.
- **[Chỉnh sửa]** [lib/core/services/notification_service.dart](file:///c:/MyFlutterProjects/hisuesl/lib/core/services/notification_service.dart): Thêm `scheduleSrsReviewNotification()` và `cancelSrsNotification()`.
- **[Chỉnh sửa]** [lib/core/services/sound_service.dart](file:///c:/MyFlutterProjects/hisuesl/lib/core/services/sound_service.dart): Chuyển `AudioPlayer` sang khởi tạo lười (lazy) và thay `print` bằng `debugPrint`.
- **[Chỉnh sửa]** [lib/features/home/screens/home_screen.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/home/screens/home_screen.dart): Thêm thẻ SRS `_buildSrsReviewCard` trên tab Hành trình, tự tải lại sau Quiz/SRS và đồng bộ lịch nhắc ôn.
- **[Chỉnh sửa]** [lib/features/home/widgets/heart_shop_sheet.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/home/widgets/heart_shop_sheet.dart): Thêm nút *"ÔN LỖI SAI SRS NHẬN +1 TIM MIỄN PHÍ"* khi hết tim (`0/5`) và thiếu điểm (`< 1000`).
- **[Tạo mới]** [test/learn/step2a_srs_test.dart](file:///c:/MyFlutterProjects/hisuesl/test/learn/step2a_srs_test.dart): Bộ kiểm thử unit + HTTP + widget 360px cho toàn bộ luồng SRS.
- **[Chỉnh sửa]** [test/learn/step1c_ux_cefr_test.dart](file:///c:/MyFlutterProjects/hisuesl/test/learn/step1c_ux_cefr_test.dart): Cập nhật xác minh nút hồi tim SRS mới trong `HeartShopSheet`.

---

## 3. Kết quả kiểm thử (Verification)

| Bộ kiểm thử | Lệnh thực thi | Kết quả |
|---|---|---|
| **Backend PHP API & SRS SM-2** | `C:\xampp\php\php.exe backend/tests/run.php` | **`PASS: 1,143 checks`** (tăng +10 check SRS mới) |
| **Toàn bộ Flutter Test + Live MySQL** | `flutter test --no-pub --dart-define=LIVE_CEFR=true` | **`+72: All tests passed!`** (gồm `step2a_srs_test.dart` unit + HTTP + 360px widget test) |
| **Phân tích tĩnh toàn bộ file Bước 2A** | `flutter analyze --no-pub lib/features/srs ...` | **`No issues found!`** (`0 error, 0 warning, 0 info`) |

---

## 4. Ghi chú đồng bộ, UX Copy & Bảo mật
- **Ngôn ngữ hiển thị thân thiện với người dùng:** Toàn bộ giao diện Flutter (thẻ trên Hành trình, Cửa hàng Tim, màn hình Ôn tập, hộp thoại tổng kết, thông báo đẩy) đã loại bỏ hoàn toàn thuật ngữ kỹ thuật (*"SRS"*, *"SM-2"*, *"đường cong quên lãng"*) và thay bằng ngôn ngữ đời thường dễ hiểu (**"Ôn lại câu sai"**, **"Đã ôn xong hôm nay!"**, **"Cần nhớ kỹ / Đang ghi nhớ / Đã nhớ vững"**, **"ÔN CÂU SAI NHẬN +1 TIM MIỄN PHÍ"**), đồng thời rút gọn phụ đề để không bị cắt `...` trên màn hình hẹp. Thuật ngữ kỹ thuật SRS/SM-2 chỉ giữ ở tầng code, API và tài liệu báo cáo đồ án.
- **Firestore Security Rules (`firestore.rules`):** Không cần sửa — quyền chủ sở hữu cập nhật `hearts`, `lastHeartUpdate`, `points`, `totalPoints` và `leaderboard/{uid}` đã được kiểm soát đầy đủ từ Cấp độ 1.
- **XAMPP Local:** Cần copy thư mục `backend/` (ghi đè, giữ lại `uploads\avatars\`) vào `C:\xampp\htdocs\hisuesl_backend\` để Apache phục vụ 2 route mới `GET /api/srs/queue` và `POST /api/srs/review`.

---

## 5. Chuẩn hóa nghiệp vụ thực tế bảo vệ Đồ án (2026-12-14)
1. **Tách bạch vòng đời 3 trạng thái & "tốt nghiệp" câu đã thuộc vững ([SrsService.php](file:///c:/MyFlutterProjects/hisuesl/backend/services/SrsService.php), [srs_item.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/srs/models/srs_item.dart), [home_screen.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/home/screens/home_screen.dart)):**
   - Bổ sung `active_count` và `upcoming_count` trong `GET /api/srs/queue`; các câu đạt chuẩn **đã nhớ vững** (`correct_streak >= 3 && interval_days >= 14`) tự động tốt nghiệp khỏi hàng đợi cần ôn (vẫn giữ bản ghi lịch sử thống kê, và sẽ quay lại nếu làm sai lại trong Quiz thật).
   - Loại bỏ hoàn toàn hiện tượng nhảy số gây hiểu nhầm `6 → 11` trên thẻ Hành trình: khi `due_count == 0` hiển thị rõ **`Đã xong hôm nay • Nhắc lại sau X ngày`** (nút **`ÔN THÊM`**), và khi `active_count == 0` tự động ẩn thẻ.
2. **Vòng sửa câu vừa nhầm ngay cuối phiên — Immediate Remediation ([srs_review_screen.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/srs/screens/srs_review_screen.dart), [SrsService.php](file:///c:/MyFlutterProjects/hisuesl/backend/services/SrsService.php)):**
   - Kết hợp 2 vòng lặp sư phạm chuẩn Duolingo/Anki: câu trả lời **sai** ở lượt đầu được ghi nhận reset chu kỳ dài hạn về `+1 ngày`, đồng thời đưa về cuối phiên ôn để học viên tự sửa đúng ngay (`Sửa lại câu vừa nhầm`, tối đa 2 lần thử tránh kẹt vòng lặp).
   - Gửi cờ `is_retry: true` lên `POST /api/srs/review` để server chấm đáp án và giải thích nhưng **không ghi đè lịch `+1 ngày`** đã đặt ở lần sai đầu tiên.
3. **Chống lách thuật toán SM-2 & chống farm điểm/tim ở chế độ `ÔN THÊM` ([SrsService.php](file:///c:/MyFlutterProjects/hisuesl/backend/services/SrsService.php), [SrsController.php](file:///c:/MyFlutterProjects/hisuesl/backend/controllers/SrsController.php), [srs_service.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/srs/services/srs_service.dart)):**
   - Trả lời đúng khi **chưa đến hạn** (`is_due == false`, `review_mode = 'early'`) sẽ **giữ nguyên `correct_streak` & `interval_days`** (`schedule_updated: false`) để bảo vệ nguyên lý đường cong quên lãng Ebbinghaus; ngược lại nếu trả lời **sai** khi ôn sớm vẫn reset về `+1 ngày`.
   - Phiên luyện thêm thuần túy (`ÔN THÊM`, không có câu đến hạn) cộng **0 điểm xếp hạng** (chỉ câu ôn đúng hạn mới cộng `+5 điểm/câu`, tối đa `50 điểm/phiên`).
   - Giới hạn hồi tim miễn phí qua ôn tập tối đa **2 tim/ngày** xác thực phía server (`POST /api/srs/claim-heart` qua bảng `api_rate_limits`), không cần thay đổi `firestore.rules`.
4. **Kiểm thử hồi quy sau chuẩn hóa:**
   - PHP Backend (`backend/tests/run.php`): **`PASS: 1,183 checks`** (bổ sung kiểm thử chống lách SM-2 ôn sớm, tốt nghiệp `mastered`, `is_retry`, giới hạn 2 tim/ngày và bộ lọc `exclude_speaking=1`).
   - Flutter (`flutter test --dart-define=LIVE_CEFR=true`): **`+107: All tests passed!`** (gồm bộ kiểm thử `SrsOverviewScreen` 360px, ngưỡng đạt 70%, vòng sửa câu sai và chế độ luyện thêm trong [step2a_srs_test.dart](file:///c:/MyFlutterProjects/hisuesl/test/learn/step2a_srs_test.dart)).
   - `flutter analyze`: **0 errors, 0 warnings**.

---

## 6. Nâng cấp UX lấy người dùng làm trung tâm — Chu kỳ 4 mốc 3-7-10-14, Anti-Cramming 24h & Ngưỡng đạt 70% (2026-12-14)
- **Chu kỳ 4 mốc tốt nghiệp (`1 → 3 → 7 → 10 → 14+ ngày`) & Hàng đợi ưu tiên khẩn cấp ([SrsService.php](file:///c:/MyFlutterProjects/hisuesl/backend/services/SrsService.php), [QuizGradingService.php](file:///c:/MyFlutterProjects/hisuesl/backend/services/QuizGradingService.php)):**
  - Bổ sung mốc đệm **10 ngày** giữa 7 và 14 ngày để tránh học viên bị sao lãng khi học nhiều từ vựng; một câu sai cần vượt qua đủ **4 chu kỳ** (`3 → 7 → 10 → >=14 ngày`, `correct_streak >= 4`) mới tốt nghiệp (`mastered`) khỏi danh sách cần ôn.
  - Sắp xếp theo **Luyện tập xen kẽ theo độ khẩn cấp (*Urgency-First Interleaved Practice*)**: `Cần ôn hôm nay` → `Quan trọng • 1 ngày` → `Đang củng cố • 3 ngày` → `Cần nhắc lại • 7 ngày` → `Sắp nhớ vững • 10 ngày`; các câu đã nâng bậc trong 24h qua tự lùi xuống cuối hàng để nhường chỗ cho câu khẩn cấp kế tiếp.
- **Cơ chế Anti-Cramming & Lịch đến hạn theo mốc 00:00 ngày mới giờ Việt Nam (`+07:00`) ([environment.php](file:///c:/MyFlutterProjects/hisuesl/backend/config/environment.php), [SrsService.php](file:///c:/MyFlutterProjects/hisuesl/backend/services/SrsService.php), [QuizGradingService.php](file:///c:/MyFlutterProjects/hisuesl/backend/services/QuizGradingService.php)):**
  - Chuẩn hóa múi giờ phiên PHP (`Asia/Ho_Chi_Minh`) và MySQL/TiDB (`SET time_zone = '+07:00'` qua `PDO::MYSQL_ATTR_INIT_COMMAND`, không phát sinh thêm round-trip).
  - Mọi mốc `next_review_at` được đặt về **00:00:00 của ngày đích** (`TIMESTAMP(DATE_ADD(CURDATE(), INTERVAL ? DAY))`) và kiểm tra đến hạn bằng `DATE(next_review_at) <= CURDATE()` → học viên làm sai tối hôm trước thì sáng hôm sau mở app lúc nào cũng đã sẵn sàng **`Cần ôn hôm nay`**, đồng bộ 100% với **Day Streak** và tự ghép với giờ nhắc thông báo ban ngày `08:30`.
  - Anti-Cramming theo ngày lịch (`DATE(updated_at) < CURDATE()`): câu mới sai (`streak = 0`) hoặc sang ngày mới sau `00:00` được nâng **+1 bậc chu kỳ** (`review_mode = 'early_advance'`), còn lặp lại trong cùng ngày lịch bị giữ nguyên chu kỳ (`review_mode = 'early_cooldown'`).
- **Màn hình tổng quan "Danh sách câu sai" tinh gọn ([srs_overview_screen.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/srs/screens/srs_overview_screen.dart), [srs_review_screen.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/srs/screens/srs_review_screen.dart), [speaking_practice_card.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/speaking/widgets/speaking_practice_card.dart)):**
  - Hiển thị nhãn gọn **`Chủ đề: ...`** (bỏ lặp cấp độ & bỏ dòng chú thích thừa dưới nút bấm), công tắc **`Bao gồm câu phát âm (Micro)`** (`exclude_speaking=1`), nút hành động **`ÔN X CÂU NGAY`** (khi có câu đến hạn) hoặc **`ÔN CÁC CÂU QUAN TRỌNG`** (ôn trọn 1 lượt trộn xen kẽ phát âm & câu thường).
  - Nút **`Chưa tiện nói (Để lần sau)`** nâng cấp sang `OutlinedButton.icon` có viền rõ ràng.
  - Đồng nhất ngưỡng đạt & hồi tim miễn phí **`>= 70%`** toàn hệ thống (giới hạn 2 tim/ngày) cùng tiêu đề tổng kết phản ánh đúng kết quả (**`Làm tốt lắm!`** / **`Cần cố gắng thêm!`** / **`Chưa đạt lượt ôn này`**).
- **Kiểm thử hồi quy cuối cùng:**
  - PHP Backend (`backend/tests/run.php`): **`PASS: 1,187 checks`** (xác minh đủ 4 mốc `3-7-10-14` đặt tại `00:00:00`, Anti-Cramming theo ngày lịch `+07:00`, thứ tự Urgency-First, `exclude_speaking=1`, `is_retry`, giới hạn 2 tim/ngày).
  - Flutter (`flutter test --dart-define=LIVE_CEFR=true`): **`+108: All tests passed!`**
