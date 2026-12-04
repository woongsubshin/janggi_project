import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import '../../core/ad_banner_widget.dart';
import '../../core/ble_manager.dart';

// 마작 패 ID 체계 (0~33: 만수 0~8, 통수 9~17, 삭수 18~26, 자패 27~33)
class MahjongTile {
  final int id; // 0..33
  const MahjongTile(this.id);

  String get topLabel {
    if (id < 9) return '${id + 1}';
    if (id < 18) return '${id - 8}';
    if (id < 27) return '${id - 17}';
    const honors = ['東', '南', '西', '北', '白', '發', '中'];
    return honors[id - 27];
  }

  String get suitLabel {
    if (id < 9) return '萬';
    if (id < 18) return '筒';
    if (id < 27) return '索';
    return '';
  }

  Color get color {
    if (id < 9) return const Color(0xFFB71C1C); // 만수: 적색
    if (id < 18) return const Color(0xFF0D47A1); // 통수: 청색
    if (id < 27) return const Color(0xFF1B5E20); // 삭수: 녹색
    if (id == 32) return const Color(0xFF1B5E20); // 發
    if (id == 33) return const Color(0xFFB71C1C); // 中
    return const Color(0xFF212121);
  }
}

class MahjongGameScreen extends StatefulWidget {
  final GameMode mode;
  final BoardBleManager? bleManager;

  const MahjongGameScreen({
    super.key,
    required this.mode,
    this.bleManager,
  });

  @override
  State<MahjongGameScreen> createState() => _MahjongGameScreenState();
}

class _MahjongGameScreenState extends State<MahjongGameScreen> {
  List<int> wall = [];
  List<int> p1Hand = []; // Host (동가 東) 손패
  List<int> p2Hand = []; // Guest (남가 南) 손패
  List<List<int>> p1Melds = []; // 퐁/치 부로 패
  List<List<int>> p2Melds = [];
  List<int> p1Discards = []; // 버림패(강)
  List<int> p2Discards = [];

  int currentPlayer = 1; // 1: 동가(Host), 2: 남가(Guest)
  int? drawnTile; // 방금 쯔모한 패
  int? lastDiscardTile; // 상대가 방금 버린 패
  bool waitingForCall = false; // 론/퐁/치 선택 대기 상태
  String? winnerMessage;
  StreamSubscription<String>? _bleMsgSub;

  @override
  void initState() {
    super.initState();
    _listenBleMessages();
    if (widget.mode != GameMode.bleGuest) {
      final seed = Random().nextInt(1 << 30);
      _setupMatchWithSeed(seed);
      if (widget.mode == GameMode.bleHost && widget.bleManager != null) {
        Future.delayed(const Duration(milliseconds: 350), () {
          widget.bleManager?.sendMessage('SEED:$seed', mode: widget.mode);
        });
      }
    }
  }

  // [7-002] 동일한 시드로 136패 산패(Wall) 셔플 및 각자 13매 배패
  void _setupMatchWithSeed(int seed) {
    final rng = Random(seed);
    final deck = <int>[];
    for (int id = 0; id < 34; id++) {
      for (int copy = 0; copy < 4; copy++) {
        deck.add(id);
      }
    }
    deck.shuffle(rng);

    setState(() {
      p1Hand = deck.sublist(0, 13)..sort();
      p2Hand = deck.sublist(13, 26)..sort();
      wall = deck.sublist(26, 96); // 2인 대전용 70매 산패
      p1Melds = [];
      p2Melds = [];
      p1Discards = [];
      p2Discards = [];
      currentPlayer = 1;
      lastDiscardTile = null;
      waitingForCall = false;
      winnerMessage = null;
      drawnTile = wall.removeAt(0); // 동가 첫 쯔모
    });
  }

  // [7-004] 공용 BLE 패킷 동기화 ("SEED:123", "DISCARD:id", "PON", "CHI:a,b", "RON", "TSUMO", "PASS_CALL")
  void _listenBleMessages() {
    if (widget.mode == GameMode.localPassAndPlay || widget.bleManager == null) return;
    _bleMsgSub = widget.bleManager!.onMessageReceived.listen((msg) {
      if (msg.startsWith('SEED:')) {
        final seed = int.tryParse(msg.substring(5));
        if (seed != null) _setupMatchWithSeed(seed);
      } else if (msg.startsWith('DISCARD:')) {
        final tileId = int.tryParse(msg.substring(8));
        if (tileId != null) _discardTileById(tileId, isRemote: true);
      } else if (msg == 'PON') {
        _executePon(isRemote: true);
      } else if (msg.startsWith('CHI:')) {
        final parts = msg.substring(4).split(',').map(int.parse).toList();
        if (parts.length == 2) _executeChi(parts[0], parts[1], isRemote: true);
      } else if (msg == 'RON') {
        _declareWin(isTsumo: false, isRemote: true);
      } else if (msg == 'TSUMO') {
        _declareWin(isTsumo: true, isRemote: true);
      } else if (msg == 'PASS_CALL') {
        _skipCallAndDrawNext(isRemote: true);
      }
    });
  }

  int get _viewingPlayer {
    if (widget.mode == GameMode.bleHost) return 1;
    if (widget.mode == GameMode.bleGuest) return 2;
    return currentPlayer;
  }

  bool get _isMyTurn {
    if (winnerMessage != null) return false;
    if (widget.mode == GameMode.localPassAndPlay) return true;
    return _viewingPlayer == currentPlayer;
  }

  // [7-003] 화료(4몸통 + 1머리) 재귀 백트래킹 판정
  bool _canWinHand(List<int> tiles) {
    if (tiles.length % 3 != 2) return false;
    final counts = List.filled(34, 0);
    for (final t in tiles) {
      counts[t]++;
    }

    for (int i = 0; i < 34; i++) {
      if (counts[i] >= 2) {
        counts[i] -= 2;
        if (_canFormMelds(counts, (tiles.length - 2) ~/ 3)) {
          return true;
        }
        counts[i] += 2;
      }
    }
    return false;
  }

  bool _canFormMelds(List<int> counts, int remainingMelds) {
    if (remainingMelds == 0) return true;
    int first = -1;
    for (int i = 0; i < 34; i++) {
      if (counts[i] > 0) {
        first = i;
        break;
      }
    }
    if (first == -1) return true;

    // 1. 커쯔(동일 패 3장)
    if (counts[first] >= 3) {
      counts[first] -= 3;
      if (_canFormMelds(counts, remainingMelds - 1)) return true;
      counts[first] += 3;
    }

    // 2. 슌쯔(수패 연속 3장)
    if (first < 27 && first % 9 <= 6) {
      if (counts[first + 1] > 0 && counts[first + 2] > 0) {
        counts[first]--;
        counts[first + 1]--;
        counts[first + 2]--;
        if (_canFormMelds(counts, remainingMelds - 1)) return true;
        counts[first]++;
        counts[first + 1]++;
        counts[first + 2]++;
      }
    }
    return false;
  }

  // 치(순자 부로) 가능한 조합 찾기
  List<int>? _findChiPair(List<int> hand, int targetTile) {
    if (targetTile >= 27) return null; // 자패 불가
    final rank = targetTile % 9;
    // [t-2, t-1, t]
    if (rank >= 2 && hand.contains(targetTile - 2) && hand.contains(targetTile - 1)) {
      return [targetTile - 2, targetTile - 1];
    }
    // [t-1, t, t+1]
    if (rank >= 1 && rank <= 7 && hand.contains(targetTile - 1) && hand.contains(targetTile + 1)) {
      return [targetTile - 1, targetTile + 1];
    }
    // [t, t+1, t+2]
    if (rank <= 6 && hand.contains(targetTile + 1) && hand.contains(targetTile + 2)) {
      return [targetTile + 1, targetTile + 2];
    }
    return null;
  }

  // 타패 실행
  void _discardTileById(int tileId, {required bool isRemote}) {
    if (!isRemote && (!_isMyTurn || waitingForCall)) return;

    final hand = currentPlayer == 1 ? p1Hand : p2Hand;
    final discards = currentPlayer == 1 ? p1Discards : p2Discards;
    final nextPlayer = currentPlayer == 1 ? 2 : 1;
    final nextHand = nextPlayer == 1 ? p1Hand : p2Hand;
    bool drawEndedGame = false;

    setState(() {
      if (drawnTile != null) {
        hand.add(drawnTile!);
        drawnTile = null;
      }
      hand.remove(tileId);
      hand.sort();
      discards.add(tileId);
      lastDiscardTile = tileId;
      currentPlayer = nextPlayer;

      final canRon = _canWinHand([...nextHand, tileId]);
      final canPon = nextHand.where((t) => t == tileId).length >= 2;
      final canChi = _findChiPair(nextHand, tileId) != null;

      if (canRon || canPon || canChi) {
        waitingForCall = true;
      } else {
        drawEndedGame = _drawForCurrentPlayer();
      }
    });

    if (!isRemote && widget.bleManager != null) {
      widget.bleManager!.sendMessage('DISCARD:$tileId', mode: widget.mode);
    }

    if (drawEndedGame && winnerMessage != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _showResultPopup(winnerMessage!, '산패 70매가 모두 소진되었습니다.', isDraw: true, winnerPlayer: 0);
      });
    }
  }

  bool _drawForCurrentPlayer() {
    waitingForCall = false;
    lastDiscardTile = null;
    if (wall.isEmpty) {
      winnerMessage = '유국 (무승부)';
      return true;
    }
    drawnTile = wall.removeAt(0);
    return false;
  }

  void _executePon({required bool isRemote}) {
    if (!isRemote && !_isMyTurn) return;
    final tile = lastDiscardTile;
    if (tile == null) return;

    final hand = currentPlayer == 1 ? p1Hand : p2Hand;
    final melds = currentPlayer == 1 ? p1Melds : p2Melds;
    final prevDiscards = currentPlayer == 1 ? p2Discards : p1Discards;

    setState(() {
      prevDiscards.removeLast();
      hand.remove(tile);
      hand.remove(tile);
      melds.add([tile, tile, tile]);
      waitingForCall = false;
      lastDiscardTile = null;
      drawnTile = null; // 부로 직후에는 쯔모 없이 타패
    });

    if (!isRemote && widget.bleManager != null) {
      widget.bleManager!.sendMessage('PON', mode: widget.mode);
    }
  }

  void _executeChi(int t1, int t2, {required bool isRemote}) {
    if (!isRemote && !_isMyTurn) return;
    final tile = lastDiscardTile;
    if (tile == null) return;

    final hand = currentPlayer == 1 ? p1Hand : p2Hand;
    final melds = currentPlayer == 1 ? p1Melds : p2Melds;
    final prevDiscards = currentPlayer == 1 ? p2Discards : p1Discards;

    setState(() {
      prevDiscards.removeLast();
      hand.remove(t1);
      hand.remove(t2);
      final group = [t1, tile, t2]..sort();
      melds.add(group);
      waitingForCall = false;
      lastDiscardTile = null;
      drawnTile = null;
    });

    if (!isRemote && widget.bleManager != null) {
      widget.bleManager!.sendMessage('CHI:$t1,$t2', mode: widget.mode);
    }
  }

  void _skipCallAndDrawNext({required bool isRemote}) {
    if (!isRemote && !_isMyTurn) return;
    bool drawEndedGame = false;
    setState(() {
      drawEndedGame = _drawForCurrentPlayer();
    });
    if (!isRemote && widget.bleManager != null) {
      widget.bleManager!.sendMessage('PASS_CALL', mode: widget.mode);
    }
    if (drawEndedGame && winnerMessage != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _showResultPopup(winnerMessage!, '산패 70매가 모두 소진되었습니다.', isDraw: true, winnerPlayer: 0);
      });
    }
  }

  void _declareWin({required bool isTsumo, required bool isRemote}) {
    if (!isRemote && !_isMyTurn) return;
    final winPlayer = currentPlayer;
    final winnerName = winPlayer == 1 ? '동가(東)' : '남가(南)';
    final title = isTsumo ? '$winnerName 쯔모 승리!' : '$winnerName 론 승리!';
    final detail = isTsumo ? '자력 쯔모 화료(4몸통 1머리 완성)!' : '상대 타패 론 화료(4몸통 1머리 완성)!';

    setState(() {
      winnerMessage = title;
      waitingForCall = false;
    });

    if (!isRemote && widget.bleManager != null) {
      widget.bleManager!.sendMessage(isTsumo ? 'TSUMO' : 'RON', mode: widget.mode);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _showResultPopup(title, detail, isDraw: false, winnerPlayer: winPlayer);
    });
  }

  // [7-003] 다른 게임들과 통일된 규격의 대형 화료/유국 팝업
  void _showResultPopup(
    String title,
    String detail, {
    required bool isDraw,
    required int winnerPlayer,
  }) {
    if (!mounted) return;
    final accentColor = isDraw
        ? const Color(0xFF546E7A)
        : (winnerPlayer == 1 ? const Color(0xFF1B5E20) : const Color(0xFFB71C1C));

    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: '마작 종료',
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        return Center(
          child: Material(
            color: Colors.transparent,
            child: Container(
              width: MediaQuery.of(context).size.width * 0.82,
              constraints: const BoxConstraints(maxWidth: 420),
              padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 24),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFFFFF8E7), Color(0xFFF3D59B)],
                ),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: accentColor, width: 5),
                boxShadow: const [
                  BoxShadow(color: Colors.black45, blurRadius: 24, offset: Offset(0, 10)),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: accentColor,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      isDraw ? '산패 소진 · 유국' : '화료(和了) · 대국 종료',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 38,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.5,
                      color: accentColor,
                      shadows: const [
                        Shadow(color: Colors.black26, offset: Offset(2, 3), blurRadius: 4),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    detail,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF4E342E),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      OutlinedButton(
                        onPressed: () {
                          if (Navigator.of(dialogContext).canPop()) {
                            Navigator.of(dialogContext).pop();
                          }
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: accentColor,
                          side: BorderSide(color: accentColor, width: 1.5),
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                        ),
                        child: const Text('작탁 보기', style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                      if (widget.mode == GameMode.localPassAndPlay) ...[
                        const SizedBox(width: 12),
                        ElevatedButton(
                          onPressed: () {
                            if (Navigator.of(dialogContext).canPop()) {
                              Navigator.of(dialogContext).pop();
                            }
                            _setupMatchWithSeed(Random().nextInt(1 << 30));
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: accentColor,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                          ),
                          child: const Text('새 판', style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        return ScaleTransition(
          scale: CurvedAnimation(parent: animation, curve: Curves.elasticOut),
          child: FadeTransition(opacity: animation, child: child),
        );
      },
    );
  }

  @override
  void dispose() {
    _bleMsgSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (wall.isEmpty && p1Hand.isEmpty && winnerMessage == null) {
      return const Scaffold(
        backgroundColor: Color(0xFF1B5E20),
        body: Center(
          child: Text('방장이 패를 섞는 중입니다...', style: TextStyle(color: Colors.white, fontSize: 18)),
        ),
      );
    }

    final viewPlayer = _viewingPlayer;
    final myHand = viewPlayer == 1 ? p1Hand : p2Hand;
    final myMelds = viewPlayer == 1 ? p1Melds : p2Melds;
    final myDiscards = viewPlayer == 1 ? p1Discards : p2Discards;
    final oppDiscards = viewPlayer == 1 ? p2Discards : p1Discards;
    final oppMelds = viewPlayer == 1 ? p2Melds : p1Melds;

    final isMyActiveTurn = currentPlayer == viewPlayer;
    final myDrawn = isMyActiveTurn ? drawnTile : null;

    final canTsumo = isMyActiveTurn && myDrawn != null && _canWinHand([...myHand, myDrawn]);
    final canRon = isMyActiveTurn &&
        waitingForCall &&
        lastDiscardTile != null &&
        _canWinHand([...myHand, lastDiscardTile!]);
    final canPon = isMyActiveTurn &&
        waitingForCall &&
        lastDiscardTile != null &&
        myHand.where((t) => t == lastDiscardTile!).length >= 2;
    final chiPair = (isMyActiveTurn && waitingForCall && lastDiscardTile != null)
        ? _findChiPair(myHand, lastDiscardTile!)
        : null;

    final statusTitle = winnerMessage ??
        '${currentPlayer == 1 ? "동가(東)" : "남가(南)"} 차례 · 남은 산패 ${wall.length}장';

    return Scaffold(
      backgroundColor: const Color(0xFF1B5E20), // 전통 작탁 녹색 배경
      appBar: AppBar(
        title: Text(statusTitle, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        backgroundColor: const Color(0xFF0D3B12),
        foregroundColor: Colors.white,
        actions: [
          if (widget.mode == GameMode.localPassAndPlay)
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: '새 판',
              onPressed: () => _setupMatchWithSeed(Random().nextInt(1 << 30)),
            ),
        ],
      ),
      bottomNavigationBar: const SafeBannerAdWidget(),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            children: [
              _buildMeldRow('상대 부로:', oppMelds),
              const SizedBox(height: 6),
              Expanded(child: _buildDiscardRiver(oppDiscards)),
              const Divider(color: Colors.white30, height: 12),
              Expanded(child: _buildDiscardRiver(myDiscards)),
              const SizedBox(height: 6),
              _buildMeldRow('내 부로:', myMelds),
              const SizedBox(height: 8),

              // 액션 바 (쯔모 / 론 / 퐁 / 치 / 패스)
              if (winnerMessage == null && (canTsumo || canRon || canPon || chiPair != null))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Wrap(
                    spacing: 8,
                    children: [
                      if (canTsumo)
                        ElevatedButton(
                          onPressed: () => _declareWin(isTsumo: true, isRemote: false),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFB71C1C),
                            foregroundColor: Colors.white,
                          ),
                          child: const Text('쯔모 (화료!)', style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      if (canRon)
                        ElevatedButton(
                          onPressed: () => _declareWin(isTsumo: false, isRemote: false),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFB71C1C),
                            foregroundColor: Colors.white,
                          ),
                          child: const Text('론 (화료!)', style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      if (canPon)
                        ElevatedButton(
                          onPressed: () => _executePon(isRemote: false),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.amber,
                            foregroundColor: Colors.black,
                          ),
                          child: const Text('퐁!', style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      if (chiPair != null)
                        ElevatedButton(
                          onPressed: () => _executeChi(chiPair[0], chiPair[1], isRemote: false),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.lightBlueAccent,
                            foregroundColor: Colors.black,
                          ),
                          child: const Text('치!', style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      if (waitingForCall)
                        OutlinedButton(
                          onPressed: () => _skipCallAndDrawNext(isRemote: false),
                          style: OutlinedButton.styleFrom(foregroundColor: Colors.white),
                          child: const Text('패스(쯔모)'),
                        ),
                    ],
                  ),
                ),

              // 내 손패 + 쯔모패 영역 (터치 시 타패)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                decoration: BoxDecoration(
                  color: Colors.black26,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final tileId in myHand)
                        _buildTileWidget(
                          tileId,
                          onTap: (_isMyTurn && !waitingForCall)
                              ? () => _discardTileById(tileId, isRemote: false)
                              : null,
                        ),
                      if (myDrawn != null) ...[
                        const SizedBox(width: 10),
                        _buildTileWidget(
                          myDrawn,
                          isDrawn: true,
                          onTap: (_isMyTurn && !waitingForCall)
                              ? () => _discardTileById(myDrawn, isRemote: false)
                              : null,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMeldRow(String label, List<List<int>> melds) {
    if (melds.isEmpty) return const SizedBox.shrink();
    return Row(
      children: [
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
        const SizedBox(width: 6),
        for (final group in melds)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Row(
              children: [for (final id in group) _buildTileWidget(id, small: true)],
            ),
          ),
      ],
    );
  }

  Widget _buildDiscardRiver(List<int> discards) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Colors.black12,
        borderRadius: BorderRadius.circular(8),
      ),
      child: SingleChildScrollView(
        child: Wrap(
          spacing: 3,
          runSpacing: 3,
          children: [
            for (final id in discards) _buildTileWidget(id, small: true),
          ],
        ),
      ),
    );
  }

  Widget _buildTileWidget(
    int tileId, {
    bool small = false,
    bool isDrawn = false,
    VoidCallback? onTap,
  }) {
    final tile = MahjongTile(tileId);
    final w = small ? 26.0 : 36.0;
    final h = small ? 36.0 : 50.0;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: w,
        height: h,
        margin: const EdgeInsets.symmetric(horizontal: 1.5),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFDF7),
          borderRadius: BorderRadius.circular(5),
          border: Border.all(
            color: isDrawn ? Colors.amber : Colors.grey.shade400,
            width: isDrawn ? 2 : 1,
          ),
          boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 2, offset: Offset(0, 1.5))],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              tile.topLabel,
              style: TextStyle(
                fontSize: small ? 13 : 18,
                fontWeight: FontWeight.w900,
                color: tile.color,
                height: 1.0,
              ),
            ),
            if (tile.suitLabel.isNotEmpty)
              Text(
                tile.suitLabel,
                style: TextStyle(
                  fontSize: small ? 10 : 13,
                  fontWeight: FontWeight.bold,
                  color: tile.color,
                  height: 1.0,
                ),
              ),
          ],
        ),
      ),
    );
  }
}