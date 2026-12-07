# Học liệu HisuESL A1–B2

Nguồn phân cấp từ vựng được thống nhất theo **Oxford**, không trộn nhãn Cambridge:

- [Oxford 3000 by CEFR level](https://www.oxfordlearnersdictionaries.com/external/pdf/wordlists/oxford-3000-5000/The_Oxford_3000_by_CEFR_level.pdf): A1–B2.
- [Oxford 5000 by CEFR level](https://www.oxfordlearnersdictionaries.com/external/pdf/wordlists/oxford-3000-5000/The_Oxford_5000_by_CEFR_level.pdf): phần bổ sung B2–C1; chỉ lấy B2 cho học liệu mới.

Ngày đối chiếu: 2026-11-05. Các PDF tải để nghiên cứu được giữ trong `backend/storage/` (được gitignore); không đưa nguyên tài liệu Oxford vào bộ dữ liệu phát hành.

## Nguyên tắc

`cefr_level` của từ vựng là mức học từ theo mục từ và từ loại Oxford; phải xét nghĩa đang dạy. Một từ có nhiều nghĩa không có một nhãn đúng cho mọi ngữ cảnh. Danh sách PDF không mô tả chi tiết mọi nghĩa: trường hợp chưa đủ căn cứ phải để chờ đối chiếu, không tự nâng/hạ nhãn để đủ số lượng. Ví dụ đã loại nghĩa **shower = cơn mưa rào** khỏi nhóm A1 vì không thể lấy nhãn của nghĩa **tắm vòi sen** áp vào nghĩa thời tiết.

`cefr_references.json` ghi mã, nguồn và đường dẫn đối chiếu cho từng mục từ/từ loại của bộ mới. Chính tả Anh/Mỹ tương ứng (`organise`/`organize`, `neighbour`/`neighbor`) và dạng số nhiều được xét khi tra nguồn. Đây là học liệu dự án tham chiếu Oxford, **không phải giáo trình hay bài thi được Oxford chứng nhận**, không phải danh sách đầy đủ mọi từ A1–B2.

Nghĩa tiếng Việt và câu ví dụ trong `cefr_vocabulary.tsv` được biên soạn riêng. Không chép ví dụ/định nghĩa Oxford. Chưa thêm IPA cho các từ mới nếu chưa có dữ liệu được xác minh; ứng dụng vẫn đọc từ bằng TTS.

## Dữ liệu cũ

`cefr_legacy_audit.json` ghi nội dung đã duyệt trước migration, giữ nguyên ID. Trong 120 từ cũ:

| Mức | Số mục |
| --- | ---: |
| A1 | 29 |
| A2 | 25 |
| B1 | 12 |
| B2 | 20 |
| Chờ đối chiếu / ngoài A1–B2 | 34 |

34 mục cuối gồm 31 mục chưa khớp được mục từ/từ loại trong hai danh sách PDF và 3 mục Oxford xếp C1 (`dawn`, `absent`, `principal`). Chưa khớp danh sách **không có nghĩa** từ đó chắc chắn trên B2. Chúng giữ nguyên dữ liệu, được đặt `cefr_level = NULL` và chưa tham gia bài học lọc theo level. Các ID yêu thích cũ vẫn đọc được.

Câu hỏi cũ được rà soát riêng theo từ đích và cấu trúc; 24/80 câu chưa đủ căn cứ được giữ làm bản nháp. Không coi cả bộ cũ là A2 hoặc B1.

## Bộ mới và câu hỏi

`cefr_vocabulary.tsv` có 513 mục được biên soạn, phủ 8 chủ đề × 4 mức, mỗi nhóm ít nhất 15 mục. Migration tận dụng các mục cũ trùng chủ đề + level + từ + từ loại; không ghi đè nghĩa, ví dụ hoặc ID cũ.

`CefrDataset.php` tạo 320 câu hỏi riêng của HisuESL (10 câu/nhóm): 3 trắc nghiệm điền từ trong ngữ cảnh, 2 nhập từ có gợi ý nghĩa, 2 nghe/chọn câu, 3 sắp xếp câu. Từ đích và phương án nhiễu nằm cùng nhóm; câu dài được chia thành cụm để thao tác trên điện thoại. Các mức câu hỏi là phân loại biên tập của dự án, cần tiếp tục đánh giá sư phạm; không phải nhãn câu hỏi do Oxford cung cấp. Admin có thể chỉnh độc lập level từ và level câu hỏi.

Không dùng số lượng từ hay điểm quiz làm chứng chỉ CEFR. Tiêu chí đạt quiz 70% chỉ là quy tắc luyện tập của ứng dụng; không tự đổi trình độ hồ sơ.

## Bổ sung dữ liệu sau này

1. Đối chiếu từ + từ loại + nghĩa với Oxford; ghi nguồn trước khi phân cấp.
2. Viết ví dụ phù hợp trình độ, kiểm tra nghĩa và ngữ pháp.
3. Tạo câu hỏi có đáp án duy nhất, phương án nhiễu hợp lý; kiểm tra TTS và thao tác sắp xếp trên điện thoại.
4. Admin/CSV bắt buộc chọn `A1`, `A2`, `B1`, `B2` hoặc `unclassified` (bản nháp). Không tự gán B1 khi thiếu level.
5. Chạy kiểm thử và xem bảng phủ học liệu trên dashboard. Các bài kiểm thử kỹ thuật không thay thế việc giáo viên/người có chuyên môn duyệt nội dung.

Migration là công cụ nạp bản phát hành ban đầu. Không chạy migration để khôi phục các mục đã cố ý xóa qua Admin: seed có thể thêm lại ID bị xóa. Sửa dữ liệu đã nạp bằng Admin; CSV bỏ qua ID đã tồn tại.
