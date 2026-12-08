import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Segment produced when splitting mixed text into normal prose and IPA (`/…/`).
class IpaSegment {
  final String text;
  final bool isIpa;

  const IpaSegment(this.text, {required this.isIpa});
}

/// Renders phonetic IPA strings cleanly using Noto Sans (full Unicode IPA
/// coverage: `ʃ`, `ɪ`, `ə`, `ŋ`, `θ`, `ð`, `ˈ`, `ˌ`, `ː`, ...) instead of
/// `GoogleFonts.dongle`, which lacks IPA glyphs and renders tofu boxes (`▯`).
class IpaText extends StatelessWidget {
  static final RegExp _ipaPattern = RegExp(
    r'(^|[\s(\[])(/[^\s/\n"](?:[^/\n"]*[^\s/\n"])?/)(?=[\s)\],.;:!?]|$)',
  );

  /// Visual scale ratio between Dongle and Noto Sans so inline IPA aligns with
  /// Dongle's compact cap/x-height.
  static const double inlineScaleRatio = 0.66;

  final String text;
  final TextStyle baseStyle;
  final TextStyle? ipaTextStyle;
  final Color? ipaColor;
  final TextAlign textAlign;
  final int? maxLines;
  final TextOverflow overflow;
  final bool _pureIpa;

  /// Renders a pure IPA string (e.g. `/ʃeɪk hændz/`) directly in Noto Sans.
  factory IpaText.pure(
    String ipa, {
    Key? key,
    double fontSize = 18,
    Color? color,
    FontWeight fontWeight = FontWeight.w500,
    FontStyle fontStyle = FontStyle.normal,
    double? height,
    TextAlign textAlign = TextAlign.center,
    int? maxLines,
    TextOverflow overflow = TextOverflow.clip,
  }) {
    return IpaText._(
      key: key,
      text: ipa,
      baseStyle: ipaStyle(
        fontSize: fontSize,
        color: color,
        fontWeight: fontWeight,
        fontStyle: fontStyle,
        height: height,
      ),
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: overflow,
      pureIpa: true,
    );
  }

  /// Renders mixed Vietnamese/English prose in [baseStyle] (e.g. Dongle) while
  /// automatically switching `/.../` IPA spans to Noto Sans at matching height.
  const IpaText.rich(
    this.text, {
    super.key,
    required this.baseStyle,
    this.ipaTextStyle,
    this.ipaColor,
    this.textAlign = TextAlign.start,
    this.maxLines,
    this.overflow = TextOverflow.clip,
  }) : _pureIpa = false;

  const IpaText._({
    super.key,
    required this.text,
    required this.baseStyle,
    this.textAlign = TextAlign.start,
    this.maxLines,
    this.overflow = TextOverflow.clip,
    required bool pureIpa,
  })  : ipaTextStyle = null,
        ipaColor = null,
        _pureIpa = pureIpa;

  /// Canonical Noto Sans TextStyle with full Unicode IPA coverage.
  static TextStyle ipaStyle({
    double fontSize = 16,
    Color? color,
    FontWeight fontWeight = FontWeight.w500,
    FontStyle fontStyle = FontStyle.normal,
    double? height,
    double? letterSpacing,
  }) {
    return GoogleFonts.notoSans(
      fontSize: fontSize,
      color: color,
      fontWeight: fontWeight,
      fontStyle: fontStyle,
      height: height,
      letterSpacing: letterSpacing,
    ).copyWith(
      fontFamilyFallback: const [
        'Noto Sans',
        'Roboto',
        'DejaVu Sans',
        'sans-serif',
      ],
    );
  }

  /// Attaches Noto Sans as a fallback font family on any [TextStyle] (e.g.
  /// Dongle in Markdown chat) so standalone IPA symbols never render as `▯`.
  static TextStyle withIpaFallback(TextStyle style) {
    final notoFamily = GoogleFonts.notoSans().fontFamily;
    final existing = style.fontFamilyFallback ?? const <String>[];
    final fallbacks = <String>[
      if (notoFamily != null && !existing.contains(notoFamily)) notoFamily,
      if (!existing.contains('Noto Sans')) 'Noto Sans',
      if (!existing.contains('Roboto')) 'Roboto',
      if (!existing.contains('sans-serif')) 'sans-serif',
      ...existing,
    ];
    return style.copyWith(fontFamilyFallback: fallbacks);
  }

  /// Splits [input] into alternating regular and IPA (`/…/`) segments.
  static List<IpaSegment> splitSegments(String input) {
    if (input.isEmpty) return const [];
    final segments = <IpaSegment>[];
    int cursor = 0;

    for (final match in _ipaPattern.allMatches(input)) {
      final prefix = match.group(1) ?? '';
      final ipa = match.group(2) ?? '';
      final ipaStart = match.start + prefix.length;

      if (ipa.length > 80 || ipa.contains('://')) {
        continue;
      }

      if (ipaStart > cursor) {
        segments.add(
          IpaSegment(input.substring(cursor, ipaStart), isIpa: false),
        );
      }
      segments.add(IpaSegment(ipa, isIpa: true));
      cursor = match.end;
    }

    if (cursor < input.length) {
      segments.add(IpaSegment(input.substring(cursor), isIpa: false));
    }
    return segments;
  }

  @override
  Widget build(BuildContext context) {
    if (_pureIpa) {
      return Text(
        text,
        style: baseStyle,
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: overflow,
      );
    }

    final resolvedBase = withIpaFallback(baseStyle);
    final segments = splitSegments(text);
    if (segments.every((s) => !s.isIpa)) {
      return Text(
        text,
        style: resolvedBase,
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: overflow,
      );
    }

    final baseSize = baseStyle.fontSize ?? 22.0;
    final resolvedIpaStyle = ipaTextStyle ??
        ipaStyle(
          fontSize: (baseSize * inlineScaleRatio).clamp(12.0, 26.0),
          color: ipaColor ?? baseStyle.color,
          fontWeight: FontWeight.w500,
          height: baseStyle.height,
        );

    return Text.rich(
      TextSpan(
        style: resolvedBase,
        children: [
          for (final seg in segments)
            TextSpan(
              text: seg.text,
              style: seg.isIpa ? resolvedIpaStyle : null,
            ),
        ],
      ),
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: overflow,
    );
  }
}
