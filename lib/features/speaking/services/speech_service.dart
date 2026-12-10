import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Giao diện trừu tượng giúp dễ dàng kiểm thử Widget Speaking mà không cần phần cứng Micro.
abstract class SpeechRecognizerAdapter {
  bool get isListening;

  Future<bool> initialize({
    void Function(String status)? onStatus,
    void Function(String errorMessage)? onError,
  });

  Future<void> startListening({
    required void Function(String recognizedWords, bool isFinal) onResult,
    String localeId = 'en_US',
    Duration listenFor = const Duration(seconds: 12),
    Duration pauseFor = const Duration(seconds: 3),
  });

  Future<void> stopListening();

  Future<void> cancel();
}

/// Triển khai thực tế dùng gói `speech_to_text` miễn phí trên Android/iOS.
///
/// Lưu ý tương thích Android 13–16 (HyperOS / OneUI / GoogleTTSRecognitionService):
/// - KHÔNG gọi `_speech.locales()` lúc khởi tạo vì `ACTION_GET_LANGUAGE_DETAILS`
///   thường treo vô hạn trên `com.google.android.tts` (targetSdk 35/36).
/// - Luôn gắn lại `statusListener` và `errorListener` trên singleton `SpeechToText`
///   mỗi khi mở thẻ mới để tránh mất sự kiện khi chuyển thẻ Flashcard / Quiz.
class DeviceSpeechRecognizerAdapter implements SpeechRecognizerAdapter {
  final SpeechToText _speech = SpeechToText();

  @override
  bool get isListening => _speech.isListening;

  static String friendlyErrorMessage(String rawCode) {
    final code = rawCode.toLowerCase();
    if (code.contains('permission')) {
      return 'Ứng dụng chưa được cấp quyền Micro. Hãy bật quyền Micro trong Cài đặt nhé.';
    }
    if (code.contains('no_match') || code.contains('speech_timeout')) {
      return 'Chưa nghe rõ giọng bạn. Hãy đưa micro gần hơn và thử đọc lại nhé!';
    }
    if (code.contains('network')) {
      return 'Không thể kết nối dịch vụ nhận diện giọng nói. Kiểm tra mạng rồi thử lại nhé.';
    }
    if (code.contains('busy')) {
      return 'Micro đang bận, chờ một giây rồi bấm thử lại nhé.';
    }
    if (code.contains('audio')) {
      return 'Không thu được âm thanh từ Micro trên thiết bị này.';
    }
    return 'Chưa thể nhận diện giọng nói lúc này. Bạn có thể thử lại hoặc bấm bỏ qua nhé.';
  }

  @override
  Future<bool> initialize({
    void Function(String status)? onStatus,
    void Function(String errorMessage)? onError,
  }) async {
    try {
      // Nếu singleton đã sẵn sàng từ lần trước -> chỉ cập nhật listener của thẻ hiện tại
      if (_speech.isAvailable) {
        _speech.statusListener = (status) => onStatus?.call(status);
        _speech.errorListener =
            (err) => onError?.call(friendlyErrorMessage(err.errorMsg));
        return true;
      }

      final available = await _speech
          .initialize(
            onStatus: (status) => onStatus?.call(status),
            onError: (err) =>
                onError?.call(friendlyErrorMessage(err.errorMsg)),
            debugLogging: kDebugMode,
          )
          .timeout(const Duration(seconds: 6), onTimeout: () => false);
      return available;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> startListening({
    required void Function(String recognizedWords, bool isFinal) onResult,
    String localeId = 'en_US',
    Duration listenFor = const Duration(seconds: 12),
    Duration pauseFor = const Duration(seconds: 3),
  }) async {
    await _speech.listen(
      onResult: (result) {
        onResult(result.recognizedWords, result.finalResult);
      },
      listenOptions: SpeechListenOptions(
        localeId: localeId,
        listenFor: listenFor,
        pauseFor: pauseFor,
        partialResults: true,
        cancelOnError: false,
        listenMode: ListenMode.confirmation,
      ),
    );
  }

  @override
  Future<void> stopListening() async {
    try {
      if (_speech.isListening) {
        await _speech.stop();
      }
    } catch (_) {}
  }

  @override
  Future<void> cancel() async {
    try {
      await _speech.cancel();
    } catch (_) {}
  }
}
