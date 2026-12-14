import 'package:flutter/material.dart';

/// Renders text with `GoogleFonts.dongle` safely without triggering Dongle's
/// OpenType GSUB bug where `Ư`/`ư` followed by `u`/`U` (e.g. `Ưu`, `ƯU`, `ưu`)
/// collapses the trailing `u`/`U` into a single `Ư`/`ư` glyph.
///
/// Inserting a 0x0 [WidgetSpan] between `[Ưư]` and `[Uu]` forces SkParagraph /
/// HarfBuzz to shape them in separate runs while keeping pure Dongle glyphs
/// and zero visual artifacts.
class SafeDongleText extends StatelessWidget {
  static final RegExp _buggySequence = RegExp(r'([Ưư])(?=[Uu])');

  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;

  const SafeDongleText(
    this.text, {
    super.key,
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
  });

  /// Splits [input] right after `[Ưư]` whenever immediately followed by `[Uu]`.
  static List<String> splitShapingRuns(String input) {
    final matches = _buggySequence.allMatches(input).toList();
    if (matches.isEmpty) return [input];

    final runs = <String>[];
    var start = 0;
    for (final m in matches) {
      runs.add(input.substring(start, m.end));
      start = m.end;
    }
    if (start < input.length) {
      runs.add(input.substring(start));
    }
    return runs;
  }

  @override
  Widget build(BuildContext context) {
    final runs = splitShapingRuns(text);
    if (runs.length == 1) {
      return Text(
        text,
        style: style,
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: overflow,
      );
    }

    final spans = <InlineSpan>[];
    for (var i = 0; i < runs.length; i++) {
      spans.add(TextSpan(text: runs[i], style: style));
      if (i < runs.length - 1) {
        spans.add(const WidgetSpan(child: SizedBox.shrink()));
      }
    }

    return Semantics(
      label: text,
      excludeSemantics: true,
      child: Text.rich(
        TextSpan(style: style, children: spans),
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: overflow,
      ),
    );
  }
}
