import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/lashwana_strings.dart';
import 'lashwana_brand.dart';

/// "How to use LashwanaAI": what it does and what to ask, opened from the
/// help button in the chat's header. Tapping an example asks it ([onAsk]);
/// null while the chat cannot take a message (no access yet).
Future<void> showLashwanaHelp(
  BuildContext context, {
  required LashwanaStrings strings,
  ValueChanged<String>? onAsk,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  backgroundColor: LashwanaBrand.panel(context),
  builder:
      (sheet) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        minChildSize: 0.4,
        maxChildSize: 0.95,
        builder:
            (_, scroll) => LashwanaHelp(
              strings: strings,
              scroll: scroll,
              onAsk:
                  onAsk == null
                      ? null
                      : (text) {
                        Navigator.of(sheet).pop();
                        onAsk(text);
                      },
            ),
      ),
);

class LashwanaHelp extends StatelessWidget {
  const LashwanaHelp({
    super.key,
    required this.strings,
    this.scroll,
    this.onAsk,
  });

  final LashwanaStrings strings;
  final ScrollController? scroll;
  final ValueChanged<String>? onAsk;

  List<_Section> get _sections => [
    _Section(Icons.document_scanner_outlined, strings.helpDocument),
    _Section(Icons.calculate_outlined, strings.helpPremium),
    _Section(Icons.lightbulb_outline, strings.helpQuestions),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ListView(
      controller: scroll,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
      children: [
        Row(
          children: [
            const LashwanaMark(size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                strings.howToUse,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: colors.textMain,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          strings.helpIntro,
          style: TextStyle(fontSize: 13, color: colors.textMuted, height: 1.4),
        ),
        for (final s in _sections) ...[
          const SizedBox(height: 20),
          _SectionView(section: s, onAsk: onAsk),
        ],
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: LashwanaBrand.inset(context),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.verified_user_outlined,
                size: 18,
                color: colors.textSecondary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  strings.helpPrivacy,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.45,
                    color: colors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Section {
  const _Section(this.icon, this.text);

  final IconData icon;
  final LashwanaHelpText text;
}

class _SectionView extends StatelessWidget {
  const _SectionView({required this.section, this.onAsk});

  final _Section section;
  final ValueChanged<String>? onAsk;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: LashwanaBrand.soft(context),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(
                section.icon,
                size: 18,
                color: LashwanaBrand.softInk(context),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                section.text.title,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: colors.textMain,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          section.text.body,
          style: TextStyle(
            fontSize: 12.8,
            height: 1.45,
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final e in section.text.examples)
              ActionChip(
                label: Text('“$e”', softWrap: true, maxLines: 2),
                onPressed: onAsk == null ? null : () => onAsk!(e),
                labelStyle: TextStyle(
                  fontSize: 12,
                  color: LashwanaBrand.softInk(context),
                ),
                backgroundColor: LashwanaBrand.soft(context),
                side: BorderSide(color: LashwanaBrand.softBorder(context)),
                shape: const StadiumBorder(),
              ),
          ],
        ),
      ],
    );
  }
}
