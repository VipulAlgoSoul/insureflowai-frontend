import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/ocr/pdf_password_dialog.dart';
import '../../../core/theme/app_colors.dart';
import '../../subscriptions/presentation/subscription_screen.dart';
import '../domain/lashwana_models.dart';
import '../domain/lashwana_strings.dart';
import 'lashwana_controller.dart';
import 'widgets/lashwana_brand.dart';
import 'widgets/lashwana_cards.dart';
import 'widgets/lashwana_help.dart';
import 'widgets/rich_reply.dart';

/// The open chat: a sheet over the whole app (the mock's "Chat window").
class LashwanaChatPanel extends StatefulWidget {
  const LashwanaChatPanel({super.key});

  @override
  State<LashwanaChatPanel> createState() => _LashwanaChatPanelState();
}

class _LashwanaChatPanelState extends State<LashwanaChatPanel> {
  final _input = TextEditingController();
  final _focus = FocusNode();
  bool _askingPassword = false;

  /// How far the sheet has been pulled down, and whether a finger holds it.
  double _pulled = 0;
  bool _pulling = false;

  void _pullStart(DragStartDetails _) {
    _focus.unfocus();
    setState(() => _pulling = true);
  }

  void _pullBy(DragUpdateDetails d) => setState(
    () => _pulled = (_pulled + d.delta.dy).clamp(0, double.infinity),
  );

  /// Far or fast enough minimises the chat; otherwise it springs back.
  void _pullEnd(LashwanaController c, double velocity) {
    if (_pulled > 120 || (_pulled > 10 && velocity > 700)) {
      c.minimise();
      return;
    }
    setState(() {
      _pulling = false;
      _pulled = 0;
    });
  }

  @override
  void dispose() {
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _send(LashwanaController c, [String? text]) {
    final value = text ?? _input.text;
    if (value.trim().isEmpty || c.isBusy) return;
    if (text == null) _input.clear();
    c.send(value);
  }

  /// A locked PDF: ask for its password once the frame is built.
  void _maybeAskPassword(LashwanaController c) {
    final request = c.passwordRequest;
    if (request == null || _askingPassword) return;
    _askingPassword = true;
    final s = c.strings;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final password = await askPdfPassword(
        context,
        fileName: request.document.name,
        message: s.pdfPasswordAsk(wrong: request.reason.wrongPassword),
        fieldLabel: s.pdfPassword,
        cancelLabel: s.cancel,
        openLabel: s.open,
      );
      _askingPassword = false;
      if (!mounted) return;
      if (password == null || password.isEmpty) {
        c.cancelPassword();
      } else {
        await c.submitPassword(password);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<LashwanaController>();
    final colors = context.colors;
    final media = MediaQuery.of(context);
    _maybeAskPassword(c);

    return Material(
      color: Colors.transparent,
      child: Stack(
        children: [
          // Dimmed app behind; a tap minimises, as pulling the sheet down does.
          Positioned.fill(
            child: GestureDetector(
              onTap: c.minimise,
              child: const ColoredBox(color: Color(0x73111827)),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: media.padding.top + 12,
            bottom: 0,
            child: AnimatedContainer(
              duration:
                  _pulling ? Duration.zero : const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              transform: Matrix4.translationValues(0, _pulled, 0),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: LashwanaBrand.panel(context),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x33111827),
                    blurRadius: 30,
                    offset: Offset(0, -10),
                  ),
                ],
              ),
              child: Padding(
                // The panel sits outside a Scaffold, so it makes room for the
                // keyboard itself.
                padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
                child: Column(
                  children: [
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onVerticalDragStart: _pullStart,
                      onVerticalDragUpdate: _pullBy,
                      onVerticalDragEnd:
                          (d) => _pullEnd(c, d.primaryVelocity ?? 0),
                      onVerticalDragCancel: () => _pullEnd(c, 0),
                      child: Column(
                        children: [
                          _Grabber(
                            label: c.strings.minimiseChat,
                            onTap: c.minimise,
                          ),
                          _Header(
                            controller: c,
                            onHelp:
                                () => showLashwanaHelp(
                                  context,
                                  strings: c.strings,
                                  onAsk:
                                      (c.access?.allowed ?? false)
                                          ? (t) => _send(c, t)
                                          : null,
                                ),
                          ),
                        ],
                      ),
                    ),
                    Divider(height: 1, color: colors.border),
                    Expanded(child: _body(context, c)),
                    if (c.access?.allowed ?? false) ...[
                      if (c.attachOpen) _AttachMenu(controller: c),
                      _Composer(
                        controller: _input,
                        focus: _focus,
                        busy: c.isBusy,
                        strings: c.strings,
                        onAttach: c.toggleAttach,
                        onSend: () => _send(c),
                        bottomInset:
                            media.viewInsets.bottom > 0
                                ? 10
                                : media.padding.bottom + 12,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, LashwanaController c) {
    final access = c.access;
    final s = c.strings;
    if (c.isStarting && c.messages.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(color: LashwanaBrand.indigo),
      );
    }
    if (access == null) {
      return _Notice(
        icon: Icons.cloud_off_outlined,
        message: c.error ?? s.unreachable,
        action: s.tryAgain,
        onAction: c.retryStart,
      );
    }
    if (!access.allowed && access.reason == 'allowance_used_up') {
      // Plan includes LashwanaAI, but this month's tokens are used up.
      return _Notice(
        icon: Icons.data_usage_rounded,
        title: s.allowanceUsedUp,
        message: access.message,
        action: s.seePlans,
        onAction:
            () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const SubscriptionScreen(),
              ),
            ),
      );
    }
    if (!access.allowed) {
      return access.upgradeRequired
          ? _Notice(
            icon: Icons.workspace_premium_outlined,
            title: s.premiumFeature,
            message: '${access.message}\n\n${s.premiumFeatureBody}',
            action: s.seePlans,
            onAction:
                () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SubscriptionScreen(),
                  ),
                ),
          )
          : _Notice(icon: Icons.lock_outline, message: access.message);
    }
    return _Messages(controller: c, onSend: (t) => _send(c, t));
  }
}

/// The bar that says the sheet can be pulled down. Screen readers, which
/// cannot pull, get it as a button.
class _Grabber extends StatelessWidget {
  const _Grabber({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    button: true,
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Center(
        child: Container(
          width: 36,
          height: 4,
          decoration: BoxDecoration(
            color: context.colors.textMuted.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ),
    ),
  );
}

/// Malayalam or English, for everything in the chat from here on.
class _LanguageMenu extends StatelessWidget {
  const _LanguageMenu({required this.controller});

  final LashwanaController controller;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final selected = controller.language;
    return PopupMenuButton<LashwanaLanguage>(
      key: const ValueKey('lashwana-language'),
      tooltip: controller.strings.chatLanguage,
      position: PopupMenuPosition.under,
      color: LashwanaBrand.panel(context),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      onSelected: controller.setLanguage,
      itemBuilder:
          (_) => [
            for (final l in LashwanaLanguage.values)
              PopupMenuItem(
                key: ValueKey('lashwana-language-${l.code}'),
                value: l,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l.label,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight:
                              l == selected ? FontWeight.w700 : FontWeight.w500,
                          color: colors.textMain,
                        ),
                      ),
                    ),
                    if (l == selected)
                      const Icon(
                        Icons.check_rounded,
                        size: 18,
                        color: LashwanaBrand.indigo,
                      ),
                  ],
                ),
              ),
          ],
      child: Container(
        height: 44,
        padding: const EdgeInsets.only(left: 12, right: 6),
        decoration: BoxDecoration(
          color: colors.bgControl,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              selected.short,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: colors.textSecondary,
              ),
            ),
            Icon(
              Icons.arrow_drop_down_rounded,
              size: 20,
              color: colors.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.controller, required this.onHelp});
  final LashwanaController controller;
  final VoidCallback onHelp;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final s = controller.strings;
    Widget roundButton(IconData icon, String label, VoidCallback onTap) =>
        Semantics(
          label: label,
          button: true,
          child: InkResponse(
            onTap: onTap,
            radius: 24,
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: colors.bgControl,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 20, color: colors.textSecondary),
            ),
          ),
        );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
      child: Row(
        children: [
          const LashwanaMark(),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'LashwanaAI',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: colors.textMain,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: const BoxDecoration(
                        color: LashwanaBrand.online,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        controller.isBusy ? controller.busyLabel : s.online,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFF15803D),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          _LanguageMenu(controller: controller),
          const SizedBox(width: 6),
          roundButton(Icons.help_outline, s.howToUse, onHelp),
          const SizedBox(width: 6),
          roundButton(Icons.close, s.closeChat, () => _confirmClose(context)),
        ],
      ),
    );
  }

  Future<void> _confirmClose(BuildContext context) async {
    if (!controller.hasConversation) {
      await controller.close();
      return;
    }
    final s = controller.strings;
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: Text(s.endTitle),
            content: Text(s.endBody),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(s.keep),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(s.endChat),
              ),
            ],
          ),
    );
    if (ok == true) await controller.close();
  }
}

class _Messages extends StatelessWidget {
  const _Messages({required this.controller, required this.onSend});
  final LashwanaController controller;
  final ValueChanged<String> onSend;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final items = <Widget>[];
    final messages = c.messages;
    for (var i = 0; i < messages.length; i++) {
      final m = messages[i];
      items.add(
        KeyedSubtree(
          key: ObjectKey(m),
          child: m.isUser ? _UserBubble(m) : _AssistantBubble(m),
        ),
      );
      for (final card in m.cards) {
        items.add(
          FractionallySizedBox(
            key: ObjectKey(card),
            alignment: Alignment.centerLeft,
            widthFactor: 0.9,
            child: LashwanaCardView(
              card: card,
              onSend: onSend,
              onSubmitForm: c.submitForm,
            ),
          ),
        );
      }
    }
    if (!c.hasConversation && !c.isBusy) {
      items.add(
        _Starter(
          strings: c.strings,
          onScan: c.scanWithCamera,
          onUpload: c.pickFile,
          suggestions: c.suggestions,
          onSuggestion: onSend,
        ),
      );
    } else if (c.suggestions.isNotEmpty) {
      items.add(_Replies(replies: c.suggestions, onTap: onSend));
    }
    if (c.isBusy) items.add(_Typing(label: c.busyLabel));
    if (c.error case final error?) {
      items.add(
        _ErrorNote(
          message: error,
          dismissLabel: c.strings.dismiss,
          onDismiss: c.clearError,
        ),
      );
    }

    // Reversed, so the newest stays in view as the list grows.
    return ColoredBox(
      color: LashwanaBrand.messagesBg(context),
      // Messages and cards are keyed, so as the list grows each keeps its
      // state (a half-filled or sent form) instead of taking its new index's.
      child: ListView.builder(
        reverse: true,
        padding: const EdgeInsets.all(16),
        itemCount: items.length,
        findChildIndexCallback: (key) {
          final at = items.indexWhere((w) => w.key == key);
          return at < 0 ? null : items.length - 1 - at;
        },
        itemBuilder: (_, i) {
          final item = items[items.length - 1 - i];
          return KeyedSubtree(
            key: item.key,
            child: Padding(
              padding: EdgeInsets.only(top: i == items.length - 1 ? 0 : 12),
              child: item,
            ),
          );
        },
      ),
    );
  }
}

class _AssistantBubble extends StatelessWidget {
  const _AssistantBubble(this.message);
  final LashwanaMessage message;

  @override
  Widget build(BuildContext context) {
    if (message.text.trim().isEmpty) return const SizedBox.shrink();
    final colors = context.colors;
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.85,
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: LashwanaBrand.bubble(context),
            border: Border.all(color: colors.border),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(4),
              topRight: Radius.circular(16),
              bottomLeft: Radius.circular(16),
              bottomRight: Radius.circular(16),
            ),
          ),
          child: RichReply(
            message.text,
            style: TextStyle(fontSize: 13, height: 1.5, color: colors.textMain),
          ),
        ),
      ),
    );
  }
}

class _UserBubble extends StatelessWidget {
  const _UserBubble(this.message);
  final LashwanaMessage message;

  @override
  Widget build(BuildContext context) {
    final attachment = message.attachment;
    final s = context.select((LashwanaController c) => c.strings);
    const radius = BorderRadius.only(
      topLeft: Radius.circular(16),
      topRight: Radius.circular(4),
      bottomLeft: Radius.circular(16),
      bottomRight: Radius.circular(16),
    );
    return Align(
      alignment: Alignment.centerRight,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.8,
        ),
        child: Opacity(
          opacity: message.pending ? 0.75 : 1,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: const BoxDecoration(
              color: LashwanaBrand.indigo,
              borderRadius: radius,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (attachment != null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 36,
                        height: 44,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Icon(
                          Icons.description_outlined,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              attachment.name,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                            Text(
                              message.pending
                                  ? s.uploading
                                  : attachment.meta(s),
                              style: const TextStyle(
                                fontSize: 11,
                                color: LashwanaBrand.indigoMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                if (message.text.isNotEmpty) ...[
                  if (attachment != null) const SizedBox(height: 8),
                  Text(
                    message.text,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.45,
                      color: Colors.white,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The opening choices: two document actions side by side, then the
/// questions to try, each a full-width row with an icon.
class _Starter extends StatelessWidget {
  const _Starter({
    required this.strings,
    required this.onScan,
    required this.onUpload,
    required this.suggestions,
    required this.onSuggestion,
  });

  final LashwanaStrings strings;
  final VoidCallback onScan;
  final VoidCallback onUpload;
  final List<String> suggestions;
  final ValueChanged<String> onSuggestion;

  static IconData iconFor(String text) {
    final t = text.toLowerCase();
    bool has(List<String> words) => words.any(t.contains);
    if (has(const ['premium', 'calculat', 'quote', 'പ്രീമിയം', 'ക്വോട്ട'])) {
      return Icons.calculate_outlined;
    }
    if (has(const ['renew', 'പുതുക്ക'])) return Icons.autorenew_rounded;
    if (t.startsWith('what') ||
        t.startsWith('how') ||
        has(const ['cover', 'കവർ', 'എന്ത', 'എങ്ങനെ'])) {
      return Icons.lightbulb_outline;
    }
    return Icons.chat_bubble_outline;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _ActionTile(
                  icon: Icons.photo_camera_outlined,
                  title: strings.scanWithCamera,
                  subtitle: strings.scanHint,
                  onTap: onScan,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ActionTile(
                  icon: Icons.upload_file_outlined,
                  title: strings.uploadFile,
                  subtitle: strings.uploadHint,
                  onTap: onUpload,
                ),
              ),
            ],
          ),
        ),
        if (suggestions.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            strings.tryAsking,
            style: TextStyle(
              fontSize: 10.5,
              letterSpacing: 0.8,
              fontWeight: FontWeight.w700,
              color: colors.textMuted,
            ),
          ),
          const SizedBox(height: 8),
          for (final s in suggestions)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _SuggestionRow(
                icon: iconFor(s),
                text: s,
                onTap: () => onSuggestion(s),
              ),
            ),
        ],
      ],
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: LashwanaBrand.soft(context),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: LashwanaBrand.softBorder(context)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: LashwanaBrand.indigo,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 19, color: Colors.white),
              ),
              const SizedBox(height: 10),
              Text(
                title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: LashwanaBrand.softInk(context),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(fontSize: 11.5, color: colors.textMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SuggestionRow extends StatelessWidget {
  const _SuggestionRow({
    required this.icon,
    required this.text,
    required this.onTap,
  });

  final IconData icon;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: colors.bgCard,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.border),
          ),
          child: Row(
            children: [
              Icon(icon, size: 18, color: LashwanaBrand.indigo),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  text,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: colors.textMain,
                  ),
                ),
              ),
              Icon(
                Icons.arrow_forward_ios_rounded,
                size: 13,
                color: colors.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The assistant's quick replies: tappable rows, as on the opening screen.
class _Replies extends StatelessWidget {
  const _Replies({required this.replies, required this.onTap});

  final List<String> replies;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) => FractionallySizedBox(
    alignment: Alignment.centerLeft,
    widthFactor: 0.9,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final r in replies)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _SuggestionRow(
              icon: _Starter.iconFor(r),
              text: r,
              onTap: () => onTap(r),
            ),
          ),
      ],
    ),
  );
}

class _Typing extends StatelessWidget {
  const _Typing({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: LashwanaBrand.bubble(context),
        border: Border.all(color: context.colors.border),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: LashwanaBrand.indigo,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(fontSize: 12, color: context.colors.textMuted),
          ),
        ],
      ),
    ),
  );
}

class _ErrorNote extends StatelessWidget {
  const _ErrorNote({
    required this.message,
    required this.dismissLabel,
    required this.onDismiss,
  });
  final String message;
  final String dismissLabel;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final t = LashwanaBrand.tone(context, 'danger');
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      decoration: BoxDecoration(
        color: t.bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, size: 18, color: t.fg),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message, style: TextStyle(fontSize: 12, color: t.fg)),
          ),
          IconButton(
            tooltip: dismissLabel,
            onPressed: onDismiss,
            icon: Icon(Icons.close, size: 16, color: t.fg),
          ),
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({
    required this.icon,
    required this.message,
    this.title,
    this.action,
    this.onAction,
  });

  final IconData icon;
  final String? title;
  final String message;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ColoredBox(
      color: LashwanaBrand.messagesBg(context),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: LashwanaBrand.soft(context),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 30, color: LashwanaBrand.indigo),
              ),
              if (title != null) ...[
                const SizedBox(height: 16),
                Text(
                  title!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: colors.textMain,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.5,
                  color: colors.textMuted,
                ),
              ),
              if (action != null) ...[
                const SizedBox(height: 18),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: LashwanaBrand.indigo,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(160, 44),
                    shape: const StadiumBorder(),
                  ),
                  onPressed: onAction,
                  child: Text(action!),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _AttachMenu extends StatelessWidget {
  const _AttachMenu({required this.controller});
  final LashwanaController controller;

  @override
  Widget build(BuildContext context) {
    Widget option(IconData icon, String label, VoidCallback onTap) => Expanded(
      child: Material(
        color: LashwanaBrand.soft(context),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Column(
              children: [
                Icon(icon, color: LashwanaBrand.indigo),
                const SizedBox(height: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: LashwanaBrand.softInk(context),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: LashwanaBrand.bubble(context),
        border: Border.all(color: context.colors.border),
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1F111827),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          option(
            Icons.photo_camera_outlined,
            controller.strings.camera,
            controller.scanWithCamera,
          ),
          const SizedBox(width: 8),
          option(
            Icons.folder_outlined,
            controller.strings.files,
            controller.pickFile,
          ),
        ],
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.focus,
    required this.busy,
    required this.strings,
    required this.onAttach,
    required this.onSend,
    required this.bottomInset,
  });

  final TextEditingController controller;
  final FocusNode focus;
  final bool busy;
  final LashwanaStrings strings;
  final VoidCallback onAttach;
  final VoidCallback onSend;
  final double bottomInset;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: EdgeInsets.fromLTRB(12, 10, 12, bottomInset),
      decoration: BoxDecoration(
        color: LashwanaBrand.panel(context),
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: Row(
        children: [
          _CircleButton(
            icon: Icons.add,
            label: strings.attachDocument,
            background: LashwanaBrand.soft(context),
            foreground: LashwanaBrand.indigo,
            onTap: busy ? null : onAttach,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focus,
              minLines: 1,
              maxLines: 4,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => onSend(),
              style: TextStyle(fontSize: 13, color: colors.textMain),
              decoration: InputDecoration(
                hintText: strings.askAnything,
                hintStyle: TextStyle(fontSize: 13, color: colors.textMuted),
                isDense: true,
                filled: true,
                fillColor: colors.inputBg,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(22),
                  borderSide: BorderSide(color: colors.border, width: 1.5),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(22),
                  borderSide: BorderSide(color: colors.border, width: 1.5),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(22),
                  borderSide: const BorderSide(
                    color: LashwanaBrand.indigo,
                    width: 1.5,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          _CircleButton(
            icon: Icons.arrow_forward,
            label: strings.send,
            background: LashwanaBrand.indigo,
            foreground: Colors.white,
            onTap: busy ? null : onSend,
          ),
        ],
      ),
    );
  }
}

class _CircleButton extends StatelessWidget {
  const _CircleButton({
    required this.icon,
    required this.label,
    required this.background,
    required this.foreground,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color background;
  final Color foreground;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    button: true,
    child: Material(
      color: onTap == null ? background.withValues(alpha: 0.5) : background,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(icon, size: 20, color: foreground),
        ),
      ),
    ),
  );
}
