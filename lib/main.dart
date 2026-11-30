import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'screens/game_hub_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // [1-002] 웹이 아닌 모바일 환경에서 AdMob SDK 초기화
  if (!kIsWeb) {
    await MobileAds.instance.initialize();
  }
  runApp(const AirBoardApp());
}

class AirBoardApp extends StatelessWidget {
  const AirBoardApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '에어보드 (AirBoard)',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF8D5B2C)),
        useMaterial3: true,
      ),
      // [1-001] 첫 화면을 통합 게임 허브 로비로 연결
      home: const GameHubScreen(),
    );
  }
}