import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/engine/campaign_engine.dart';
import '../../l10n/strings.dart';

/// Couleurs des bandes, dans un ordre fixe (jamais recyclé) : une bande garde
/// sa couleur quel que soit le nombre de courbes. Au-delà de 8 bandes, les
/// couleurs reviennent, mais la légende et la table restent lisibles.
const _light = [
  Color(0xFF257DE0),
  Color(0xFFF47230),
  Color(0xFF00B894),
  Color(0xFFF2A600),
  Color(0xFFEE7FAC),
  Color(0xFF008A17),
  Color(0xFF6A4CE2),
  Color(0xFFEC4647),
];
const _dark = [
  Color(0xFF338CED),
  Color(0xFFE76624),
  Color(0xFF00A888),
  Color(0xFFD28E05),
  Color(0xFFE24D8B),
  Color(0xFF0AAC23),
  Color(0xFF9887EF),
  Color(0xFFEB6263),
];

/// Évolution de la valeur de bande, partie après partie (F17) : une courbe
/// par bande, un point par instantané (0 = création).
class RatingChart extends StatelessWidget {
  const RatingChart({super.key, required this.series, required this.names});

  /// Points par bande, dans l'ordre d'attribution des couleurs.
  final Map<String, List<RatingPoint>> series;
  final Map<String, String> names;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = theme.brightness == Brightness.dark ? _dark : _light;
    final ids = series.keys.toList();
    Color color(int i) => palette[i % palette.length];
    final summary = [
      for (final id in ids)
        '${names[id] ?? id} : ${series[id]!.map((p) => '${Strings.snapshotTitle(p.gameNumber)} ${p.rating}').join(', ')}',
    ].join('. ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          label: '${Strings.ratingChart}. $summary',
          child: SizedBox(
            height: 200,
            child: CustomPaint(
              size: Size.infinite,
              painter: _ChartPainter(
                series: [for (final (i, id) in ids.indexed) (color(i), series[id]!)],
                textStyle: theme.textTheme.labelSmall!.copyWith(color: theme.colorScheme.onSurfaceVariant),
                gridColor: theme.colorScheme.outlineVariant,
                surface: theme.colorScheme.surface,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        // Légende : l'identité ne repose jamais sur la seule couleur.
        Wrap(
          spacing: 16,
          runSpacing: 4,
          children: [
            for (final (i, id) in ids.indexed)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(color: color(i), shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 6),
                  Text(names[id] ?? id, style: theme.textTheme.bodySmall),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({required this.series, required this.textStyle, required this.gridColor, required this.surface});

  final List<(Color, List<RatingPoint>)> series;
  final TextStyle textStyle;
  final Color gridColor;
  final Color surface;

  TextPainter _text(String s) => TextPainter(
    text: TextSpan(text: s, style: textStyle),
    textDirection: TextDirection.ltr,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    final points = series.expand((s) => s.$2).toList();
    if (points.isEmpty) return;
    final maxGame = math.max(1, points.map((p) => p.gameNumber).reduce(math.max));
    var lo = points.map((p) => p.rating).reduce(math.min);
    var hi = points.map((p) => p.rating).reduce(math.max);
    // Échelle arrondie à la dizaine, avec une marge.
    lo = (lo ~/ 10) * 10;
    hi = ((hi + 9) ~/ 10) * 10;
    if (hi == lo) hi = lo + 10;

    const left = 36.0, bottom = 20.0, top = 8.0, right = 8.0;
    final w = size.width - left - right, h = size.height - top - bottom;
    Offset at(int game, int rating) => Offset(left + w * game / maxGame, top + h * (1 - (rating - lo) / (hi - lo)));

    // Grille discrète et graduations.
    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final value = lo + (hi - lo) * i ~/ 4;
      final y = at(0, value).dy;
      canvas.drawLine(Offset(left, y), Offset(size.width - right, y), grid);
      final label = _text('$value');
      label.paint(canvas, Offset(left - label.width - 6, y - label.height / 2));
    }
    final step = math.max(1, (maxGame / 8).ceil());
    for (var g = 0; g <= maxGame; g += step) {
      final label = _text(g == 0 ? 'C' : '$g');
      final x = at(g, lo).dx;
      label.paint(canvas, Offset(x - label.width / 2, size.height - bottom + 4));
    }

    // Courbes de 2 px, points de 8 px cerclés de la couleur de fond.
    for (final (color, pts) in series) {
      final line = Paint()
        ..color = color
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round;
      final path = Path();
      for (final (i, p) in pts.indexed) {
        final o = at(p.gameNumber, p.rating);
        i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
      }
      canvas.drawPath(path, line);
      for (final p in pts) {
        final o = at(p.gameNumber, p.rating);
        canvas.drawCircle(o, 5, Paint()..color = surface);
        canvas.drawCircle(o, 4, Paint()..color = color);
      }
    }
  }

  @override
  bool shouldRepaint(_ChartPainter old) => old.series != series || old.textStyle != textStyle;
}
