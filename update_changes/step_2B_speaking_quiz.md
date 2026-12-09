# Nhật ký cập nhật — Bước 2B: Luyện Nói & Chấm Phát Âm (Speaking) tích hợp Quiz & Flashcard

- **Ngày thực hiện:** 2026-12-09
- **Mục tiêu:** Bổ sung kỹ năng **Luyện nói & Đánh giá phát âm tiếng Anh miễn phí** (dùng `speech_to_text` có sẵn trên Android/iOS, không tốn phí API bên thứ 3), chấm điểm từng từ bằng căn chỉnh quy hoạch động (DP alignment) kết hợp độ tương đồng ký tự Levenshtein, tô màu xanh/đỏ trực quan, tích hợp mượt vào **Quiz** (có nút bỏ qua không mất tim cho phòng yên tĩnh/giả lập) và **Flashcard từ vựng**.

---

## 1. Bảng đối chiếu Trước → Sau (Before → After)

| Hạng mục | Trước Bước 2B | Sau Bước 2B |
|---|---|---|
| **Gói nhận diện giọng nói & Quyền thiết bị** | Chỉ có `flutter_tts` (đọc phát âm 1 chiều), chưa có thư viện thu âm/nhận diện giọng nói và chưa khai báo quyền Micro | Thêm `speech_to_text: ^7.4.0` trong [pubspec.yaml](file:///c:/MyFlutterProjects/hisuesl/pubspec.yaml); bổ sung quyền `RECORD_AUDIO` và `<queries>` cho `android.speech.RecognitionService` trong [AndroidManifest.xml](file:///c:/MyFlutterProjects/hisuesl/android/app/src/main/AndroidManifest.xml) (cùng mô tả quyền Micro/Speech trong [Info.plist](file:///c:/MyFlutterProjects/hisuesl/ios/Runner/Info.plist)) |
| **Thuật toán chấm điểm phát âm** | Chưa có tính năng đánh giá phát âm | Xây dựng [pronunciation_evaluator.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/speaking/services/pronunciation_evaluator.dart): chuẩn hóa chữ hoa/dấu câu, mở rộng từ viết tắt (`I'm` ↔ `I am`, `don't` ↔ `do not`…), chuẩn hóa số đếm `0–20`, căn chỉnh từng từ bằng quy hoạch động (DP alignment) + độ tương đồng Levenshtein (từ dài `>= 4` ký tự châm chước sai nhỏ `>= 75%`, từ ngắn `<= 3` ký tự bắt khớp chính xác), ngưỡng đạt **`>= 75%`** |
| **Giao diện Luyện nói tô màu xanh/đỏ** | Chưa có màn hình/thẻ luyện nói | Tạo [speaking_practice_card.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/speaking/widgets/speaking_practice_card.dart) và [speaking_practice_sheet.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/speaking/widgets/speaking_practice_sheet.dart): hỗ trợ **Nghe mẫu** & **Nghe chậm**, hiện phiên âm IPA (`IpaText.pure`), nút Micro lớn hiển thị lời đọc trực tiếp, tô nền **xanh lá** cho từ đọc đúng và **đỏ gạch chân** cho từ sai/thiếu, báo lỗi thiết bị thân thiện bằng tiếng Việt thuần túy |
| **Tích hợp vào Bài kiểm tra (`QuizScreen`)** | Quiz chỉ có 4 dạng (trắc nghiệm, nghe, sắp xếp, gõ đáp án) | Lồng ghép tự động **1–2 thử thách Luyện nói** (lấy từ câu ví dụ & từ vựng đúng Unit/CEFR qua `TopicService.getVocabulariesByUnit`) xen kẽ trong [quiz_screen.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/learn/screens/quiz_screen.dart): gắn nhãn *"Đọc sai không mất tim"*, đọc đạt `>= 75%` mở nút `TIẾP TỤC`, có nút **"Hiện chưa tiện nói (Bỏ qua)"** không phạt tim và không làm ảnh hưởng kết quả chấm server (`POST /api/quiz/submit`), hiển thị thêm huy hiệu *"Luyện nói đạt X/Y câu"* tại hộp thoại tổng kết |
| **Tích hợp vào Thẻ Từ vựng (`FlashcardScreen`)** | Mặt trước chỉ có nút Loa nghe mẫu, mặt sau chỉ hiển thị câu ví dụ tĩnh | Thêm nút **Micro ("Tập đọc")** ngay cạnh nút **Nghe mẫu** ở mặt trước và nút **"Tập đọc câu ví dụ"** ở mặt sau trong [flashcard_screen.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/learn/screens/flashcard_screen.dart), mở bottom sheet chuyển đổi nhanh giữa đọc từ đơn và đọc câu ví dụ |

---

## 2. Danh sách file đã tạo mới & chỉnh sửa

### Tạo mới
- [lib/features/speaking/models/speaking_models.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/speaking/models/speaking_models.dart): `SpeakingChallenge`, `WordMatchResult`, `PronunciationEvaluation`.
- [lib/features/speaking/services/pronunciation_evaluator.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/speaking/services/pronunciation_evaluator.dart): Thuật toán chấm phát âm DP alignment + Levenshtein và chọn thử thách nói tự động từ danh sách từ vựng.
- [lib/features/speaking/services/speech_service.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/speaking/services/speech_service.dart): `SpeechRecognizerAdapter` & `DeviceSpeechRecognizerAdapter` dùng API mới nhất của `speech_to_text 7.4.0` (`SpeechListenOptions`) + ánh xạ thông báo lỗi tiếng Việt.
- [lib/features/speaking/widgets/speaking_practice_card.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/speaking/widgets/speaking_practice_card.dart): Thẻ luyện nói tái sử dụng (chuẩn 360px, không overflow).
- [lib/features/speaking/widgets/speaking_practice_sheet.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/speaking/widgets/speaking_practice_sheet.dart): Bottom sheet luyện đọc từ vựng & câu ví dụ mở từ Flashcard.
- [test/learn/step2b_speaking_test.dart](file:///c:/MyFlutterProjects/hisuesl/test/learn/step2b_speaking_test.dart): 12 bài kiểm thử đơn vị + kiểm thử widget 360px (đạt `>= 75%`, bỏ qua khi không có Micro, lỗi nhận diện, chuyển tab Từ/Câu trên Flashcard sheet).

### Chỉnh sửa
- [pubspec.yaml](file:///c:/MyFlutterProjects/hisuesl/pubspec.yaml) & `pubspec.lock`: Cài đặt `speech_to_text: ^7.4.0`.
- [android/app/src/main/AndroidManifest.xml](file:///c:/MyFlutterProjects/hisuesl/android/app/src/main/AndroidManifest.xml): Thêm quyền `RECORD_AUDIO` và query `android.speech.RecognitionService`.
- [ios/Runner/Info.plist](file:///c:/MyFlutterProjects/hisuesl/ios/Runner/Info.plist): Thêm `NSMicrophoneUsageDescription` và `NSSpeechRecognitionUsageDescription`.
- [lib/features/learn/services/topic_service.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/learn/services/topic_service.dart): Bổ sung `getVocabulariesByUnit(int unitId, {required String level})`.
- [lib/features/learn/screens/flashcard_screen.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/learn/screens/flashcard_screen.dart): Thêm nút **Tập đọc** (mặt trước) và **Tập đọc câu ví dụ** (mặt sau).
- [lib/features/learn/screens/quiz_screen.dart](file:///c:/MyFlutterProjects/hisuesl/lib/features/learn/screens/quiz_screen.dart): Lồng ghép thử thách Luyện nói (`_QuizStep`) không làm ảnh hưởng chấm bài phía server, bổ sung huy hiệu Luyện nói ở hộp thoại tổng kết.

---

## 3. Kết quả kiểm thử (Verification)

| Bộ kiểm thử | Lệnh thực thi | Kết quả |
|---|---|---|
| **Phân tích tĩnh module Speaking & Test 2B** | `flutter analyze --no-pub lib/features/speaking ...` | **`No issues found!`** (`0 error, 0 warning, 0 info`) |
| **Toàn bộ Flutter Test + Live MySQL** | `flutter test --no-pub --dart-define=LIVE_CEFR=true` | **`+84: All tests passed!`** (+12 bài test Speaking mới) |
| **Biên dịch Android Debug APK** | `flutter build apk --debug --no-pub` | **`√ Built build\app\outputs\flutter-apk\app-debug.apk`** (26.8s, exit code 0) |

---

## 4. Lưu ý khi chạy thử trên máy thật & LDPlayer
- **Do có thêm gói native `speech_to_text` và quyền mới trong `AndroidManifest.xml`:** Cần tắt phiên `flutter run` cũ (`q`) rồi chạy lại `flutter run` (build lại APK mới) — Hot Reload `r` không áp dụng được thay đổi native Android.
- **Không cần copy lại thư mục `backend/`** (Bước 2B hoàn toàn chạy phía ứng dụng Flutter và tái sử dụng API `GET /api/vocabularies` sẵn có).
- Trên **điện thoại thật / LDPlayer có bật Micro + Google Speech Services**: bấm nút Micro, cấp quyền Micro lần đầu và đọc to tiếng Anh để xem từng từ sáng xanh/đỏ trực tiếp. Nếu LDPlayer không gắn Micro hoặc chưa cài Google Speech Recognition, app sẽ hiện thông báo rõ ràng và nút **"Hiện chưa tiện nói (Bỏ qua)"** giúp vượt qua mượt mà không mất tim.
