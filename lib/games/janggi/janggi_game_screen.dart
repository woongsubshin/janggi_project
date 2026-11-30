import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/ad_banner_widget.dart';
import '../../core/ble_manager.dart';

enum Team { cho, han }
enum PieceType { gung, cha, po, ma, sang, sa, jol }

class JanggiPiece {
  final Team team;
  final PieceType type;
  JanggiPiece(this.team, this.type);

  String get label {
    switch (type) {
      case PieceType.gung:
        return team == Team.cho ? '楚' : '漢';
      case PieceType.cha:
        return '車';
      case PieceType.po:
        return '包';
      case PieceType.ma:
        return '馬';
      case PieceType.sang:
        return '象';
      case PieceType.sa:
        return '士';
      case PieceType.jol:
        return team == Team.cho ? '卒' : '兵';
    }
  }
}

class JanggiGameScreen extends StatefulWidget {
  final GameMode mode;
  final BoardBleManager? bleManager;

  const JanggiGameScreen({
    super.key,
    required this.mode,
    this.bleManager,
  });

  @override
  State<JanggiGameScreen> createState() => _JanggiGameScreenState();
}

class _JanggiGameScreenState extends State<JanggiGameScreen> {
  late List<List<JanggiPiece?>> board;
  Team currentTurn = Team.cho;
  int? selectedRow;
  int? selectedCol;
  List<Point<int>> validMoves = [];
  StreamSubscription<String>? _bleMsgSub;
  String? winnerMessage;
  bool isInCheck = false;

  @override
  void initState() {
    super.initState();
    _initBoard();
    _listenBleMoves();
  }

  void _initBoard() {
    board = List.generate(10, (_) => List.filled(9, null));

    // 한나라 (상단: 0~3행)
    board[0][0] = JanggiPiece(Team.han, PieceType.cha);
    board[0][1] = JanggiPiece(Team.han, PieceType.sang);
    board[0][2] = JanggiPiece(Team.han, PieceType.ma);
    board[0][3] = JanggiPiece(Team.han, PieceType.sa);
    board[0][5] = JanggiPiece(Team.han, PieceType.sa);
    board[0][6] = JanggiPiece(Team.han, PieceType.sang);
    board[0][7] = JanggiPiece(Team.han, PieceType.ma);
    board[0][8] = JanggiPiece(Team.han, PieceType.cha);
    board[1][4] = JanggiPiece(Team.han, PieceType.gung);
    board[2][1] = JanggiPiece(Team.han, PieceType.po);
    board[2][7] = JanggiPiece(Team.han, PieceType.po);
    for (int c = 0; c <= 8; c += 2) {
      board[3][c] = JanggiPiece(Team.han, PieceType.jol);
    }

    // 초나라 (하단: 6~9행)
    board[9][0] = JanggiPiece(Team.cho, PieceType.cha);
    board[9][1] = JanggiPiece(Team.cho, PieceType.sang);
    board[9][2] = JanggiPiece(Team.cho, PieceType.ma);
    board[9][3] = JanggiPiece(Team.cho, PieceType.sa);
    board[9][5] = JanggiPiece(Team.cho, PieceType.sa);
    board[9][6] = JanggiPiece(Team.cho, PieceType.sang);
    board[9][7] = JanggiPiece(Team.cho, PieceType.ma);
    board[9][8] = JanggiPiece(Team.cho, PieceType.cha);
    board[8][4] = JanggiPiece(Team.cho, PieceType.gung);
    board[7][1] = JanggiPiece(Team.cho, PieceType.po);
    board[7][7] = JanggiPiece(Team.cho, PieceType.po);
    for (int c = 0; c <= 8; c += 2) {
      board[6][c] = JanggiPiece(Team.cho, PieceType.jol);
    }
  }

  // [2-004] 공용 BLE 매니저로부터 상대방 착수 좌표 수신
  void _listenBleMoves() {
    if (widget.mode == GameMode.localPassAndPlay || widget.bleManager == null) return;
    _bleMsgSub = widget.bleManager!.onMessageReceived.listen((data) {
      final parts = data.split('-');
      if (parts.length != 2) return;
      final from = parts[0].split(',').map(int.parse).toList();
      final to = parts[1].split(',').map(int.parse).toList();
      _executeMove(from[0], from[1], to[0], to[1], isRemote: true);
    });
  }

  bool get _canControlCurrentTurn {
    if (winnerMessage != null) return false;
    if (widget.mode == GameMode.localPassAndPlay) return true;
    if (widget.mode == GameMode.bleHost && currentTurn == Team.cho) return true;
    if (widget.mode == GameMode.bleGuest && currentTurn == Team.han) return true;
    return false;
  }

  void _onCellTap(int r, int c) {
    if (!_canControlCurrentTurn) return;

    if (selectedRow != null && selectedCol != null) {
      if (validMoves.any((p) => p.x == r && p.y == c)) {
        _executeMove(selectedRow!, selectedCol!, r, c, isRemote: false);
        return;
      }
    }

    final piece = board[r][c];
    if (piece != null && piece.team == currentTurn) {
      setState(() {
        selectedRow = r;
        selectedCol = c;
        validMoves = _getValidMoves(r, c);
      });
    } else {
      setState(() {
        selectedRow = null;
        selectedCol = null;
        validMoves = [];
      });
    }
  }

  // [3-003] 실시간 장군 감지 로직
  bool _isKingInCheck(Team defenderTeam) {
    Point<int>? kingPos;
    for (int r = 0; r < 10; r++) {
      for (int c = 0; c < 9; c++) {
        final p = board[r][c];
        if (p != null && p.team == defenderTeam && p.type == PieceType.gung) {
          kingPos = Point(r, c);
          break;
        }
      }
      if (kingPos != null) break;
    }
    if (kingPos == null) return false;

    final attackerTeam = defenderTeam == Team.cho ? Team.han : Team.cho;
    for (int r = 0; r < 10; r++) {
      for (int c = 0; c < 9; c++) {
        final p = board[r][c];
        if (p != null && p.team == attackerTeam) {
          final moves = _getValidMoves(r, c);
          if (moves.any((m) => m.x == kingPos!.x && m.y == kingPos.y)) {
            return true;
          }
        }
      }
    }
    return false;
  }

  // [3-003] '장이요!' 대형 팝업 알림
  void _showJangPopup(Team attackerTeam) {
    if (!mounted) return;
    final attackerName = attackerTeam == Team.cho ? '초나라(楚)' : '한나라(漢)';
    final accentColor = attackerTeam == Team.cho ? const Color(0xFF0D47A1) : const Color(0xFFB71C1C);

    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: '장이요',
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        Future.delayed(const Duration(milliseconds: 1400), () {
          if (dialogContext.mounted && Navigator.of(dialogContext).canPop()) {
            Navigator.of(dialogContext).pop();
          }
        });

        return Center(
          child: Material(
            color: Colors.transparent,
            child: GestureDetector(
              onTap: () {
                if (Navigator.of(dialogContext).canPop()) {
                  Navigator.of(dialogContext).pop();
                }
              },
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
                        '$attackerName의 공격!',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      '장이요!',
                      style: TextStyle(
                        fontSize: 58,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 4,
                        color: accentColor,
                        shadows: const [
                          Shadow(color: Colors.black26, offset: Offset(2, 3), blurRadius: 4),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      '궁(王)이 위험합니다. 방어하세요!',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF4E342E),
                      ),
                    ),
                  ],
                ),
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

  // [3-004] 착수 실행, 승패 판정 및 BLE 좌표 전송
  void _executeMove(int fr, int fc, int tr, int tc, {required bool isRemote}) {
    final movingPiece = board[fr][fc];
    final targetPiece = board[tr][tc];
    if (movingPiece == null) return;

    final attackerTeam = movingPiece.team;
    final defenderTeam = attackerTeam == Team.cho ? Team.han : Team.cho;
    bool calledJang = false;

    setState(() {
      board[tr][tc] = movingPiece;
      board[fr][fc] = null;
      selectedRow = null;
      selectedCol = null;
      validMoves = [];

      if (targetPiece != null && targetPiece.type == PieceType.gung) {
        winnerMessage = attackerTeam == Team.cho ? '초나라(楚) 승리!' : '한나라(漢) 승리!';
        isInCheck = false;
      } else {
        currentTurn = defenderTeam;
        calledJang = _isKingInCheck(defenderTeam);
        isInCheck = calledJang;
      }
    });

    if (!isRemote && widget.bleManager != null) {
      widget.bleManager!.sendMessage('$fr,$fc-$tr,$tc', mode: widget.mode);
    }

    if (calledJang && winnerMessage == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _showJangPopup(attackerTeam);
      });
    }
  }

  // [3-002] 정통 장기 기물 이동 규칙 엔진
  List<Point<int>> _getValidMoves(int r, int c) {
    final piece = board[r][c];
    if (piece == null) return [];
    final moves = <Point<int>>[];

    bool isInside(int nr, int nc) => nr >= 0 && nr < 10 && nc >= 0 && nc < 9;
    bool isFriendly(int nr, int nc) => board[nr][nc]?.team == piece.team;
    bool isInPalace(int nr, int nc, Team t) {
      if (nc < 3 || nc > 5) return false;
      return t == Team.han ? (nr >= 0 && nr <= 2) : (nr >= 7 && nr <= 9);
    }

    List<Point<int>> palaceDiagonals(int nr, int nc) {
      final res = <Point<int>>[];
      final centers = [const Point(1, 4), const Point(8, 4)];
      final corners = [
        const Point(0, 3), const Point(0, 5), const Point(2, 3), const Point(2, 5),
        const Point(7, 3), const Point(7, 5), const Point(9, 3), const Point(9, 5),
      ];
      final cur = Point(nr, nc);
      if (centers.contains(cur)) {
        res.addAll([
          Point(nr - 1, nc - 1), Point(nr - 1, nc + 1),
          Point(nr + 1, nc - 1), Point(nr + 1, nc + 1),
        ]);
      } else if (corners.contains(cur)) {
        res.add(nr <= 2 ? const Point(1, 4) : const Point(8, 4));
      }
      return res;
    }

    switch (piece.type) {
      case PieceType.gung:
      case PieceType.sa:
        const dirs = [[-1, 0], [1, 0], [0, -1], [0, 1]];
        for (var d in dirs) {
          int nr = r + d[0], nc = c + d[1];
          if (isInPalace(nr, nc, piece.team) && !isFriendly(nr, nc)) {
            moves.add(Point(nr, nc));
          }
        }
        for (var diag in palaceDiagonals(r, c)) {
          if (isInPalace(diag.x, diag.y, piece.team) && !isFriendly(diag.x, diag.y)) {
            moves.add(diag);
          }
        }
        break;

      case PieceType.jol:
        int forward = piece.team == Team.cho ? -1 : 1;
        final dirs = [[forward, 0], [0, -1], [0, 1]];
        for (var d in dirs) {
          int nr = r + d[0], nc = c + d[1];
          if (isInside(nr, nc) && !isFriendly(nr, nc)) moves.add(Point(nr, nc));
        }
        for (var diag in palaceDiagonals(r, c)) {
          if ((diag.x - r) == forward && !isFriendly(diag.x, diag.y)) {
            moves.add(diag);
          }
        }
        break;

      case PieceType.cha:
        const dirs = [[-1, 0], [1, 0], [0, -1], [0, 1]];
        for (var d in dirs) {
          int nr = r + d[0], nc = c + d[1];
          while (isInside(nr, nc)) {
            if (board[nr][nc] == null) {
              moves.add(Point(nr, nc));
            } else {
              if (!isFriendly(nr, nc)) moves.add(Point(nr, nc));
              break;
            }
            nr += d[0];
            nc += d[1];
          }
        }
        for (var diag in palaceDiagonals(r, c)) {
          if (!isFriendly(diag.x, diag.y)) {
            moves.add(diag);
            if ((diag.x == 1 || diag.x == 8) && diag.y == 4 && board[diag.x][diag.y] == null) {
              int farR = diag.x + (diag.x - r);
              int farC = diag.y + (diag.y - c);
              if (!isFriendly(farR, farC)) moves.add(Point(farR, farC));
            }
          }
        }
        break;

      case PieceType.po:
        const dirs = [[-1, 0], [1, 0], [0, -1], [0, 1]];
        for (var d in dirs) {
          int nr = r + d[0], nc = c + d[1];
          bool jumped = false;
          while (isInside(nr, nc)) {
            final target = board[nr][nc];
            if (!jumped) {
              if (target != null) {
                if (target.type == PieceType.po) break;
                jumped = true;
              }
            } else {
              if (target == null) {
                moves.add(Point(nr, nc));
              } else {
                if (!isFriendly(nr, nc) && target.type != PieceType.po) {
                  moves.add(Point(nr, nc));
                }
                break;
              }
            }
            nr += d[0];
            nc += d[1];
          }
        }
        for (var diag in palaceDiagonals(r, c)) {
          if ((diag.x == 1 || diag.x == 8) && diag.y == 4) {
            final bridge = board[diag.x][diag.y];
            if (bridge != null && bridge.type != PieceType.po) {
              int farR = diag.x + (diag.x - r);
              int farC = diag.y + (diag.y - c);
              final dest = board[farR][farC];
              if (dest == null || (!isFriendly(farR, farC) && dest.type != PieceType.po)) {
                moves.add(Point(farR, farC));
              }
            }
          }
        }
        break;

      case PieceType.ma:
        const steps = [
          [-1, 0, -2, -1], [-1, 0, -2, 1],
          [1, 0, 2, -1], [1, 0, 2, 1],
          [0, -1, -1, -2], [0, -1, 1, -2],
          [0, 1, -1, 2], [0, 1, 1, 2],
        ];
        for (var s in steps) {
          int mr = r + s[0], mc = c + s[1];
          int nr = r + s[2], nc = c + s[3];
          if (isInside(nr, nc) && board[mr][mc] == null && !isFriendly(nr, nc)) {
            moves.add(Point(nr, nc));
          }
        }
        break;

      case PieceType.sang:
        const steps = [
          [-1, 0, -2, -1, -3, -2], [-1, 0, -2, 1, -3, 2],
          [1, 0, 2, -1, 3, -2], [1, 0, 2, 1, 3, 2],
          [0, -1, -1, -2, -2, -3], [0, -1, 1, -2, 2, -3],
          [0, 1, -1, 2, -2, 3], [0, 1, 1, 2, 2, 3],
        ];
        for (var s in steps) {
          int m1r = r + s[0], m1c = c + s[1];
          int m2r = r + s[2], m2c = c + s[3];
          int nr = r + s[4], nc = c + s[5];
          if (isInside(nr, nc) &&
              board[m1r][m1c] == null &&
              board[m2r][m2c] == null &&
              !isFriendly(nr, nc)) {
            moves.add(Point(nr, nc));
          }
        }
        break;
    }
    return moves;
  }

  @override
  void dispose() {
    _bleMsgSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // [2-003] 게스트(후공) 접속 시 화면 180도 자동 반전
    final isGuest = widget.mode == GameMode.bleGuest;
    String turnInfo = winnerMessage ??
        (currentTurn == Team.cho ? '초나라(楚) 차례' : '한나라(漢) 차례');
    if (winnerMessage == null) {
      if (isInCheck) {
        turnInfo += ' [장군!]';
      } else if (widget.mode != GameMode.localPassAndPlay) {
        turnInfo += _canControlCurrentTurn ? ' (내 차례)' : ' (상대방 생각 중...)';
      }
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF5E6C8),
      appBar: AppBar(
        title: Text(turnInfo, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        backgroundColor: currentTurn == Team.cho ? const Color(0xFF1565C0) : const Color(0xFFC62828),
        foregroundColor: Colors.white,
        actions: [
          // [3-004] 로컬 대전 새 게임 초기화 버튼
          if (widget.mode == GameMode.localPassAndPlay)
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: '새 게임',
              onPressed: () {
                setState(() {
                  winnerMessage = null;
                  isInCheck = false;
                  currentTurn = Team.cho;
                  selectedRow = null;
                  validMoves = [];
                  _initBoard();
                });
              },
            )
        ],
      ),
      bottomNavigationBar: const SafeBannerAdWidget(),
      body: Center(
        child: AspectRatio(
          aspectRatio: 9 / 10,
          child: Container(
            margin: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFDEB887),
              border: Border.all(color: const Color(0xFF5D3A1A), width: 3),
              boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 8)],
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final cellW = constraints.maxWidth / 9;
                final cellH = constraints.maxHeight / 10;

                return Stack(
                  children: [
                    CustomPaint(
                      size: Size(constraints.maxWidth, constraints.maxHeight),
                      painter: JanggiBoardPainter(),
                    ),
                    for (int r = 0; r < 10; r++)
                      for (int c = 0; c < 9; c++)
                        _buildCell(
                          displayR: isGuest ? 9 - r : r,
                          displayC: isGuest ? 8 - c : c,
                          actualR: r,
                          actualC: c,
                          cellW: cellW,
                          cellH: cellH,
                        ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCell({
    required int displayR,
    required int displayC,
    required int actualR,
    required int actualC,
    required double cellW,
    required double cellH,
  }) {
    final piece = board[actualR][actualC];
    final isSelected = selectedRow == actualR && selectedCol == actualC;
    final isValidTarget = validMoves.any((p) => p.x == actualR && p.y == actualC);

    return Positioned(
      left: displayC * cellW,
      top: displayR * cellH,
      width: cellW,
      height: cellH,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _onCellTap(actualR, actualC),
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (piece != null)
              Container(
                width: cellW * 0.84,
                height: cellW * 0.84,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF8E7),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isSelected
                        ? Colors.amber
                        : (piece.team == Team.cho ? const Color(0xFF0D47A1) : const Color(0xFFB71C1C)),
                    width: isSelected ? 3.5 : 2.2,
                  ),
                  boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 3, offset: Offset(1, 2))],
                ),
                alignment: Alignment.center,
                child: Text(
                  piece.label,
                  style: TextStyle(
                    fontSize: piece.type == PieceType.gung ? cellW * 0.48 : cellW * 0.40,
                    fontWeight: FontWeight.w900,
                    color: piece.team == Team.cho ? const Color(0xFF0D47A1) : const Color(0xFFB71C1C),
                  ),
                ),
              ),
            if (isValidTarget)
              Container(
                width: cellW * 0.35,
                height: cellW * 0.35,
                decoration: BoxDecoration(
                  color: Colors.green.withValues(alpha: 0.75),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class Point<T> {
  final T x;
  final T y;
  const Point(this.x, this.y);
}

// [3-001] 9×10 장기판 및 궁성 대각선 렌더링
class JanggiBoardPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF4E342E)
      ..strokeWidth = 1.4;

    final cellW = size.width / 9;
    final cellH = size.height / 10;

    for (int r = 0; r < 10; r++) {
      final y = (r + 0.5) * cellH;
      canvas.drawLine(Offset(0.5 * cellW, y), Offset(8.5 * cellW, y), paint);
    }

    for (int c = 0; c < 9; c++) {
      final x = (c + 0.5) * cellW;
      canvas.drawLine(Offset(x, 0.5 * cellH), Offset(x, 9.5 * cellH), paint);
    }

    canvas.drawLine(Offset(3.5 * cellW, 0.5 * cellH), Offset(5.5 * cellW, 2.5 * cellH), paint);
    canvas.drawLine(Offset(5.5 * cellW, 0.5 * cellH), Offset(3.5 * cellW, 2.5 * cellH), paint);

    canvas.drawLine(Offset(3.5 * cellW, 7.5 * cellH), Offset(5.5 * cellW, 9.5 * cellH), paint);
    canvas.drawLine(Offset(5.5 * cellW, 7.5 * cellH), Offset(3.5 * cellW, 9.5 * cellH), paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}