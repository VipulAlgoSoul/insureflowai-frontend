/// One story in the home screen's "Industry Insights" feed.
///
/// Mirrors an entry from `/api/insurance-news`, which the Django view builds
/// by parsing an RSS feed. Every field is best-effort: the upstream feed is
/// third-party, so a missing title or link is a data problem, not a crash.
class NewsItem {
  const NewsItem({
    required this.title,
    required this.link,
    required this.description,
    required this.pubDate,
  });

  final String title;
  final String link;
  final String description;

  /// Raw RSS date string, e.g. `Mon, 24 Nov 2025 11:02:00 +0530`.
  final String pubDate;

  static NewsItem? fromJson(Map<String, dynamic> json) {
    final title = (json['title'] as String?)?.trim() ?? '';
    // A story with no headline has nothing to render.
    if (title.isEmpty) return null;

    return NewsItem(
      title: title,
      link: (json['link'] as String?)?.trim() ?? '',
      description: (json['description'] as String?)?.trim() ?? '',
      pubDate: (json['pubDate'] as String?)?.trim() ?? '',
    );
  }

  /// The web UI renders `pubDate.split(' ').slice(0, 4).join(' ')`, i.e. the
  /// first four whitespace-separated tokens ("Mon, 24 Nov 2025"), falling back
  /// to "Recently" when the feed omits a date.
  String get shortDate {
    if (pubDate.isEmpty) return 'Recently';
    final parts = pubDate.split(' ').where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'Recently';
    return parts.take(4).join(' ');
  }
}
