import 'dart:async';
import 'dart:collection';
import 'dart:math';
import 'package:flutter/material.dart';
import '../../core/ad_banner_widget.dart';
import '../../core/ble_manager.dart';

enum BadukStone { black, white }

class BadukGameScreen extends StatefulWidget {
  final GameMode mode;
  final int boardSize; // 9, 13, 19
  final BoardBleManager? bleManager;

  const BadukGameScreen({
    super.key,
    required this.mode,
    required this.boardSize,
    this.bleManager,
  });

  @override
  State<BadukGameScreen> createState() => _BadukGameScreenState();
}

class _BadukGameScreenState extends State<BadukGameScreen> {
  late List<List<BadukStone?>> board;
  BadukStone currentTurn = BadukStone.black;
  int blackCaptures = 0; // 흑이 따낸 백돌 수
  int whiteCaptures = 0; // 백이 따낸 흑돌 수
  int consecutivePasses = 0;
  Point<int>? lastMove;
  String? previousBoardHash; // 패(Ko) 방지용 직전 반상 상태
  String? resultMessage;
  StreamSubscription<String>? _bleMsgSub;

  @override
  void initState() {
    super.initState();
    _initBoard();
    _listenBleMoves();
  }

  void _initBoard() {
    board = List.generate(widget.boardSize, (_) => List.filled(widget.boardSize, null));
    currentTurn = BadukStone.black;
    blackCaptures = 0;
    whiteCaptures = 0;
    consecutivePasses = 0;
    lastMove = null;
    previousBoardHash = null;
    resultMessage = null;
  }

  // [6-004] 공용 BLE 매니저로부터 착수 좌표("r,c") 또는 "PASS" 수신
  void _listenBleMoves() {
    if (widget.mode == GameMode.localPassAndPlay || widget.bleManager == null) return;
    _bleMsgSub = widget.bleManager!.onMessageReceived.listen((data) {
      if (data == 'PASS') {
        _handlePass(isRemote: true);
        return;
      }
      final parts = data.split(',');
      if (parts.length != 2) return;
      final r = int.tryParse(parts[0]);
      final c = int.tryParse(parts[1]);
      if (r != null && c != null) {
        _tryPlaceStone(r, c, isRemote: true);
      }
    });
  }

  bool get _canControlCurrentTurn {
    if (resultMessage != null) return false;
    if (widget.mode == GameMode.localPassAndPlay) return true;
    if (widget.mode == GameMode.bleHost && currentTurn == BadukStone.black) return true;
    if (widget.mode == GameMode.bleGuest && currentTurn == BadukStone.white) return true;
    return false;
  }

  String _serializeBoard(List<List<BadukStone?>> state) {
    final sb = StringBuffer();
    for (final row in state) {
      for (final cell in row) {
        sb.write(cell == null ? '.' : (cell == BadukStone.black ? 'B' : 'W'));
      }
    }
    return sb.toString();
  }

  // [6-003] 연결된 돌 그룹 및 활로(Liberties) BFS 탐색
  ({Set<Point<int>> stones, int liberties}) _getGroupAndLiberties(
    List<List<BadukStone?>> state,
    int startR,
    int startC,
  ) {
    final targetColor = state[startR][startC]!;
    final visited = <Point<int>>{};
    final libertyPoints = <Point<int>>{};
    final queue = Queue<Point<int>>()..add(Point(startR, startC));
    visited.add(Point(startR, startC));

    const dirs = [[-1, 0], [1, 0], [0, -1], [0, 1]];
    while (queue.isNotEmpty) {
      final cur = queue.removeFirst();
      for (final d in dirs) {
        final nr = cur.x + d[0];
        final nc = cur.y + d[1];
        if (nr < 0 || nr >= widget.boardSize || nc < 0 || nc >= widget.boardSize) continue;
        final neighbor = Point(nr, nc);
        final cell = state[nr][nc];
        if (cell == null) {
          libertyPoints.add(neighbor);
        } else if (cell == targetColor && !visited.contains(neighbor)) {
          visited.add(neighbor);
          queue.add(neighbor);
        }
      }
    }
    return (stones: visited, liberties: libertyPoints.length);
  }

  // [6-003][6-004] 착수 규칙 검증 (따내기, 자충수 금지, 패 금지) 및 BLE 전송
  void _tryPlaceStone(int r, int c, {required bool isRemote}) {
    if (!isRemote && !_canControlCurrentTurn) return;
    if (r < 0 || r >= widget.boardSize || c < 0 || c >= widget.boardSize) return;
    if (board[r][c] != null) return;

    final myColor = currentTurn;
    final enemyColor = myColor == BadukStone.black ? BadukStone.white : BadukStone.black;

    final nextBoard = [
      for (final row in board) [...row]
    ];
    nextBoard[r][c] = myColor;

    int capturedCount = 0;
    const dirs = [[-1, 0], [1, 0], [0, -1], [0, 1]];

    // 1. 인접한 상대 돌 그룹 중 활로가 0이 된 그룹 제거(따내기)
    for (final d in dirs) {
      final nr = r + d[0];
      final nc = c + d[1];
      if (nr < 0 || nr >= widget.boardSize || nc < 0 || nc >= widget.boardSize) continue;
      if (nextBoard[nr][nc] == enemyColor) {
        final groupInfo = _getGroupAndLiberties(nextBoard, nr, nc);
        if (groupInfo.liberties == 0) {
          for (final pt in groupInfo.stones) {
            nextBoard[pt.x][pt.y] = null;
            capturedCount++;
          }
        }
      }
    }

    // 2. 자충수(Suicide) 검사: 상대 돌을 따내지 못했는데 내 그룹 활로가 0이면 착수 불가
    final myGroup = _getGroupAndLiberties(nextBoard, r, c);
    if (myGroup.liberties == 0) {
      if (!isRemote) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(
            content: Text('착수 금지(자충수) 위치입니다.'),
            duration: Duration(milliseconds: 900),
          ));
      }
      return;
    }

    // 3. 패(Ko) 검사: 직전 반상과 완전히 동일한 형태로 복귀 금지
    final nextHash = _serializeBoard(nextBoard);
    if (previousBoardHash != null && nextHash == previousBoardHash) {
      if (!isRemote) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(
            content: Text('패(Ko) 규칙에 의해 바로 되따낼 수 없습니다.'),
            duration: Duration(milliseconds: 1000),
          ));
      }
      return;
    }

    final currentHash = _serializeBoard(board);
    setState(() {
      previousBoardHash = currentHash;
      board = nextBoard;
      lastMove = Point(r, c);
      consecutivePasses = 0;
      if (myColor == BadukStone.black) {
        blackCaptures += capturedCount;
      } else {
        whiteCaptures += capturedCount;
      }
      currentTurn = enemyColor;
    });

    if (!isRemote && widget.bleManager != null) {
      widget.bleManager!.sendMessage('$r,$c', mode: widget.mode);
    }
  }

  // [6-003] 한 수 쉼(Pass) 및 연속 2회 패스 시 중국식 면적 계가 + 대형 팝업
  void _handlePass({required bool isRemote}) {
    if (!isRemote && !_canControlCurrentTurn) return;

    ({String title, String detail, BadukStone winner})? scoreResult;

    setState(() {
      consecutivePasses++;
      lastMove = null;
      if (consecutivePasses >= 2) {
        scoreResult = _calculateChineseScore();
        resultMessage = scoreResult!.title;
      } else {
        currentTurn = currentTurn == BadukStone.black ? BadukStone.white : BadukStone.black;
      }
    });

    if (!isRemote && widget.bleManager != null) {
      widget.bleManager!.sendMessage('PASS', mode: widget.mode);
    }

    if (scoreResult != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _showScorePopup(scoreResult!.title, scoreResult!.detail, scoreResult!.winner);
      });
    }
  }

  // 중국식 계가 (반상 돌 수 + 둘러싼 빈 교차점 + 덤 6.5집)
  ({String title, String detail, BadukStone winner}) _calculateChineseScore() {
    double blackArea = 0;
    double whiteArea = 6.5; // 백 덤 6.5집
    final visitedEmpty = <Point<int>>{};

    for (int r = 0; r < widget.boardSize; r++) {
      for (int c = 0; c < widget.boardSize; c++) {
        final stone = board[r][c];
        if (stone == BadukStone.black) {
          blackArea += 1;
        } else if (stone == BadukStone.white) {
          whiteArea += 1;
        } else {
          final pt = Point(r, c);
          if (visitedEmpty.contains(pt)) continue;

          final region = <Point<int>>{pt};
          final queue = Queue<Point<int>>()..add(pt);
          bool touchesBlack = false;
          bool touchesWhite = false;
          const dirs = [[-1, 0], [1, 0], [0, -1], [0, 1]];

          while (queue.isNotEmpty) {
            final cur = queue.removeFirst();
            for (final d in dirs) {
              final nr = cur.x + d[0];
              final nc = cur.y + d[1];
              if (nr < 0 || nr >= widget.boardSize || nc < 0 || nc >= widget.boardSize) continue;
              final cell = board[nr][nc];
              if (cell == BadukStone.black) {
                touchesBlack = true;
              } else if (cell == BadukStone.white) {
                touchesWhite = true;
              } else {
                final nPt = Point(nr, nc);
                if (!region.contains(nPt)) {
                  region.add(nPt);
                  queue.add(nPt);
                }
              }
            }
          }
          visitedEmpty.addAll(region);
          if (touchesBlack && !touchesWhite) blackArea += region.length;
          if (touchesWhite && !touchesBlack) whiteArea += region.length;
        }
      }
    }

    final diff = (blackArea - whiteArea).abs();
    final winner = blackArea > whiteArea ? BadukStone.black : BadukStone.white;
    final winnerLabel = winner == BadukStone.black ? '흑돌(●)' : '백돌(○)';
    return (
      title: '$winnerLabel ${diff.toStringAsFixed(1)}집 승!',
      detail: '흑 ${blackArea.toStringAsFixed(1)}집 vs 백 ${whiteArea.toStringAsFixed(1)}집 (덤 6.5집 포함)',
      winner: winner,
    );
  }

  // [6-003] 오목·체스와 동일한 규격의 대형 계가 결과 팝업
  void _showScorePopup(String title, String detail, BadukStone winner) {
    if (!mounted) return;
    final accentColor = winner == BadukStone.black
        ? const Color(0xFF212121)
        : const Color(0xFF455A64);

    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: '바둑 계가 결과',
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
                      '계가 완료 · 대국 종료',
                      style: TextStyle(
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
                      fontSize: 40,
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
                        child: const Text('바둑판 보기', style: TextStyle(fontWeight: FontWeight.bold)),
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

  @override
  void dispose() {
    _bleMsgSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final turnLabel = resultMessage ??
        '${currentTurn == BadukStone.black ? "흑(●)" : "백(○)"} 차례  |  사석 흑:$blackCaptures 백:$whiteCaptures';

    return Scaffold(
      backgroundColor: const Color(0xFFF5E6C8),
      appBar: AppBar(
        title: Text(turnLabel, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
        backgroundColor: currentTurn == BadukStone.black
            ? const Color(0xFF263238)
            : const Color(0xFF546E7A),
        foregroundColor: Colors.white,
        actions: [
          if (resultMessage == null)
            TextButton(
              onPressed: _canControlCurrentTurn ? () => _handlePass(isRemote: false) : null,
              child: const Text('한수쉼', style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold)),
            ),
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
            margin: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFDEB887),
              border: Border.all(color: const Color(0xFF5D3A1A), width: 3),
              boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 8)],
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final cellSize = constraints.maxWidth / widget.boardSize;
                return Stack(
                  children: [
                    CustomPaint(
                      size: Size(constraints.maxWidth, constraints.maxHeight),
                      painter: BadukBoardPainter(boardSize: widget.boardSize),
                    ),
                    for (int r = 0; r < widget.boardSize; r++)
                      for (int c = 0; c < widget.boardSize; c++)
                        _buildIntersection(r, c, cellSize),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildIntersection(int r, int c, double cellSize) {
    final stone = board[r][c];
    final isLast = lastMove?.x == r && lastMove?.y == c;

    return Positioned(
      left: c * cellSize,
      top: r * cellSize,
      width: cellSize,
      height: cellSize,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _tryPlaceStone(r, c, isRemote: false),
        child: Center(
          child: stone != null
              ? Container(
                  width: cellSize * 0.88,
                  height: cellSize * 0.88,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      center: const Alignment(-0.3, -0.3),
                      colors: stone == BadukStone.black
                          ? [const Color(0xFF424242), const Color(0xFF0A0A0A)]
                          : [Colors.white, const Color(0xFFE0E0E0)],
                    ),
                    border: Border.all(
                      color: stone == BadukStone.black ? Colors.black : Colors.grey.shade500,
                      width: 0.8,
                    ),
                    boxShadow: const [
                      BoxShadow(color: Colors.black38, blurRadius: 2, offset: Offset(1, 1)),
                    ],
                  ),
                  child: isLast
                      ? Center(
                          child: Container(
                            width: cellSize * 0.25,
                            height: cellSize * 0.25,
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

// [6-002] 19/13/9줄 바둑판 격자 및 화점 렌더링
class BadukBoardPainter extends CustomPainter {
  final int boardSize;
  BadukBoardPainter({required this.boardSize});

  @override
  void paint(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..color = const Color(0xFF4E342E)
      ..strokeWidth = boardSize == 19 ? 1.0 : 1.3;

    final cell = size.width / boardSize;
    final start = 0.5 * cell;
    final end = (boardSize - 0.5) * cell;

    for (int i = 0; i < boardSize; i++) {
      final pos = (i + 0.5) * cell;
      canvas.drawLine(Offset(start, pos), Offset(end, pos), linePaint);
      canvas.drawLine(Offset(pos, start), Offset(pos, end), linePaint);
    }

    final dotPaint = Paint()..color = const Color(0xFF3E2723);
    final stars = <List<int>>[];
    if (boardSize == 19) {
      for (final r in [3, 9, 15]) {
        for (final c in [3, 9, 15]) {
          stars.add([r, c]);
        }
      }
    } else if (boardSize == 13) {
      stars.addAll([
        [3, 3], [3, 9], [6, 6], [9, 3], [9, 9],
      ]);
    } else if (boardSize == 9) {
      stars.addAll([
        [2, 2], [2, 6], [4, 4], [6, 2], [6, 6],
      ]);
    }

    for (final pt in stars) {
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