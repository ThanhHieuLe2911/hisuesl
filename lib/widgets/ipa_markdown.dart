import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:markdown/markdown.dart' as md;
import 'ipa_text.dart';

/// Inline Markdown syntax that recognizes phonetic IPA transcriptions like
/// `/pleɪ ˈbeɪsbɔːl/` and emits an `<ipa>` element so [IpaMarkdownBuilder]
/// renders the entire transcription uniformly in Noto Sans at Dongle-matched
/// visual height.
class IpaInlineSyntax extends md.InlineSyntax {
  static final RegExp _precedingBoundary = RegExp(r'[\s(\[]');
  static final RegExp _followingBoundary = RegExp(r'[\s)\],.;:!?]');

  IpaInlineSyntax()
      : super(
          r'(/[^\s/\n"`](?:[^/\n"`]*[^\s/\n"`])?/)',
          startCharacter: 0x2F, // '/'
        );

  @override
  bool tryMatch(md.InlineParser parser, [int? startMatchPos]) {
    final pos = startMatchPos ?? parser.pos;
    if (pos > 0 && !_precedingBoundary.hasMatch(parser.source[pos - 1])) {
      return false;
    }
    return super.tryMatch(parser, startMatchPos);
  }

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final matched = match.group(1) ?? '';
    if (matched.isEmpty || matched.length > 80 || matched.contains('://')) {
      return false;
    }
    final end = match.end;
    if (end < parser.source.length &&
        !_followingBoundary.hasMatch(parser.source[end])) {
      return false;
    }
    parser.addNode(md.Element.text('ipa', matched));
    return true;
  }
}

/// Renders `<ipa>` inline elements as `Text.rich(TextSpan(...))` styled with
/// [IpaText.ipaStyle] so `flutter_markdown` merges them inline on the exact
/// same alphabetic baseline as surrounding `Dongle` text.
class IpaMarkdownBuilder extends MarkdownElementBuilder {
  final Color? ipaColor;

  IpaMarkdownBuilder({this.ipaColor});

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final baseSize = parentStyle?.fontSize ?? 26.0;
    final style = IpaText.ipaStyle(
      fontSize: (baseSize * IpaText.inlineScaleRatio).clamp(12.0, 26.0),
      color: ipaColor ?? parentStyle?.color ?? Colors.black87,
      fontWeight: parentStyle?.fontWeight ?? FontWeight.w500,
      height: parentStyle?.height,
    );
    return Text.rich(TextSpan(text: element.textContent, style: style));
  }
}

/// Shared Markdown extension set for Hisubot (GitHub Flavored Markdown + IPA).
md.ExtensionSet hisubotMarkdownExtensionSet() => md.ExtensionSet(
      md.ExtensionSet.gitHubFlavored.blockSyntaxes,
      <md.InlineSyntax>[
        ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
        IpaInlineSyntax(),
      ],
    );
