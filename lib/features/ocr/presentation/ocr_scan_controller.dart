import 'package:flutter/foundation.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/ocr/device_document_reader.dart';
import '../../../core/ocr/document_picker.dart';
import '../data/ocr_repository.dart';

/// OCR Scan: read a document's text on this phone. Nothing is uploaded; the
/// server is asked only whether this user may use it.
class OcrScanController extends ChangeNotifier {
  OcrScanController({
    required OcrRepository repository,
    DocumentReader? reader,
    DocumentPicker? picker,
  }) : _repo = repository,
       _reader = reader ?? const DeviceDocumentReader(),
       _picker = picker ?? DocumentPicker();

  final OcrRepository _repo;
  final DocumentReader _reader;
  final DocumentPicker _picker;

  OcrAccess? _access;
  bool _loading = false;
  bool _reading = false;
  String? _error;
  PickedDocument? _document;
  DeviceReading? _result;
  DocumentPasswordRequired? _passwordNeeded;

  OcrAccess? get access => _access;
  bool get isLoading => _loading;
  bool get isReading => _reading;
  String? get error => _error;
  PickedDocument? get document => _document;
  DeviceReading? get result => _result;

  /// Set while a locked PDF waits for its password.
  DocumentPasswordRequired? get passwordNeeded => _passwordNeeded;

  bool get canRecogniseText => DeviceDocumentReader.canRecogniseText;

  Future<void> load() async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      _access = await _repo.access();
    } on ApiException catch (e) {
      _error = e.message;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> scanWithCamera() => _pick(_picker.camera);
  Future<void> pickFile() => _pick(_picker.file);

  Future<void> _pick(Future<PickedDocument?> Function() pick) async {
    if (_reading) return;
    try {
      final doc = await pick();
      if (doc != null) await read(doc);
    } on DocumentReadError catch (e) {
      _setError(e.message);
    }
  }

  Future<void> read(PickedDocument doc, {String? password}) async {
    if (DocumentPicker.problemWith(doc) case final problem?) {
      _setError(problem);
      return;
    }
    _document = doc;
    _result = null;
    _reading = true;
    _error = null;
    _passwordNeeded = null;
    notifyListeners();
    try {
      final reading = await _reader.read(
        doc,
        password: password,
        maxPages: _access?.maxPages ?? 10,
      );
      _result = reading;
      if (reading.text.trim().isEmpty) {
        _error = 'No text was found. Try a clearer, well-lit photo.';
      }
    } on DocumentPasswordRequired catch (e) {
      _passwordNeeded = e;
    } on DocumentReadError catch (e) {
      _error = e.message;
    } finally {
      _reading = false;
      notifyListeners();
    }
  }

  Future<void> submitPassword(String password) async {
    final doc = _document;
    _passwordNeeded = null;
    if (doc != null) await read(doc, password: password);
  }

  void cancelPassword() {
    _passwordNeeded = null;
    _document = null;
    notifyListeners();
  }

  /// Forgets the document and its text.
  void clear() {
    _document = null;
    _result = null;
    _error = null;
    notifyListeners();
  }

  void _setError(String message) {
    _error = message;
    notifyListeners();
  }
}
