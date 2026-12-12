import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/core/config/app_config.dart';
import 'package:insureflowai/core/ocr/device_document_reader.dart';
import 'package:insureflowai/core/ocr/document_picker.dart';
import 'package:insureflowai/core/theme/app_theme.dart';
import 'package:insureflowai/features/ocr/data/ocr_repository.dart';
import 'package:insureflowai/features/ocr/presentation/ocr_scan_controller.dart';
import 'package:insureflowai/features/ocr/presentation/ocr_scan_screen.dart';
import 'package:provider/provider.dart';

import '../helpers/fake_api_client.dart';

FakeApiClient _api({bool allowed = true, int maxPages = 3}) => FakeApiClient({
  'GET ${AppConfig.ocrAccess}':
      (_, __) => {
        'allowed': allowed,
        'reason': allowed ? 'plan' : 'plan_not_entitled',
        'message':
            allowed
                ? ''
                : 'Document OCR is included in the Pro and Pro+ plans. '
                    'Upgrade to use it.',
        'max_pages': maxPages,
      },
});

class _Reader implements DocumentReader {
  int? maxPagesAsked;
  bool? imagesAsked;

  @override
  Future<DeviceReading> read(
    PickedDocument doc, {
    String? password,
    int maxPages = 10,
    bool imagesIfUnread = false,
  }) async {
    maxPagesAsked = maxPages;
    imagesAsked = imagesIfUnread;
    return const DeviceReading(
      text: 'POLICY NO 1234\nMH12AB1234',
      source: 'ocr',
      pageCount: 5,
      pagesRead: 3,
    );
  }
}

class _Picker extends DocumentPicker {
  @override
  Future<PickedDocument?> file() async =>
      const PickedDocument(name: 'scan.pdf', path: '/x/scan.pdf', size: 100);
}

void main() {
  test(
    'reads on the phone with the admin page limit; nothing is sent',
    () async {
      final api = _api();
      final reader = _Reader();
      final c = OcrScanController(
        repository: OcrRepository(client: api),
        reader: reader,
        picker: _Picker(),
      );
      await c.load();
      await c.pickFile();
      expect(reader.maxPagesAsked, 3);
      expect(reader.imagesAsked, isFalse);
      expect(c.result!.text, contains('POLICY NO 1234'));
      expect(c.result!.truncated, isTrue);
      // The only call is the access check.
      expect(api.calls.map((call) => '${call.$1} ${call.$2}'), [
        'GET ${AppConfig.ocrAccess}',
      ]);
    },
  );

  Widget host(FakeApiClient api) => Provider<OcrRepository>.value(
    value: OcrRepository(client: api),
    child: MaterialApp(theme: AppTheme.light(), home: const OcrScanScreen()),
  );

  testWidgets('basic plan sees the upgrade card', (tester) async {
    await tester.pumpWidget(host(_api(allowed: false)));
    await tester.pumpAndSettle();
    expect(find.text('OCR is a premium feature'), findsOneWidget);
    expect(find.text('See plans'), findsOneWidget);
    expect(find.text('Scan with camera'), findsNothing);
  });

  testWidgets('allowed: scan buttons and the on-phone promise', (tester) async {
    await tester.pumpWidget(host(_api()));
    await tester.pumpAndSettle();
    expect(find.text('Scan with camera'), findsOneWidget);
    expect(find.text('Choose file'), findsOneWidget);
    expect(find.textContaining('nothing is uploaded'), findsOneWidget);
  });
}
