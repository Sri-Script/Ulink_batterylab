import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ulink_batterylab/models/ulink_api_models.dart';
import 'package:ulink_batterylab/services/api_session_store.dart';
import 'package:ulink_batterylab/services/ulink_api_repository.dart';

void main() {
  group('provisioning PUT contract', () {
    for (final flow in <_UlinkFlow>[
      const _UlinkFlow(
        name: 'Flash',
        flashed: true,
        appType: UlinkAppType.demo,
      ),
      const _UlinkFlow(
        name: 'Attach',
        flashed: true,
        appType: UlinkAppType.demo,
      ),
      const _UlinkFlow(
        name: 'Live flash',
        flashed: true,
        appType: UlinkAppType.live,
      ),
      const _UlinkFlow(name: 'Unflash', flashed: false),
      const _UlinkFlow(name: 'Detach', flashed: false),
    ]) {
      test('${flow.name} dispatches the documented U-Link PUT', () async {
        final requests = <http.Request>[];
        final store = MemoryApiSessionStore()
          ..value = _session(authenticationId: flow.flashed ? null : 'fresh');
        final repository = UlinkApiRepository(
          sessionStore: store,
          client: MockClient((request) async {
            requests.add(request);
            if (request.method == 'PUT') {
              return http.Response('{"Result":1,"Message":"ok"}', 200);
            }
            if (request.url.path.endsWith('/Login')) {
              return http.Response(_loginResponse(), 200);
            }
            return http.Response(
              '{"Result":1,"Ulinks":[{"UID":11,"UCode":"U-11","UIF":${flow.flashed ? 1 : 0}}]}',
              200,
            );
          }),
          now: () => DateTime.utc(2029),
        );
        if (!flow.flashed) {
          // An actual password Login, not Refresh, supplies the fresh-login
          // evidence required for a destructive update.
          await repository.login(username: 'si', password: 'not logged');
          requests.clear();
        }

        await repository.updateUlinkProvisioning(
          companyId: '4',
          ulinkId: '11',
          flashed: flow.flashed,
          appType: flow.appType,
          requireFreshAuthentication: !flow.flashed,
        );

        final put = requests.singleWhere((request) => request.method == 'PUT');
        expect(put.url.path, '/api/v1/ulinks/UpdateUlinkProvisioning');
        expect(put.headers['accept'], 'application/json');
        expect(put.headers['content-type'], 'application/json');
        expect(put.headers['authorization'], 'Bearer access-token');
        expect(put.headers['idempotency-key'], matches(_uuid));
        expect(jsonDecode(put.body), <String, dynamic>{
          'UserId': 7,
          'CompanyID': 4,
          'UlinkID': 11,
          'IsFlashed': flow.flashed ? 1 : 0,
          'AppType': flow.flashed ? flow.appType!.apiValue : '',
        });
      });
    }

    test(
      'device provisioning dispatches its documented PUT then reloads devices',
      () async {
        final requests = <http.Request>[];
        final repository = UlinkApiRepository(
          client: MockClient((request) async {
            requests.add(request);
            if (request.method == 'PUT') {
              return http.Response('{"Result":1}', 200);
            }
            return http.Response(
              '{"Result":1,"Devices":[{"DID":22,"DCode":"D-22"}]}',
              200,
            );
          }),
          sessionStore: MemoryApiSessionStore()..value = _session(role: 'CA'),
          now: () => DateTime.utc(2029),
        );

        final devices = await repository.updateDeviceProvisioning(
          companyId: '4',
          ulinkId: '11',
          deviceId: '22',
          flashed: true,
        );

        expect(devices.single.did, '22');
        final put = requests.singleWhere((request) => request.method == 'PUT');
        expect(put.url.path, '/api/v1/devices/UpdateDeviceProvisioning');
        expect(jsonDecode(put.body), <String, dynamic>{
          'UserId': 7,
          'UlinkID': 11,
          'DeviceID': 22,
          'IsFlashed': 1,
        });
      },
    );
  });

  test(
    'a 401 refreshes once and retries the same provisioning operation',
    () async {
      final store = MemoryApiSessionStore()..value = _session();
      final keys = <String?>[];
      final bodies = <Map<String, dynamic>>[];
      var puts = 0;
      final repository = UlinkApiRepository(
        sessionStore: store,
        client: MockClient((request) async {
          if (request.method == 'PUT') {
            puts += 1;
            keys.add(request.headers['idempotency-key']);
            bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
            return http.Response(
              '{"Result":${puts == 1 ? 0 : 1},"Message":"expired"}',
              puts == 1 ? 401 : 200,
            );
          }
          if (request.url.path.endsWith('/Refresh')) {
            return http.Response(_refreshResponse(), 200);
          }
          return http.Response('{"Result":1,"Ulinks":[]}', 200);
        }),
        now: () => DateTime.utc(2029),
      );

      await repository.updateUlinkProvisioning(
        companyId: '4',
        ulinkId: '11',
        flashed: true,
        appType: UlinkAppType.demo,
      );

      expect(puts, 2);
      expect(keys[1], keys[0]);
      expect(bodies[1], bodies[0]);
    },
  );

  test(
    'an unknown response is retried only by explicit recovery with its same key',
    () async {
      final store = MemoryApiSessionStore()..value = _session();
      final keys = <String?>[];
      final bodies = <Map<String, dynamic>>[];
      var puts = 0;
      final repository = UlinkApiRepository(
        sessionStore: store,
        client: MockClient((request) async {
          if (request.method == 'PUT') {
            puts += 1;
            keys.add(request.headers['idempotency-key']);
            bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
            if (puts == 1) throw http.ClientException('connection lost');
            return http.Response('{"Result":1}', 200);
          }
          return http.Response('{"Result":1,"Ulinks":[]}', 200);
        }),
        now: () => DateTime.utc(2029),
      );

      await expectLater(
        repository.updateUlinkProvisioning(
          companyId: '4',
          ulinkId: '11',
          flashed: true,
          appType: UlinkAppType.demo,
        ),
        throwsA(isA<UlinkApiException>()),
      );
      expect(await repository.retryPendingProvisioning(), isTrue);
      expect(keys, hasLength(2));
      expect(keys[1], keys[0]);
      expect(bodies[1], bodies[0]);
    },
  );

  test('a 403 does not attempt token refresh', () async {
    var refreshes = 0;
    final repository = _repository((request) async {
      if (request.url.path.endsWith('/Refresh')) refreshes += 1;
      return http.Response('{"Result":0,"Message":"forbidden"}', 403);
    });

    await expectLater(
      repository.updateUlinkProvisioning(
        companyId: '4',
        ulinkId: '11',
        flashed: true,
        appType: UlinkAppType.demo,
      ),
      throwsA(
        isA<UlinkApiException>()
            .having((error) => error.statusCode, 'statusCode', 403)
            .having((error) => error.message, 'message', 'forbidden'),
      ),
    );
    expect(refreshes, 0);
  });

  test('missing fresh password login prevents unflash dispatch', () async {
    var calls = 0;
    final repository = UlinkApiRepository(
      sessionStore: MemoryApiSessionStore()
        ..value = _session(authenticationId: 'old-login'),
      client: MockClient((_) async {
        calls += 1;
        return http.Response('{"Result":1}', 200);
      }),
      now: () => DateTime.utc(2029),
    );

    await expectLater(
      repository.updateUlinkProvisioning(
        companyId: '4',
        ulinkId: '11',
        flashed: false,
      ),
      throwsA(
        isA<UlinkApiException>().having(
          (error) => error.message,
          'message',
          'A successful password sign-in from the last five minutes is required.',
        ),
      ),
    );
    expect(calls, 0);
  });

  test('non-numeric IDs prevent a malformed PUT from being sent', () async {
    var calls = 0;
    final repository = _repository((_) async {
      calls += 1;
      return http.Response('{"Result":1}', 200);
    });

    await expectLater(
      repository.updateUlinkProvisioning(
        companyId: 'company-4',
        ulinkId: '11',
        flashed: true,
        appType: UlinkAppType.demo,
      ),
      throwsA(isA<StateError>()),
    );
    expect(calls, 0);
  });
}

class _UlinkFlow {
  const _UlinkFlow({
    required this.name,
    required this.flashed,
    this.appType,
  });
  final String name;
  final bool flashed;
  final UlinkAppType? appType;
}

final _uuid = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
);

ApiSession _session({String? authenticationId, String role = 'SI'}) =>
    ApiSession(
      userId: '7',
      userRole: role,
      userName: 'si',
      accessToken: 'access-token',
      accessTokenExpiresAtUtc: DateTime.utc(2030),
      refreshToken: 'refresh-token',
      refreshTokenExpiresAtUtc: DateTime.utc(2030),
      authenticationId: authenticationId,
    );

UlinkApiRepository _repository(
  Future<http.Response> Function(http.Request request) callback,
) => UlinkApiRepository(
  client: MockClient(callback),
  sessionStore: MemoryApiSessionStore()..value = _session(),
  now: () => DateTime.utc(2029),
);

String _loginResponse() => jsonEncode(<String, dynamic>{
  'Result': 1,
  'UserId': 7,
  'UserRole': 'SI',
  'UserName': 'si',
  'Tokens': <String, dynamic>{
    'AccessToken': 'access-token',
    'RefreshToken': 'refresh-token',
    'AccessTokenExpiresAtUtc': '2030-01-01T00:00:00Z',
    'RefreshTokenExpiresAtUtc': '2030-01-02T00:00:00Z',
  },
});

String _refreshResponse() => jsonEncode(<String, dynamic>{
  'Result': 1,
  'Tokens': <String, dynamic>{
    'AccessToken': 'refreshed-access-token',
    'RefreshToken': 'refreshed-refresh-token',
    'AccessTokenExpiresAtUtc': '2030-01-01T00:00:00Z',
    'RefreshTokenExpiresAtUtc': '2030-01-02T00:00:00Z',
  },
});
