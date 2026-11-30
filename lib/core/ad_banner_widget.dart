import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

// [1-002] 하단 하이브리드 배너 영역 (온라인 AdMob 광고 / 오프라인 대체 바)
class SafeBannerAdWidget extends StatefulWidget {
  const SafeBannerAdWidget({super.key});

  @override
  State<SafeBannerAdWidget> createState() => _SafeBannerAdWidgetState();
}

class _SafeBannerAdWidgetState extends State<SafeBannerAdWidget> {
  BannerAd? _bannerAd;
  bool _isLoaded = false;

  // Google 공식 AdMob 테스트 배너 단위 ID (정식 출시 직전 본인 ID로 교체)
  String get _testAdUnitId {
    if (kIsWeb) return '';
    if (Platform.isAndroid) {
      return 'ca-app-pub-3940256099942544/6300978111';
    } else if (Platform.isIOS) {
      return 'ca-app-pub-3940256099942544/2934735716';
    }
    return '';
  }

  @override
  void initState() {
    super.initState();
    _loadBannerAd();
  }

  void _loadBannerAd() {
    if (kIsWeb || _testAdUnitId.isEmpty) return;

    _bannerAd = BannerAd(
      adUnitId: _testAdUnitId,
      size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          if (!mounted) return;
          setState(() => _isLoaded = true);
        },
        onAdFailedToLoad: (ad, error) {
          ad.dispose();
          if (!mounted) return;
          setState(() {
            _bannerAd = null;
            _isLoaded = false;
          });
        },
      ),
    )..load();
  }

  @override
  void dispose() {
    _bannerAd?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoaded && _bannerAd != null) {
      return SafeArea(
        top: false,
        child: Container(
          color: const Color(0xFFE8D3B0),
          width: double.infinity,
          height: _bannerAd!.size.height.toDouble(),
          alignment: Alignment.center,
          child: SizedBox(
            width: _bannerAd!.size.width.toDouble(),
            height: _bannerAd!.size.height.toDouble(),
            child: AdWidget(ad: _bannerAd!),
          ),
        ),
      );
    }

    // 오프라인(비행기 모드) 또는 웹 테스트 시 깔끔한 대체 안내 UI
    return SafeArea(
      top: false,
      child: Container(
        width: double.infinity,
        height: 50,
        color: const Color(0xFFE8D3B0),
        alignment: Alignment.center,
        child: Text(
          kIsWeb
              ? '[광고 배너 영역 - Android/iOS 기기에서 테스트 광고 표시]'
              : '오프라인 모드 · 인터넷 없이 블루투스 대전 가능',
          style: const TextStyle(
            fontSize: 12,
            color: Color(0xFF5D3A1A),
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}