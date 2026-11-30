import 'package:flutter/material.dart';
import '../core/ad_banner_widget.dart';
import '../games/janggi/janggi_lobby_screen.dart';

// [1-001] 통합 게임 선택 로비 화면
class GameHubScreen extends StatelessWidget {
  const GameHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final games = [
      _GameMenuItem(
        title: '장기 (Janggi)',
        subtitle: '9×10 정통 장기 · 장군 팝업 지원',
        icon: Icons.grid_on,
        color: const Color(0xFF8D5B2C),
        isAvailable: true,
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const JanggiLobbyScreen()),
          );
        },
      ),
      _GameMenuItem(
        title: '오목 (Omok)',
        subtitle: '15×15 오목 대전 (업데이트 예정)',
        icon: Icons.radio_button_checked,
        color: const Color(0xFF455A64),
        isAvailable: false,
      ),
      _GameMenuItem(
        title: '체스 (Chess)',
        subtitle: '글로벌 클래식 체스 (업데이트 예정)',
        icon: Icons.castle,
        color: const Color(0xFF37474F),
        isAvailable: false,
      ),
      _GameMenuItem(
        title: '바둑 (Baduk)',
        subtitle: '19줄 / 13줄 / 9줄 대국 (업데이트 예정)',
        icon: Icons.blur_circular,
        color: const Color(0xFF263238),
        isAvailable: false,
      ),
      _GameMenuItem(
        title: '마작 (Mahjong)',
        subtitle: '오프라인 마작 대전 (업데이트 예정)',
        icon: Icons.view_module,
        color: const Color(0xFF1B5E20),
        isAvailable: false,
      ),
    ];

    return Scaffold(
      backgroundColor: const Color(0xFFF5E6C8),
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('에어보드 (AirBoard)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20)),
            Text('인터넷 없이 즐기는 2인용 보드게임 허브', style: TextStyle(fontSize: 12)),
          ],
        ),
        backgroundColor: const Color(0xFFD2A679),
      ),
      // [1-002] 하단 하이브리드 배너 영역
      bottomNavigationBar: const SafeBannerAdWidget(),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF8D5B2C)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.flight_takeoff, color: Color(0xFF8D5B2C)),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '비행기 모드에서도 폰 1대 또는 블루투스 연결로 바로 대국할 수 있습니다.',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              '플레이할 게임을 선택하세요',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF4E342E)),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: ListView.separated(
                itemCount: games.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final item = games[index];
                  return Card(
                    elevation: item.isAvailable ? 3 : 0,
                    color: item.isAvailable ? Colors.white : Colors.white.withValues(alpha: 0.55),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(
                        color: item.isAvailable ? item.color : Colors.grey.shade400,
                        width: item.isAvailable ? 2 : 1,
                      ),
                    ),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      leading: CircleAvatar(
                        backgroundColor: item.isAvailable ? item.color : Colors.grey,
                        foregroundColor: Colors.white,
                        radius: 24,
                        child: Icon(item.icon, size: 26),
                      ),
                      title: Text(
                        item.title,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 17,
                          color: item.isAvailable ? Colors.black87 : Colors.black45,
                        ),
                      ),
                      subtitle: Text(
                        item.subtitle,
                        style: TextStyle(
                          fontSize: 13,
                          color: item.isAvailable ? Colors.black54 : Colors.black38,
                        ),
                      ),
                      trailing: item.isAvailable
                          ? ElevatedButton(
                              onPressed: item.onTap,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: item.color,
                                foregroundColor: Colors.white,
                              ),
                              child: const Text('입장'),
                            )
                          : Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.grey.shade300,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Text('준비 중', style: TextStyle(fontSize: 12, color: Colors.black54)),
                            ),
                      onTap: item.isAvailable ? item.onTap : null,
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GameMenuItem {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final bool isAvailable;
  final VoidCallback? onTap;

  _GameMenuItem({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.isAvailable,
    this.onTap,
  });
}