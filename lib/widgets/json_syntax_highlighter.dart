import 'package:flutter/material.dart';
import 'package:jedi/utils/Constants.dart';

/// Returns a syntax-coloured [TextSpan] for a single formatted JSON line.
///
/// Works by simple regex tokenisation — no full JSON parser needed.
/// Handles:
///   "key": value    – colon-separated key/value
///   bare value      – array items
///   structural      – { } [ ] , on their own
TextSpan highlightJsonLine(String line, Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  final textColor   = isDark ? Constants.darkText   : Colors.black87;
  final keyColor    = Constants.syntaxKey(brightness);
  final strColor    = Constants.syntaxString(brightness);
  final numColor    = Constants.syntaxNumber(brightness);
  final boolColor   = Constants.syntaxBool(brightness);
  final nullColor   = Constants.syntaxNull(brightness);
  final bracketColor= Constants.syntaxBracket(brightness);
  final commaColor  = Constants.syntaxComma(brightness);

  if (line.trim().isEmpty) return TextSpan(text: line, style: TextStyle(color: textColor));

  final spans = <InlineSpan>[];

  // Preserve leading whitespace (indentation)
  final trimLeft = line.trimLeft();
  final indentLen = line.length - trimLeft.length;
  if (indentLen > 0) {
    spans.add(TextSpan(text: line.substring(0, indentLen), style: TextStyle(color: textColor)));
  }

  if (trimLeft.isEmpty) return TextSpan(children: spans);

  // Pure structural lines: { } [ ] , combinations (possibly with trailing comma)
  if (RegExp(r'^[\{\[\]\},]+\s*$').hasMatch(trimLeft)) {
    spans.add(TextSpan(text: trimLeft, style: TextStyle(color: bracketColor)));
    return TextSpan(children: spans);
  }

  // "key": <value>  pattern
  final kvMatch = RegExp(r'^("(?:[^"\\]|\\.)*")(\s*:\s*)(.+)$').firstMatch(trimLeft);
  if (kvMatch != null) {
    spans.add(TextSpan(text: kvMatch.group(1)!, style: TextStyle(color: keyColor, fontWeight: FontWeight.w600)));
    spans.add(TextSpan(text: kvMatch.group(2)!, style: TextStyle(color: textColor)));
    _appendValueSpans(spans, kvMatch.group(3)!, strColor, numColor, boolColor, nullColor, bracketColor, commaColor, textColor);
    return TextSpan(children: spans);
  }

  // Bare value (array item)
  _appendValueSpans(spans, trimLeft, strColor, numColor, boolColor, nullColor, bracketColor, commaColor, textColor);
  return TextSpan(children: spans);
}

void _appendValueSpans(
  List<InlineSpan> spans,
  String raw,
  Color strColor,
  Color numColor,
  Color boolColor,
  Color nullColor,
  Color bracketColor,
  Color commaColor,
  Color textColor,
) {
  // Strip trailing comma so we can colour it separately
  final hasComma = raw.endsWith(',');
  final v = hasComma ? raw.substring(0, raw.length - 1).trimRight() : raw;

  Color color;
  if (v.startsWith('"')) {
    color = strColor;
  } else if (v == 'true' || v == 'false') {
    color = boolColor;
  } else if (v == 'null') {
    color = nullColor;
  } else if (v == '{' || v == '}' || v == '[' || v == ']' || v == '{}' || v == '[]') {
    color = bracketColor;
  } else if (RegExp(r'^-?\d+(\.\d+)?([eE][+\-]?\d+)?$').hasMatch(v)) {
    color = numColor;
  } else {
    color = textColor;
  }

  spans.add(TextSpan(text: v, style: TextStyle(color: color)));
  if (hasComma) {
    spans.add(TextSpan(text: ',', style: TextStyle(color: commaColor)));
  }
}
