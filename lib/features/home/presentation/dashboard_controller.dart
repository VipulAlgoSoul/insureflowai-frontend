import 'package:flutter/foundation.dart';

import '../../../core/network/api_exception.dart';
import '../data/dashboard_repository.dart';
import '../domain/dashboard_stats.dart';
import '../domain/news_item.dart';

enum LoadState { idle, loading, ready, error }

/// Holds the home screen's stats and its "Industry Insights" feed.
///
/// Kept separate from [AuthController] so a failed stats call never affects
/// whether the user is considered signed in: the dashboard can show an error
/// strip while the rest of the app carries on.
class DashboardController extends ChangeNotifier {
  DashboardController({required DashboardRepository repository})
    : _repository = repository;

  final DashboardRepository _repository;

  LoadState _state = LoadState.idle;
  DashboardStats _stats = DashboardStats.empty;
  List<NewsItem> _news = const [];
  String? _errorMessage;

  LoadState get state => _state;
  DashboardStats get stats => _stats;
  String? get errorMessage => _errorMessage;

  /// Stories for the news section. Empty until the feed resolves, and empty
  /// again if it fails -- the section renders its own placeholder for that.
  List<NewsItem> get news => _news;

  bool get isLoading => _state == LoadState.loading;

  /// [silent] keeps the previously loaded numbers on screen while refetching,
  /// which is what pull-to-refresh wants - the alternative flashes the whole
  /// dashboard back to zeros.
  Future<void> load({bool silent = false}) async {
    if (_state == LoadState.loading) return;

    _errorMessage = null;
    if (!silent) {
      _state = LoadState.loading;
      notifyListeners();
    }

    try {
      // The news feed reaches a third-party RSS source and is slower than the
      // stats call, so the two run concurrently. Its failure is swallowed in
      // the repository: it must not flip the dashboard into an error state.
      final results = await Future.wait([
        _repository.fetchStats(),
        _repository.fetchNews().catchError((_) => const <NewsItem>[]),
      ]);
      _stats = results[0] as DashboardStats;
      _news = results[1] as List<NewsItem>;
      _state = LoadState.ready;
    } on ApiException catch (e) {
      // A 401 here is already handled upstream: the API client refreshes or,
      // if that fails, fires onSessionExpired and AuthController ejects to
      // sign-in. So a 401 gets no error strip -- but the attempt is still
      // over, and the state has to leave `loading` either way or every
      // spinner on the dashboard runs forever.
      if (!e.isUnauthorized) {
        _errorMessage = e.message;
      }
      _state = LoadState.error;
    } finally {
      notifyListeners();
    }
  }

  /// Clears state on sign-out so the next user never sees the previous one's
  /// numbers on first paint.
  void reset() {
    _stats = DashboardStats.empty;
    _news = const [];
    _state = LoadState.idle;
    _errorMessage = null;
    notifyListeners();
  }
}
