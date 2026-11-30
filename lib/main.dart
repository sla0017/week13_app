import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

void main() {
  runApp(const BrickBreakerApp());
}

class BrickBreakerApp extends StatelessWidget {
  const BrickBreakerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Flutter 벽돌깨기',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0F172A),
      ),
      home: const BrickBreakerPage(),
    );
  }
}

enum GameState { ready, playing, paused, gameOver, victory }

class Brick {
  final Rect rect;
  int hp;
  final int maxHp;
  final Color color;
  final int points;

  Brick({
    required this.rect,
    required this.hp,
    required this.color,
    required this.points,
  }) : maxHp = hp;

  bool get isDestroyed => hp <= 0;
}

class BrickBreakerPage extends StatefulWidget {
  const BrickBreakerPage({super.key});

  @override
  State<BrickBreakerPage> createState() => _BrickBreakerPageState();
}

class _BrickBreakerPageState extends State<BrickBreakerPage>
    with SingleTickerProviderStateMixin {
  // 논리적 게임 해상도 (모든 기기에서 동일한 비율로 스케일링)
  static const double boardWidth = 400.0;
  static const double boardHeight = 600.0;

  // 패들 설정
  static const double paddleWidth = 86.0;
  static const double paddleHeight = 14.0;
  static const double paddleY = 552.0;
  static const double paddleKeyboardSpeed = 460.0;

  // 공 설정
  static const double ballRadius = 8.0;
  static const double initialBallSpeed = 360.0;
  static const double maxBallSpeed = 540.0;

  // 벽돌 배치 설정
  static const int brickRows = 6;
  static const int brickCols = 8;
  static const double brickSidePadding = 16.0;
  static const double brickTopOffset = 56.0;
  static const double brickGap = 6.0;
  static const double brickHeight = 20.0;

  late final Ticker _ticker;
  final FocusNode _focusNode = FocusNode();
  final Set<LogicalKeyboardKey> _pressedKeys = {};
  final Random _random = Random();

  Duration? _lastElapsed;
  GameState _gameState = GameState.ready;

  double _paddleX = boardWidth / 2;
  double _ballX = boardWidth / 2;
  double _ballY = paddleY - ballRadius - 1;
  double _ballVx = 0;
  double _ballVy = 0;
  double _currentSpeed = initialBallSpeed;

  int _score = 0;
  int _lives = 3;
  int _combo = 0;
  List<Brick> _bricks = [];

  @override
  void initState() {
    super.initState();
    _initGame();
    _ticker = createTicker(_onTick)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _initGame() {
    _score = 0;
    _lives = 3;
    _combo = 0;
    _currentSpeed = initialBallSpeed;
    _gameState = GameState.ready;
    _createBricks();
    _resetPaddleAndBall();
  }

  void _createBricks() {
    final List<Brick> created = [];
    const List<Color> rowColors = [
      Color(0xFFF43F5E), // 1행: 내구도 2 (루비)
      Color(0xFFFB923C), // 2행: 내구도 2 (오렌지)
      Color(0xFFFACC15), // 3행: 내구도 1 (옐로우)
      Color(0xFF4ADE80), // 4행: 내구도 1 (그린)
      Color(0xFF38BDF8), // 5행: 내구도 1 (스카이)
      Color(0xFFA78BFA), // 6행: 내구도 1 (바이올렛)
    ];

    final double totalGap = brickGap * (brickCols - 1);
    final double brickWidth =
        (boardWidth - (brickSidePadding * 2) - totalGap) / brickCols;

    for (int row = 0; row < brickRows; row++) {
      final int hp = row < 2 ? 2 : 1;
      final int points = (brickRows - row) * 10;
      for (int col = 0; col < brickCols; col++) {
        final double left = brickSidePadding + col * (brickWidth + brickGap);
        final double top = brickTopOffset + row * (brickHeight + brickGap);
        created.add(
          Brick(
            rect: Rect.fromLTWH(left, top, brickWidth, brickHeight),
            hp: hp,
            color: rowColors[row % rowColors.length],
            points: points,
          ),
        );
      }
    }
    _bricks = created;
  }

  void _resetPaddleAndBall() {
    _paddleX = boardWidth / 2;
    _ballX = _paddleX;
    _ballY = paddleY - ballRadius - 1;
    _ballVx = 0;
    _ballVy = 0;
    _combo = 0;
  }

  void _launchBall() {
    if (_gameState != GameState.ready) return;
    // 위쪽 방향(-65도 ~ -115도 사이)으로 랜덤 발사
    final double angle = -pi / 2 + (_random.nextDouble() - 0.5) * 0.7;
    _ballVx = cos(angle) * _currentSpeed;
    _ballVy = sin(angle) * _currentSpeed;
    setState(() {
      _gameState = GameState.playing;
    });
  }

  void _togglePause() {
    if (_gameState == GameState.playing) {
      setState(() => _gameState = GameState.paused);
    } else if (_gameState == GameState.paused) {
      setState(() => _gameState = GameState.playing);
    }
  }

  void _onTick(Duration elapsed) {
    if (_lastElapsed == null) {
      _lastElapsed = elapsed;
      return;
    }

    // 프레임 드랍 시 물리 관통 방지를 위해 최대 dt 제한
    final double dt = ((elapsed - _lastElapsed!).inMicroseconds / 1000000.0)
        .clamp(0.0, 0.033);
    _lastElapsed = elapsed;

    if (_gameState != GameState.ready && _gameState != GameState.playing) {
      return;
    }

    bool needsUpdate = false;

    // 1. 키보드 패들 이동 처리
    double moveDir = 0;
    if (_pressedKeys.contains(LogicalKeyboardKey.arrowLeft) ||
        _pressedKeys.contains(LogicalKeyboardKey.keyA)) {
      moveDir -= 1;
    }
    if (_pressedKeys.contains(LogicalKeyboardKey.arrowRight) ||
        _pressedKeys.contains(LogicalKeyboardKey.keyD)) {
      moveDir += 1;
    }

    if (moveDir != 0) {
      _movePaddle(_paddleX + moveDir * paddleKeyboardSpeed * dt);
      needsUpdate = true;
    }

    // 2. 발사 대기 상태면 공이 패들 위를 따라다님
    if (_gameState == GameState.ready) {
      _ballX = _paddleX;
      _ballY = paddleY - ballRadius - 1;
      if (needsUpdate) setState(() {});
      return;
    }

    // 3. 공 이동 및 충돌 처리 (터널링 방지를 위해 2단계 서브스텝 적용)
    const int subSteps = 2;
    final double subDt = dt / subSteps;
    for (int step = 0; step < subSteps; step++) {
      if (_gameState != GameState.playing) break;
      _updatePhysics(subDt);
    }

    setState(() {});
  }

  void _movePaddle(double targetX) {
    const double minX = paddleWidth / 2;
    const double maxX = boardWidth - paddleWidth / 2;
    _paddleX = targetX.clamp(minX, maxX);
    if (_gameState == GameState.ready) {
      _ballX = _paddleX;
    }
  }

  void _updatePhysics(double dt) {
    _ballX += _ballVx * dt;
    _ballY += _ballVy * dt;

    // 좌우 벽 충돌
    if (_ballX - ballRadius <= 0) {
      _ballX = ballRadius;
      _ballVx = _ballVx.abs();
    } else if (_ballX + ballRadius >= boardWidth) {
      _ballX = boardWidth - ballRadius;
      _ballVx = -_ballVx.abs();
    }

    // 상단 벽 충돌
    if (_ballY - ballRadius <= 0) {
      _ballY = ballRadius;
      _ballVy = _ballVy.abs();
    }

    // 바닥 낙하 (생명 감소)
    if (_ballY - ballRadius > boardHeight) {
      _lives--;
      if (_lives <= 0) {
        _gameState = GameState.gameOver;
      } else {
        _gameState = GameState.ready;
        _resetPaddleAndBall();
      }
      return;
    }

    // 패들 충돌 검사 (공이 아래로 내려오는 중일 때만)
    final Rect paddleRect = Rect.fromCenter(
      center: Offset(_paddleX, paddleY + paddleHeight / 2),
      width: paddleWidth,
      height: paddleHeight,
    );

    if (_ballVy > 0 &&
        _circleIntersectsRect(_ballX, _ballY, ballRadius, paddleRect)) {
      _ballY = paddleRect.top - ballRadius;
      _combo = 0;

      // 패들 맞은 위치에 따라 반사각 조절 (-1.0: 왼쪽 끝 ~ +1.0: 오른쪽 끝)
      final double hitOffset = ((_ballX - _paddleX) / (paddleWidth / 2)).clamp(
        -0.95,
        0.95,
      );
      final double bounceAngle = -pi / 2 + hitOffset * (pi / 3); // 최대 60도 각도

      _ballVx = cos(bounceAngle) * _currentSpeed;
      _ballVy = sin(bounceAngle) * _currentSpeed;
    }

    // 벽돌 충돌 검사 (한 서브스텝당 1개 벽돌만 처리하여 모서리 이중 반사 방지)
    for (final brick in _bricks) {
      if (brick.isDestroyed) continue;
      if (_circleIntersectsRect(_ballX, _ballY, ballRadius, brick.rect)) {
        _resolveBrickCollision(brick);
        break;
      }
    }
  }

  bool _circleIntersectsRect(double cx, double cy, double r, Rect rect) {
    final double closestX = cx.clamp(rect.left, rect.right);
    final double closestY = cy.clamp(rect.top, rect.bottom);
    final double dx = cx - closestX;
    final double dy = cy - closestY;
    return (dx * dx + dy * dy) <= (r * r);
  }

  void _resolveBrickCollision(Brick brick) {
    final Rect r = brick.rect;
    final double overlapLeft = (_ballX + ballRadius) - r.left;
    final double overlapRight = r.right - (_ballX - ballRadius);
    final double overlapTop = (_ballY + ballRadius) - r.top;
    final double overlapBottom = r.bottom - (_ballY - ballRadius);

    final double minOverlapX = min(overlapLeft, overlapRight);
    final double minOverlapY = min(overlapTop, overlapBottom);

    if (minOverlapX < minOverlapY) {
      // 좌우 측면 충돌
      if (overlapLeft < overlapRight) {
        _ballX = r.left - ballRadius;
        _ballVx = -_ballVx.abs();
      } else {
        _ballX = r.right + ballRadius;
        _ballVx = _ballVx.abs();
      }
    } else {
      // 상하 면 충돌
      if (overlapTop < overlapBottom) {
        _ballY = r.top - ballRadius;
        _ballVy = -_ballVy.abs();
      } else {
        _ballY = r.bottom + ballRadius;
        _ballVy = _ballVy.abs();
      }
    }

    brick.hp--;
    _combo++;
    _score += brick.points + (_combo - 1) * 5;

    // 벽돌을 깰 때마다 공 속도 점진적 증가
    if (brick.isDestroyed) {
      _currentSpeed = (_currentSpeed + 3.5).clamp(
        initialBallSpeed,
        maxBallSpeed,
      );
      final double currentMag = sqrt(_ballVx * _ballVx + _ballVy * _ballVy);
      if (currentMag > 0) {
        _ballVx = (_ballVx / currentMag) * _currentSpeed;
        _ballVy = (_ballVy / currentMag) * _currentSpeed;
      }
    }

    // 모든 벽돌 파괴 시 승리
    if (_bricks.every((b) => b.isDestroyed)) {
      _gameState = GameState.victory;
    }
  }

  void _handleKeyEvent(KeyEvent event) {
    if (event is KeyDownEvent) {
      _pressedKeys.add(event.logicalKey);

      if (event.logicalKey == LogicalKeyboardKey.space ||
          event.logicalKey == LogicalKeyboardKey.enter) {
        if (_gameState == GameState.ready) {
          _launchBall();
        } else if (_gameState == GameState.gameOver ||
            _gameState == GameState.victory) {
          setState(_initGame);
        }
      } else if (event.logicalKey == LogicalKeyboardKey.keyP ||
          event.logicalKey == LogicalKeyboardKey.escape) {
        _togglePause();
      }
    } else if (event is KeyUpEvent) {
      _pressedKeys.remove(event.logicalKey);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Focus(
          focusNode: _focusNode,
          autofocus: true,
          onFocusChange: (hasFocus) {
            if (!hasFocus) _pressedKeys.clear();
          },
          onKeyEvent: (node, event) {
            _handleKeyEvent(event);
            return KeyEventResult.handled;
          },
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // 상단 HUD (점수, 생명, 일시정지 버튼)
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: _buildHeader(),
                  ),
                  const SizedBox(height: 12),
                  // 메인 게임 보드
                  Expanded(
                    child: Center(
                      child: AspectRatio(
                        aspectRatio: boardWidth / boardHeight,
                        child: FittedBox(
                          fit: BoxFit.contain,
                          child: SizedBox(
                            width: boardWidth,
                            height: boardHeight,
                            child: _buildGameBoard(),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  // 하단 조작 안내
                  Text(
                    '이동: 마우스/터치 드래그 또는 ← → (A/D)  |  발사: 탭 / Space',
                    style: TextStyle(
                      color: Colors.blueGrey.shade400,
                      fontSize: 12,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // 점수 및 콤보 표시
          Row(
            children: [
              const Icon(Icons.bolt, color: Color(0xFFFACC15), size: 20),
              const SizedBox(width: 6),
              Text(
                '$_score',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                ),
              ),
              if (_combo > 1) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF38BDF8).withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '${_combo}x',
                    style: const TextStyle(
                      color: Color(0xFF38BDF8),
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ],
          ),
          // 남은 생명 및 일시정지 버튼
          Row(
            children: [
              Row(
                children: List.generate(3, (index) {
                  final bool active = index < _lives;
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Icon(
                      active ? Icons.favorite : Icons.favorite_border,
                      color: active
                          ? const Color(0xFFF43F5E)
                          : Colors.white.withValues(alpha: 0.2),
                      size: 20,
                    ),
                  );
                }),
              ),
              const SizedBox(width: 12),
              IconButton(
                onPressed:
                    (_gameState == GameState.playing ||
                        _gameState == GameState.paused)
                    ? _togglePause
                    : null,
                icon: Icon(
                  _gameState == GameState.paused
                      ? Icons.play_arrow_rounded
                      : Icons.pause_rounded,
                ),
                tooltip: '일시정지 (P)',
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildGameBoard() {
    return GestureDetector(
      onTapDown: (details) {
        _focusNode.requestFocus();
        if (_gameState == GameState.ready) {
          _movePaddle(details.localPosition.dx);
          _launchBall();
        } else if (_gameState == GameState.playing) {
          _movePaddle(details.localPosition.dx);
        }
      },
      onHorizontalDragUpdate: (details) {
        if (_gameState == GameState.ready || _gameState == GameState.playing) {
          _movePaddle(_paddleX + details.delta.dx);
        }
      },
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF1E293B),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: const Color(0xFF38BDF8).withValues(alpha: 0.3),
            width: 2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.4),
              blurRadius: 16,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Stack(
            children: [
              CustomPaint(
                size: const Size(boardWidth, boardHeight),
                painter: _BrickBreakerPainter(
                  bricks: _bricks,
                  paddleX: _paddleX,
                  paddleY: paddleY,
                  paddleWidth: paddleWidth,
                  paddleHeight: paddleHeight,
                  ballX: _ballX,
                  ballY: _ballY,
                  ballRadius: ballRadius,
                ),
              ),
              if (_gameState == GameState.ready)
                _buildCenterHint('화면을 탭하거나 Space 키를 눌러 시작'),
              if (_gameState == GameState.paused)
                _buildOverlay(
                  title: '일시정지',
                  subtitle: '계속하려면 아래 버튼을 누르세요',
                  buttonText: '계속하기',
                  accentColor: const Color(0xFF38BDF8),
                  onPressed: _togglePause,
                ),
              if (_gameState == GameState.gameOver)
                _buildOverlay(
                  title: 'GAME OVER',
                  subtitle: '최종 점수: $_score점',
                  buttonText: '다시 도전하기',
                  accentColor: const Color(0xFFF43F5E),
                  onPressed: () => setState(_initGame),
                ),
              if (_gameState == GameState.victory)
                _buildOverlay(
                  title: 'STAGE CLEAR!',
                  subtitle: '모든 벽돌 파괴! 최종 점수: $_score점',
                  buttonText: '새 게임 시작',
                  accentColor: const Color(0xFF4ADE80),
                  onPressed: () => setState(_initGame),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCenterHint(String text) {
    return Positioned(
      bottom: 110,
      left: 0,
      right: 0,
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            text,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOverlay({
    required String title,
    required String subtitle,
    required String buttonText,
    required Color accentColor,
    required VoidCallback onPressed,
  }) {
    return Container(
      color: const Color(0xFF0F172A).withValues(alpha: 0.82),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              style: TextStyle(
                color: accentColor,
                fontSize: 32,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.5,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              style: const TextStyle(color: Colors.white70, fontSize: 16),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: onPressed,
              style: ElevatedButton.styleFrom(
                backgroundColor: accentColor,
                foregroundColor: const Color(0xFF0F172A),
                padding: const EdgeInsets.symmetric(
                  horizontal: 28,
                  vertical: 14,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                buttonText,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BrickBreakerPainter extends CustomPainter {
  final List<Brick> bricks;
  final double paddleX;
  final double paddleY;
  final double paddleWidth;
  final double paddleHeight;
  final double ballX;
  final double ballY;
  final double ballRadius;

  _BrickBreakerPainter({
    required this.bricks,
    required this.paddleX,
    required this.paddleY,
    required this.paddleWidth,
    required this.paddleHeight,
    required this.ballX,
    required this.ballY,
    required this.ballRadius,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // 1. 배경 미세 그리드
    final Paint gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.03)
      ..strokeWidth = 1;
    for (double x = 40; x < size.width; x += 40) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 40; y < size.height; y += 40) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    // 2. 벽돌 그리기
    for (final brick in bricks) {
      if (brick.isDestroyed) continue;

      final RRect rRect = RRect.fromRectAndRadius(
        brick.rect,
        const Radius.circular(5),
      );

      final Paint brickPaint = Paint()
        ..color = brick.hp < brick.maxHp
            ? brick.color.withValues(alpha: 0.55)
            : brick.color;
      canvas.drawRRect(rRect, brickPaint);

      // 상단 하이라이트 라인
      final Paint highlightPaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.25)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2;
      canvas.drawRRect(rRect.deflate(0.6), highlightPaint);

      // 내구도가 2인 벽돌 표시
      if (brick.hp == 2) {
        final Paint innerDot = Paint()
          ..color = Colors.white.withValues(alpha: 0.6);
        canvas.drawCircle(brick.rect.center, 2.5, innerDot);
      }
    }

    // 3. 패들 그리기
    final Rect paddleRect = Rect.fromCenter(
      center: Offset(paddleX, paddleY + paddleHeight / 2),
      width: paddleWidth,
      height: paddleHeight,
    );
    final RRect paddleRRect = RRect.fromRectAndRadius(
      paddleRect,
      const Radius.circular(7),
    );

    final Paint paddlePaint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFF38BDF8), Color(0xFF818CF8)],
      ).createShader(paddleRect);
    canvas.drawRRect(paddleRRect, paddlePaint);

    // 4. 공 그리기 (은은한 글로우 효과 포함)
    final Offset ballCenter = Offset(ballX, ballY);
    final Paint glowPaint = Paint()
      ..color = const Color(0xFF38BDF8).withValues(alpha: 0.35)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.drawCircle(ballCenter, ballRadius + 2, glowPaint);

    final Paint ballPaint = Paint()..color = Colors.white;
    canvas.drawCircle(ballCenter, ballRadius, ballPaint);
  }

  @override
  bool shouldRepaint(covariant _BrickBreakerPainter oldDelegate) => true;
}
