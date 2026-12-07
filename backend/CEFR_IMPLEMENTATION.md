# Kiểm tra luồng A1–B2

## Kết quả triển khai

Đã áp dụng trên `hisuesl_db` (MySQL 8.0.44). Sau migration: 8 chủ đề, 566 từ vựng, 400 câu hỏi; trong đó 34 từ/24 câu chờ đối chiếu. Học liệu đang dùng A1–B2: 532 từ và 376 câu. Bản sao lưu trước cập nhật: `storage/backups/cefr_20261105_113124_b141bcd3.json` (91.408 byte). Chạy lại migration trả `changed: false`.

Đã hoàn tất lượt kiểm tra cuối trên phiên bản nguồn hiện tại ngày 2026-11-05:

- **44 test Flutter đạt**, chạy cùng bộ với `--dart-define=LIVE_CEFR=true`, bao gồm Firebase giả lập, đổi level trên widget và đọc PHP/MySQL thật qua các service/model Flutter cho đủ 32 nhóm chủ đề–trình độ.
- **Build APK debug thành công** sau chỉnh sửa cuối ở hộp thoại thử lưu lại kết quả quiz. File: `build/app/outputs/flutter-apk/app-debug.apk` tính từ thư mục gốc dự án.
- Phân tích các file thay đổi và `test/learn` không có error/warning; còn 44 thông báo mức info về style/API deprecated. Đây là kiểm tra phạm vi thay đổi, không phải tuyên bố toàn bộ codebase sạch lint.
- Backend/HTTP/CSV đã đạt **997 kiểm tra**, migration đã đạt **1.154 kiểm tra** trong phiên triển khai. Lần kiểm tra kết nối cuối xác nhận MySQL hoạt động và số lượng học liệu giữ nguyên như trên.

Đã chạy bản sửa kết nối trên LDPlayer: Hành trình hiển thị unit, Từ vựng hiển thị chủ đề và số từ của hồ sơ B1, không còn thanh chọn level. Đọc profile/tiến độ không bị chặn trong lần chạy này. Chưa xác minh đầy đủ quyền ghi quiz/tiến độ trên Firebase thật; workspace chưa có cấu hình rules triển khai để đọc trạng thái trên server.

MySQL có danh mục `cefr_levels` và cột `vocabularies.cefr_level`, `questions.cefr_level`, khóa ngoại và chỉ mục `(cefr_level, unit_id)`. Chủ đề được dùng chung. NULL là bản nháp/chưa đối chiếu, không nằm trong bài học theo level.

Admin thêm/sửa/lọc/CSV có level; dashboard cho biết số từ/câu của từng chủ đề–level. CSV mới thêm cột cuối `cefr_level`. Dùng `unclassified` cho bản nháp để xuất rồi nhập lại không mất trạng thái.

API:

```text
GET /api/topics?level=A2
GET /api/topics?id=1&level=A2
GET /api/vocabularies?unit_id=1&level=A2
GET /api/questions?unit_id=1&level=A2
```

Không có level: giữ API đọc cũ, dùng cho kho yêu thích nhiều trình độ. Có level sai: 400. Nhóm không có học liệu: trả rỗng/đếm 0, không lấy bù từ level khác.

Flutter đọc được cả `Sơ cấp (A2)` và `A2`. Onboarding mới lưu mã. Nếu thiếu/sai level, yêu cầu cập nhật hồ sơ; không ngầm gán A1. Màn từ vựng/hành trình tự tải đúng level trong Firebase, không có thanh chọn “Học / ôn tập” và không gắn level lên thẻ chủ đề. Phản hồi của level cũ không được hiển thị sau khi profile đổi. Nếu backend trả sai/mất metadata level, ứng dụng báo lỗi.

## Tiến độ Firestore

```text
users/{uid}/unitProgress/{topicId}_{cefrLevel}
  topicId: 1
  cefrLevel: A2
  vocabularyCompleted: true
  quizPassed: false
  bestAccuracy: 0.7
  lastAccuracy: 0.6

users/{uid}/quizAttempts/{attemptId}
  topicId, cefrLevel, correctCount, totalQuestions, pointsEarned, completedAt
```

Học hết flashcard mở quiz **cùng chủ đề, cùng level**. Quiz đạt từ 70% câu đúng; số điểm thưởng không dùng để tính đạt. Lưu quiz/điểm/streak cùng transaction, attemptId chống cộng điểm trùng khi thử lưu lại. Đã đạt rồi thì làm lại điểm thấp hơn không mất trạng thái đạt. Flashcard không đặt quizPassed.

Mảng `learnedUnits` cũ được giữ và tiếp tục cập nhật để tương thích hồ sơ/thành tích tổng hợp, nhưng không dùng mở bài/đánh dấu quiz theo level. Không suy diễn mức độ của kết quả cũ vì không có đủ thông tin lịch sử. Người dùng cũ cần học lại flashcard ở level muốn mở quiz.

Chưa triển khai thay đổi rules lên Firebase thật. Kiểm thử dùng Firebase giả lập, nên quyền của dự án thật cần được kiểm tra khi chạy tài khoản của bạn. Hai subcollection mới cần quyền đọc/ghi của chủ tài khoản. Nếu rules hiện tại chỉ cho phép `users/{uid}` mà không bao gồm subcollection, cần **ghép** các match sau vào rules hiện có (không thay toàn bộ rules bằng đoạn này):

```text
match /users/{uid}/unitProgress/{progressId} {
  allow read, write: if request.auth != null && request.auth.uid == uid;
}
match /users/{uid}/quizAttempts/{attemptId} {
  allow read, create: if request.auth != null && request.auth.uid == uid;
  allow update, delete: if false;
}
```

Các rules này chỉ minh họa phạm vi người sở hữu; hệ thống hiện vẫn chấm điểm trên client. Không coi đó là cơ chế chống gian lận cho bảng xếp hạng. Xác thực kết quả bằng backend là công việc khác.

## Migration và kiểm thử

```powershell
C:\xampp\php\php.exe backend/scripts/migrate_cefr.php
C:\xampp\php\php.exe backend/scripts/migrate_cefr.php --apply
C:\xampp\php\php.exe backend/scripts/check_database.php --cefr
C:\xampp\php\php.exe backend/tests/run.php
C:\xampp\php\php.exe backend/tests/migrate_cefr.php
flutter test --no-pub test/learn
flutter test --no-pub --dart-define=LIVE_CEFR=true test/learn/live_cefr_test.dart
# Chạy cả bộ, bao gồm tích hợp MySQL thật:
flutter test --no-pub --dart-define=LIVE_CEFR=true test/learn
```

Migration mặc định dry-run. `--apply` sao lưu schema và tất cả học liệu cũ dưới `backend/storage/backups/`, kiểm tra snapshot đã duyệt, thêm schema, phân loại/nạp dữ liệu trong transaction. DDL MySQL tự commit nên có journal để tiếp tục khi dừng giữa chừng; không xóa journal nếu chưa xác minh dữ liệu. Chạy lại không ghi đè chỉnh sửa Admin hoặc thêm trùng các ID còn tồn tại. Kiểm thử migration và HTTP dùng database ngẫu nhiên riêng, dọn đúng database đó khi kết thúc. Bài `LIVE_CEFR` chỉ đọc MySQL thật qua PHP và các model/service Flutter.

## Chạy thử trên ứng dụng

1. Khởi động đúng backend vừa sửa: `C:\xampp\php\php.exe -S 127.0.0.1:8080 -t backend backend/dev_router.php`; Admin tại `http://127.0.0.1:8080/admin/`. Nếu dùng Apache ở `C:\xampp\htdocs\hisuesl_backend`, cần đồng bộ bản backend mới (kể cả `data/`, `services/`, `.env`) rồi trỏ API đúng bản đó. Phiên làm việc này cập nhật code trong repository, không tự ghi đè bản htdocs bên ngoài workspace.
2. Đăng nhập hồ sơ `Sơ cấp (A2)` hoặc `A2`. Vào từ vựng, kiểm tra dữ liệu đúng chủ đề và đúng A2 qua API; màn hình không hiện thanh chọn level.
3. Học hết flashcard một chủ đề. Sang Hành trình, cùng chủ đề A2 phải mở quiz; A1/B1/B2 chưa được tự đánh dấu.
4. Làm đủ quiz, kiểm tra nhãn đạt/ôn thêm và mở lại ứng dụng để kiểm tra lưu tiến độ.
5. Đổi profile lên B2 ở Firestore để kiểm tra tự tải lại cả hai tab, không hiển thị lại phản hồi A2 đến muộn.
6. Từ yêu thích đã lưu ở A2 vẫn có trong kho khi học B2. Từ cũ chờ đối chiếu có nhãn riêng.
7. Ngắt kết nối khi lưu kết quả: có thông báo thử lại, không giả báo thành công. Nếu Firestore báo permission-denied, kiểm tra rules cho hai collection mới.

Đây là bộ học liệu khởi đầu phủ đủ mức, không phải toàn bộ giáo trình CEFR; xem `data/README.md` về nguồn và giới hạn phân cấp.

## LDPlayer với Apache XAMPP (cập nhật sửa lỗi tải học liệu)

Apache đang phục vụ `http://127.0.0.1/hisuesl_backend/api/` trên cổng 80. Không cần chạy thêm PHP dev server khi dùng cách này. `.env` ở gốc Flutter đã được cấu hình `API_BASE_URL=http://127.0.0.1:8080/hisuesl_backend/api/`. Sau mỗi lần khởi động lại LDPlayer, chạy từ thư mục gốc dự án:

```powershell
& "$env:LOCALAPPDATA\Android\sdk\platform-tools\adb.exe" -s emulator-5554 reverse tcp:8080 tcp:80
flutter run -d emulator-5554
```

Kiểm tra Apache/MySQL tại `http://localhost/hisuesl_backend/api/health`. Nếu thiết bị khác ID, thay `emulator-5554` bằng ID lấy từ `flutter devices`. Không cần địa chỉ IP mạng LAN. `--dart-define=API_BASE_URL=...` nếu có vẫn ưu tiên hơn `.env`. Thay đổi `.env` cần chạy lại app để đóng gói và nạp cấu hình mới.

Log lỗi ban đầu gồm hai vấn đề độc lập: URL mặc định `10.0.2.2:8080/api/` không trỏ đến Apache hiện tại (LDPlayer gọi bị timeout), và callback `setState(() => _topics = _load())` trả về Future khi bấm thử lại. Đã sửa callback thành khối lệnh đồng bộ, đồng thời ghi URL/lỗi API vào debug log để truy vết. Không tăng timeout để che lỗi cấu hình.

Kiểm thử hồi quy: 45 test Flutter đạt, gồm bấm thử lại qua hai lần lỗi liên tiếp và đọc học liệu A1–B2 của cả 8 chủ đề qua Apache đang chạy (`LIVE_CEFR_URL=http://127.0.0.1/hisuesl_backend/api/`, `--dart-define=LIVE_CEFR=true`). Kiểm tra HTTP từ LDPlayer sau chuyển tiếp cổng trả `200` và `database: connected`. Đã mở Hành trình, danh sách chủ đề và flashcard trên LDPlayer; bỏ nhãn level ở tiêu đề flashcard, giữ tên chủ đề. Phân tích 5 file sửa không có error/warning, còn 15 info về style/API deprecated.
