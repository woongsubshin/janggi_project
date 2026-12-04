import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import '../../core/ad_banner_widget.dart';
import '../../core/ble_manager.dart';

enum ChessSide { white, black }
enum ChessPieceType { king, queen, rook, bishop, knight, pawn }
enum ChessPieceStyle { flat2D, shaded3D } // [5-002] 2D 평면 / 3D 입체 음영 기물 스타일 옵션

class ChessPiece {
  final ChessSide side;
  final ChessPieceType type;
  final bool hasMoved;

  const ChessPiece(this.side, this.type, {this.hasMoved = false});

  ChessPiece copyWith({bool? hasMoved}) =>
      ChessPiece(side, type, hasMoved: hasMoved ?? this.hasMoved);

  // 2D 모드용 외곽선/채움 유니코드 기호
  String get flatSymbol {
    if (side == ChessSide.white) {
      switch (type) {
        case ChessPieceType.king:
          return '♔';
        case ChessPieceType.queen:
          return '♕';
        case ChessPieceType.rook:
          return '♖';
        case ChessPieceType.bishop:
          return '♗';
        case ChessPieceType.knight:
          return '♘';
        case ChessPieceType.pawn:
          return '♙';
      }
    } else {
      switch (type) {
        case ChessPieceType.king:
          return '♚';
        case ChessPieceType.queen:
          return '♛';
        case ChessPieceType.rook:
          return '♜';
        case ChessPieceType.bishop:
          return '♝';
        case ChessPieceType.knight:
          return '♞';
        case ChessPieceType.pawn:
          return '♟';
      }
    }
  }

  // 3D 입체 음영 모드용 솔리드 실루엣 기호 (백/흑 모두 채움 형태 기반에 재질·광원 적용)
  String get solidSymbol {
    switch (type) {
      case ChessPieceType.king:
        return '♚';
      case ChessPieceType.queen:
        return '♛';
      case ChessPieceType.rook:
        return '♜';
      case ChessPieceType.bishop:
        return '♝';
      case ChessPieceType.knight:
        return '♞';
      case ChessPieceType.pawn:
        return '♟';
    }
  }
}

class ChessGameScreen extends StatefulWidget {
  final GameMode mode;
  final BoardBleManager? bleManager;

  const ChessGameScreen({
    super.key,
    required this.mode,
    this.bleManager,
  });

  @override
  State<ChessGameScreen> createState() => _ChessGameScreenState();
}

class _ChessGameScreenState extends State<ChessGameScreen> {
  late List<List<ChessPiece?>> board;
  ChessSide currentTurn = ChessSide.white;
  ChessPieceStyle pieceStyle = ChessPieceStyle.shaded3D; // 기본값: 3D 입체 음영 스타일
  Point<int>? selectedPos;
  List<Point<int>> validMoves = [];
  Point<int>? lastFrom;
  Point<int>? lastTo;
  bool isInCheck = false;
  String? winnerMessage;
  StreamSubscription<String>? _bleMsgSub;

  @override
  void initState() {
    super.initState();
    _initBoard();
    _listenBleMoves();
  }

  void _initBoard() {
    board = List.generate(8, (_) => List.filled(8, null));
    const backRank = [
      ChessPieceType.rook,
      ChessPieceType.knight,
      ChessPieceType.bishop,
      ChessPieceType.queen,
      ChessPieceType.king,
      ChessPieceType.bishop,
      ChessPieceType.knight,
      ChessPieceType.rook,
    ];

    for (int c = 0; c < 8; c++) {
      board[0][c] = ChessPiece(ChessSide.black, backRank[c]);
      board[1][c] = const ChessPiece(ChessSide.black, ChessPieceType.pawn);
      board[6][c] = const ChessPiece(ChessSide.white, ChessPieceType.pawn);
      board[7][c] = ChessPiece(ChessSide.white, backRank[c]);
    }
    currentTurn = ChessSide.white;
    selectedPos = null;
    validMoves = [];
    lastFrom = null;
    lastTo = null;
    isInCheck = false;
    winnerMessage = null;
  }

  // [5-004] 공용 BLE 매니저로부터 상대방 착수 좌표("fr,fc-tr,tc") 수신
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
    if (widget.mode == GameMode.bleHost && currentTurn == ChessSide.white) return true;
    if (widget.mode == GameMode.bleGuest && currentTurn == ChessSide.black) return true;
    return false;
  }

  void _onCellTap(int r, int c) {
    if (!_canControlCurrentTurn) return;

    if (selectedPos != null && validMoves.any((p) => p.x == r && p.y == c)) {
      _executeMove(selectedPos!.x, selectedPos!.y, r, c, isRemote: false);
      return;
    }

    final piece = board[r][c];
    if (piece != null && piece.side == currentTurn) {
      setState(() {
        selectedPos = Point(r, c);
        validMoves = _getLegalMoves(r, c);
      });
    } else {
      setState(() {
        selectedPos = null;
        validMoves = [];
      });
    }
  }

  // [5-003][5-004] 착수 실행, 체크/체크메이트 판정 및 BLE 전송
  void _executeMove(int fr, int fc, int tr, int tc, {required bool isRemote}) {
    final piece = board[fr][fc];
    if (piece == null) return;

    final attacker = piece.side;
    final defender = attacker == ChessSide.white ? ChessSide.black : ChessSide.white;
    bool checkNow = false;
    bool gameEnded = false;

    setState(() {
      if (piece.type == ChessPieceType.king && (tc - fc).abs() == 2) {
        if (tc == 6) {
          board[fr][5] = board[fr][7]?.copyWith(hasMoved: true);
          board[fr][7] = null;
        } else if (tc == 2) {
          board[fr][3] = board[fr][0]?.copyWith(hasMoved: true);
          board[fr][0] = null;
        }
      }

      if (piece.type == ChessPieceType.pawn && (tr == 0 || tr == 7)) {
        board[tr][tc] = ChessPiece(piece.side, ChessPieceType.queen, hasMoved: true);
      } else {
        board[tr][tc] = piece.copyWith(hasMoved: true);
      }
      board[fr][fc] = null;

      lastFrom = Point(fr, fc);
      lastTo = Point(tr, tc);
      selectedPos = null;
      validMoves = [];
      currentTurn = defender;

      checkNow = _isKingInCheck(board, defender);
      isInCheck = checkNow;
      final hasAnyMove = _hasAnyLegalMove(defender);

      if (!hasAnyMove) {
        gameEnded = true;
        if (checkNow) {
          winnerMessage = attacker == ChessSide.white ? '백(♔) 체크메이트 승리!' : '흑(♚) 체크메이트 승리!';
        } else {
          winnerMessage = '스테일메이트! 무승부!';
        }
      }
    });

    if (!isRemote && widget.bleManager != null) {
      widget.bleManager!.sendMessage('$fr,$fc-$tr,$tc', mode: widget.mode);
    }

    if (gameEnded && winnerMessage != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _showEndPopup(winnerMessage!, isDraw: !checkNow, winnerSide: attacker);
      });
    } else if (checkNow) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _showCheckPopup(attacker);
      });
    }
  }

  void _showCheckPopup(ChessSide attacker) {
    if (!mounted) return;
    final attackerName = attacker == ChessSide.white ? '백(♔)' : '흑(♚)';
    final accentColor = attacker == ChessSide.white ? const Color(0xFF37474F) : const Color(0xFF212121);

    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'CHECK',
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        Future.delayed(const Duration(milliseconds: 1300), () {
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
                  border: Border.all(color: const Color(0xFFB71C1C), width: 5),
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
                    const Text(
                      'CHECK!',
                      style: TextStyle(
                        fontSize: 54,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 3,
                        color: Color(0xFFB71C1C),
                        shadows: [
                          Shadow(color: Colors.black26, offset: Offset(2, 3), blurRadius: 4),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      '킹(King)이 위협받고 있습니다. 방어하세요!',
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

  void _showEndPopup(String title, {required bool isDraw, required ChessSide winnerSide}) {
    if (!mounted) return;
    final accentColor = isDraw
        ? const Color(0xFF546E7A)
        : (winnerSide == ChessSide.white ? const Color(0xFF37474F) : const Color(0xFF212121));

    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: '체스 종료',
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
                      isDraw ? '대국 종료 · 무승부' : '체크메이트 · 대국 종료',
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
                      fontSize: 34,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.5,
                      color: accentColor,
                      shadows: const [
                        Shadow(color: Colors.black26, offset: Offset(2, 3), blurRadius: 4),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    '수고하셨습니다! 훌륭한 대국이었습니다.',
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
                        child: const Text('체스판 보기', style: TextStyle(fontWeight: FontWeight.bold)),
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

  bool _hasAnyLegalMove(ChessSide side) {
    for (int r = 0; r < 8; r++) {
      for (int c = 0; c < 8; c++) {
        if (board[r][c]?.side == side && _getLegalMoves(r, c).isNotEmpty) {
          return true;
        }
      }
    }
    return false;
  }

  List<Point<int>> _getLegalMoves(int r, int c) {
    final piece = board[r][c];
    if (piece == null) return [];
    final pseudo = _getPseudoMoves(board, r, c, includeCastling: true);
    final legal = <Point<int>>[];

    for (final move in pseudo) {
      if (piece.type == ChessPieceType.king && (move.y - c).abs() == 2) {
        final passCol = (c + move.y) ~/ 2;
        final passSim = [
          for (final row in board) [...row]
        ];
        passSim[r][passCol] = piece;
        passSim[r][c] = null;
        if (_isKingInCheck(passSim, piece.side)) continue;
      }

      final sim = [
        for (final row in board) [...row]
      ];
      sim[move.x][move.y] = piece.copyWith(hasMoved: true);
      sim[r][c] = null;
      if (!_isKingInCheck(sim, piece.side)) {
        legal.add(move);
      }
    }
    return legal;
  }

  bool _isKingInCheck(List<List<ChessPiece?>> state, ChessSide side) {
    Point<int>? kingPos;
    for (int r = 0; r < 8; r++) {
      for (int c = 0; c < 8; c++) {
        final p = state[r][c];
        if (p != null && p.side == side && p.type == ChessPieceType.king) {
          kingPos = Point(r, c);
          break;
        }
      }
      if (kingPos != null) break;
    }
    if (kingPos == null) return false;

    final enemy = side == ChessSide.white ? ChessSide.black : ChessSide.white;
    for (int r = 0; r < 8; r++) {
      for (int c = 0; c < 8; c++) {
        if (state[r][c]?.side == enemy) {
          final attacks = _getPseudoMoves(state, r, c, includeCastling: false);
          if (attacks.any((m) => m.x == kingPos!.x && m.y == kingPos.y)) {
            return true;
          }
        }
      }
    }
    return false;
  }

  List<Point<int>> _getPseudoMoves(
    List<List<ChessPiece?>> state,
    int r,
    int c, {
    required bool includeCastling,
  }) {
    final piece = state[r][c];
    if (piece == null) return [];
    final moves = <Point<int>>[];
    bool inside(int nr, int nc) => nr >= 0 && nr < 8 && nc >= 0 && nc < 8;
    bool friendly(int nr, int nc) => state[nr][nc]?.side == piece.side;

    void slide(List<List<int>> dirs) {
      for (final d in dirs) {
        int nr = r + d[0], nc = c + d[1];
        while (inside(nr, nc)) {
          if (state[nr][nc] == null) {
            moves.add(Point(nr, nc));
          } else {
            if (!friendly(nr, nc)) moves.add(Point(nr, nc));
            break;
          }
          nr += d[0];
          nc += d[1];
        }
      }
    }

    switch (piece.type) {
      case ChessPieceType.pawn:
        final dir = piece.side == ChessSide.white ? -1 : 1;
        final startRow = piece.side == ChessSide.white ? 6 : 1;
        if (inside(r + dir, c) && state[r + dir][c] == null) {
          moves.add(Point(r + dir, c));
          if (r == startRow && state[r + dir * 2][c] == null) {
            moves.add(Point(r + dir * 2, c));
          }
        }
        for (final dc in [-1, 1]) {
          final nr = r + dir, nc = c + dc;
          if (inside(nr, nc) && state[nr][nc] != null && !friendly(nr, nc)) {
            moves.add(Point(nr, nc));
          }
        }
        break;

      case ChessPieceType.rook:
        slide([[-1, 0], [1, 0], [0, -1], [0, 1]]);
        break;

      case ChessPieceType.bishop:
        slide([[-1, -1], [-1, 1], [1, -1], [1, 1]]);
        break;

      case ChessPieceType.queen:
        slide([
          [-1, 0], [1, 0], [0, -1], [0, 1],
          [-1, -1], [-1, 1], [1, -1], [1, 1],
        ]);
        break;

      case ChessPieceType.knight:
        const jumps = [
          [-2, -1], [-2, 1], [-1, -2], [-1, 2],
          [1, -2], [1, 2], [2, -1], [2, 1],
        ];
        for (final j in jumps) {
          final nr = r + j[0], nc = c + j[1];
          if (inside(nr, nc) && !friendly(nr, nc)) moves.add(Point(nr, nc));
        }
        break;

      case ChessPieceType.king:
        for (int dr = -1; dr <= 1; dr++) {
          for (int dc = -1; dc <= 1; dc++) {
            if (dr == 0 && dc == 0) continue;
            final nr = r + dr, nc = c + dc;
            if (inside(nr, nc) && !friendly(nr, nc)) moves.add(Point(nr, nc));
          }
        }
        if (includeCastling && !piece.hasMoved && !_isKingInCheck(state, piece.side)) {
          final kRook = state[r][7];
          if (kRook != null &&
              kRook.type == ChessPieceType.rook &&
              !kRook.hasMoved &&
              state[r][5] == null &&
              state[r][6] == null) {
            moves.add(Point(r, 6));
          }
          final qRook = state[r][0];
          if (qRook != null &&
              qRook.type == ChessPieceType.rook &&
              !qRook.hasMoved &&
              state[r][1] == null &&
              state[r][2] == null &&
              state[r][3] == null) {
            moves.add(Point(r, 2));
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
    final isGuest = widget.mode == GameMode.bleGuest;
    String turnInfo = winnerMessage ??
        (currentTurn == ChessSide.white ? '백(♔) 차례' : '흑(♚) 차례');

    if (winnerMessage == null) {
      if (isInCheck) {
        turnInfo += ' [CHECK!]';
      } else if (widget.mode != GameMode.localPassAndPlay) {
        turnInfo += _canControlCurrentTurn ? ' (내 차례)' : ' (상대방 생각 중...)';
      }
    }

    final is3D = pieceStyle == ChessPieceStyle.shaded3D;

    return Scaffold(
      backgroundColor: const Color(0xFFF5E6C8),
      appBar: AppBar(
        title: Text(turnInfo, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
        backgroundColor: currentTurn == ChessSide.white
            ? const Color(0xFF455A64)
            : const Color(0xFF212121),
        foregroundColor: Colors.white,
        actions: [
          // [5-002] 2D / 3D 기물 스타일 선택 버튼
          PopupMenuButton<ChessPieceStyle>(
            tooltip: '2D / 3D Style',
            initialValue: pieceStyle,
            onSelected: (ChessPieceStyle selected) {
              setState(() => pieceStyle = selected);
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: ChessPieceStyle.shaded3D,
                child: Row(
                  children: [
                    Icon(
                      Icons.view_in_ar,
                      size: 18,
                      color: is3D ? const Color(0xFF8D5B2C) : Colors.black54,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '3D (Shadow)',
                      style: TextStyle(fontWeight: is3D ? FontWeight.bold : FontWeight.normal),
                    ),
                    if (is3D) ...[
                      const Spacer(),
                      const Icon(Icons.check, size: 16, color: Color(0xFF8D5B2C)),
                    ],
                  ],
                ),
              ),
              PopupMenuItem(
                value: ChessPieceStyle.flat2D,
                child: Row(
                  children: [
                    Icon(
                      Icons.crop_square,
                      size: 18,
                      color: !is3D ? const Color(0xFF8D5B2C) : Colors.black54,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '2D (Flat)',
                      style: TextStyle(fontWeight: !is3D ? FontWeight.bold : FontWeight.normal),
                    ),
                    if (!is3D) ...[
                      const Spacer(),
                      const Icon(Icons.check, size: 16, color: Color(0xFF8D5B2C)),
                    ],
                  ],
                ),
              ),
            ],
            child: Container(
              margin: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white54, width: 1),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(is3D ? Icons.view_in_ar : Icons.crop_square, size: 15, color: Colors.white),
                  const SizedBox(width: 4),
                  Text(
                    is3D ? '3D' : '2D',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
                  ),
                ],
              ),
            ),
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
            margin: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0xFF5D3A1A), width: 3.5),
              boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 8)],
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final cellSize = constraints.maxWidth / 8;
                return Stack(
                  children: [
                    for (int r = 0; r < 8; r++)
                      for (int c = 0; c < 8; c++)
                        _buildSquare(
                          displayR: isGuest ? 7 - r : r,
                          displayC: isGuest ? 7 - c : c,
                          actualR: r,
                          actualC: c,
                          cellSize: cellSize,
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

  // [5-002] 8×8 체스판 격자, 직전 이동 하이라이트 및 기물 렌더링
  Widget _buildSquare({
    required int displayR,
    required int displayC,
    required int actualR,
    required int actualC,
    required double cellSize,
  }) {
    final isLight = (actualR + actualC) % 2 == 0;
    final piece = board[actualR][actualC];
    final isSelected = selectedPos?.x == actualR && selectedPos?.y == actualC;
    final isLastSquare = (lastFrom?.x == actualR && lastFrom?.y == actualC) ||
        (lastTo?.x == actualR && lastTo?.y == actualC);
    final isTarget = validMoves.any((p) => p.x == actualR && p.y == actualC);

    Color bgColor = isLight ? const Color(0xFFF0D9B5) : const Color(0xFFB58863);
    if (isLastSquare) {
      bgColor = isLight ? const Color(0xFFCDD26A) : const Color(0xFFAAA23A);
    }
    if (isSelected) {
      bgColor = const Color(0xFFF6F669);
    }

    return Positioned(
      left: displayC * cellSize,
      top: displayR * cellSize,
      width: cellSize,
      height: cellSize,
      child: GestureDetector(
        onTap: () => _onCellTap(actualR, actualC),
        child: Container(
          color: bgColor,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (piece != null)
                pieceStyle == ChessPieceStyle.shaded3D
                    ? _build3DPiece(piece, cellSize, isSelected)
                    : _build2DPiece(piece, cellSize),
              if (isTarget)
                Container(
                  width: piece == null ? cellSize * 0.30 : cellSize * 0.85,
                  height: piece == null ? cellSize * 0.30 : cellSize * 0.85,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: piece == null ? Colors.black26 : Colors.transparent,
                    border: piece != null
                        ? Border.all(color: Colors.redAccent.withValues(alpha: 0.85), width: 3)
                        : null,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // 기존 2D 플랫 기물 렌더링
  Widget _build2DPiece(ChessPiece piece, double cellSize) {
    return Text(
      piece.flatSymbol,
      style: TextStyle(
        fontSize: cellSize * 0.72,
        height: 1.0,
        color: piece.side == ChessSide.white ? Colors.white : const Color(0xFF1A1A1A),
        shadows: [
          Shadow(
            color: piece.side == ChessSide.white ? Colors.black87 : Colors.white54,
            blurRadius: 2.5,
            offset: const Offset(0.5, 1.2),
          ),
        ],
      ),
    );
  }

  // 3D 입체 음영 체스 기물 렌더링 (바닥 접지 그림자 + 입체 바디 + 광택 하이라이트)
  Widget _build3DPiece(ChessPiece piece, double cellSize, bool isSelected) {
    final isWhite = piece.side == ChessSide.white;
    final liftOffset = isSelected ? -cellSize * 0.06 : 0.0;

    return Transform.translate(
      offset: Offset(0, liftOffset),
      child: SizedBox(
        width: cellSize * 0.88,
        height: cellSize * 0.88,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // 1. 체스판 위 바닥 접촉 타원 그림자 (Contact Shadow)
            Positioned(
              bottom: cellSize * 0.06,
              child: Container(
                width: cellSize * 0.62,
                height: cellSize * 0.18,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(cellSize),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isSelected ? 0.55 : 0.42),
                      blurRadius: isSelected ? 6 : 3.5,
                      spreadRadius: 0.5,
                    ),
                  ],
                ),
              ),
            ),
            // 2. 기물 3D 입체 외곽선 및 깊이감 그림자 레이어
            Text(
              piece.solidSymbol,
              style: TextStyle(
                fontSize: cellSize * 0.75,
                height: 1.0,
                color: isWhite ? const Color(0xFF4E342E) : const Color(0xFF000000),
                shadows: [
                  Shadow(
                    color: Colors.black.withValues(alpha: 0.55),
                    offset: Offset(cellSize * 0.03, cellSize * 0.05),
                    blurRadius: 3.0,
                  ),
                  Shadow(
                    color: isWhite ? const Color(0xFF3E2723) : const Color(0xFF78909C),
                    offset: const Offset(-0.8, -0.8),
                    blurRadius: 1.0,
                  ),
                ],
              ),
            ),
            // 3. 상아(백) / 흑단(흑) 방사형 입체 그라디언트 바디
            ShaderMask(
              blendMode: BlendMode.srcIn,
              shaderCallback: (bounds) {
                return RadialGradient(
                  center: const Alignment(-0.35, -0.45),
                  radius: 0.95,
                  colors: isWhite
                      ? const [
                          Color(0xFFFFFFFF), // 상단 좌측 정반사 하이라이트
                          Color(0xFFFFF8E7), // 따뜻한 상아빛 중간톤
                          Color(0xFFD7CCC8), // 하단 우측 음영
                        ]
                      : const [
                          Color(0xFF78909C), // 상단 좌측 광택 하이라이트
                          Color(0xFF263238), // 흑단 중간톤
                          Color(0xFF0A0A0A), // 하단 우측 깊은 그림자
                        ],
                  stops: const [0.0, 0.55, 1.0],
                ).createShader(bounds);
              },
              child: Text(
                piece.solidSymbol,
                style: TextStyle(
                  fontSize: cellSize * 0.72,
                  height: 1.0,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}