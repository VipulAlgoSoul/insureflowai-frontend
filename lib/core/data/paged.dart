import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import '../network/api_exception.dart';

/// One page of a list endpoint.
///
/// Two backend shapes arrive here: DRF's paginator (`count`, `next`,
/// `results`; the CRM list) and the hand-built pages that match the web
/// pages' own paginators (`count`, `page`, `has_next`, `results`; My Quotes,
/// Renewals, InsureSnap). [extra] keeps the rest of the body (figures, filter
/// choices) for screens that send them with the first page.
class PageResult<T> {
  const PageResult({
    required this.items,
    required this.count,
    required this.hasNext,
    this.extra = const {},
  });

  factory PageResult.fromJson(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic>) parse,
  ) {
    final results = json['results'];
    return PageResult(
      items:
          results is List
              ? results
                  .whereType<Map>()
                  .map((e) => parse(Map<String, dynamic>.from(e)))
                  .toList()
              : <T>[],
      count: asInt(json['count']) ?? 0,
      hasNext: json['has_next'] == true || json['next'] != null,
      extra: json,
    );
  }

  final List<T> items;
  final int count;
  final bool hasNext;
  final Map<String, dynamic> extra;
}

/// A value/label pair from the backend's choice lists.
class Choice {
  const Choice(this.value, this.label);
  final String value;
  final String label;

  static List<Choice> listFrom(Object? raw) => [
    if (raw is List)
      for (final e in raw.whereType<Map>())
        Choice('${e['value'] ?? ''}', '${e['label'] ?? e['value'] ?? ''}'),
  ];
}

int? asInt(Object? v) =>
    v is int ? v : (v is num ? v.toInt() : int.tryParse('${v ?? ''}'));

/// Decimal fields arrive as strings ("12000.00"), so money is parsed here.
double? asDouble(Object? v) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}');

String asString(Object? v) => v == null ? '' : '$v';

DateTime? asDate(Object? v) =>
    v is String && v.isNotEmpty ? DateTime.tryParse(v)?.toLocal() : null;

Map<String, int> asCounts(Object? raw) => {
  if (raw is Map)
    for (final e in raw.entries) '${e.key}': asInt(e.value) ?? 0,
};

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// `d M Y`, as the web templates print dates: 08 Dec 2026.
String formatDay(DateTime? d) =>
    d == null
        ? '—'
        : '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]} ${d.year}';

String formatTime(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

enum LoadPhase { idle, loading, ready, error }

/// State for a screen built on one paged list: first load, pull to refresh,
/// load more at the end, and the error to show. Subclasses say how to fetch
/// a page and can read the first page's [PageResult.extra] for figures.
abstract class PagedListController<T> extends ChangeNotifier {
  LoadPhase phase = LoadPhase.idle;
  List<T> items = [];
  int count = 0;
  bool hasNext = false;
  bool loadingMore = false;
  String? error;
  int _page = 1;
  int _generation = 0;

  @protected
  Future<PageResult<T>> fetchPage(int page);

  /// Called with each first page, to pick up figures sent alongside it.
  @protected
  void onFirstPage(PageResult<T> result) {}

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Loads page one. [silent] keeps the current rows on screen (pull to
  /// refresh, a changed filter) instead of flashing to a spinner.
  Future<void> load({bool silent = false}) async {
    final gen = ++_generation;
    error = null;
    if (!silent || phase != LoadPhase.ready) {
      phase = LoadPhase.loading;
      _notify();
    }
    try {
      final result = await fetchPage(1);
      if (gen != _generation) return; // a newer filter won
      items = result.items;
      count = result.count;
      hasNext = result.hasNext;
      _page = 1;
      onFirstPage(result);
      phase = LoadPhase.ready;
    } on ApiException catch (e) {
      if (gen != _generation) return;
      error = e.message;
      phase = LoadPhase.error;
    }
    _notify();
  }

  Future<void> loadMore() async {
    if (!hasNext || loadingMore || phase != LoadPhase.ready) return;
    final gen = _generation;
    loadingMore = true;
    _notify();
    try {
      final result = await fetchPage(_page + 1);
      if (gen != _generation) return;
      items = [...items, ...result.items];
      hasNext = result.hasNext;
      _page++;
    } on ApiException catch (e) {
      error = e.message;
    } finally {
      loadingMore = false;
      _notify();
    }
  }

  /// Replaces one row in place after an action (status change, send link).
  void replaceWhere(bool Function(T) test, T row) {
    items = [for (final i in items) test(i) ? row : i];
    _notify();
  }

  void removeWhere(bool Function(T) test) {
    final before = items.length;
    items = items.where((i) => !test(i)).toList();
    count -= before - items.length;
    _notify();
  }
}

/// Opens a wa.me, tel: or web link outside the app. Returns false when
/// nothing on the device can open it.
Future<bool> openExternal(String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null || url.isEmpty) return false;
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}
