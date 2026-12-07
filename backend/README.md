# Backend HisuESL

Backend PHP phục vụ Admin và API học liệu, kết nối **MySQL Server 8** bằng PDO.
MySQL Workbench là công cụ quản lý server; ứng dụng Flutter luôn gọi PHP API, không kết nối trực tiếp MySQL.

Đã bổ sung học liệu A1–B2 theo Oxford, lọc API và tiến độ theo chủ đề–level. Xem [triển khai và chạy thử CEFR](CEFR_IMPLEMENTATION.md) và [nguồn học liệu](data/README.md).

## Cấu hình và chạy

Yêu cầu PHP 8.1+ với `pdo_mysql`, `mbstring`, MySQL 8.
Trong `backend/.env` cấu hình `DB_HOST`, `DB_PORT`, `DB_NAME`, `DB_USER`, `DB_PASS` theo `.env.example`.
Máy hiện tại dùng server `127.0.0.1:3306`, database `hisuesl_db`, user `root`; mật khẩu chỉ nằm trong `.env` đã được Git bỏ qua.

Từ thư mục gốc dự án:

```powershell
php backend/scripts/check_database.php
php backend/scripts/migrate_content.php
# Áp dụng khi kiểm tra đề xuất thay đổi; có sao lưu học liệu trước khi sửa:
php backend/scripts/migrate_content.php --apply
php backend/scripts/migrate_cefr.php
php backend/scripts/migrate_cefr.php --apply

# Chạy trực tiếp code trong repo, không cần copy sang htdocs:
php -S 127.0.0.1:8080 -t backend backend/dev_router.php
```

Admin: <http://127.0.0.1:8080/admin/> (hoặc `/admin/index.php`).
Health check: <http://127.0.0.1:8080/api/health>.
Tài khoản admin là tài khoản trong bảng `admin_users`, độc lập với tài khoản MySQL.

Server phát triển này phục vụ code trong **thư mục dự án**. Bản copy cũ tại `C:/xampp/htdocs/hisuesl_backend` không tự cập nhật.
Nếu dùng Apache, triển khai cùng thư mục backend, bật `mod_rewrite` và cho phép `.htaccess`.
Đường dẫn API khi đó thường là `http://localhost/hisuesl_backend/api/`.
Router phát triển cũng hỗ trợ tiền tố `/hisuesl_backend/` để kiểm thử tương thích.

Database mới: tạo `hisuesl_db`, import `sql/content_schema.sql` và `sql/admin_schema.sql`, sau đó nhập học liệu.
Database hiện có: dùng script migration; **không import lại dump lên các bảng đang có dữ liệu**.
Backup của migration nằm tại `backend/storage/backups/` và không được đưa lên Git/phục vụ qua web.

## Kết nối Flutter không dùng IP Wi-Fi cố định

URL nằm trong `lib/features/learn/services/api_service.dart`. Thứ tự ưu tiên:

1. `--dart-define=API_BASE_URL=...` khi chạy/build.
2. `API_BASE_URL` trong file `.env` ở gốc Flutter (khác `backend/.env`).
3. Mặc định `http://10.0.2.2:8080/api/` dành cho Android Studio Emulator.

Android Emulator dùng địa chỉ host đặc biệt `10.0.2.2`, không phụ thuộc địa chỉ Wi-Fi của máy.
Với điện thoại Android cắm USB hoặc emulator hỗ trợ ADB:

```powershell
adb reverse tcp:8080 tcp:8080
flutter run --dart-define=API_BASE_URL=http://127.0.0.1:8080/api/
```

Nếu `adb` chưa có trong PATH, dùng đường dẫn `.../Android/Sdk/platform-tools/adb.exe`.
Nếu có nhiều thiết bị: `adb -s <device_id> reverse tcp:8080 tcp:8080`.
Lệnh reverse cần chạy lại sau khi kết nối lại thiết bị. Với LDPlayer, chọn thiết bị qua ADB nếu emulator cho phép.
Tham khảo: [Android local server](https://developer.android.com/develop/ui/views/layout/webapps/access-local-server), [Dart environment declarations](https://dart.dev/libraries/core/environment-declarations).

Khi triển khai dùng thật, dùng domain HTTPS ổn định cho PHP API và truyền domain bằng `API_BASE_URL`; MySQL vẫn ở phía server.

## Hợp đồng dữ liệu

| Nội dung | Trường | Giá trị |
|---|---|---|
| Chủ đề | `id` | Số nguyên, tự tăng |
| Từ vựng | `id` | Chuỗi ổn định tối đa 20 ký tự; tự cấp khi thêm |
| Từ vựng | `type` | Từ loại: `noun`, `verb`, `adj`, `adv`, `phrase`, `verb/noun`, … |
| Câu hỏi | `id` | Chuỗi ổn định tối đa 20 ký tự; tự cấp khi thêm |
| Câu hỏi | `type` | `multipleChoice`, `typing`, `listening`, `arrange` |
| Câu hỏi | `correct_answer` | Chuỗi; riêng `arrange` là mảng chuỗi trong JSON API |
| Câu hỏi | `options` | Mảng chuỗi trong JSON API; `typing` trả `null` |
| Học liệu con | `unit_id` | Số nguyên tham chiếu `topics.id` |
| Từ vựng / câu hỏi | `cefr_level` | A1, A2, B1, B2; NULL là bản nháp chưa vào bài học |

`multiplechoice`, `multiple_choice`, `Multiple Choice` được chuẩn hóa về **`multipleChoice`** trước khi ghi/trả API. Loại không được hỗ trợ bị từ chối.
Việc chuẩn hóa cũng áp dụng cho `Typing`/`TYPING` → `typing`, `Listening`/`LISTENING` → `listening`, `Arrange`/`ARRANGE` → `arrange`, kể cả khoảng trắng ở đầu/cuối. Khi form báo lỗi ở trường khác, loại đã chọn vẫn được giữ đúng. Loại rỗng hoặc không hỗ trợ yêu cầu chọn lại, không tự chuyển thành trắc nghiệm.
Từ loại `adjective`/`adverb` được chuẩn hóa thành `adj`/`adv`; không dùng loại câu hỏi làm từ loại.
ID cũ được giữ nguyên; đổi chủ đề không đổi ID, xóa rồi thêm mới không tái sử dụng ID.

Trắc nghiệm/nghe cần ít nhất hai lựa chọn khác nhau và đáp án trùng chính xác một lựa chọn.
Trong textarea, mỗi dòng là một option; dấu `*` có thể chỉ đáp án, nhưng phải thống nhất với Correct Answer.
Arrange cho phép options nhiễu và cụm nhiều từ. Đáp án có thể nhập dạng câu hoặc mảng JSON theo thứ tự đúng; backend chuyển thành các phần tử ghép được từ options, kiểm tra số lần lặp.
Typing xóa options cũ khi đổi loại.

Chỉ xóa chủ đề không còn từ vựng và câu hỏi. Mọi thao tác ghi/xóa yêu cầu đăng nhập và CSRF; GET chỉ hiển thị xác nhận.
Import và các form CRUD dùng chung `services/ContentRules.php` và `ContentService.php`.

CSV dùng UTF-8, giữ ID chuỗi, hỗ trợ dấu phẩy/dấu nháy/nội dung nhiều dòng.
File export có thể chứa ba phần; màn hình import chỉ xử lý phần đã chọn. Có thể export riêng bằng `export.php?type=questions` (hoặc `topics`, `vocabularies`).
ID đã tồn tại được bỏ qua, không ghi đè. Nếu một bản ghi mới sai, toàn bộ lần import được hoàn tác.
Import thêm mới; chỉnh sửa bản ghi đã có bằng màn hình Edit.

CSV học liệu thêm cột cuối `cefr_level`, dùng `unclassified` khi chưa phân cấp. API nhận `level=A1/A2/B1/B2`; bỏ level chỉ dùng cho đọc tương thích/kho yêu thích. Ảnh chủ đề được kiểm tra với assets trong repo hoặc danh sách `data/flutter_assets.json` khi chỉ triển khai backend lên Apache; khi bổ sung asset Flutter cần cập nhật danh sách này.

Flutter đọc dữ liệu thật; lỗi API hoặc danh sách rỗng không chuyển sang mock để tránh học liệu đã xóa xuất hiện lại.
Kho yêu thích cũng tra học liệu từ backend theo ID đã lưu trong Firestore.

## Kiểm thử

```powershell
php backend/tests/run.php
flutter test --no-pub test/learn
```

Kiểm thử PHP tự tạo database `hisuesl_test_<random>` cùng server, chạy CRUD, API HTTP, admin auth/CSRF và import/export, rồi chỉ xóa database kiểm thử đó. Cần quyền tạo database cho tài khoản kiểm thử.
`tests/question_types.php` kiểm tra đủ bốn loại qua lưu/đọc/sửa/xóa, CSV, API và form Admin, gồm 16 cách chuyển giữa các loại. Các trường hợp sai đáp án/options và việc giữ loại khi form báo lỗi cũng có kiểm thử riêng. Flutter kiểm tra ánh xạ tên loại và đọc đúng định dạng đáp án/options tương ứng.
