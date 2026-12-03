import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../shell/presentation/app_top_bar.dart';
import '../data/calc_product.dart';
import 'calculator_routes.dart';

/// The web's Premium Calculator page as a phone shows it
/// (`calculator/index.html` + `calculator.css`): a heading with the gold
/// "Calculator", a search pill, then two-column illustrated cards per group.
class CalculatorsHubScreen extends StatefulWidget {
  const CalculatorsHubScreen({super.key, this.asTab = false});

  /// True inside the bottom-nav shell (the CALC tab): the shared top bar and
  /// room for the floating nav. False when pushed from a home tile: a normal
  /// app bar with a back button.
  final bool asTab;

  @override
  State<CalculatorsHubScreen> createState() => _CalculatorsHubScreenState();
}

/// The phone copy of each card (`hub-label-mobile` / `hub-description-mobile`)
/// and its tint and illustration.
class _HubCard {
  const _HubCard(this.title, this.subtitle, this.tone, this.art);
  final String title;
  final String subtitle;
  final _Tone tone;
  final String art;
}

enum _Tone { coral, blue, mint, lilac, peach }

const _cards = {
  CalcProduct.privateCar: _HubCard(
    'Private Car',
    'Sedans and SUVs',
    _Tone.coral,
    'private_car',
  ),
  CalcProduct.twoWheeler: _HubCard(
    'Two Wheeler',
    'Bikes and scooters',
    _Tone.blue,
    'two_wheeler',
  ),
  CalcProduct.commercial: _HubCard(
    'Commercial',
    'Goods & passengers',
    _Tone.mint,
    'commercial',
  ),
  CalcProduct.misc: _HubCard(
    'Misc Vehicles',
    'Specialty vehicles',
    _Tone.lilac,
    'misc',
  ),
  CalcProduct.yuva: _HubCard(
    'Yuva Bharat',
    'Health cover',
    _Tone.peach,
    'yuva',
  ),
  CalcProduct.mediclaim: _HubCard(
    'Mediclaim',
    'Individual protection',
    _Tone.blue,
    'mediclaim',
  ),
  CalcProduct.nbFloater: _HubCard(
    'Floater Mediclaim',
    'Family protection',
    _Tone.coral,
    'nb_floater',
  ),
  CalcProduct.ashakiran: _HubCard(
    'Ashakiran',
    'Family health cover',
    _Tone.mint,
    'ashakiran',
  ),
  CalcProduct.sanjeevani: _HubCard(
    'Sanjeevani',
    'Arogya Sanjeevani',
    _Tone.blue,
    'sanjeevani',
  ),
  CalcProduct.cancerGuard: _HubCard(
    'Cancer Guard',
    'Cancer protection',
    _Tone.lilac,
    'cancer_guard',
  ),
};

class _CalculatorsHubScreenState extends State<CalculatorsHubScreen> {
  String _query = '';

  bool _matches(CalcProduct p) {
    final q = _query.trim().toLowerCase();
    final card = _cards[p]!;
    return q.isEmpty ||
        p.label.toLowerCase().contains(q) ||
        p.subtitle.toLowerCase().contains(q) ||
        card.title.toLowerCase().contains(q) ||
        card.subtitle.toLowerCase().contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    const groups = {
      CalcGroup.vehicle: 'Vehicle Protection',
      CalcGroup.health: 'Health & Wellness',
    };
    final sections = <Widget>[];
    for (final MapEntry(key: group, value: title) in groups.entries) {
      final products =
          CalcProduct.values
              .where((p) => p.group == group && _matches(p))
              .toList();
      if (products.isEmpty) continue;
      sections
        ..add(
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 4, 0, 10),
            child: Text(
              title,
              style: TextStyle(
                color: colors.textMain,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        )
        ..add(
          GridView.count(
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 166 / 132,
            shrinkWrap: true,
            // Without this the grid adds the screen's safe-area insets.
            padding: EdgeInsets.zero,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (final p in products)
                _ProductCard(
                  card: _cards[p]!,
                  onTap: () => openCalculator(context, p),
                ),
            ],
          ),
        )
        ..add(const SizedBox(height: 20));
    }

    final bottom =
        widget.asTab ? 112 + MediaQuery.paddingOf(context).bottom : 24.0;

    return Scaffold(
      backgroundColor: colors.bgMain,
      appBar:
          widget.asTab
              ? const AppTopBar()
              : AppBar(title: const Text('Premium Calculator')),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: ListView(
          padding: EdgeInsets.fromLTRB(24, 16, 24, bottom),
          children: [
            const _Heading(),
            const SizedBox(height: 16),
            _SearchPill(onChanged: (v) => setState(() => _query = v)),
            const SizedBox(height: 20),
            ...sections,
            if (sections.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 24),
                child: Text(
                  'No calculators match your search. Try another product or '
                  'category.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colors.textMuted, fontSize: 13),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// "Premium **Calculator**" and the line under it.
class _Heading extends StatelessWidget {
  const _Heading();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            text: 'Premium ',
            children: const [
              TextSpan(
                text: 'Calculator',
                // .hub-title-accent: rgb(155, 101, 24)
                style: TextStyle(color: Color(0xFF9B6518)),
              ),
            ],
          ),
          style: TextStyle(
            color: colors.textMain,
            fontSize: 24,
            fontWeight: FontWeight.w700,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Select a product to start your premium calculation.',
          style: TextStyle(color: colors.textMuted, fontSize: 12.5),
        ),
      ],
    );
  }
}

/// `.hub-search`: a warm off-white pill with a magnifier.
class _SearchPill extends StatelessWidget {
  const _SearchPill({required this.onChanged});

  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      height: 46,
      padding: const EdgeInsets.only(left: 14, right: 6),
      decoration: BoxDecoration(
        color: dark ? colors.bgCard : const Color(0xFFFFFDF9),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: dark ? colors.border : const Color(0xFFE8E1D8),
        ),
      ),
      child: Row(
        children: [
          Icon(Icons.search, size: 20, color: colors.textMuted),
          const SizedBox(width: 9),
          Expanded(
            child: TextField(
              onChanged: onChanged,
              textInputAction: TextInputAction.search,
              style: TextStyle(color: colors.textMain, fontSize: 14),
              decoration: InputDecoration(
                hintText: 'Search calculators...',
                hintStyle: TextStyle(color: colors.textMuted, fontSize: 14),
                filled: false,
                isDense: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// `.hub-card`: tinted gradient, product art on top, name and one-line
/// description at the bottom, a small round arrow in the corner.
class _ProductCard extends StatelessWidget {
  const _ProductCard({required this.card, required this.onTap});

  final _HubCard card;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final (tint, edge) = switch (card.tone) {
      // (gradient end, border) per `.hub-tone-*`
      _Tone.coral => (colors.tileCoral, const Color(0xFFF2D7D1)),
      _Tone.blue => (colors.tileBlue, const Color(0xFFD9E7F5)),
      _Tone.mint => (colors.tileMint, const Color(0xFFD1E9E1)),
      _Tone.lilac => (colors.tileLilac, const Color(0xFFE4DDF3)),
      _Tone.peach => (colors.tilePeach, const Color(0xFFF0E0CB)),
    };
    final border = dark ? colors.border : edge;
    final radius = BorderRadius.circular(10);

    return Material(
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            // 155deg
            begin: const Alignment(-0.42, -0.9),
            end: const Alignment(0.42, 0.9),
            colors: [dark ? colors.bgCard : const Color(0xFFFFFDF9), tint],
          ),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 10, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Image.asset(
                    'assets/images/hub/${card.art}.png',
                    fit: BoxFit.contain,
                    alignment: Alignment.bottomCenter,
                    errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            card.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: colors.textMain,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            card.subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: colors.textMuted,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      width: 22,
                      height: 22,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color.lerp(tint, border, 0.5),
                        border: Border.all(color: border),
                      ),
                      child: Icon(
                        Icons.arrow_forward,
                        size: 13,
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
