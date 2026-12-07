import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

import 'device_document_reader.dart';

/// Picks a document to read on this phone: a camera photo, or a PDF/image
/// from the device. Throws [DocumentReadError] when the camera or the file
/// browser cannot be opened; returns null when the user backs out.
class DocumentPicker {
  DocumentPicker({ImagePicker? imagePicker})
    : _imagePicker = imagePicker ?? ImagePicker();

  final ImagePicker _imagePicker;

  static const maxBytes = 10 * 1024 * 1024;
  static const allowedExtensions = ['pdf', 'jpg', 'jpeg', 'png', 'webp'];

  Future<PickedDocument?> camera() async {
    final XFile? shot;
    try {
      shot = await _imagePicker.pickImage(
        source: ImageSource.camera,
        imageQuality: 90,
        maxWidth: 3000,
        maxHeight: 3000,
      );
    } catch (_) {
      throw const DocumentReadError(
        'The camera could not be opened. Check the camera permission.',
      );
    }
    if (shot == null) return null;
    return PickedDocument(
      name: shot.name.isEmpty ? 'scan.jpg' : shot.name,
      path: kIsWeb ? null : shot.path,
      bytes: kIsWeb ? await shot.readAsBytes() : null,
      size: await shot.length(),
    );
  }

  Future<PickedDocument?> file() async {
    final FilePickerResult? result;
    try {
      result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: allowedExtensions,
        withData: kIsWeb,
      );
    } catch (_) {
      throw const DocumentReadError(
        'Files could not be opened on this device.',
      );
    }
    final file = result?.files.singleOrNull;
    if (file == null) return null;
    return PickedDocument(
      name: file.name,
      path: kIsWeb ? null : file.path,
      bytes: kIsWeb ? file.bytes : null,
      size: file.size,
    );
  }

  /// Why [doc] cannot be read, or null when it can.
  static String? problemWith(PickedDocument doc) {
    if (doc.size > maxBytes) {
      return 'That file is over 10 MB. Try a smaller PDF or photo.';
    }
    if (doc.path == null && doc.bytes == null) {
      return 'That file could not be read.';
    }
    return null;
  }
}
