import 'package:flutter/foundation.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/ocr/device_document_reader.dart';
import '../../../core/ocr/document_picker.dart';
import '../data/lashwana_repository.dart';
import '../domain/lashwana_models.dart';

/// Where the assistant is on screen: the floating button, the open chat, or
/// the bar a minimised chat leaves behind.
enum LashwanaView { closed, open, minimised }

/// The LashwanaAI chat, app-wide, so minimising and switching tabs keeps it.
///
/// The conversation lives only here, in memory: it can hold text read from a
/// customer's documents, so the server keeps no copy (data protection). Each
/// call sends the server's signed conversation token back and keeps the new
/// one. Closing the chat, signing out or quitting the app forgets it.
///
/// Documents are read on this phone ([DocumentReader]); only their text, or
/// small page images when the text could not be read, is sent for analysis.
class LashwanaController extends ChangeNotifier {
  LashwanaController({
    required LashwanaRepository repository,
    DocumentReader? reader,
    DocumentPicker? picker,
  }) : _repo = repository,
       _reader = reader ?? const DeviceDocumentReader(),
       _picker = picker ?? DocumentPicker();

  final LashwanaRepository _repo;
  final DocumentReader _reader;
  final DocumentPicker _picker;

  /// Pages read from one PDF for the chat.
  static const maxPages = 6;

  LashwanaView _view = LashwanaView.closed;
  LashwanaAccess? _access;
  String? _conversation;
  int? _ownerId;
  final List<LashwanaMessage> _messages = [];
  bool _starting = false;
  bool _busy = false;
  String _busyLabel = '';
  bool _attachOpen = false;
  String? _error;
  PasswordRequest? _passwordRequest;

  LashwanaView get view => _view;
  LashwanaAccess? get access => _access;
  List<LashwanaMessage> get messages => List.unmodifiable(_messages);
  bool get isStarting => _starting;
  bool get isBusy => _busy;
  String get busyLabel => _busyLabel;
  bool get attachOpen => _attachOpen;
  String? get error => _error;

  /// Set while a locked PDF waits for its password; the panel asks for it
  /// and calls [submitPassword] or [cancelPassword].
  PasswordRequest? get passwordRequest => _passwordRequest;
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

  /// Opens (or restores) the chat for [userId], starting one the first time.
  /// A different user than the last one starts clean.
  Future<void> open({required int userId}) async {
    if (_ownerId != null && _ownerId != userId) _resetLocal();
    _ownerId = userId;
    _view = LashwanaView.open;
    _error = null;
    notifyListeners();
    if (_conversation == null) await _start();
  }

  void minimise() {
    _view = LashwanaView.minimised;
    _attachOpen = false;
    notifyListeners();
  }

  /// Ends the chat. It only ever lived here, so forgetting it deletes it.
  Future<void> close() async {
    _resetLocal();
    _view = LashwanaView.closed;
    notifyListeners();
  }

  /// Sign-out: forget everything.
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
        final turn = await _repo.start();
        _conversation = turn.conversation;
        _messages
          ..clear()
          ..addAll(turn.messages);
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
    final conversation = _conversation;
    if (trimmed.isEmpty || conversation == null || _busy) return;
    final local = LashwanaMessage.local(text: trimmed);
    await _run(local, 'Thinking…', () => _repo.sendText(conversation, trimmed));
  }

  /// A filled quote form. The server shows the agent's own summary line, so
  /// nothing is added locally until it answers.
  Future<void> submitForm(String product, Map<String, Object?> values) async {
    final conversation = _conversation;
    if (conversation == null || _busy) return;
    await _run(
      null,
      'Calculating…',
      () => _repo.sendForm(conversation, product, values),
    );
  }

  /// Camera photo of a document.
  Future<void> scanWithCamera() => _pick(_picker.camera);

  /// A PDF or image from the device.
  Future<void> pickFile() => _pick(_picker.file);

  Future<void> _pick(Future<PickedDocument?> Function() pick) async {
    _attachOpen = false;
    notifyListeners();
    final PickedDocument? doc;
    try {
      doc = await pick();
    } on DocumentReadError catch (e) {
      _setError(e.message);
      return;
    }
    if (doc != null) await _upload(doc);
  }

  Future<void> _upload(PickedDocument doc, {String? password}) async {
    final conversation = _conversation;
    if (conversation == null || _busy) return;
    if (DocumentPicker.problemWith(doc) case final problem?) {
      _setError(problem);
      return;
    }
    final local = LashwanaMessage.local(
      text: '',
      attachment: LashwanaAttachment(name: doc.name),
    );
    await _run(local, 'Reading it on this phone…', () async {
      final DeviceReading reading;
      try {
        reading = await _reader.read(
          doc,
          password: password,
          maxPages: maxPages,
          imagesIfUnread: true,
        );
      } on DocumentPasswordRequired catch (e) {
        _passwordRequest = PasswordRequest(doc, e);
        return null;
      } on DocumentReadError catch (e) {
        throw ApiException(message: e.message, kind: ApiErrorKind.validation);
      }
      if (!reading.hasUsefulText && reading.pageImages.isEmpty) {
        throw const ApiException(
          message:
              'Not enough text could be read from this document. '
              'Try a clearer photo or the PDF.',
          kind: ApiErrorKind.validation,
        );
      }
      _busyLabel = 'Working out what it is…';
      notifyListeners();
      return _repo.sendDocument(conversation, doc: doc, reading: reading);
    });
  }

  /// Reads the locked PDF again with [password].
  Future<void> submitPassword(String password) async {
    final request = _passwordRequest;
    if (request == null) return;
    _passwordRequest = null;
    notifyListeners();
    await _upload(request.document, password: password);
  }

  void cancelPassword() {
    _passwordRequest = null;
    notifyListeners();
  }

  /// Shows [local] at once, then swaps it for the server's messages. A
  /// [call] that returns null (a PDF waiting for its password) just removes
  /// [local].
  Future<void> _run(
    LashwanaMessage? local,
    String label,
    Future<LashwanaTurn?> Function() call,
  ) async {
    if (local != null) _messages.add(local);
    _busy = true;
    _busyLabel = label;
    _error = null;
    notifyListeners();
    try {
      final turn = await call();
      _messages.remove(local);
      if (turn != null) {
        _conversation = turn.conversation;
        _messages.addAll(turn.messages);
      }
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
      if (e.statusCode == 409) {
        // The conversation expired (or the server's key changed): start a
        // fresh one, keeping the message that explains why.
        final message = e.message;
        _conversation = null;
        _messages.clear();
        await _start();
        _error = message;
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
    _conversation = null;
    _passwordRequest = null;
    _messages.clear();
    _access = null;
    _busy = false;
    _starting = false;
    _attachOpen = false;
    _error = null;
  }
}

/// A locked PDF waiting for its password.
class PasswordRequest {
  const PasswordRequest(this.document, this.reason);
  final PickedDocument document;
  final DocumentPasswordRequired reason;
}
