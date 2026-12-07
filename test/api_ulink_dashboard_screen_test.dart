import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ulink_batterylab/features/ulink_dashboard/presentation/widgets/dashboard_widgets.dart';
import 'package:ulink_batterylab/models/ulink_api_models.dart';
import 'package:ulink_batterylab/screens/api_ulink_dashboard_screen.dart';
import 'package:ulink_batterylab/services/api_session_store.dart';
import 'package:ulink_batterylab/services/ulink_api_repository.dart';
import 'package:ulink_batterylab/services/ulink_flash_workflow.dart';

void main() {
  testWidgets(
    'keeps the existing device-detail unflash action available only for flashed records',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ApiDevicesScreen(
            company: const ApiCompany(cid: 'company-1', cName: 'Alpha'),
            ulink: const ApiUlink(
              uid: 'assigned-1',
              uCode: 'U-ASSIGNED-1',
              uif: true,
            ),
            session: _login().session,
            repository: _repository(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('unflash-ulink')), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          home: ApiDevicesScreen(
            company: const ApiCompany(cid: 'company-1', cName: 'Alpha'),
            ulink: const ApiUlink(
              uid: 'stock-1',
              uCode: 'U-STOCK-1',
              uif: false,
            ),
            session: _login().session,
            repository: _repository(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('unflash-ulink')), findsNothing);
    },
  );

  testWidgets(
    'unflash status remains safe under a plain MaterialApp theme',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ApiDevicesScreen(
            company: const ApiCompany(cid: 'company-1', cName: 'Alpha'),
            ulink: const ApiUlink(
              uid: 'assigned-1',
              uCode: 'U-ASSIGNED-1',
              uif: true,
            ),
            session: _login().session,
            repository: _repository(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('unflash-ulink')));
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('Preparing Unflash'), findsOneWidget);
      expect(find.text('Confirm API password'), findsOneWidget);
    },
  );

  testWidgets('uses bottom navigation and preserves provision tab state', (
    tester,
  ) async {
    await _pumpDashboard(tester);
    expect(find.text('Home'), findsOneWidget);
    await _openProvision(tester);
    await _chooseCompany(tester);
    expect(find.text('Alpha Industries'), findsWidgets);

    await tester.tap(find.text('Home'));
    await tester.pump();
    await _openProvision(tester);
    expect(find.text('Alpha Industries'), findsWidgets);
  });

  testWidgets(
    'dashboard uses Ulink branding while the factory protocol stays ULINK',
    (tester) async {
      await _pumpDashboard(tester);
      expect(find.text('Ulink Dashboard'), findsOneWidget);
      await _openProvision(tester);
      expect(
        find.text('Factory device must advertise as ULINK.'),
        findsOneWidget,
      );
      expect(find.text('Provision a Ulink'), findsOneWidget);
    },
  );

  testWidgets('provision steps lock and flash CTA follows selection state', (
    tester,
  ) async {
    await _pumpDashboard(tester);
    await _openProvision(tester);
    expect(
      tester
          .widget<PickerField>(
            find.byKey(const Key('provision-stock-picker')).first,
          )
          .enabled,
      isFalse,
    );
    expect(
      tester
          .widget<PrimaryActionButton>(
            find.byKey(const Key('flash-new-ulink')).first,
          )
          .onPressed,
      isNull,
    );
  });

  testWidgets(
    'normal Provision picker shows only unflashed Ulinks assigned to the selected Company',
    (tester) async {
      await _pumpDashboard(tester);
      await _openProvision(tester);
      await _chooseCompany(tester);
      await tester.tap(find.byKey(const Key('provision-stock-picker')).last);
      await tester.pumpAndSettle();

      expect(find.text('U-NOT-FLASHED'), findsAtLeastNWidgets(1));
      expect(find.text('U-STOCK-1'), findsNothing);
      expect(find.text('U-ASSIGNED-1'), findsNothing);
    },
  );

  testWidgets('Attach More Ulinks is disabled until a Company is selected', (
    tester,
  ) async {
    await _pumpDashboard(tester);
    await _openManagement(tester);
    expect(find.text('Select a company to attach a Ulink.'), findsOneWidget);
    expect(find.bySemanticsLabel('Attach more Ulinks'), findsOneWidget);

    await tester.tap(find.byKey(const Key('attach-more-ulinks')));
    await tester.pumpAndSettle();
    expect(find.text('Select a Ulink to attach'), findsNothing);
  });

  testWidgets(
    'Company management keeps assigned Ulinks and opens stock picker',
    (tester) async {
      await _pumpDashboard(tester);
      await _openManagement(tester);
      await tester.tap(find.byKey(const Key('management-company-picker')).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alpha Industries').last);
      await tester.pumpAndSettle();

      expect(find.textContaining('Assigned Ulinks'), findsOneWidget);
      expect(find.text('Ulinks In Stock'), findsNothing);
      expect(find.text('U-ASSIGNED-1'), findsOneWidget);
      expect(find.text('U-NOT-FLASHED'), findsOneWidget);
      expect(find.text('U-STOCK-1'), findsNothing);
      expect(find.byKey(const Key('detach-ulink-assigned-1')), findsOneWidget);
      expect(find.byKey(const Key('detach-ulink-assigned-2')), findsNothing);
      expect(find.byKey(const Key('attach-flash-stock-1')), findsNothing);
      expect(
        find.bySemanticsLabel('Attach more Ulinks to Alpha Industries'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('attach-more-ulinks')));
      await tester.pumpAndSettle();
      expect(find.text('Select a Ulink to attach'), findsOneWidget);
      expect(find.text('U-STOCK-1'), findsOneWidget);
      expect(find.widgetWithText(ListTile, 'U-NOT-FLASHED'), findsNothing);
      expect(find.widgetWithText(ListTile, 'U-ASSIGNED-1'), findsNothing);
    },
  );

  testWidgets('detach confirmation contains the selected Ucode and Company', (
    tester,
  ) async {
    await _pumpDashboard(tester);
    await _openManagement(tester);
    await tester.tap(find.byKey(const Key('management-company-picker')).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alpha Industries').last);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('detach-ulink-assigned-1')));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Are you sure you want to detach Ulink U-ASSIGNED-1 from Alpha Industries? It will be unflashed and returned to Ulink stock.',
      ),
      findsOneWidget,
    );
    expect(find.text('Detach'), findsOneWidget);
  });

  testWidgets(
    'Attach More Ulinks prefills Provision without starting Flash work',
    (tester) async {
      final requests = _RequestCounter();
      var flashWorkflowBuilds = 0;
      await _pumpDashboard(
        tester,
        repository: _repository(requests: requests),
        flashWorkflowBuilder: () {
          flashWorkflowBuilds++;
          throw StateError(
            'Flash workflow must not start before Flash is confirmed.',
          );
        },
      );
      await _openManagement(tester);
      await tester.tap(find.byKey(const Key('management-company-picker')).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alpha Industries').last);
      await tester.pumpAndSettle();
      expect(requests.getUlinks, 1);

      await tester.tap(find.byKey(const Key('attach-more-ulinks')));
      await tester.pumpAndSettle();
      expect(requests.getUlinks, 1);
      expect(requests.writes, 0);
      expect(flashWorkflowBuilds, 0);

      await tester.tap(find.text('U-STOCK-1'));
      await tester.pumpAndSettle();
      expect(find.text('Provision a Ulink'), findsOneWidget);
      expect(find.text('U-STOCK-1'), findsWidgets);
      expect(
        tester
            .widget<PickerField>(
              find.byKey(const Key('provision-company-picker')).first,
            )
            .value,
        'Alpha Industries',
      );
      expect(
        tester
            .widget<PickerField>(
              find.byKey(const Key('provision-stock-picker')).first,
            )
            .value,
        'U-STOCK-1',
      );
      final appTypeOptions = tester
          .widgetList<SelectableOptionCard>(
            find.byType(SelectableOptionCard, skipOffstage: false),
          )
          .toList();
      expect(
        appTypeOptions.singleWhere((option) => option.title == 'Demo').selected,
        isFalse,
      );
      expect(
        appTypeOptions.singleWhere((option) => option.title == 'Live').selected,
        isFalse,
      );
      expect(
        tester
            .widget<PrimaryActionButton>(
              find.byKey(const Key('flash-new-ulink')).first,
            )
            .onPressed,
        isNull,
      );
      expect(requests.getUlinks, 1);
      expect(requests.writes, 0);
      expect(flashWorkflowBuilds, 0);
    },
  );

  testWidgets('dashboard avoids overflow on a narrow large-text layout', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.35)),
        child: MaterialApp(
          home: ApiSiDashboardScreen(
            login: _login(),
            repository: _repository(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _openManagement(tester);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _pumpDashboard(
  WidgetTester tester, {
  UlinkApiRepository? repository,
  UlinkFlashWorkflow Function()? flashWorkflowBuilder,
}) => tester.pumpWidget(
  MaterialApp(
    home: ApiSiDashboardScreen(
      login: _login(),
      repository: repository ?? _repository(),
      flashWorkflowBuilder: flashWorkflowBuilder,
    ),
  ),
);

Future<void> _openProvision(WidgetTester tester) async {
  final navigationBar = tester.getRect(find.byType(NavigationBar));
  await tester.tapAt(Offset(navigationBar.center.dx, navigationBar.center.dy));
  await tester.pumpAndSettle();
  expect(find.text('Provision a Ulink'), findsOneWidget);
}

Future<void> _openManagement(WidgetTester tester) async {
  final navigationBar = tester.getRect(find.byType(NavigationBar));
  await tester.tapAt(
    Offset(
      navigationBar.left + navigationBar.width * 5 / 6,
      navigationBar.center.dy,
    ),
  );
  await tester.pumpAndSettle();
  expect(find.text('Company Ulink Management'), findsOneWidget);
}

Future<void> _chooseCompany(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('provision-company-picker')).last);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Alpha Industries').last);
  await tester.pumpAndSettle();
}

UlinkApiRepository _repository({_RequestCounter? requests}) {
  final session = _login().session;
  return UlinkApiRepository(
    sessionStore: MemoryApiSessionStore()..value = session,
    client: MockClient((request) async {
      if (request.url.path.endsWith('/GetUlinks')) requests?.getUlinks++;
      if (!request.url.path.endsWith('/GetUlinks') &&
          !request.url.path.endsWith('/GetDevices')) {
        requests?.writes++;
      }
      if (request.url.path.endsWith('/GetUlinks')) {
        return http.Response('''{"Result":1,"Ulinks":[
            {"UID":"assigned-1","UCode":"U-ASSIGNED-1","UIF":true},
            {"UID":"assigned-2","UCode":"U-NOT-FLASHED","UIF":false},
            {"UID":"assigned-duplicate","UCode":"U-NOT-FLASHED","UIF":false}
          ]}''', 200);
      }
      if (request.url.path.endsWith('/GetDevices')) {
        return http.Response('{"Result":1,"Devices":[]}', 200);
      }
      return http.Response('{"Result":1}', 200);
    }),
  );
}

class _RequestCounter {
  var getUlinks = 0;
  var writes = 0;
}

ApiLoginResult _login() => ApiLoginResult(
  session: ApiSession(
    userId: 'user-1',
    userRole: 'SI',
    userName: 'integrator',
    accessToken: 'access',
    accessTokenExpiresAtUtc: DateTime.utc(2030),
    refreshToken: 'refresh',
    refreshTokenExpiresAtUtc: DateTime.utc(2030),
  ),
  companies: const [
    ApiCompany(
      cid: 'company-1',
      cName: 'Alpha Industries',
      cia: true,
      uCount: 2,
    ),
    ApiCompany(cid: 'company-2', cName: 'Beta Works', cia: false, uCount: 1),
  ],
  ulinks: const [ApiUlink(uid: 'assigned-1', uCode: 'U-ASSIGNED-1', uif: true)],
  ulinksInStock: const [
    ApiUlink(uid: 'stock-1', uCode: 'U-STOCK-1', uif: false),
    ApiUlink(uid: 'stock-duplicate', uCode: 'U-STOCK-1', uif: false),
    ApiUlink(uid: 'stock-2', uCode: 'U-STOCK-2', uif: false),
  ],
);
