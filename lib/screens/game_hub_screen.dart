import 'package:flutter/material.dart';
import '../core/ad_banner_widget.dart';
import '../core/app_language.dart';
import '../games/janggi/janggi_lobby_screen.dart';
import '../games/omok/omok_lobby_screen.dart';
import '../games/chess/chess_lobby_screen.dart';
import '../games/baduk/baduk_lobby_screen.dart';
import '../games/mahjong/mahjong_lobby_screen.dart';

// [1-001] 통합 게임 선택 로비 화면 (다국어 지원)
class GameHubScreen extends StatelessWidget {
  const GameHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final langCtrl = LanguageController.instance;

    // 언어 변경 시 화면 전체 즉시 리빌드
    return ValueListenableBuilder<AppLanguage>(
      valueListenable: langCtrl,
      builder: (context, currentLang, _) {
        final games = [
          _GameMenuItem(
            title: langCtrl.tr('janggi_title'),
            subtitle: langCtrl.tr('janggi_sub'),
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
            title: langCtrl.tr('omok_title'),
            subtitle: langCtrl.tr('omok_sub'),
            icon: Icons.radio_button_checked,
            color: const Color(0xFF263238),
            isAvailable: true,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const OmokLobbyScreen()),
              );
            },
          ),
          _GameMenuItem(
            title: langCtrl.tr('chess_title'),
            subtitle: langCtrl.tr('chess_sub'),
            icon: Icons.castle,
            color: const Color(0xFF37474F),
            isAvailable: true,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ChessLobbyScreen()),
              );
            },
          ),
          _GameMenuItem(
            title: langCtrl.tr('baduk_title'),
            subtitle: langCtrl.tr('baduk_sub'),
            icon: Icons.blur_circular,
            color: const Color(0xFF263238),
            isAvailable: true,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const BadukLobbyScreen()),
              );
            },
          ),
          _GameMenuItem(
            title: langCtrl.tr('mahjong_title'),
            subtitle: langCtrl.tr('mahjong_sub'),
            icon: Icons.view_module,
            color: const Color(0xFF1B5E20),
            isAvailable: true,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const MahjongLobbyScreen()),
              );
            },
          ),
        ];

        return Scaffold(
          backgroundColor: const Color(0xFFF5E6C8),
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  langCtrl.tr('app_title'),
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
                ),
                Text(
                  langCtrl.tr('app_subtitle'),
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ),
            backgroundColor: const Color(0xFFD2A679),
            // 우측 상단 언어 선택 버튼 (한국어 / English / 中文)
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 12.0),
                child: PopupMenuButton<AppLanguage>(
                  tooltip: 'Language / 언어 선택',
                  onSelected: (AppLanguage selected) {
                    langCtrl.setLanguage(selected);
                  },
                  itemBuilder: (context) => [
                    _buildLanguageMenuItem(AppLanguage.ko, '한국어', currentLang),
                    _buildLanguageMenuItem(AppLanguage.en, 'English', currentLang),
                    _buildLanguageMenuItem(AppLanguage.zh, '中文', currentLang),
                  ],
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFF8D5B2C), width: 1.2),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.language, size: 16, color: Color(0xFF5D3A1A)),
                        const SizedBox(width: 4),
                        Text(
                          langCtrl.currentLabel,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF4E342E),
                          ),
                        ),
                        const Icon(Icons.arrow_drop_down, size: 18, color: Color(0xFF5D3A1A)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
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
                  child: Row(
                    children: [
                      const Icon(Icons.flight_takeoff, color: Color(0xFF8D5B2C)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          langCtrl.tr('offline_notice'),
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  langCtrl.tr('select_game'),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF4E342E),
                  ),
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
                        color: item.isAvailable
                            ? Colors.white
                            : Colors.white.withValues(alpha: 0.55),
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
                                  child: Text(langCtrl.tr('enter')),
                                )
                              : Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.grey.shade300,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    langCtrl.tr('coming_soon'),
                                    style: const TextStyle(fontSize: 12, color: Colors.black54),
                                  ),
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
      },
    );
  }

  PopupMenuItem<AppLanguage> _buildLanguageMenuItem(
    AppLanguage lang,
    String label,
    AppLanguage currentLang,
  ) {
    final isSelected = lang == currentLang;
    return PopupMenuItem<AppLanguage>(
      value: lang,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              color: isSelected ? const Color(0xFF8D5B2C) : Colors.black87,
            ),
          ),
          if (isSelected)
            const Icon(Icons.check, size: 18, color: Color(0xFF8D5B2C)),
        ],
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