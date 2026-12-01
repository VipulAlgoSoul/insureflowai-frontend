import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/news_item.dart';

/// `.m-news-section` — the "Industry Insights" feed.
///
/// The phone block strips the card entirely: transparent background, no
/// radius, and a single hairline along the top. The JS fetch injects three
/// stories but `.m-news-item-card:not(:first-child) { display: none }` hides
/// all but the first, so only the leading story is rendered here.
class NewsSection extends StatelessWidget {
  const NewsSection({
    super.key,
    required this.items,
    required this.isLoading,
    required this.onViewAll,
    required this.onOpenArticle,
  });

  final List<NewsItem> items;
  final bool isLoading;
  final VoidCallback onViewAll;
  final ValueChanged<NewsItem> onOpenArticle;

  static const _topMargin = 10.0;
  static const _paddingTop = 17.0;
  static const _gap = 12.0;

  static const _headingFontSize = 16.0; // 1rem
  static const _illustrationSize = 31.0;
  static const _headingGap = 8.0;
  static const _viewAllFontSize = 13.12; // 0.82rem

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      margin: const EdgeInsets.only(top: _topMargin),
      padding: const EdgeInsets.only(top: _paddingTop),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  SvgPicture.asset(
                    'assets/icons/feature-news.svg',
                    width: _illustrationSize,
                    height: _illustrationSize,
                  ),
                  const SizedBox(width: _headingGap),
                  Text(
                    'Industry Insights',
                    style: TextStyle(
                      color: colors.textMain,
                      fontSize: _headingFontSize,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
              InkWell(
                onTap: onViewAll,
                child: Row(
                  children: [
                    Text(
                      'View All',
                      style: TextStyle(
                        color: colors.shellAccent,
                        fontSize: _viewAllFontSize,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.arrow_right_alt,
                      size: 15,
                      color: colors.shellAccent,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: _gap),
          if (isLoading && items.isEmpty)
            const _NewsPlaceholder(label: 'Fetching insights...')
          else if (items.isEmpty)
            const _NewsPlaceholder(
              label: 'News unavailable right now — please check back later.',
            )
          else
            _NewsCard(
              item: items.first,
              onTap: () => onOpenArticle(items.first),
            ),
        ],
      ),
    );
  }
}

/// `.m-news-item-card`. The phone block's own padding, radius and background
/// all lose the cascade to the later ≤768px rules, so the effective values
/// here come from `dashboard.css:2372` and `:3174`.
class _NewsCard extends StatelessWidget {
  const _NewsCard({required this.item, required this.onTap});

  final NewsItem item;
  final VoidCallback onTap;

  static const _padding = 14.0;
  static const _radius = 14.0;
  static const _gap = 8.0;

  static const _titleFontSize = 12.48; // 0.78rem
  static const _titleLineHeight = 1.45;
  static const _bodyFontSize = 10.4; // 0.65rem
  static const _bodyTopMargin = 4.0;
  static const _footerFontSize = 9.92; // 0.62rem
  static const _footerPaddingTop = 6.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(_radius),
      child: Container(
        padding: const EdgeInsets.all(_padding),
        decoration: BoxDecoration(
          color: colors.newsCardBg,
          borderRadius: BorderRadius.circular(_radius),
          border: Border.all(color: colors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              item.title,
              style: TextStyle(
                color: colors.textMain,
                fontSize: _titleFontSize,
                fontWeight: FontWeight.w700,
                height: _titleLineHeight,
              ),
            ),
            if (item.description.isNotEmpty) ...[
              const SizedBox(height: _bodyTopMargin),
              Text(
                item.description,
                // `-webkit-line-clamp: 2`.
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: colors.textMuted,
                  fontSize: _bodyFontSize,
                  height: 1.4,
                ),
              ),
            ],
            const SizedBox(height: _gap),
            Container(
              padding: const EdgeInsets.only(top: _footerPaddingTop),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: colors.border)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(Icons.schedule, size: 11, color: colors.textMuted),
                      const SizedBox(width: 4),
                      Text(
                        item.shortDate,
                        style: TextStyle(
                          color: colors.textMuted,
                          fontSize: _footerFontSize,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Text(
                        'Read',
                        style: TextStyle(
                          color: colors.primary,
                          fontSize: _footerFontSize,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(Icons.open_in_new, size: 10, color: colors.primary),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Stands in for the template's spinner block and its two failure messages.
class _NewsPlaceholder extends StatelessWidget {
  const _NewsPlaceholder({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: TextStyle(color: colors.textMuted, fontSize: 11.5, height: 1.4),
      ),
    );
  }
}
