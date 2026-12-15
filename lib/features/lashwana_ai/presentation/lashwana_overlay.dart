import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../auth/presentation/auth_controller.dart';
import 'lashwana_chat_panel.dart';
import 'lashwana_controller.dart';
import 'widgets/lashwana_brand.dart';

/// Puts LashwanaAI over [child] (the app shell): the floating button on
/// screens that show it, the bar a minimised chat leaves on every tab, and
/// the open chat over everything, bottom nav included.
class LashwanaOverlay extends StatelessWidget {
  const LashwanaOverlay({
    super.key,
    required this.child,
    required this.showButton,
    required this.bottomOffset,
  });

  final Widget child;

  /// The mock shows the button on Home only.
  final bool showButton;

  /// Distance from the screen bottom to clear the floating nav pill.
  final double bottomOffset;

  @override
  Widget build(BuildContext context) {
    final c = context.watch<LashwanaController>();
    final user = context.select<AuthController, int?>((a) => a.user?.id);

    Future<void> open() async {
      if (user != null) await c.open(userId: user);
    }

    return PopScope(
      // Android back closes the sheet to the bar instead of leaving the app.
      canPop: c.view != LashwanaView.open,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && c.view == LashwanaView.open) c.minimise();
      },
      child: Stack(
        children: [
          child,
          if (c.view == LashwanaView.closed && showButton)
            Positioned(
              right: 18,
              bottom: bottomOffset + 14,
              child: _AiButton(onTap: open),
            ),
          if (c.view == LashwanaView.minimised)
            Positioned(
              left: 16,
              right: 16,
              bottom: bottomOffset + 10,
              child: _MinimisedBar(
                label: c.strings.restoreChat,
                line: c.minimisedLine,
                busy: c.isBusy,
                onTap: open,
              ),
            ),
          Positioned.fill(
            child: IgnorePointer(
              ignoring: c.view != LashwanaView.open,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder:
                    (w, a) => FadeTransition(
                      opacity: a,
                      child: SlideTransition(
                        position: Tween(
                          begin: const Offset(0, 0.08),
                          end: Offset.zero,
                        ).animate(a),
                        child: w,
                      ),
                    ),
                child:
                    c.view == LashwanaView.open
                        ? const LashwanaChatPanel(
                          key: ValueKey('lashwana-open'),
                        )
                        : const SizedBox.shrink(
                          key: ValueKey('lashwana-closed'),
                        ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The mock's floating button: indigo sparkle, white ring, soft halo, "AI" badge.
class _AiButton extends StatelessWidget {
  const _AiButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Open LashwanaAI',
    button: true,
    child: SizedBox(
      width: 64,
      height: 64,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: LashwanaBrand.indigo,
                border: Border.all(color: Colors.white, width: 3),
                boxShadow: const [
                  BoxShadow(color: Color(0x386366F1), spreadRadius: 6),
                  BoxShadow(
                    color: Color(0x734338CA),
                    blurRadius: 24,
                    offset: Offset(0, 10),
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: onTap,
                  child: const Icon(
                    Icons.auto_awesome,
                    color: Colors.white,
                    size: 28,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: -4,
            right: -6,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: LashwanaBrand.badge,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.white, width: 2),
                ),
                child: const Text(
                  'AI',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _MinimisedBar extends StatelessWidget {
  const _MinimisedBar({
    required this.label,
    required this.line,
    required this.busy,
    required this.onTap,
  });

  final String label;
  final String line;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    button: true,
    child: Material(
      color: LashwanaBrand.indigoDeep,
      elevation: 10,
      shadowColor: const Color(0x591E1B4B),
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: SizedBox(
          height: 56,
          child: Row(
            children: [
              const SizedBox(width: 8),
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: LashwanaBrand.indigo,
                  shape: BoxShape.circle,
                ),
                child:
                    busy
                        ? const Padding(
                          padding: EdgeInsets.all(11),
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                        : const Icon(
                          Icons.auto_awesome,
                          color: Colors.white,
                          size: 20,
                        ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'LashwanaAI',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      line,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: LashwanaBrand.indigoMuted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.keyboard_arrow_up, color: Colors.white),
              ),
              const SizedBox(width: 8),
            ],
          ),
        ),
      ),
    ),
  );
}
