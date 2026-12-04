import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:bluetooth_low_energy/bluetooth_low_energy.dart';
import '../../core/ad_banner_widget.dart';
import '../../core/ble_manager.dart';
import 'mahjong_game_screen.dart';

// [7-001] 2인 오프라인 마작 대전 모드 선택 및 BLE 매칭 로비 화면
class MahjongLobbyScreen extends StatefulWidget {
  const MahjongLobbyScreen({super.key});

  @override
  State<MahjongLobbyScreen> createState() => _MahjongLobbyScreenState();
}

class _MahjongLobbyScreenState extends State<MahjongLobbyScreen> {
  final BoardBleManager _bleManager = BoardBleManager();
  String _statusText = '오프라인 2인 마작 대전 모드를 선택하세요.';
  final List<DiscoveredEventArgs> _discoveredDevices = [];

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) {
      _bleManager.requestPermissions();
    } else {
      _statusText = '웹 브라우저 테스트 모드입니다.\n[폰 1대로 번갈아 두기]로 게임을 테스트하세요.';
    }
  }

  // [2-002] 블루투스 방 만들기 (Host / 동가 東 선공)
  Future<void> _onHostPressed() async {
    if (kIsWeb) {
      setState(() => _statusText = '블루투스 기능은 실제 스마트폰(Android/iOS)에서만 작동합니다.');
      return;
    }

    setState(() {
      _discoveredDevices.clear();
      _statusText = '방 생성 중... 상대방이 [방 찾기]로 접속하기를 기다립니다.';
    });

    await _bleManager.startHost(
      roomName: 'Mahjong_Host',
      onGuestJoined: () {
        if (!mounted) return;
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => MahjongGameScreen(
              mode: GameMode.bleHost,
              bleManager: _bleManager,
            ),
          ),
        );
      },
    );
  }

  // [2-003] 블루투스 방 찾기 (Guest / 남가 南 후공)
  Future<void> _onScanPressed() async {
    if (kIsWeb) {
      setState(() => _statusText = '블루투스 기능은 실제 스마트폰(Android/iOS)에서만 작동합니다.');
      return;
    }

    setState(() {
      _discoveredDevices.clear();
      _statusText = '주변 마작 방을 찾는 중...';
    });

    await _bleManager.startScan(
      roomPrefix: 'Mahjong',
      onRoomFound: (event) {
        if (!_discoveredDevices.any((e) => e.peripheral.uuid == event.peripheral.uuid)) {
          setState(() => _discoveredDevices.add(event));
        }
      },
    );
  }

  // [2-003] 발견된 방에 접속
  Future<void> _onJoinRoom(Peripheral host) async {
    setState(() => _statusText = '방에 연결하는 중...');
    final connected = await _bleManager.connectToHost(host);
    if (connected && mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => MahjongGameScreen(
            mode: GameMode.bleGuest,
            bleManager: _bleManager,
          ),
        ),
      );
    } else if (mounted) {
      setState(() => _statusText = '방 연결에 실패했습니다. 다시 시도해 주세요.');
    }
  }

  @override
  void dispose() {
    _bleManager.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5E6C8),
      appBar: AppBar(
        title: const Text('마작 (2인 마작) 대전 선택', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFFD2A679),
      ),
      bottomNavigationBar: const SafeBannerAdWidget(),
      body: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF8D5B2C)),
              ),
              child: Text(
                _statusText,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 24),
            // [2-001] 로컬 2인 대전 (Pass & Play)
            ElevatedButton.icon(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const MahjongGameScreen(mode: GameMode.localPassAndPlay),
                  ),
                );
              },
              icon: const Icon(Icons.phone_android),
              label: const Text('폰 1대로 번갈아 두기 (로컬 2인 대전)', style: TextStyle(fontSize: 16)),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                backgroundColor: const Color(0xFF2E7D32),
                foregroundColor: Colors.white,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _onHostPressed,
                    icon: const Icon(Icons.bluetooth_audio),
                    label: const Text('블루투스 방 만들기\n(동가 東 / 선공)', textAlign: TextAlign.center),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      backgroundColor: const Color(0xFF1B5E20),
                      foregroundColor: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _onScanPressed,
                    icon: const Icon(Icons.bluetooth_searching),
                    label: const Text('블루투스 방 찾기\n(남가 南 / 후공)', textAlign: TextAlign.center),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      backgroundColor: const Color(0xFF388E3C),
                      foregroundColor: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            if (_discoveredDevices.isNotEmpty) ...[
              const Text('발견된 마작 대국 방:', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Expanded(
                child: ListView.builder(
                  itemCount: _discoveredDevices.length,
                  itemBuilder: (context, index) {
                    final device = _discoveredDevices[index];
                    return Card(
                      child: ListTile(
                        leading: const Icon(Icons.view_module, color: Color(0xFF1B5E20)),
                        title: Text(device.advertisement.name ?? '마작 대국방'),
                        subtitle: Text(device.peripheral.uuid.toString()),
                        trailing: ElevatedButton(
                          onPressed: () => _onJoinRoom(device.peripheral),
                          child: const Text('입장'),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}