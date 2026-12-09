import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ulink_batterylab/models/ulink_api_models.dart';
import 'package:ulink_batterylab/services/ulink_ble_provisioning_client.dart';
import 'package:ulink_batterylab/services/ulink_flash_workflow.dart';
import 'package:ulink_batterylab/services/ulink_api_repository.dart';
import 'package:ulink_batterylab/services/ulink_unflash_workflow.dart';

void main() {
  test('UNFLASH_UCODE is LF framed and split into 20-byte response writes', () {
    const ucode = 'U20260718220700';
    final command = UlinkFlashProtocol.encodeUnflashUcode(ucode);
    expect(command, '{"cmd":"UNFLASH_UCODE","ucode":"$ucode"}\n');
    final chunks = UlinkBleWriteChunks.split(utf8.encode(command));
    expect(chunks.every((chunk) => chunk.length <= 20), isTrue);
    expect(utf8.decode(chunks.expand((chunk) => chunk).toList()), command);
  });

  test('only an exact selected ucode_cleared ACK completes unflash', () async {
    const ucode = 'U20260718220700';
    final parser = UlinkSettingsParser();
    final event = parser
        .add(
          utf8.encode('{"ok":true,"event":"ucode_cleared","ucode":"$ucode"}\n'),
        )
        .single;
    final gate = UlinkUnflashResponseGate(ucode);
    gate.accept(event);
    await expectLater(gate.wait(const Duration(milliseconds: 1)), completes);

    final mismatch = UlinkUnflashResponseGate(ucode);
    mismatch.accept(const UlinkUcodeClearedEvent('other'));
    await expectLater(
      mismatch.wait(const Duration(milliseconds: 1)),
      throwsA(isA<UlinkSettingsException>()),
    );

    final negative = UlinkUnflashResponseGate(ucode);
    negative.accept(const UlinkUcodeClearedEvent(ucode, ok: false));
    await expectLater(
      negative.wait(const Duration(milliseconds: 1)),
      throwsA(isA<UlinkSettingsException>()),
    );
  });

  test('negative firmware ACK never succeeds', () async {
    final gate = UlinkUnflashResponseGate('Expected');
    gate.accept(const UlinkErrorEvent('NETWORK_BUSY'));
    await expectLater(
      gate.wait(const Duration(milliseconds: 1)),
      throwsA(isA<UlinkSettingsException>()),
    );
  });

  test('BLE gateway rejects unflash operations without a connected client',
      () async {
    final gateway = FlutterUlinkUnflashBleGateway();

    await expectLater(
      gateway.clearUcode('U20260718220700'),
      throwsA(
        isA<UlinkUnflashException>().having(
          (error) => error.message,
          'message',
          'The assigned U-Link is not connected.',
        ),
      ),
    );
    await expectLater(
      gateway.waitForRestart(),
      throwsA(
        isA<UlinkUnflashException>().having(
          (error) => error.message,
          'message',
          'The assigned U-Link is not connected.',
        ),
      ),
    );
  });

  test('assigned scan and post-reset verification names stay exact', () {
    const ucode = 'U20260718220700';
    expect(
      UlinkAdvertisementMatcher.isAssignedName('ULINK-$ucode', ucode),
      isTrue,
    );
    expect(UlinkAdvertisementMatcher.isAssignedName(ucode, ucode), isTrue);
    expect(
      UlinkAdvertisementMatcher.isAssignedName('ULINK-${ucode}x', ucode),
      isFalse,
    );
    expect(UlinkAdvertisementMatcher.isFactoryName('ULINK'), isTrue);
    expect(UlinkAdvertisementMatcher.isFactoryName('ULINK-$ucode'), isFalse);
  });

  test('scan matching falls back to the Bluetooth platform name', () {
    const ucode = 'U20260718220700';

    expect(
      UlinkAdvertisementMatcher.isAssignedDevice(
        advertisedName: '',
        platformName: 'ULINK-$ucode',
        ucode: ucode,
      ),
      isTrue,
    );
    expect(
      UlinkAdvertisementMatcher.isFactoryDevice(
        advertisedName: '',
        platformName: 'ULINK',
      ),
      isTrue,
    );
    expect(
      UlinkAdvertisementMatcher.isAssignedDevice(
        advertisedName: '',
        platformName: 'ULINK-$ucode-OTHER',
        ucode: ucode,
      ),
      isFalse,
    );
  });

  test(
    'unflash API update follows positive ACK and precedes exact ULINK verification',
    () async {
      final log = <String>[];
      final api = _FakeApi(log);
      final result = await UlinkUnflashWorkflow(
        ble: _FakeBle(log),
        api: api,
      ).run(_selection(), onProgress: (_) {});
      expect(result.single.uif, isFalse);
      expect(
        log.indexOf('api-update'),
        greaterThan(log.indexOf('ble-clear')),
      );
      expect(
        log.indexOf('ble-verify-ulink'),
        greaterThan(log.indexOf('api-update')),
      );
      expect(log.where((item) => item == 'ble-clear'), hasLength(1));
    },
  );

  test('verify failure after a positive ACK and PUT still completes', () async {
    final log = <String>[];
    final api = _FakeApi(log);
    final result = await UlinkUnflashWorkflow(
      ble: _FakeBle(log, verifyFails: true),
      api: api,
    ).run(_selection(), onProgress: (_) {});

    expect(result.single.uif, isFalse);
    expect(api.updateCalls, 1);
  });

  test('fresh-login preflight failure prevents all BLE work', () async {
    final log = <String>[];
    await expectLater(
      UlinkUnflashWorkflow(
        ble: _FakeBle(log),
        api: _FakeApi(log, rejectPreflight: true),
      ).run(_selection(), onProgress: (_) {}),
      throwsA(isA<UlinkUnflashException>()),
    );
    expect(log, isNot(contains('ble-ready')));
    expect(log, isNot(contains('ble-find-assigned')));
  });

  test(
    'no positive clear ACK means no server reset and no command retry',
    () async {
      final log = <String>[];
      final ble = _FakeBle(log, clearFails: true);
      await expectLater(
        UlinkUnflashWorkflow(
          ble: ble,
          api: _FakeApi(log),
        ).run(_selection(), onProgress: (_) {}),
        throwsA(isA<UlinkUnflashException>()),
      );
      expect(log, isNot(contains('api-update')));
      expect(log.where((item) => item == 'ble-clear'), hasLength(1));
      expect(log, isNot(contains('ble-verify-ulink')));
    },
  );

  test('PUT HTTP failure still requires reconciliation', () async {
    final log = <String>[];
    await expectLater(
      UlinkUnflashWorkflow(
        ble: _FakeBle(log),
        api: _FakeApi(log, updateHttpFails: true),
      ).run(_selection(), onProgress: (_) {}),
      throwsA(
        isA<UlinkUnflashException>().having(
          (error) => error.needsReconciliation,
          'needsReconciliation',
          isTrue,
        ),
      ),
    );
  });
}

UlinkUnflashSelection _selection() => UlinkUnflashSelection(
  session: ApiSession(
    userId: 'user-1',
    userRole: 'SI',
    userName: 'si',
    accessToken: 'access',
    accessTokenExpiresAtUtc: DateTime.utc(2030),
    refreshToken: 'refresh',
    refreshTokenExpiresAtUtc: DateTime.utc(2030),
    authenticationId: 'fresh-login',
  ),
  company: const ApiCompany(cid: 'company-1', cName: 'Factory One'),
  ulink: const ApiUlink(uid: 'ulink-1', uCode: 'U20260718220700', uif: true),
);

class _FakeBle implements UlinkUnflashBleGateway {
  _FakeBle(this.log, {this.clearFails = false, this.verifyFails = false});
  final List<String> log;
  final bool clearFails;
  final bool verifyFails;
  @override
  Future<void> clearUcode(String ucode) async {
    log.add('ble-clear');
    if (clearFails) throw const UlinkSettingsException('NETWORK_BUSY');
  }

  @override
  Future<void> connectAssigned() async => log.add('ble-connect');
  @override
  Future<void> disconnect() async => log.add('ble-disconnect');
  @override
  Future<void> ensureBluetoothReady() async => log.add('ble-ready');
  @override
  Future<void> findAssigned(String ucode) async => log.add('ble-find-assigned');
  @override
  Future<void> prepare() async => log.add('ble-prepare');
  @override
  Future<void> verifyFactory() async {
    log.add('ble-verify-ulink');
    if (verifyFails) throw const UlinkSettingsException('not advertising');
  }
  @override
  Future<void> waitForRestart() async => log.add('ble-restart');
}

class _FakeApi implements UlinkUnflashApiGateway {
  _FakeApi(
    this.log, {
    this.rejectPreflight = false,
    this.updateHttpFails = false,
  });
  final List<String> log;
  final bool rejectPreflight;
  final bool updateHttpFails;
  int updateCalls = 0;
  @override
  Future<ApiLoginResult> authenticateFreshly({
    required String username,
    required String password,
  }) => throw UnimplementedError();

  @override
  Future<void> verifyPrerequisites(UlinkUnflashSelection selection) async {
    if (rejectPreflight) {
      throw const UlinkUnflashException('fresh login required');
    }
  }

  @override
  Future<List<ApiUlink>> updateCleared(UlinkUnflashSelection selection) async {
    log.add('api-update');
    updateCalls += 1;
    if (updateHttpFails) {
      throw const UlinkUnflashException(
        'The server rejected the reset (HTTP 409): already assigned.',
        needsReconciliation: true,
      );
    }
    return [
      ApiUlink(uid: selection.ulink.uid, uCode: selection.ucode, uif: false),
    ];
  }

  @override
  Future<List<ApiUlink>> retryPendingUpdate(UlinkUnflashSelection selection) =>
      throw UnimplementedError();
}
