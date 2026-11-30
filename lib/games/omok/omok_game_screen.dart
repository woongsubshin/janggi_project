import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/ad_banner_widget.dart';
import '../../core/ble_manager.dart';

enum StoneColor { black, white }

class OmokPoint {
  final int r;
  final int c;
  const OmokPoint(this.r, this.c);

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is OmokPoint && r == other.r && c == other.c);

  @override
  int get hashCode => Object.hash(r, c);
}

class OmokGameScreen extends StatefulWidget {
  final GameMode mode;
  final BoardBleManager? bleManager;

  const OmokGameScreen({
    super.key,
    required this.mode,
    this.bleManager,
  });

  @override
  State<OmokGameScreen> createState() => _OmokGameScreenState();
}

class _OmokGameScreenState extends State<OmokGameScreen> {
  static const int boardSize = 15; // 표준 15x15 오목판
  late List<List<StoneColor?>> board;
  StoneColor currentTurn = StoneColor.black; // 흑돌 선공
  OmokPoint? lastMove;
  List<OmokPoint> winningLine = [];
  String? winnerMessage;
  StreamSubscription<String>? _bleMsgSub;

  @override
  void initState() {
    super.initState();
    _initBoard();
    _listenBleMoves();
  }

  void _initBoard() {
    board = List.generate(boardSize, (_) => List.filled(boardSize, null));
    currentTurn = StoneColor.black;
    lastMove = null;
    winningLine = [];
    winnerMessage = null;
  }

  // [4-004] 공용 BLE 매니저로부터 상대방 착수 좌표("r,c") 수신
  void _listenBleMoves() {
    if (widget.mode == GameMode.localPassAndPlay || widget.bleManager == null) return;
    _bleMsgSub = widget.bleManager!.onMessageReceived.listen((data) {
      final parts = data.split(',');
      if (parts.length != 2) return;
      final r = int.tryParse(parts[0]);
      final c = int.tryParse(parts[1]);
      if (r != null && c != null) {
        _placeStone(r, c, isRemote: true);
      }
    });
  }

  bool get _canControlCurrentTurn {
    if (winnerMessage != null) return false;
    if (widget.mode == GameMode.localPassAndPlay) return true;
    if (widget.mode == GameMode.bleHost && currentTurn == StoneColor.black) return true;
    if (widget.mode == GameMode.bleGuest && currentTurn == StoneColor.white) return true;
    return false;
  }

  void _onCellTap(int r, int c) {
    if (!_canControlCurrentTurn) return;
    if (board[r][c] != null) return; // 이미 돌이 놓인 자리
    _placeStone(r, c, isRemote: false);
  }

  // [4-003] 착수 실행, 5목 승패 판정, 대형 승리 팝업 및 BLE 전송
  void _placeStone(int r, int c, {required bool isRemote}) {
    if (r < 0 || r >= boardSize || c < 0 || c >= boardSize) return;
    if (board[r][c] != null) return;

    final placedColor = currentTurn;
    StoneColor? winnerColor;

    setState(() {
      board[r][c] = placedColor;
      lastMove = OmokPoint(r, c);

      final line = _checkFiveInARow(r, c, placedColor);
      if (line.length >= 5) {
        winningLine = line;
        winnerColor = placedColor;
        winnerMessage = placedColor == StoneColor.black ? '흑돌(●) 승리!' : '백돌(○) 승리!';
      } else if (_isBoardFull()) {
        winnerMessage = '무승부!';
      } else {
        currentTurn = placedColor == StoneColor.black ? StoneColor.white : StoneColor.black;
      }
    });

    if (!isRemote && widget.bleManager != null) {
      widget.bleManager!.sendMessage('$r,$c', mode: widget.mode);
    }

    if (winnerColor != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _showWinPopup(winnerColor!);
      });
    }
  }

  // [4-003] 장기의 '장이요!' 팝업과 동일한 규격의 대형 승리 팝업
  void _showWinPopup(StoneColor winner) {
    if (!mounted) return;
    final isBlack = winner == StoneColor.black;
    final winnerTitle = isBlack ? '흑돌(●)' : '백돌(○)';
    final accentColor = isBlack ? const Color(0xFF212121) : const Color(0xFF455A64);

    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: '오목 승리',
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
                    child: const Text(
                      '5목 완성 · 대국 종료',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    '$winnerTitle 승리!',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 46,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 2,
                      color: accentColor,
                      shadows: const [
                        Shadow(color: Colors.black26, offset: Offset(2, 3), blurRadius: 4),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    '축하합니다! 멋진 수읽기였습니다.',
                    style: TextStyle(
                      fontSize: 16,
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
                        child: const Text('오목판 보기', style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                      if (widget.mode == GameMode.localPassAndPlay) ...[
                        const SizedBox(width: 12),
                        ElevatedButton(
                          onPressed: () {
                            if (Navigator.of(dialogContext).canPop()) {
                              Navigator.of(dialogContext).pop();
                            }
                            setState(_initBoard);
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: accentColor,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                          ),
                          child: const Text('새 게임', style: TextStyle(fontWeight: FontWeight.bold)),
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

  bool _isBoardFull() {
    for (int r = 0; r < boardSize; r++) {
      for (int c = 0; c < boardSize; c++) {
        if (board[r][c] == null) return false;
      }
    }
    return true;
  }

  // [4-003] 4방향(가로, 세로, 양대각선) 연속 5목 탐색
  List<OmokPoint> _checkFiveInARow(int r, int c, StoneColor color) {
    const directions = [
      [0, 1],  // 가로
      [1, 0],  // 세로
      [1, 1],  // 우하향 대각선
      [1, -1], // 좌하향 대각선
    ];

    for (final dir in directions) {
      final line = <OmokPoint>[OmokPoint(r, c)];

      // 정방향 탐색
      int nr = r + dir[0];
      int nc = c + dir[1];
      while (nr >= 0 && nr < boardSize && nc >= 0 && nc < boardSize && board[nr][nc] == color) {
        line.add(OmokPoint(nr, nc));
        nr += dir[0];
        nc += dir[1];
      }

      // 역방향 탐색
      nr = r - dir[0];
      nc = c - dir[1];
      while (nr >= 0 && nr < boardSize && nc >= 0 && nc < boardSize && board[nr][nc] == color) {
        line.add(OmokPoint(nr, nc));
        nr -= dir[0];
        nc -= dir[1];
      }

      if (line.length >= 5) {
        return line;
      }
    }
    return [];
  }

  @override
  void dispose() {
    _bleMsgSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    String turnInfo = winnerMessage ??
        (currentTurn == StoneColor.black ? '흑돌(●) 차례' : '백돌(○) 차례');

    if (winnerMessage == null && widget.mode != GameMode.localPassAndPlay) {
      turnInfo += _canControlCurrentTurn ? ' (내 차례)' : ' (상대방 생각 중...)';
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF5E6C8),
      appBar: AppBar(
        title: Text(turnInfo, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        backgroundColor: currentTurn == StoneColor.black
            ? const Color(0xFF263238)
            : const Color(0xFF546E7A),
        foregroundColor: Colors.white,
        actions: [
          if (widget.mode == GameMode.localPassAndPlay)
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: '새 게임',
              onPressed: () => setState(_initBoard),
            ),
        ],
      ),
      bottomNavigationBar: const SafeBannerAdWidget(),
      body: Center(
        child: AspectRatio(
          aspectRatio: 1.0,
          child: Container(
            margin: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFDEB887),
              border: Border.all(color: const Color(0xFF5D3A1A), width: 3),
              boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 8)],
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final cellSize = constraints.maxWidth / boardSize;

                return Stack(
                  children: [
                    CustomPaint(
                      size: Size(constraints.maxWidth, constraints.maxHeight),
                      painter: OmokBoardPainter(boardSize: boardSize),
                    ),
                    for (int r = 0; r < boardSize; r++)
                      for (int c = 0; c < boardSize; c++)
                        _buildCell(r, c, cellSize),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCell(int r, int c, double cellSize) {
    final stone = board[r][c];
    final isLastMove = lastMove?.r == r && lastMove?.c == c;
    final isWinningStone = winningLine.contains(OmokPoint(r, c));

    return Positioned(
      left: c * cellSize,
      top: r * cellSize,
      width: cellSize,
      height: cellSize,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _onCellTap(r, c),
        child: Center(
          child: stone != null
              ? Container(
                  width: cellSize * 0.86,
                  height: cellSize * 0.86,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      center: const Alignment(-0.3, -0.3),
                      colors: stone == StoneColor.black
                          ? [const Color(0xFF424242), const Color(0xFF0A0A0A)]
                          : [Colors.white, const Color(0xFFE0E0E0)],
                    ),
                    border: Border.all(
                      color: isWinningStone
                          ? Colors.amber
                          : (stone == StoneColor.black ? Colors.black : Colors.grey.shade500),
                      width: isWinningStone ? 2.5 : 1.0,
                    ),
                    boxShadow: const [
                      BoxShadow(color: Colors.black38, blurRadius: 2.5, offset: Offset(1, 1.5)),
                    ],
                  ),
                  child: isLastMove
                      ? Center(
                          child: Container(
                            width: cellSize * 0.24,
                            height: cellSize * 0.24,
                            decoration: const BoxDecoration(
                              color: Colors.redAccent,
                              shape: BoxShape.circle,
                            ),
                          ),
                        )
                      : null,
                )
              : const SizedBox.shrink(),
        ),
      ),
    );
  }
}

// [4-002] 15×15 오목판 격자 및 화점(Star Points) 렌더링
class OmokBoardPainter extends CustomPainter {
  final int boardSize;
  OmokBoardPainter({required this.boardSize});

  @override
  void paint(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..color = const Color(0xFF4E342E)
      ..strokeWidth = 1.2;

    final cell = size.width / boardSize;
    final start = 0.5 * cell;
    final end = (boardSize - 0.5) * cell;

    for (int i = 0; i < boardSize; i++) {
      final pos = (i + 0.5) * cell;
      canvas.drawLine(Offset(start, pos), Offset(end, pos), linePaint);
      canvas.drawLine(Offset(pos, start), Offset(pos, end), linePaint);
    }

    // 15x15 표준 화점 위치: (3,3), (3,11), (7,7), (11,3), (11,11)
    final dotPaint = Paint()..color = const Color(0xFF3E2723);
    const starCoords = [
      [3, 3],
      [3, 11],
      [7, 7],
      [11, 3],
      [11, 11],
    ];
    for (final pt in starCoords) {
      canvas.drawCircle(
        Offset((pt[1] + 0.5) * cell, (pt[0] + 0.5) * cell),
        cell * 0.14,
        dotPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}