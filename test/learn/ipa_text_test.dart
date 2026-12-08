import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hisuesl/widgets/ipa_text.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('IpaText.splitSegments', () {
    test('extracts IPA inside explanation sentences', () {
      final segments = IpaText.splitSegments(
        '"Shake hands" (/ʃeɪk hændz/) có nghĩa là "Bắt tay".',
      );
      expect(segments.length, 3);
      expect(segments[0].text, '"Shake hands" (');
      expect(segments[0].isIpa, isFalse);
      expect(segments[1].text, '/ʃeɪk hændz/');
      expect(segments[1].isIpa, isTrue);
      expect(segments[2].text, ') có nghĩa là "Bắt tay".');
      expect(segments[2].isIpa, isFalse);
    });

    test('handles standalone and multiple IPA spans', () {
      final single = IpaText.splitSegments('/ˌkɒnvəˈseɪʃn/');
      expect(single.length, 1);
      expect(single.first.isIpa, isTrue);
      expect(single.first.text, '/ˌkɒnvəˈseɪʃn/');

      final multi = IpaText.splitSegments('UK (/ˈɡreɪtfəl/); US (/ˈɡreɪtfl/).');
      final ipas = multi.where((s) => s.isIpa).map((s) => s.text).toList();
      expect(ipas, ['/ˈɡreɪtfəl/', '/ˈɡreɪtfl/']);
    });

    test('does not falsely match non-IPA slashes', () {
      for (final sample in [
        'Độ (C/F)',
        'Hài lòng/Vui mừng',
        'Điểm số: 9/10',
        'Chọn A/B/C',
        'Tỷ lệ a / b / c',
      ]) {
        final segments = IpaText.splitSegments(sample);
        expect(
          segments.where((s) => s.isIpa),
          isEmpty,
          reason: 'Should not treat "$sample" as IPA',
        );
      }
    });
  });

  testWidgets('IpaText.rich styles IPA span with Noto Sans fallback',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              IpaText.rich(
                '"Shake hands" (/ʃeɪk hændz/) có nghĩa là "Bắt tay".',
                baseStyle: TextStyle(fontSize: 22, color: Colors.black87),
              ),
            ],
          ),
        ),
      ),
    );

    final textWidget = tester.widget<Text>(find.byType(Text));
    final rootSpan = textWidget.textSpan as TextSpan;
    final children = rootSpan.children!.cast<TextSpan>();
    expect(children.length, 3);
    expect(children[1].text, '/ʃeɪk hændz/');
    expect(children[1].style?.fontFamily, contains('NotoSans'));
    expect(children[1].style?.fontSize, closeTo(22 * IpaText.inlineScaleRatio, 0.1));
  });

  testWidgets('IpaText.pure renders IPA using Noto Sans', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: IpaText.pure('/ˈsɜːneɪm/', fontSize: 18),
        ),
      ),
    );

    final textWidget = tester.widget<Text>(find.text('/ˈsɜːneɪm/'));
    expect(textWidget.style?.fontFamily, contains('NotoSans'));
    expect(textWidget.style?.fontFamilyFallback, contains('Noto Sans'));
  });
}
