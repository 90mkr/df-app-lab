part of 'main.dart';

// ---------------- 룰렛 원판 (12-02 대표님: 니즈콕 룰렛처럼 실감 나게) ----------------
// 칸: 따뜻한 파스텔 (가운데 밝게 → 바깥 진하게 입체) · 흰 칸 나눔 선
// 테두리: 콕플 빨강 둥근 띠 + 전구 (돌 때 번갈아 깜빡) · 바늘: 입체 핀 (칸을 넘을 때마다 톡 튕김)

const _kSeg = [Color(0xFFFFB9A3), Color(0xFFFFE08A), Color(0xFFBFE6A8), Color(0xFFFFCFA0), Color(0xFFFFC4D0), Color(0xFFA9DDC4), Color(0xFFFFD98F), Color(0xFFC9D8FF)];

/// 원판 그림. names 가 있으면 칸마다 가게 이름을 바깥→안쪽으로 (왼쪽 반은 뒤집혀 보이지 않게).
class KokPie extends CustomPainter {
  final int n, bulb;
  final int? win;
  final double angle;
  final List<String> names;
  KokPie({required this.n, required this.angle, this.win, this.bulb = -1, this.names = const []});

  @override
  void paint(Canvas c, Size s) {
    if (n == 0) return;
    final r = s.width / 2;
    final o = Offset(r, r);
    final rim = r * 0.085;
    final inner = r - rim;
    final seg = 2 * math.pi / n;
    // 바닥 그림자 (붕 떠 보이게, 고르게 퍼지게)
    c.drawCircle(o, r - 1, Paint()
      ..color = const Color(0x33401A10)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.06));
    c.save();
    c.translate(r, r);
    c.rotate(angle);
    final rect = Rect.fromCircle(center: Offset.zero, radius: inner);
    for (var i = 0; i < n; i++) {
      final col = _kSeg[i % _kSeg.length];
      final shader = RadialGradient(colors: [Color.lerp(col, Colors.white, 0.55)!, col, Color.lerp(col, const Color(0xFF7A4A20), 0.12)!], stops: const [0, 0.7, 1]).createShader(rect);
      final start = -math.pi / 2 + seg * i;
      c.drawArc(rect, start, seg, true, Paint()..shader = shader);
      if (win == i) {
        c.drawArc(rect, start, seg, true, Paint()..color = const Color(0x66FFFFFF));
        c.drawArc(rect.deflate(2), start, seg, true, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeJoin = StrokeJoin.round
          ..color = const Color(0xFFFFB800));
      }
    }
    final line = Paint()
      ..color = Colors.white
      ..strokeWidth = math.max(1.5, r * 0.016);
    for (var i = 0; i < n; i++) {
      final a = -math.pi / 2 + seg * i;
      c.drawLine(Offset.zero, Offset(math.cos(a), math.sin(a)) * inner, line);
    }
    // 가게 이름
    if (names.length == n) {
      for (var i = 0; i < n; i++) {
        final nm = names[i];
        final label = nm.length > 7 ? '${nm.substring(0, 7)}…' : nm;
        final hot = win == i;
        final tp = TextPainter(
          text: TextSpan(
            text: label,
            style: TextStyle(
                fontFamily: 'Pretendard',
                fontSize: hot ? 13 : 12,
                fontWeight: hot ? FontWeight.w900 : FontWeight.w700,
                color: const Color(0xFF4A2A12),
                letterSpacing: -0.3,
                shadows: const [Shadow(color: Color(0xCCFFFFFF), blurRadius: 3)]),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout(maxWidth: inner * 0.62);
        final mid = -math.pi / 2 + seg * i + seg / 2;
        c.save();
        if (math.cos(mid + angle) < 0) {
          c.rotate(mid + math.pi);
          tp.paint(c, Offset(-inner * 0.92 + (inner * 0.62 - tp.width) / 2, -tp.height / 2));
        } else {
          c.rotate(mid);
          tp.paint(c, Offset(inner * 0.3 + (inner * 0.62 - tp.width) / 2, -tp.height / 2));
        }
        c.restore();
      }
    }
    c.restore();
    // 테두리: 콕플 빨강 띠 (위 밝게 → 아래 진하게)
    final band = Rect.fromCircle(center: o, radius: r - rim / 2);
    c.drawCircle(o, r - rim / 2, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = rim
      ..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFF8A6B), Color(0xFFE23A1E)]).createShader(band));
    c.drawCircle(o, inner, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = const Color(0x66FFFFFF));
    // 전구
    final nb = n * 2 < 16 ? 16 : n * 2;
    for (var k = 0; k < nb; k++) {
      final a = -math.pi / 2 + 2 * math.pi * k / nb;
      final p = o + Offset(math.cos(a), math.sin(a)) * (r - rim / 2);
      final on = bulb < 0 || (k + bulb) % 2 == 0;
      final br = rim * 0.3;
      if (on) c.drawCircle(p, br * 2.2, Paint()..color = const Color(0x66FFE58A));
      c.drawCircle(p, br, Paint()..color = on ? const Color(0xFFFFF6CC) : const Color(0xFFFFB3A3));
    }
  }

  @override
  bool shouldRepaint(covariant KokPie o) => o.angle != angle || o.win != win || o.bulb != bulb || o.n != n || !identical(o.names, names);
}

/// 입체 바늘 (아래 끝이 원판 위 칸을 가리킴). flick: 0~1 튕김
Widget kokPin(double size, {double flick = 0}) => Transform.rotate(
      angle: -flick * 0.38,
      alignment: Alignment.topCenter,
      child: Image.asset('assets/art/roulette_pin.png', width: size, height: size, filterQuality: FilterQuality.medium),
    );

/// 금색 꼭지 (가운데)
BoxDecoration kokHub(double size) => BoxDecoration(
      shape: BoxShape.circle,
      gradient: const RadialGradient(center: Alignment(-0.35, -0.4), colors: [Color(0xFFFFFBEA), Color(0xFFFFD45C), Color(0xFFD99A1E)], stops: [0, 0.55, 1]),
      border: Border.all(color: Colors.white, width: math.max(2, size * 0.05)),
      boxShadow: [BoxShadow(color: const Color(0xFF6B4200).withValues(alpha: 0.3), blurRadius: size * 0.15, offset: Offset(0, size * 0.04))],
    );
