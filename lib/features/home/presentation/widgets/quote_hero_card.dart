import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../core/theme/app_colors.dart';

/// `.m-quote-hero-card`.
///
/// On the phone this stops being a two-column grid and becomes a fixed-height
/// canvas with every child absolutely placed (`padding: 0; display: block`),
/// so it is built as a [Stack] of [Positioned] pieces at the exact offsets
/// from `dashboard.css`'s ≤480px block.
///
/// Two deliberate approximations, both unavailable in Flutter:
///  - CSS paints three stacked gradients in one `background`; here they are
///    three layered boxes, and the radial stops are relative to the shortest
///    side rather than CSS's `farthest-corner`.
///  - `.m-hero-note` asks for a cursive family ("Comic Sans MS", "Segoe
///    Print"). No such font is bundled, so it falls back to an italic of the
///    platform face.
class QuoteHeroCard extends StatelessWidget {
  const QuoteHeroCard({super.key, required this.onStartQuote});

  final VoidCallback onStartQuote;

  static const _height = 218.0;
  static const _radius = 17.0;

  // .m-quote-hero-copy — inset: 26px auto auto 18px
  static const _copyTop = 26.0;
  static const _copyLeft = 18.0;
  static const _copyWidth = 188.0;

  static const _eyebrowFontSize = 8.96; // 0.56rem
  static const _eyebrowTracking = 1.1648; // 0.13em
  static const _eyebrowBottomMargin = 9.0;

  static const _headlineFontSize = 16.96; // 1.06rem
  static const _subTopMargin = 11.0;
  static const _subMaxWidth = 170.0;
  static const _subFontSize = 12.0; // 0.75rem

  static const _ctaTopMargin = 13.0;
  static const _ctaMinHeight = 39.0;
  static const _ctaPaddingHorizontal = 18.0;
  static const _ctaGap = 8.0;
  static const _ctaFontSize = 12.8; // 0.8rem

  // .m-quote-product-stack
  static const _stackTop = 75.0;
  static const _stackLeft = 174.0;
  static const _stackWidth = 74.0;
  static const _stackGap = 3.0;
  static const _stackRadius = 12.0;
  static const _stackFontSize = 7.52; // 0.47rem
  static const _stackGlyphWidth = 10.0;
  static const _stackGlyphGap = 4.0;

  // .m-hero-advisor-img
  static const _advisorWidth = 174.0;
  static const _advisorRight = -25.0;
  static const _advisorBottom = -3.0;

  // .m-hero-note
  static const _noteTop = 20.0;
  static const _noteRight = 9.0;
  static const _noteMaxWidth = 52.0;
  static const _noteFontSize = 9.12; // 0.57rem
  static const _noteRotationTurns = -8 / 360;

  // ::after decorative blob
  static const _blobWidth = 190.0;
  static const _blobHeight = 128.0;
  static const _blobRight = -20.0;
  static const _blobBottom = -42.0;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // At least the web's height; taller when a large font setting makes the
    // copy longer, so the "Start a Quote" button is never cut off.
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: _height),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(_radius),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(_radius),
            border: Border.all(
              color:
                  isDark
                      // rgba(255, 139, 120, 0.26)
                      ? const Color(0x42FF8B78)
                      // rgba(255, 159, 130, 0.32)
                      : const Color(0x52FF9F82),
            ),
            boxShadow: [
              isDark
                  ? const BoxShadow(
                    color: Color(0x47000000),
                    offset: Offset(0, 16),
                    blurRadius: 38,
                  )
                  : const BoxShadow(
                    color: Color(0x176A412F),
                    offset: Offset(0, 16),
                    blurRadius: 36,
                  ),
            ],
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              ..._background(isDark),
              _blob(isDark),
              Positioned(
                right: _advisorRight,
                bottom: _advisorBottom,
                child: SvgPicture.asset(
                  'assets/icons/hero-advisor.svg',
                  width: _advisorWidth,
                ),
              ),
              Positioned(
                top: _stackTop,
                left: _stackLeft,
                child: _ProductStack(isDark: isDark),
              ),
              Positioned(
                top: _noteTop,
                right: _noteRight,
                child: _HeroNote(isDark: isDark),
              ),
              // The one child in normal flow: it sets the card's height.
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  _copyLeft,
                  _copyTop,
                  0,
                  _copyTop,
                ),
                child: SizedBox(
                  width: _copyWidth,
                  child: _Copy(isDark: isDark, onStartQuote: onStartQuote),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The `background` shorthand's three layers, bottom-most last in CSS but
  /// first here since [Stack] paints in order.
  List<Widget> _background(bool isDark) => [
    Positioned.fill(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            // CSS 135deg points to the bottom-right.
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors:
                isDark
                    ? const [Color(0xF53A232B), Color(0xF5121F30)]
                    : const [Color(0xFFFFF2EA), Color(0xFFFFE0D2)],
          ),
        ),
      ),
    ),
    Positioned.fill(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center:
                isDark
                    ? const Alignment(0.64, -0.64)
                    : const Alignment(0.72, -0.72),
            radius: isDark ? 0.36 : 0.33,
            colors:
                isDark
                    ? const [Color(0x47FFA68B), Color(0x00FFA68B)]
                    : const [Color(0xDBFFDBCA), Color(0x00FFDBCA)],
          ),
        ),
      ),
    ),
    Positioned.fill(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center:
                isDark
                    ? const Alignment(0.90, 0.92)
                    : const Alignment(0.82, 0.84),
            radius: isDark ? 0.44 : 0.43,
            colors:
                isDark
                    ? const [Color(0x1FFFDABD), Color(0x00FFDABD)]
                    : const [Color(0xE6FFF5E8), Color(0x00FFF5E8)],
          ),
        ),
      ),
    ),
  ];

  /// `.m-quote-hero-card::after` — a soft white dome bleeding off the
  /// bottom-right corner. `border-radius: 52% 48% 0 0`.
  Widget _blob(bool isDark) => Positioned(
    right: _blobRight,
    bottom: _blobBottom,
    child: Container(
      width: _blobWidth,
      height: _blobHeight,
      decoration: BoxDecoration(
        color:
            isDark
                ? const Color(0x0AFFFFFF)
                // rgba(255, 255, 255, 0.38)
                : const Color(0x61FFFFFF),
        borderRadius: const BorderRadius.only(
          topLeft: Radius.elliptical(_blobWidth * 0.52, _blobHeight * 0.52),
          topRight: Radius.elliptical(_blobWidth * 0.48, _blobHeight * 0.48),
        ),
      ),
    ),
  );
}

class _Copy extends StatelessWidget {
  const _Copy({required this.isDark, required this.onStartQuote});

  final bool isDark;
  final VoidCallback onStartQuote;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "LET'S GET STARTED",
          style: TextStyle(
            color: isDark ? const Color(0xFFFF8D80) : const Color(0xFFFF594B),
            fontSize: QuoteHeroCard._eyebrowFontSize,
            fontWeight: FontWeight.w800,
            letterSpacing: QuoteHeroCard._eyebrowTracking,
          ),
        ),
        const SizedBox(height: QuoteHeroCard._eyebrowBottomMargin),
        Text(
          'Create a new quote\nin seconds ✨',
          style: TextStyle(
            color: isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0B1224),
            fontSize: QuoteHeroCard._headlineFontSize,
            fontWeight: FontWeight.w900,
            height: 1.1,
          ),
        ),
        const SizedBox(height: QuoteHeroCard._subTopMargin),
        ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: QuoteHeroCard._subMaxWidth,
          ),
          child: Text(
            'Compare, customize and share with your customers effortlessly.',
            style: TextStyle(
              color: isDark ? const Color(0xFFD6E0EA) : const Color(0xFF526172),
              fontSize: QuoteHeroCard._subFontSize,
              height: 1.31,
            ),
          ),
        ),
        const SizedBox(height: QuoteHeroCard._ctaTopMargin),
        _StartQuoteButton(onTap: onStartQuote),
      ],
    );
  }
}

/// `.m-quote-hero-btn` — a coral gradient pill. Identical in both themes.
class _StartQuoteButton extends StatelessWidget {
  const _StartQuoteButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          constraints: const BoxConstraints(
            minHeight: QuoteHeroCard._ctaMinHeight,
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: QuoteHeroCard._ctaPaddingHorizontal,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFFF705F), Color(0xFFFF4F46)],
            ),
            boxShadow: const [
              BoxShadow(
                // rgba(255, 79, 70, 0.24)
                color: Color(0x3DFF4F46),
                offset: Offset(0, 12),
                blurRadius: 20,
              ),
            ],
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Start a Quote',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: QuoteHeroCard._ctaFontSize,
                  fontWeight: FontWeight.w800,
                  height: 1,
                ),
              ),
              SizedBox(width: QuoteHeroCard._ctaGap),
              Icon(Icons.arrow_right_alt, size: 14, color: Colors.white),
            ],
          ),
        ),
      ),
    );
  }
}

/// `.m-quote-product-stack` — the little frosted card listing product lines.
class _ProductStack extends StatelessWidget {
  const _ProductStack({required this.isDark});

  final bool isDark;

  static const _lines = [
    (Icons.directions_car_filled, 'Motor'),
    (Icons.favorite, 'Health'),
    (Icons.home, 'Home'),
    (Icons.flight, 'Travel'),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textColor =
        isDark ? const Color(0xFFD6E0EA) : const Color(0xFF536275);

    return Container(
      width: QuoteHeroCard._stackWidth,
      padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 8),
      decoration: BoxDecoration(
        color:
            isDark
                // rgba(17, 28, 45, 0.78)
                ? const Color(0xC7111C2D)
                // rgba(255, 255, 255, 0.78)
                : const Color(0xC7FFFFFF),
        borderRadius: BorderRadius.circular(QuoteHeroCard._stackRadius),
        border: Border.all(
          color:
              isDark
                  ? const Color(0x24FFFFFF)
                  // rgba(255, 255, 255, 0.68)
                  : const Color(0xADFFFFFF),
        ),
        boxShadow: [
          isDark
              ? const BoxShadow(
                color: Color(0x3D000000),
                offset: Offset(0, 14),
                blurRadius: 28,
              )
              : const BoxShadow(
                // rgba(84, 52, 36, 0.13)
                color: Color(0x21543424),
                offset: Offset(0, 12),
                blurRadius: 22,
              ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (icon, label) in _lines) ...[
            Row(
              children: [
                SizedBox(
                  width: QuoteHeroCard._stackGlyphWidth,
                  child: Icon(
                    icon,
                    size: QuoteHeroCard._stackGlyphWidth,
                    color: colors.shellAccent,
                  ),
                ),
                const SizedBox(width: QuoteHeroCard._stackGlyphGap),
                Text(
                  label,
                  style: TextStyle(
                    color: textColor,
                    fontSize: QuoteHeroCard._stackFontSize,
                    fontWeight: FontWeight.w700,
                    height: 1.14,
                  ),
                ),
              ],
            ),
            const SizedBox(height: QuoteHeroCard._stackGap),
          ],
          Text(
            '& more...',
            style: TextStyle(
              color: textColor,
              fontSize: QuoteHeroCard._stackFontSize,
              fontWeight: FontWeight.w700,
              height: 1.14,
            ),
          ),
        ],
      ),
    );
  }
}

/// `.m-hero-note` — the rotated handwritten aside.
class _HeroNote extends StatelessWidget {
  const _HeroNote({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: 0.86,
      child: Transform.rotate(
        angle: QuoteHeroCard._noteRotationTurns * 2 * 3.1415926535,
        child: SizedBox(
          width: QuoteHeroCard._noteMaxWidth,
          child: Text(
            'More Policies,\nHappier People',
            style: TextStyle(
              color: isDark ? const Color(0xFFFFE3D8) : const Color(0xFF6D554B),
              fontSize: QuoteHeroCard._noteFontSize,
              fontWeight: FontWeight.w600,
              fontStyle: FontStyle.italic,
              height: 1.08,
            ),
          ),
        ),
      ),
    );
  }
}
