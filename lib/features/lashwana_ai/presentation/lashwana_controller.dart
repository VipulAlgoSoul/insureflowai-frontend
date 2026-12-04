import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/network/api_exception.dart';
import '../data/lashwana_repository.dart';
import '../domain/lashwana_models.dart';

/// Where the assistant is on screen: the floating button, the open chat, or
/// the bar a minimised chat leaves behind.
enum LashwanaView { closed, open, minimised }

/// The LashwanaAI chat, app-wide, so minimising and switching tabs keeps it.
///
/// The conversation lives on the server (apps/lashwana_ai); this holds the
/// copy on screen. Closing the chat deletes it there too: it can hold text
/// read from a customer's documents.
class LashwanaController extends ChangeNotifier {
  LashwanaController({
    required LashwanaRepository repository,
    ImagePicker? imagePicker,
  }) : _repo = repository,
       _imagePicker = imagePicker ?? ImagePicker();

  final LashwanaRepository _repo;
  final ImagePicker _imagePicker;

  static const maxUploadBytes = 10 * 1024 * 1024;
  static const allowedExtensions = ['pdf', 'jpg', 'jpeg', 'png', 'webp'];

  LashwanaView _view = LashwanaView.closed;
  LashwanaAccess? _access;
  String? _sessionId;
  int? _ownerId;
  final List<LashwanaMessage> _messages = [];
  bool _starting = false;
  bool _busy = false;
  String _busyLabel = '';
  bool _attachOpen = false;
  String? _error;

  LashwanaView get view => _view;
  LashwanaAccess? get access => _access;
  List<LashwanaMessage> get messages => List.unmodifiable(_messages);
  bool get isStarting => _starting;
  bool get isBusy => _busy;
  String get busyLabel => _busyLabel;
  bool get attachOpen => _attachOpen;
  String? get error => _error;
  bool get hasConversation => _messages.any((m) => m.isUser);

  /// The quick replies of the latest assistant message, while it is the last.
  List<String> get suggestions {
    if (_busy || _messages.isEmpty || _messages.last.isUser) return const [];
    return _messages.last.suggestions;
  }

  /// One line for the minimised bar.
  String get minimisedLine {
    for (final m in _messages.reversed) {
      for (final c in m.cards) {
        if (c is DocumentCard && c.tags.isNotEmpty) {
          return '${c.tags.map((t) => t.label).join(' · ')} — tap to continue';
        }
        if (c is PremiumCard) return 'Premium ready — tap to continue';
        if (c is QuoteSavedCard) return 'Quote ${c.quoteNumber} saved';
      }
    }
    return _busy ? 'Working on it…' : 'Tap to continue chatting';
  }

  /// Opens (or restores) the chat for [userId], starting a session the first
  /// time. A different user than the last one starts clean.
  Future<void> open({required int userId}) async {
    if (_ownerId != null && _ownerId != userId) _resetLocal();
    _ownerId = userId;
    _view = LashwanaView.open;
    _error = null;
    notifyListeners();
    if (_sessionId == null) await _start();
  }

  void minimise() {
    _view = LashwanaView.minimised;
    _attachOpen = false;
    notifyListeners();
  }

  /// Ends the chat: deleted on the server, cleared here.
  Future<void> close() async {
    final id = _sessionId;
    _resetLocal();
    _view = LashwanaView.closed;
    notifyListeners();
    if (id != null) {
      try {
        await _repo.deleteSession(id);
      } on ApiException {
        // Old sessions are also removed by the server's cleanup job.
      }
    }
  }

  /// Sign-out: forget everything without a network call.
  void reset() {
    _resetLocal();
    _ownerId = null;
    _view = LashwanaView.closed;
    notifyListeners();
  }

  void toggleAttach() {
    _attachOpen = !_attachOpen;
    notifyListeners();
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }

  Future<void> retryStart() => _start();

  Future<void> _start() async {
    _starting = true;
    _error = null;
    notifyListeners();
    try {
      _access = await _repo.access();
      if (_access!.allowed) {
        final session = await _repo.startSession();
        _sessionId = session.id;
        _messages
          ..clear()
          ..addAll(session.messages);
      }
    } on ApiException catch (e) {
      _error = e.message;
    } finally {
      _starting = false;
      notifyListeners();
    }
  }

  Future<void> send(String text) async {
    final trimmed = text.trim();
    final id = _sessionId;
    if (trimmed.isEmpty || id == null || _busy) return;
    final local = LashwanaMessage.local(text: trimmed);
    await _run(local, 'Thinking…', () => _repo.sendText(id, trimmed));
  }

  /// Camera photo of a document.
  Future<void> scanWithCamera() async {
    _attachOpen = false;
    notifyListeners();
    final XFile? shot;
    try {
      shot = await _imagePicker.pickImage(
        source: ImageSource.camera,
        imageQuality: 85,
        maxWidth: 2400,
        maxHeight: 2400,
      );
    } catch (_) {
      _setError('The camera could not be opened. Check the camera permission.');
      return;
    }
    if (shot == null) return;
    final bytes = kIsWeb ? await shot.readAsBytes() : null;
    final size = await shot.length();
    await _upload(
      PickedDocument(
        name: shot.name.isEmpty ? 'scan.jpg' : shot.name,
        path: kIsWeb ? null : shot.path,
        bytes: bytes,
        size: size,
      ),
    );
  }

  /// A PDF or image from the device.
  Future<void> pickFile() async {
    _attachOpen = false;
    notifyListeners();
    final FilePickerResult? result;
    try {
      result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: allowedExtensions,
        withData: kIsWeb,
      );
    } catch (_) {
      _setError('Files could not be opened on this device.');
      return;
    }
    final file = result?.files.singleOrNull;
    if (file == null) return;
    await _upload(
      PickedDocument(
        name: file.name,
        path: kIsWeb ? null : file.path,
        bytes: kIsWeb ? file.bytes : null,
        size: file.size,
      ),
    );
  }

  Future<void> _upload(PickedDocument doc) async {
    final id = _sessionId;
    if (id == null || _busy) return;
    if (doc.size > maxUploadBytes) {
      _setError('That file is over 10 MB. Try a smaller PDF or photo.');
      return;
    }
    if (doc.path == null && doc.bytes == null) {
      _setError('That file could not be read.');
      return;
    }
    final local = LashwanaMessage.local(
      text: '',
      attachment: LashwanaAttachment(name: doc.name),
    );
    await _run(
      local,
      'Reading your document…',
      () => _repo.uploadDocument(id, doc),
    );
  }

  /// Shows [local] at once, then swaps it for the server's messages.
  Future<void> _run(
    LashwanaMessage local,
    String label,
    Future<List<LashwanaMessage>> Function() call,
  ) async {
    _messages.add(local);
    _busy = true;
    _busyLabel = label;
    _error = null;
    notifyListeners();
    try {
      final fresh = await call();
      _messages.remove(local);
      _messages.addAll(fresh);
    } on ApiException catch (e) {
      _messages.remove(local);
      _error = e.message;
      if (e.kind == ApiErrorKind.forbidden) {
        // The plan may have changed mid-chat; show the right panel.
        try {
          _access = await _repo.access();
        } on ApiException {
          // Keep the error already shown.
        }
      }
      if (e.kind == ApiErrorKind.notFound) {
        // The server's cleanup removed this chat; start a fresh one.
        _sessionId = null;
        _messages.clear();
        await _start();
      }
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  void _setError(String message) {
    _error = message;
    notifyListeners();
  }

  void _resetLocal() {
    _sessionId = null;
    _messages.clear();
    _access = null;
    _busy = false;
    _starting = false;
    _attachOpen = false;
    _error = null;
  }
}
