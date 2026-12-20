import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/ocr/device_document_reader.dart';
import '../../../core/ocr/document_picker.dart';
import '../../../core/privacy/pii_redactor.dart';
import '../data/lashwana_repository.dart';
import '../domain/lashwana_models.dart';
import '../domain/lashwana_strings.dart';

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
/// The text goes through [PiiRedactor] first: the client's name, address,
/// phone, email, PAN and Aadhaar are replaced on the phone, so neither the
/// server nor the AI model sees them. [clientNames] (the agent's renewal
/// register and CRM, on this phone) help it find names. Page images are sent as
/// they are; they are only used when the phone could not read the text.
class LashwanaController extends ChangeNotifier {
  LashwanaController({
    required LashwanaRepository repository,
    DocumentReader? reader,
    DocumentPicker? picker,
    Future<Iterable<String>> Function(int userId)? clientNames,
    LashwanaLanguage? language,
  }) : _language = language ?? LashwanaLanguage.fallback,
       _languageLoaded = language != null,
       _repo = repository,
       _clientNames = clientNames,
       _reader = reader ?? const DeviceDocumentReader(),
       _picker = picker ?? DocumentPicker() {
    _repo.language = _language;
  }

  final LashwanaRepository _repo;
  final DocumentReader _reader;
  final DocumentPicker _picker;
  final Future<Iterable<String>> Function(int userId)? _clientNames;

  /// Pages read from one PDF for the chat.
  static const maxPages = 6;

  /// Where the chosen language is kept, on this phone.
  static const languageKey = 'ifa_lashwana_language';

  LashwanaLanguage _language;
  bool _languageLoaded;

  /// Numbers each [_start], so one overtaken by a language change, a message
  /// or closing the chat cannot replace what came after it.
  int _startNo = 0;

  LashwanaView _view = LashwanaView.closed;
  LashwanaAccess? _access;
  String? _conversation;
  int? _ownerId;
  final List<LashwanaMessage> _messages = [];
  bool _starting = false;
  bool _busy = false;
  LashwanaBusy _busyWith = LashwanaBusy.thinking;
  bool _attachOpen = false;
  String? _error;
  PasswordRequest? _passwordRequest;

  LashwanaLanguage get language => _language;
  LashwanaStrings get strings => LashwanaStrings(_language);

  LashwanaView get view => _view;
  LashwanaAccess? get access => _access;
  List<LashwanaMessage> get messages => List.unmodifiable(_messages);
  bool get isStarting => _starting;
  bool get isBusy => _busy;
  String get busyLabel => strings.busy(_busyWith);
  bool get attachOpen => _attachOpen;
  String? get error => _error == null ? null : strings.error(_error!);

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
          return '${c.tags.map((t) => t.label).join(' · ')} — ${strings.tapToContinue}';
        }
        if (c is PremiumCard) {
          return '${strings.premiumReady} — ${strings.tapToContinue}';
        }
        if (c is QuoteSavedCard) return strings.quoteSaved(c.quoteNumber);
      }
    }
    return _busy ? strings.workingOnIt : strings.continueChatting;
  }

  /// Opens (or restores) the chat for [userId], starting one the first time.
  /// A different user than the last one starts clean.
  Future<void> open({required int userId}) async {
    if (_ownerId != null && _ownerId != userId) _resetLocal();
    _ownerId = userId;
    _view = LashwanaView.open;
    _error = null;
    notifyListeners();
    await _loadLanguage();
    if (_conversation == null && !_starting) await _start();
  }

  /// The language chosen last time, read once.
  Future<void> _loadLanguage() async {
    if (_languageLoaded) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      // Chosen on the switch while this was being read: that choice stands.
      if (_languageLoaded) return;
      _use(LashwanaLanguage.fromCode(prefs.getString(languageKey)));
    } catch (_) {
      // Not readable: the default language.
    }
    _languageLoaded = true;
    notifyListeners();
  }

  void _use(LashwanaLanguage language) {
    _language = language;
    _repo.language = language;
  }

  /// Switches the chat's language. The app's words change at once and the
  /// next replies come in it; messages already there stay as written. A chat
  /// with nothing asked yet starts again, for its greeting in [language].
  Future<void> setLanguage(LashwanaLanguage language) async {
    _languageLoaded = true;
    if (language == _language) return;
    _use(language);
    notifyListeners();
    final restart = hasConversation || _busy ? null : _start();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(languageKey, language.code);
    } catch (_) {
      // Still used now; only the next launch forgets it.
    }
    await restart;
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
    final no = ++_startNo;
    _starting = true;
    _error = null;
    notifyListeners();
    try {
      final access = await _repo.access();
      if (no != _startNo) return;
      _access = access;
      if (access.allowed) {
        final turn = await _repo.start();
        if (no != _startNo) return;
        _conversation = turn.conversation;
        _messages
          ..clear()
          ..addAll(turn.messages);
      }
    } on ApiException catch (e) {
      if (no == _startNo) _error = e.message;
    } finally {
      if (no == _startNo) {
        _starting = false;
        notifyListeners();
      }
    }
  }

  Future<void> send(String text) async {
    final trimmed = text.trim();
    final conversation = _conversation;
    if (trimmed.isEmpty || conversation == null || _busy) return;
    final local = LashwanaMessage.local(text: trimmed);
    await _run(
      local,
      LashwanaBusy.thinking,
      () => _repo.sendText(conversation, trimmed),
    );
  }

  /// A filled quote form. The server shows the agent's own summary line, so
  /// nothing is added locally until it answers.
  Future<void> submitForm(String product, Map<String, Object?> values) async {
    final conversation = _conversation;
    if (conversation == null || _busy) return;
    await _run(
      null,
      LashwanaBusy.calculating,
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
    await _run(local, LashwanaBusy.reading, () async {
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
      final redaction = PiiRedactor(
        knownNames: await _registerNames(),
      ).redact(reading.text);
      _busyWith = LashwanaBusy.identifying;
      notifyListeners();
      final turn = await _repo.sendDocument(
        conversation,
        doc: doc,
        reading: reading.withText(redaction.text),
      );
      return redaction.changed ? _markRemoved(turn, redaction.summary) : turn;
    });
  }

  /// The client names in the agent's register on this phone; none if it
  /// cannot be opened (the document is still cleaned by its labels).
  Future<Iterable<String>> _registerNames() async {
    final owner = _ownerId;
    final names = _clientNames;
    if (owner == null || names == null) return const [];
    try {
      return await names(owner);
    } catch (_) {
      return const [];
    }
  }

  /// Notes on the uploaded document's bubble what the phone took out.
  static LashwanaTurn _markRemoved(LashwanaTurn turn, String summary) =>
      LashwanaTurn(
        conversation: turn.conversation,
        messages: [
          for (final m in turn.messages)
            if (m.isUser && m.attachment != null)
              m.withAttachment(m.attachment!.withRemoved(summary))
            else
              m,
        ],
      );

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
    LashwanaBusy busyWith,
    Future<LashwanaTurn?> Function() call,
  ) async {
    if (local != null) _messages.add(local);
    _busy = true;
    _busyWith = busyWith;
    // A greeting still being fetched must not replace this message.
    _startNo++;
    _starting = false;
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
    _startNo++;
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
