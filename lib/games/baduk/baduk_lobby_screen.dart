import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:bluetooth_low_energy/bluetooth_low_energy.dart';
import '../../core/ad_banner_widget.dart';
import '../../core/ble_manager.dart';
import 'baduk_game_screen.dart';

// [6-001] 바둑 판 크기(19/13/9줄) 및 대전 모드 선택 로비 화면
class BadukLobbyScreen extends StatefulWidget {
  const BadukLobbyScreen({super.key});

  @override
  State<BadukLobbyScreen> createState() => _BadukLobbyScreenState();
}

class _BadukLobbyScreenState extends State<BadukLobbyScreen> {
  final BoardBleManager _bleManager = BoardBleManager();
  int _selectedSize = 19; // 기본값: 19줄 정통 바둑판
  String _statusText = '바둑판 크기와 오프라인 대전 모드를 선택하세요.';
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

  // [2-002] 블루투스 방 만들기 (Host / 흑돌 선공)
  Future<void> _onHostPressed() async {
    if (kIsWeb) {
      setState(() => _statusText = '블루투스 기능은 실제 스마트폰(Android/iOS)에서만 작동합니다.');
      return;
    }

    setState(() {
      _discoveredDevices.clear();
      _statusText = '$_selectedSize줄 방 생성 중... 상대방이 [방 찾기]로 접속하기를 기다립니다.';
    });

    await _bleManager.startHost(
      roomName: 'Baduk_${_selectedSize}_Host',
      onGuestJoined: () {
        if (!mounted) return;
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => BadukGameScreen(
              mode: GameMode.bleHost,
              boardSize: _selectedSize,
              bleManager: _bleManager,
            ),
          ),
        );
      },
    );
  }

  // [2-003] 블루투스 방 찾기 (Guest / 백돌 후공)
  Future<void> _onScanPressed() async {
    if (kIsWeb) {
      setState(() => _statusText = '블루투스 기능은 실제 스마트폰(Android/iOS)에서만 작동합니다.');
      return;
    }

    setState(() {
      _discoveredDevices.clear();
      _statusText = '주변 바둑 방을 찾는 중...';
    });

    await _bleManager.startScan(
      roomPrefix: 'Baduk',
      onRoomFound: (event) {
        if (!_discoveredDevices.any((e) => e.peripheral.uuid == event.peripheral.uuid)) {
          setState(() => _discoveredDevices.add(event));
        }
      },
    );
  }

  // [2-003] 발견된 방에 접속 (방 이름에서 19/13/9줄 크기 자동 파싱)
  Future<void> _onJoinRoom(DiscoveredEventArgs device) async {
    final name = device.advertisement.name ?? '';
    int parsedSize = 19;
    if (name.contains('_9_')) parsedSize = 9;
    if (name.contains('_13_')) parsedSize = 13;

    setState(() => _statusText = '방에 연결하는 중...');
    final connected = await _bleManager.connectToHost(device.peripheral);
    if (connected && mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => BadukGameScreen(
            mode: GameMode.bleGuest,
            boardSize: parsedSize,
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
        title: const Text('바둑 (Baduk) 대전 선택', style: TextStyle(fontWeight: FontWeight.bold)),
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
            const SizedBox(height: 16),
            // 바둑판 크기 선택 (9줄 / 13줄 / 19줄)
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 9, label: Text('9줄 (입문)')),
                ButtonSegment(value: 13, label: Text('13줄 (중급)')),
                ButtonSegment(value: 19, label: Text('19줄 (정통)')),
              ],
              selected: {_selectedSize},
              onSelectionChanged: (set) => setState(() => _selectedSize = set.first),
            ),
            const SizedBox(height: 20),
            // [2-001] 로컬 2인 대전 (Pass & Play)
            ElevatedButton.icon(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => BadukGameScreen(
                      mode: GameMode.localPassAndPlay,
                      boardSize: _selectedSize,
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.phone_android),
              label: Text('폰 1대로 번갈아 두기 ($_selectedSize줄)', style: const TextStyle(fontSize: 16)),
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
                    label: Text('방 만들기 ($_selectedSize줄)\n(흑돌 ● / 선공)', textAlign: TextAlign.center),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      backgroundColor: const Color(0xFF263238),
                      foregroundColor: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _onScanPressed,
                    icon: const Icon(Icons.bluetooth_searching),
                    label: const Text('블루투스 방 찾기\n(백돌 ○ / 후공)', textAlign: TextAlign.center),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      backgroundColor: const Color(0xFF546E7A),
                      foregroundColor: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            if (_discoveredDevices.isNotEmpty) ...[
              const Text('발견된 바둑 대국 방:', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Expanded(
                child: ListView.builder(
                  itemCount: _discoveredDevices.length,
                  itemBuilder: (context, index) {
                    final device = _discoveredDevices[index];
                    return Card(
                      child: ListTile(
                        leading: const Icon(Icons.blur_circular, color: Colors.black87),
                        title: Text(device.advertisement.name ?? '바둑 대국방'),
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