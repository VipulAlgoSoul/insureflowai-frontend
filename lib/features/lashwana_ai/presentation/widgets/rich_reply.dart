import 'package:flutter/material.dart';

/// The small Markdown subset LashwanaAI's skills allow: **bold** and "- " /
/// "1. " list lines. Anything else is shown as typed (never parsed as HTML).
class RichReply extends StatelessWidget {
  const RichReply(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  static final _bullet = RegExp(r'^\s*(?:[-*•]|\d+[.)])\s+');

  List<InlineSpan> _inline(String line) {
    final spans = <InlineSpan>[];
    final parts = line.split('**');
    for (var i = 0; i < parts.length; i++) {
      if (parts[i].isEmpty) continue;
      // Odd segments sit between a pair of ** markers; an unpaired trailing
      // marker leaves the rest plain.
      final bold = i.isOdd && i < parts.length - 1;
      spans.add(
        TextSpan(
          text: parts[i],
          style: bold ? const TextStyle(fontWeight: FontWeight.w700) : null,
        ),
      );
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final lines = text.trim().split('\n');
    final children = <Widget>[];
    for (final raw in lines) {
      final match = _bullet.firstMatch(raw);
      if (raw.trim().isEmpty) {
        children.add(const SizedBox(height: 6));
      } else if (match != null) {
        final marker = match.group(0)!.trim();
        final numbered = RegExp(r'^\d').hasMatch(marker);
        children.add(
          Padding(
            padding: const EdgeInsets.only(left: 2, top: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: numbered ? 20 : 14,
                  child: Text(numbered ? marker : '•', style: style),
                ),
                Expanded(
                  child: Text.rich(
                    TextSpan(children: _inline(raw.substring(match.end))),
                    style: style,
                  ),
                ),
              ],
            ),
          ),
        );
      } else {
        children.add(Text.rich(TextSpan(children: _inline(raw)), style: style));
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
  }
}
