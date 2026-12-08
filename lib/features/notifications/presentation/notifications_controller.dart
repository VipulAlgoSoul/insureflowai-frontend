import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../core/network/api_exception.dart';
import '../../home/presentation/dashboard_controller.dart' show LoadState;
import '../data/notifications_repository.dart';
import '../domain/app_notification.dart';

/// The bell's unread count and the notifications list.
///
/// Usage warnings are created on the server when a LashwanaAI request or a
/// new quote crosses 80% / 100% of the plan, so the count is polled every
/// [pollEvery] while signed in, and refreshed when the app comes back to the
/// foreground.
class NotificationsController extends ChangeNotifier
    with WidgetsBindingObserver {
  NotificationsController({required NotificationsRepository repository})
    : _repository = repository;

  static const pollEvery = Duration(minutes: 1);

  final NotificationsRepository _repository;

  LoadState _state = LoadState.idle;
  List<AppNotification> _items = const [];
  int _unread = 0;
  String? _error;
  Timer? _timer;
  bool _observing = false;

  LoadState get state => _state;
  List<AppNotification> get items => _items;
  int get unreadCount => _unread;
  String? get errorMessage => _error;

  /// Starts the poll (idempotent): called when the top bar shows.
  void start() {
    if (!_observing) {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    }
    if (_timer != null) return;
    refreshCount();
    _timer = Timer.periodic(pollEvery, (_) => refreshCount());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _timer != null) refreshCount();
  }

  Future<void> refreshCount() async {
    try {
      final (unread, _) = await _repository.fetch(unreadOnly: true);
      if (unread != _unread) {
        _unread = unread;
        notifyListeners();
      }
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized) _stopTimer();
    }
  }

  Future<void> load() async {
    _state = LoadState.loading;
    _error = null;
    notifyListeners();
    try {
      final (unread, items) = await _repository.fetch();
      _unread = unread;
      _items = items;
      _state = LoadState.ready;
    } on ApiException catch (e) {
      _error = e.message;
      _state = LoadState.error;
    } finally {
      notifyListeners();
    }
  }

  Future<void> markRead(AppNotification n) async {
    if (n.isRead) return;
    _items = [
      for (final i in _items) i.id == n.id ? i.copyWith(isRead: true) : i,
    ];
    _unread = (_unread - 1).clamp(0, 1 << 30);
    notifyListeners();
    try {
      _unread = await _repository.markRead(n.id);
      notifyListeners();
    } on ApiException {
      // The next refresh corrects the count.
    }
  }

  Future<void> markAllRead() async {
    _items = [for (final i in _items) i.copyWith(isRead: true)];
    _unread = 0;
    notifyListeners();
    try {
      await _repository.markAllRead();
    } on ApiException {
      await refreshCount();
    }
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  /// On sign-out: the next user never sees this one's notifications.
  void reset() {
    _stopTimer();
    _items = const [];
    _unread = 0;
    _state = LoadState.idle;
    _error = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _stopTimer();
    if (_observing) WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
