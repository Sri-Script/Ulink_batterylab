import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ulink_batterylab/features/battery_gateway/presentation/widgets/scanner_status_chip.dart';
import 'package:ulink_batterylab/features/battery_gateway/presentation/widgets/scanner_overlay.dart';
import 'package:ulink_batterylab/providers/connection_controller.dart';
import 'package:ulink_batterylab/screens/programmer_home_screen.dart';
import 'package:ulink_batterylab/screens/scanner_screen.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Widget buildSubject() => ChangeNotifierProvider<ConnectionController>(
    create: (_) => ConnectionController(),
    child: const MaterialApp(home: ScannerScreen()),
  );

  testWidgets('shows Data Matrix gateway actions without QR or barcode modes', (
    tester,
  ) async {
    await tester.pumpWidget(buildSubject());
    await tester.pump();

    expect(find.text('Scan Data Matrix'), findsOneWidget);
    expect(find.text('Connect via Bluetooth'), findsOneWidget);
    expect(find.text('Discover via Wi-Fi instead'), findsOneWidget);
    expect(find.text('Restart scanner'), findsOneWidget);
    expect(find.text('Program a Device'), findsOneWidget);
    expect(find.text('View Live Data'), findsOneWidget);
    expect(
      find.textContaining('For small Data Matrix codes, hold the phone steady'),
      findsOneWidget,
    );
    expect(find.text('Scan QR Code'), findsNothing);
    expect(find.text('Scan Barcode'), findsNothing);
  });

  testWidgets('Program a Device keeps the existing programmer route', (
    tester,
  ) async {
    await tester.pumpWidget(buildSubject());
    await tester.pump();

    final program = find.text('Program a Device');
    await tester.ensureVisible(program);
    await tester.tap(program);
    await tester.pumpAndSettle();

    expect(find.byType(ProgrammerHomeScreen), findsOneWidget);
  });

  testWidgets(
    'Bluetooth action opens the established programmer discovery route',
    (tester) async {
      await tester.pumpWidget(buildSubject());
      await tester.pump();

      final bluetooth = find.text('Connect via Bluetooth');
      await tester.ensureVisible(bluetooth);
      await tester.tap(bluetooth);
      await tester.pumpAndSettle();

      expect(find.byType(ProgrammerHomeScreen), findsOneWidget);
    },
  );

  testWidgets('scanner status communicates permission and camera errors', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Column(
          children: [
            ScannerStatusChip(
              status: GatewayScannerStatus.permissionDenied,
              message: 'Camera permission is denied. Allow access and retry.',
            ),
            ScannerStatusChip(
              status: GatewayScannerStatus.cameraUnavailable,
              message: 'Camera is unavailable. Check access and retry.',
            ),
          ],
        ),
      ),
    );

    expect(find.textContaining('Camera permission is denied'), findsOneWidget);
    expect(find.textContaining('Camera is unavailable'), findsOneWidget);
    expect(find.byIcon(Icons.block_outlined), findsOneWidget);
    expect(find.byIcon(Icons.no_photography_outlined), findsOneWidget);
  });

  testWidgets('focus state and indicator are accessible', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Column(
          children: [
            ScannerStatusChip(
              status: GatewayScannerStatus.focusing,
              message: 'Focusing…',
            ),
            Expanded(
              child: Stack(
                children: [
                  ScannerFocusIndicator(point: Offset(.5, .5), visible: true),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    expect(find.text('Focusing…'), findsOneWidget);
    expect(find.bySemanticsLabel('Focus point'), findsOneWidget);
  });
}
