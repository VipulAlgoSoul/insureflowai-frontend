import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insureflowai/features/home/domain/dashboard_tool.dart';

/// The tool tiles render illustrations split out of the Django side's
/// `mobile_tool_icons.svg` sprite. A typo in [DashboardTool.asset] or a missing
/// file would only surface as an empty tile at runtime, so assert here that
/// every catalog entry resolves to a file `flutter_svg` can actually parse.
void main() {
  final allTools = [...DashboardTools.primary, ...DashboardTools.secondary];

  test('every tool declares a distinct sprite asset', () {
    final assets = allTools.map((t) => t.asset).toList();
    expect(assets, everyElement(isNotEmpty));
    expect(
      assets.toSet().length,
      assets.length,
      reason: 'two tools point at the same illustration',
    );
  });

  test('every tool asset exists on disk and is declared in pubspec', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('assets/icons/'));

    for (final tool in allTools) {
      expect(
        File(tool.assetPath).existsSync(),
        isTrue,
        reason: 'missing ${tool.assetPath} for tool "${tool.id}"',
      );
    }
  });

  test('the feature illustrations exist', () {
    for (final name in const [
      'feature-inspections',
      'feature-whatsapp',
      'feature-news',
      'hero-advisor',
    ]) {
      expect(
        File('assets/icons/$name.svg').existsSync(),
        isTrue,
        reason: 'missing assets/icons/$name.svg',
      );
    }
  });

  test('flutter_svg parses every tool illustration', () async {
    for (final tool in allTools) {
      final raw = File(tool.assetPath).readAsStringSync();
      // Throws on malformed markup or unsupported constructs.
      final picture = await vg.loadPicture(SvgStringLoader(raw), null);
      addTearDown(picture.picture.dispose);
      expect(picture.size.width, greaterThan(0), reason: tool.assetPath);
      expect(picture.size.height, greaterThan(0), reason: tool.assetPath);
    }
  });

  testWidgets('a tool illustration renders without error', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SvgPicture.asset(
            DashboardTools.primary.first.assetPath,
            width: 43,
            height: 43,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(SvgPicture), findsOneWidget);
  });
}
