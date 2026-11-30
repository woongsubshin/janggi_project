import 'package:flutter/foundation.dart';

// 지원 언어 열거형 (한국어, 영어, 중국어)
enum AppLanguage { ko, en, zh }

// 앱 전체 언어 상태를 관리하는 싱글톤 컨트롤러
class LanguageController extends ValueNotifier<AppLanguage> {
  LanguageController._() : super(AppLanguage.ko);
  static final LanguageController instance = LanguageController._();

  void setLanguage(AppLanguage lang) {
    value = lang;
  }

  String get currentLabel {
    switch (value) {
      case AppLanguage.ko:
        return '한국어';
      case AppLanguage.en:
        return 'English';
      case AppLanguage.zh:
        return '中文';
    }
  }

  // 화면별 다국어 텍스트 반환
  String tr(String key) {
    return _localizedStrings[value]?[key] ?? _localizedStrings[AppLanguage.ko]![key]!;
  }

  static const Map<AppLanguage, Map<String, String>> _localizedStrings = {
    AppLanguage.ko: {
      'app_title': '에어보드 (AirBoard)',
      'app_subtitle': '인터넷 없이 즐기는 2인용 보드게임 허브',
      'offline_notice': '비행기 모드에서도 폰 1대 또는 블루투스 연결로 바로 대국할 수 있습니다.',
      'select_game': '플레이할 게임을 선택하세요',
      'enter': '입장',
      'coming_soon': '준비 중',
      'janggi_title': '장기 (Janggi)',
      'janggi_sub': '9×10 정통 장기 · 장군 팝업 지원',
      'omok_title': '오목 (Omok)',
      'omok_sub': '15×15 오목 대전',
      'chess_title': '체스 (Chess)',
      'chess_sub': '글로벌 클래식 체스 (업데이트 예정)',
      'baduk_title': '바둑 (Baduk)',
      'baduk_sub': '19줄 / 13줄 / 9줄 대국 (업데이트 예정)',
      'mahjong_title': '마작 (Mahjong)',
      'mahjong_sub': '오프라인 마작 대전 (업데이트 예정)',
    },
    AppLanguage.en: {
      'app_title': 'AirBoard',
      'app_subtitle': 'Offline 2-Player Board Game Hub',
      'offline_notice': 'Play anytime in Airplane Mode via Pass & Play or Bluetooth.',
      'select_game': 'Select a game to play',
      'enter': 'Play',
      'coming_soon': 'Soon',
      'janggi_title': 'Janggi (Korean Chess)',
      'janggi_sub': '9×10 Classic Janggi · Check Popup',
      'omok_title': 'Gomoku (Omok)',
      'omok_sub': '15×15 Five in a Row (Coming Soon)',
      'chess_title': 'Chess',
      'chess_sub': 'Classic International Chess (Coming Soon)',
      'baduk_title': 'Go (Baduk)',
      'baduk_sub': '19×19 / 13×13 / 9×9 Board (Coming Soon)',
      'mahjong_title': 'Mahjong',
      'mahjong_sub': 'Offline Mahjong Match (Coming Soon)',
    },
    AppLanguage.zh: {
      'app_title': 'AirBoard 空中棋牌',
      'app_subtitle': '无需网络的离线双人棋牌中心',
      'offline_notice': '飞行模式下也可通过单机轮流或蓝牙连接立即对弈。',
      'select_game': '请选择要游玩的棋牌游戏',
      'enter': '进入',
      'coming_soon': '敬请期待',
      'janggi_title': '韩国象棋 (Janggi)',
      'janggi_sub': '9×10 正统韩国象棋 · 支持将军弹窗',
      'omok_title': '五子棋 (Gomoku)',
      'omok_sub': '15×15 五子棋对战（即将更新）',
      'chess_title': '国际象棋 (Chess)',
      'chess_sub': '经典国际象棋（即将更新）',
      'baduk_title': '围棋 (Go)',
      'baduk_sub': '19路 / 13路 / 9路对弈（即将更新）',
      'mahjong_title': '麻将 (Mahjong)',
      'mahjong_sub': '离线麻将对战（即将更新）',
    },
  };
}