import 'dart:io' show Directory, File, Platform;
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show Colors;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';

/// A file picked from the camera or the device.
class PickedDocument {
  const PickedDocument({
    required this.name,
    this.path,
    this.bytes,
    required this.size,
  });

  final String name;
  final String? path;
  final Uint8List? bytes;
  final int size;

  bool get isPdf => name.toLowerCase().endsWith('.pdf');
}

/// What was read from a document, on this phone.
class DeviceReading {
  const DeviceReading({
    required this.text,
    required this.source,
    required this.pageCount,
    required this.pagesRead,
    this.pageImages = const [],
  });

  final String text;

  /// `pdf_text` (the PDF's own text), `ocr` (text recognition on the page
  /// images) or `vision` (too little text; [pageImages] carries the pages).
  final String source;
  final int pageCount;
  final int pagesRead;

  /// Small JPEGs of the first pages, only when the text could not be read
  /// and the caller asked for them.
  final List<Uint8List> pageImages;

  /// The same reading with [text] in place of what was read (the text with
  /// the client's personal details taken out, see PiiRedactor).
  DeviceReading withText(String text) => DeviceReading(
    text: text,
    source: source,
    pageCount: pageCount,
    pagesRead: pagesRead,
    pageImages: pageImages,
  );

  bool get truncated => pagesRead < pageCount;
  bool get hasUsefulText =>
      text.trim().length >= DeviceDocumentReader.minUsefulText;
}

/// A password-protected PDF: ask for the password and read again.
class DocumentPasswordRequired implements Exception {
  const DocumentPasswordRequired({required this.wrongPassword});
  final bool wrongPassword;

  String get message =>
      wrongPassword
          ? 'That password did not open the PDF. Try again.'
          : 'This PDF is password-protected. Enter its password to read it.';
}

/// The document could not be read; [message] is fit to show.
class DocumentReadError implements Exception {
  const DocumentReadError(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Reads documents without sending them anywhere.
abstract class DocumentReader {
  /// Reads [doc]: a PDF's own text when it has some, otherwise text
  /// recognition on each page. With [imagesIfUnread], up to
  /// [DeviceDocumentReader.visionPages] small page images are added when
  /// too little text could be read.
  Future<DeviceReading> read(
    PickedDocument doc, {
    String? password,
    int maxPages = 10,
    bool imagesIfUnread = false,
  });
}

/// The phone's own reader: pdfrx (PDFium) for PDFs and Google ML Kit text
/// recognition (Latin script) for page images.
///
/// Customers' documents never leave the device here. Page images written for
/// the recogniser go to the app's temporary folder and are deleted at once.
class DeviceDocumentReader implements DocumentReader {
  const DeviceDocumentReader();

  static const minUsefulText = 80;
  static const visionPages = 2;

  /// OCR resolution: about 300 dpi, capped so a big page stays a sane size.
  static const _ocrDpi = 300.0;
  static const _ocrMaxSide = 3000.0;

  /// Page images for the model: small enough for the API's request limit.
  static const _visionMaxSide = 1600;
  static const _visionMaxBytes = 900 * 1024;

  /// ML Kit runs on Android and iOS only.
  static bool get canRecogniseText =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  @override
  Future<DeviceReading> read(
    PickedDocument doc, {
    String? password,
    int maxPages = 10,
    bool imagesIfUnread = false,
  }) async {
    final Uint8List bytes;
    try {
      bytes = doc.bytes ?? await File(doc.path!).readAsBytes();
    } catch (_) {
      throw const DocumentReadError('That file could not be opened.');
    }
    final isPdf =
        doc.isPdf ||
        (bytes.length > 4 &&
            bytes[0] == 0x25 &&
            bytes[1] == 0x50 &&
            bytes[2] == 0x44 &&
            bytes[3] == 0x46);
    return isPdf
        ? _readPdf(bytes, doc.name, password, maxPages, imagesIfUnread)
        : _readImage(bytes, doc, imagesIfUnread);
  }

  // --- PDF -----------------------------------------------------------------

  Future<DeviceReading> _readPdf(
    Uint8List bytes,
    String name,
    String? password,
    int maxPages,
    bool imagesIfUnread,
  ) async {
    final PdfDocument pdf;
    try {
      pdf = await PdfDocument.openData(
        bytes,
        sourceName: 'ocr-${DateTime.now().microsecondsSinceEpoch}',
        passwordProvider:
            password == null ? null : createSimplePasswordProvider(password),
      );
    } on PdfPasswordException {
      throw DocumentPasswordRequired(wrongPassword: password != null);
    } catch (_) {
      throw const DocumentReadError(
        'This PDF could not be opened. It may be damaged.',
      );
    }

    try {
      final pageCount = pdf.pages.length;
      final pages = pdf.pages.take(math.max(1, maxPages)).toList();

      // 1. A text PDF: its own text is exact and instant.
      final own = <String>[];
      for (final page in pages) {
        try {
          own.add((await page.loadText()).fullText.trim());
        } catch (_) {
          own.add('');
        }
      }
      final ownText = own.where((t) => t.isNotEmpty).join('\n\n');
      if (ownText.length >= minUsefulText) {
        return DeviceReading(
          text: ownText,
          source: 'pdf_text',
          pageCount: pageCount,
          pagesRead: pages.length,
        );
      }

      // 2. A scanned PDF: recognise the text on each rendered page.
      var ocrText = '';
      if (canRecogniseText) {
        final texts = <String>[];
        for (final page in pages) {
          final jpeg = await _renderPage(page, _ocrDpi, _ocrMaxSide, 90);
          if (jpeg != null) texts.add(await _recognise(jpeg));
        }
        ocrText = texts.where((t) => t.isNotEmpty).join('\n\n');
      }
      final best = ocrText.length >= ownText.length ? ocrText : ownText;
      if (best.length >= minUsefulText || !imagesIfUnread) {
        return DeviceReading(
          text: best,
          source: ocrText.isNotEmpty ? 'ocr' : 'pdf_text',
          pageCount: pageCount,
          pagesRead: pages.length,
        );
      }

      // 3. Still unread: small page images for the model to look at.
      final images = <Uint8List>[];
      for (final page in pages.take(visionPages)) {
        final jpeg = await _renderPage(
          page,
          150,
          _visionMaxSide.toDouble(),
          75,
        );
        if (jpeg != null) images.add(await _shrinkForVision(jpeg));
      }
      return DeviceReading(
        text: best,
        source: 'vision',
        pageCount: pageCount,
        pagesRead: pages.length,
        pageImages: images,
      );
    } finally {
      await pdf.dispose();
    }
  }

  /// One page as a JPEG at about [dpi], longest side at most [maxSide].
  Future<Uint8List?> _renderPage(
    PdfPage page,
    double dpi,
    double maxSide,
    int quality,
  ) async {
    var scale = dpi / 72;
    final longest = math.max(page.width, page.height) * scale;
    if (longest > maxSide) scale *= maxSide / longest;
    final w = (page.width * scale).round();
    final h = (page.height * scale).round();
    final rendered = await page.render(
      width: w,
      height: h,
      fullWidth: w.toDouble(),
      fullHeight: h.toDouble(),
      backgroundColor: Colors.white,
    );
    if (rendered == null) return null;
    try {
      return await compute(
        _encodePixels,
        _Pixels(
          Uint8List.fromList(rendered.pixels),
          rendered.width,
          rendered.height,
          rendered.format == ui.PixelFormat.bgra8888,
          quality,
        ),
      );
    } finally {
      rendered.dispose();
    }
  }

  // --- Photos --------------------------------------------------------------

  Future<DeviceReading> _readImage(
    Uint8List bytes,
    PickedDocument doc,
    bool imagesIfUnread,
  ) async {
    var text = '';
    if (canRecogniseText) {
      text = await _recognise(bytes, existingPath: doc.path);
    }
    if (text.length >= minUsefulText || !imagesIfUnread) {
      return DeviceReading(
        text: text,
        source: 'ocr',
        pageCount: 1,
        pagesRead: 1,
      );
    }
    final Uint8List jpeg;
    try {
      jpeg = await _shrinkForVision(bytes);
    } catch (_) {
      throw const DocumentReadError(
        'This file is not a PDF or an image that can be read.',
      );
    }
    return DeviceReading(
      text: text,
      source: 'vision',
      pageCount: 1,
      pagesRead: 1,
      pageImages: [jpeg],
    );
  }

  // --- Shared --------------------------------------------------------------

  /// ML Kit text recognition on an image. ML Kit reads from a file, so a
  /// rendered page goes to the temporary folder and is deleted straight
  /// after; a photo already on disk is read where it is.
  Future<String> _recognise(Uint8List image, {String? existingPath}) async {
    final recogniser = TextRecognizer(script: TextRecognitionScript.latin);
    File? temp;
    try {
      var path = existingPath;
      if (path == null) {
        final dir = await getTemporaryDirectory();
        temp = File(
          '${dir.path}${Platform.pathSeparator}'
          'ocr_${DateTime.now().microsecondsSinceEpoch}.jpg',
        );
        await temp.writeAsBytes(image, flush: true);
        path = temp.path;
      }
      final result = await recogniser.processImage(
        InputImage.fromFilePath(path),
      );
      return _tidy(result);
    } catch (_) {
      throw const DocumentReadError(
        'Text recognition failed on this phone. Try a clearer photo.',
      );
    } finally {
      await recogniser.close();
      if (temp != null && await temp.exists()) await temp.delete();
    }
  }

  /// Blocks as paragraphs, lines as lines, in ML Kit's reading order.
  static String _tidy(RecognizedText result) => result.blocks
      .map((b) => b.lines.map((l) => l.text.trim()).join('\n'))
      .where((b) => b.isNotEmpty)
      .join('\n\n');

  Future<Uint8List> _shrinkForVision(Uint8List bytes) =>
      compute(_shrink, bytes);

  /// Deletes stray page images from an earlier run that was killed mid-read.
  static Future<void> clearTemporaryFiles() async {
    if (kIsWeb) return;
    try {
      final dir = await getTemporaryDirectory();
      await for (final f in Directory(dir.path).list()) {
        final name = f.uri.pathSegments.last;
        if (f is File && name.startsWith('ocr_') && name.endsWith('.jpg')) {
          await f.delete();
        }
      }
    } catch (_) {
      // Best effort: the OS clears the temporary folder too.
    }
  }
}

class _Pixels {
  const _Pixels(this.data, this.width, this.height, this.bgra, this.quality);
  final Uint8List data;
  final int width;
  final int height;
  final bool bgra;
  final int quality;
}

Uint8List _encodePixels(_Pixels p) {
  final image = img.Image.fromBytes(
    width: p.width,
    height: p.height,
    bytes: p.data.buffer,
    numChannels: 4,
    order: p.bgra ? img.ChannelOrder.bgra : img.ChannelOrder.rgba,
  );
  return img.encodeJpg(image, quality: p.quality);
}

/// Any JPEG/PNG/WEBP -> an upright JPEG under the model's size budget.
Uint8List _shrink(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) throw const FormatException('not an image');
  var image = img.bakeOrientation(decoded);
  var side = DeviceDocumentReader._visionMaxSide;
  var quality = 75;
  while (true) {
    final longest = math.max(image.width, image.height);
    final sized =
        longest > side
            ? img.copyResize(
              image,
              width: image.width >= image.height ? side : null,
              height: image.height > image.width ? side : null,
            )
            : image;
    final jpeg = img.encodeJpg(sized, quality: quality);
    if (jpeg.length <= DeviceDocumentReader._visionMaxBytes || side <= 800) {
      return jpeg;
    }
    image = sized;
    side = (side * 0.8).round();
    quality = math.max(55, quality - 10);
  }
}
