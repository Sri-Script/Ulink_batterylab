import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ulink_batterylab/features/battery_gateway/presentation/scan_result_screen.dart';
import 'package:ulink_batterylab/features/battery_gateway/presentation/widgets/scanned_ucode_card.dart';

void main() {
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') return null;
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  testWidgets('shows decoded content and generated Data Matrix details', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: ScanResultScreen(content: 'BATTERY-123')),
    );

    expect(find.text('Content'), findsOneWidget);
    expect(find.text('Data Matrix content'), findsOneWidget);
    expect(find.text('UCode'), findsOneWidget);
    expect(find.text('BATTERY-123'), findsWidgets);
    expect(find.text('11 characters'), findsOneWidget);
    expect(find.text('Format: Data Matrix'), findsOneWidget);
    expect(
      find.text(
        'A 2D matrix barcode used to encode device information in a compact area.',
      ),
      findsOneWidget,
    );
    expect(find.text('Decoded data'), findsOneWidget);
    expect(find.text('Decoded UTF-8 bytes'), findsOneWidget);
    expect(find.text('Generated from scanned content'), findsOneWidget);
    expect(find.text('Connect via Bluetooth'), findsNothing);
  });

  testWidgets('copy action is exposed by the selectable content card', (
    tester,
  ) async {
    var copied = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: ScannedUcodeCard(
          content: 'BATTERY-123',
          contentLabel: 'UCode',
          onCopy: () => copied++,
        ),
      ),
    );

    await tester.tap(find.byTooltip('Copy scanned content'));

    expect(copied, 1);
    expect(find.byType(SelectionArea), findsOneWidget);
  });

  testWidgets('copies scanned content from the Content screen', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: ScanResultScreen(content: 'U20261201174200999')),
    );

    await tester.tap(find.byTooltip('Copy scanned content'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Content copied to clipboard.'), findsOneWidget);
  });

  testWidgets('non-UCode Data Matrix text remains displayable content', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: ScanResultScreen(content: 'inspection: pass')),
    );

    expect(find.text('Scanned content'), findsOneWidget);
    expect(find.text('inspection: pass'), findsWidgets);
    expect(find.text('UCode'), findsNothing);
  });

  testWidgets('Scan Again returns the explicit scanner restart result', (
    tester,
  ) async {
    ScanResultExit? exit;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => FilledButton(
            onPressed: () async {
              exit = await Navigator.of(context).push<ScanResultExit>(
                MaterialPageRoute<ScanResultExit>(
                  builder: (_) => ScanResultScreen(content: 'BATTERY-123'),
                ),
              );
            },
            child: const Text('Open result'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open result'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final scanAgain = find.text('Scan Again');
    await tester.ensureVisible(scanAgain);
    await tester.tap(scanAgain);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(exit, ScanResultExit.scanAgain);
    expect(find.text('Open result'), findsOneWidget);
  });
}
