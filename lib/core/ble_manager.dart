import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:bluetooth_low_energy/bluetooth_low_energy.dart';
import 'package:permission_handler/permission_handler.dart';

// [2-001] 대전 모드 열거형 (모든 보드게임 공용)
enum GameMode { localPassAndPlay, bleHost, bleGuest }

// [2-002 ~ 2-004] 모든 보드게임에서 공통으로 사용하는 P2P BLE 통신 매니저
class BoardBleManager {
  CentralManager? _central;
  PeripheralManager? _peripheral;

  // AirBoard 공용 서비스 및 특성 UUID
  final UUID serviceUuid = UUID.fromString('0000180d-0000-1000-8000-00805f9b34fb');
  final UUID charUuid = UUID.fromString('00002a37-0000-1000-8000-00805f9b34fb');

  GATTCharacteristic? _hostCharacteristic;
  Central? _connectedCentral;
  Peripheral? _hostPeripheral;
  GATTCharacteristic? _guestCharacteristic;

  StreamSubscription? _scanSub;
  StreamSubscription? _hostWriteSub;
  StreamSubscription? _guestNotifySub;

  final _messageController = StreamController<String>.broadcast();
  Stream<String> get onMessageReceived => _messageController.stream;

  bool isScanning = false;
  bool isAdvertising = false;

  BoardBleManager() {
    if (!kIsWeb) {
      _central = CentralManager();
      _peripheral = PeripheralManager();
    }
  }

  Future<void> requestPermissions() async {
    if (kIsWeb) return;
    await [
      Permission.bluetooth,
      Permission.bluetoothScan,
      Permission.bluetoothAdvertise,
      Permission.bluetoothConnect,
      Permission.location,
    ].request();
  }

  // [2-002] 블루투스 방 만들기 (Host / 선공)
  Future<void> startHost({
    required String roomName,
    required void Function() onGuestJoined,
  }) async {
    if (kIsWeb || _peripheral == null) return;
    await stopDiscoveryAndAdvertising();
    isAdvertising = true;

    _hostCharacteristic = GATTCharacteristic.mutable(
      uuid: charUuid,
      properties: [
        GATTCharacteristicProperty.read,
        GATTCharacteristicProperty.write,
        GATTCharacteristicProperty.notify,
      ],
      permissions: [
        GATTCharacteristicPermission.read,
        GATTCharacteristicPermission.write,
      ],
      descriptors: [],
    );

    final service = GATTService(
      uuid: serviceUuid,
      isPrimary: true,
      includedServices: [],
      characteristics: [_hostCharacteristic!],
    );

    await _peripheral!.removeAllServices();
    await _peripheral!.addService(service);

    await _peripheral!.startAdvertising(
      Advertisement(
        name: roomName,
        serviceUUIDs: [serviceUuid],
      ),
    );

    _hostWriteSub?.cancel();
    _hostWriteSub = _peripheral!.characteristicWriteRequested.listen((args) async {
      await _peripheral!.respondWriteRequest(args.request);
      final msg = utf8.decode(args.request.value);
      if (msg == 'JOIN') {
        _connectedCentral = args.central;
        await _peripheral!.stopAdvertising();
        isAdvertising = false;
        onGuestJoined();
      } else {
        _messageController.add(msg);
      }
    });
  }

  // [2-003] 블루투스 방 찾기 (Guest / 후공)
  Future<void> startScan({
    required String roomPrefix,
    required void Function(DiscoveredEventArgs event) onRoomFound,
  }) async {
    if (kIsWeb || _central == null) return;
    await stopDiscoveryAndAdvertising();
    isScanning = true;

    _scanSub = _central!.discovered.listen((event) {
      final name = event.advertisement.name ?? '';
      if (name.startsWith(roomPrefix) ||
          event.advertisement.serviceUUIDs.contains(serviceUuid)) {
        onRoomFound(event);
      }
    });

    await _central!.startDiscovery(serviceUUIDs: [serviceUuid]);
  }

  // [2-003] 발견된 방에 접속 및 입장 신호("JOIN") 전송
  Future<bool> connectToHost(Peripheral host) async {
    if (_central == null) return false;
    await _central!.stopDiscovery();
    isScanning = false;

    await _central!.connect(host);
    final services = await _central!.discoverGATT(host);
    for (var s in services) {
      if (s.uuid == serviceUuid) {
        for (var c in s.characteristics) {
          if (c.uuid == charUuid) {
            _hostPeripheral = host;
            _guestCharacteristic = c;

            await _central!.setCharacteristicNotifyState(host, c, state: true);

            _guestNotifySub?.cancel();
            _guestNotifySub = _central!.characteristicNotified.listen((args) {
              _messageController.add(utf8.decode(args.value));
            });

            await sendMessage('JOIN', mode: GameMode.bleGuest);
            return true;
          }
        }
      }
    }
    return false;
  }

  // [2-004] 실시간 착수 좌표 및 게임 데이터 양방향 전송
  Future<void> sendMessage(String message, {required GameMode mode}) async {
    if (kIsWeb || mode == GameMode.localPassAndPlay) return;
    final payload = Uint8List.fromList(utf8.encode(message));

    if (mode == GameMode.bleHost &&
        _peripheral != null &&
        _connectedCentral != null &&
        _hostCharacteristic != null) {
      await _peripheral!.notifyCharacteristic(
        _connectedCentral!,
        _hostCharacteristic!,
        value: payload,
      );
    } else if (mode == GameMode.bleGuest &&
        _central != null &&
        _hostPeripheral != null &&
        _guestCharacteristic != null) {
      await _central!.writeCharacteristic(
        _hostPeripheral!,
        _guestCharacteristic!,
        value: payload,
        type: GATTCharacteristicWriteType.withResponse,
      );
    }
  }

  Future<void> stopDiscoveryAndAdvertising() async {
    await _scanSub?.cancel();
    _scanSub = null;
    if (isScanning && _central != null) {
      await _central!.stopDiscovery();
    }
    if (isAdvertising && _peripheral != null) {
      await _peripheral!.stopAdvertising();
    }
    isScanning = false;
    isAdvertising = false;
  }

  Future<void> dispose() async {
    await stopDiscoveryAndAdvertising();
    await _hostWriteSub?.cancel();
    await _guestNotifySub?.cancel();
    await _messageController.close();
  }
}