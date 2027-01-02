import 'package:flutter/material.dart';
import '../models/batch.dart';
import '../theme.dart';

/// Ett punkt på kurven.
typedef ChartPoint = ({DateTime at, double value});

/// Kurve over tid for én størrelse. Trykk eller dra for å lese av et punkt.
class FermentChart extends StatefulWidget {
  final String title;
  final List<ChartPoint> points;
  final Color color;
  final String Function(double) format;

  /// Minste høyde på verdiaksen, så små utslag ikke ser dramatiske ut.
  final double minSpan;

  const FermentChart({
    super.key,
    required this.title,
    required this.points,
    required this.color,
    required this.format,
    required this.minSpan,
  });

  @override
  State<FermentChart> createState() => _FermentChartState();
}

class _FermentChartState extends State<FermentChart> {
  static const _left = 48.0, _right = 10.0, _top = 8.0, _bottom = 20.0;
  int? _selected;

  void _pick(Offset p, double width) {
    final pts = widget.points;
    final plot = width - _left - _right;
    final t0 = pts.first.at.millisecondsSinceEpoch;
    final span = pts.last.at.millisecondsSinceEpoch - t0;
    var best = 0;
    var dist = double.infinity;
    for (final (i, q) in pts.indexed) {
      final x = _left +
          (span == 0
              ? plot / 2
              : plot * (q.at.millisecondsSinceEpoch - t0) / span);
      if ((x - p.dx).abs() < dist) {
        dist = (x - p.dx).abs();
        best = i;
      }
    }
    if (best != _selected) setState(() => _selected = best);
  }

  @override
  Widget build(BuildContext context) {
    final pts = widget.points;
    final sel = _selected != null && _selected! < pts.length
        ? _selected!
        : pts.length - 1;
    final shown = pts[sel];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(widget.title,
                  style: const TextStyle(color: Colors.white54, fontSize: 12)),
            ),
            Text('${formatDate(shown.at)}  ',
                style: const TextStyle(color: Colors.white54, fontSize: 12)),
            Text(widget.format(shown.value),
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.bold)),
          ],
        ),
        LayoutBuilder(
          builder: (_, box) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => _pick(d.localPosition, box.maxWidth),
            onHorizontalDragUpdate: (d) =>
                _pick(d.localPosition, box.maxWidth),
            child: Semantics(
              label: '${widget.title}: fra ${widget.format(pts.first.value)} '
                  'til ${widget.format(pts.last.value)}',
              child: CustomPaint(
                size: Size(box.maxWidth, 130),
                painter: _ChartPainter(
                  points: pts,
                  color: widget.color,
                  format: widget.format,
                  minSpan: widget.minSpan,
                  selected: _selected == null ? null : sel,
                  scaler: MediaQuery.textScalerOf(context)
                      .clamp(maxScaleFactor: 1.3),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ChartPainter extends CustomPainter {
  final List<ChartPoint> points;
  final Color color;
  final String Function(double) format;
  final double minSpan;
  final int? selected;
  final TextScaler scaler;

  _ChartPainter({
    required this.points,
    required this.color,
    required this.format,
    required this.minSpan,
    required this.selected,
    required this.scaler,
  });

  TextPainter _text(String s) => TextPainter(
        text: TextSpan(
            text: s,
            style: const TextStyle(
                color: Colors.white54, fontSize: 10, fontFamily: 'Roboto')),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    const l = _FermentChartState._left, r = _FermentChartState._right;
    const t = _FermentChartState._top, b = _FermentChartState._bottom;
    final plot = Rect.fromLTRB(l, t, size.width - r, size.height - b);

    var lo = points.map((p) => p.value).reduce((a, b) => a < b ? a : b);
    var hi = points.map((p) => p.value).reduce((a, b) => a > b ? a : b);
    if (hi - lo < minSpan) {
      final mid = (hi + lo) / 2;
      lo = mid - minSpan / 2;
      hi = mid + minSpan / 2;
    }
    final t0 = points.first.at.millisecondsSinceEpoch;
    final span = points.last.at.millisecondsSinceEpoch - t0;
    Offset at(ChartPoint p) => Offset(
          span == 0
              ? plot.center.dx
              : plot.left +
                  plot.width * (p.at.millisecondsSinceEpoch - t0) / span,
          plot.bottom - plot.height * (p.value - lo) / (hi - lo),
        );

    final grid = Paint()
      ..color = Colors.white12
      ..strokeWidth = 1;
    for (final f in const [0.0, 0.5, 1.0]) {
      final y = plot.bottom - plot.height * f;
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), grid);
      final label = _text(format(lo + (hi - lo) * f));
      label.paint(
          canvas, Offset(l - 6 - label.width, y - label.height / 2));
    }

    String day(ChartPoint p) => '${p.at.day}.${p.at.month}.';
    final first = _text(day(points.first));
    if (span == 0) {
      first.paint(canvas,
          Offset(plot.center.dx - first.width / 2, plot.bottom + 5));
    } else {
      first.paint(canvas, Offset(plot.left, plot.bottom + 5));
      final last = _text(day(points.last));
      last.paint(
          canvas, Offset(plot.right - last.width, plot.bottom + 5));
    }

    if (selected != null) {
      final x = at(points[selected!]).dx;
      canvas.drawLine(Offset(x, plot.top), Offset(x, plot.bottom),
          Paint()..color = Colors.white38);
    }

    final path = Path()..moveTo(at(points.first).dx, at(points.first).dy);
    for (final p in points.skip(1)) {
      path.lineTo(at(p).dx, at(p).dy);
    }
    canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round
          ..style = PaintingStyle.stroke);
    for (final (i, p) in points.indexed) {
      canvas.drawCircle(
          at(p), i == selected ? 7 : 6, Paint()..color = AppTheme.surface);
      canvas.drawCircle(
          at(p), i == selected ? 5 : 4, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_ChartPainter old) => true;
}
