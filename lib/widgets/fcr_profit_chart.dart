import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

// ======================================================================
// Model
// ======================================================================

enum EggType { all, hatching, table }

/// One data point for a given batch age (day). All money figures are
/// **cumulative** up to that day:
///
/// * [cost]              — total cost from batch start to that day
/// * [meatIncome]        — what you'd get if all remaining birds were sold
///                         that day (live birds × avg weight × bird rate)
///                         + income from birds already sold
/// * [hatchingEggIncome] — total hatching-egg income up to that day
/// * [tableEggIncome]    — total table-egg income up to that day
/// * [marketPrice]       — market price that day (৳/kg or ৳/egg); 0 if unknown
class FcrChartData {
  final int batchAge;
  final double cost;
  final double meatIncome;
  final double hatchingEggIncome;
  final double tableEggIncome;
  final double marketPrice; // Head price or relevant price

  FcrChartData({
    required this.batchAge,
    required this.cost,
    required this.meatIncome,
    required this.hatchingEggIncome,
    required this.tableEggIncome,
    required this.marketPrice,
  });

  double get totalEggIncome => hatchingEggIncome + tableEggIncome;

  double profitLoss({required EggType type}) {
    double income = meatIncome;
    switch (type) {
      case EggType.hatching:
        income += hatchingEggIncome;
        break;
      case EggType.table:
        income += tableEggIncome;
        break;
      case EggType.all:
        income += totalEggIncome;
        break;
    }
    return income - cost;
  }
}

// ======================================================================
// Chart
// ======================================================================

/// "If I sold at this age, would I make a profit or a loss?" — line chart
/// by batch age.
///
/// * Left axis: profit/loss (৳). Green above the zero line, red below.
/// * Right axis: market price (separate scale, because the price is a
///   small number). Right-axis labels are drawn in BLUE so the eye can
///   match the blue dashed price line to the blue right axis.
/// * The best sale day is marked with a vertical line.
class FcrProfitChart extends StatefulWidget {
  final List<FcrChartData> data;
  final double height;

  /// Right-axis unit: '৳/kg' for broilers, '৳/egg' for layers
  final String priceUnit;

  const FcrProfitChart({
    super.key,
    required this.data,
    this.height = 300,
    this.priceUnit = '৳/kg',
  });

  @override
  State<FcrProfitChart> createState() => _FcrProfitChartState();
}

class _FcrProfitChartState extends State<FcrProfitChart> {
  static const Color _profit = Color(0xFF2E7D32);
  static const Color _loss = Color(0xFFC62828);
  static const Color _price = Color(0xFF1565C0);
  static const Color _best = Color(0xFFF9A825);

  EggType _type = EggType.all;

  /// Sorted by age; if several entries share an age, the last one wins.
  List<FcrChartData> _prepared() {
    final byAge = <int, FcrChartData>{};
    for (final d in widget.data) {
      byAge[d.batchAge] = d;
    }
    final list = byAge.values.toList()
      ..sort((a, b) => a.batchAge.compareTo(b.batchAge));
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final muted = scheme.onSurfaceVariant;
    final labelStyle = TextStyle(color: muted, fontSize: 11);

    final data = _prepared();
    if (data.isEmpty) {
      return SizedBox(
        height: 120,
        child: Center(
          child: Text('No data available', style: TextStyle(color: muted)),
        ),
      );
    }

    // No egg income (e.g. broiler) -> no need to show the toggle.
    final hasEggs =
        data.any((d) => d.hatchingEggIncome > 0 || d.tableEggIncome > 0);
    final type = hasEggs ? _type : EggType.all;

    final values = data.map((d) {
      final v = d.profitLoss(type: type);
      return v.isFinite ? v : 0.0;
    }).toList();

    final spots = <FlSpot>[
      for (var i = 0; i < data.length; i++)
        FlSpot(data[i].batchAge.toDouble(), values[i]),
    ];

    // ---- Left axis (profit/loss): zero is always inside the range ----
    final lo = math.min(0.0, values.reduce(math.min));
    var hi = math.max(0.0, values.reduce(math.max));
    if (hi == lo) hi = lo + 1;
    final yStep = _niceStep(hi - lo, 4);
    final minY = (lo / yStep).floorToDouble() * yStep;
    final maxY = ((hi / yStep).floorToDouble() + 1) * yStep;
    final n = math.max(1, ((maxY - minY) / yStep).round());

    // ---- X axis ----
    var minX = data.first.batchAge.toDouble();
    var maxX = data.last.batchAge.toDouble();
    if (minX == maxX) {
      minX -= 1;
      maxX += 1;
    }
    final xStep = math.max(1.0, _niceStep(maxX - minX, 5).roundToDouble());

    // ---- Right axis (market price): separate scale on the same grid ----
    final priced = <int>[
      for (var i = 0; i < data.length; i++)
        if (data[i].marketPrice > 0 && data[i].marketPrice.isFinite) i,
    ];
    final hasPrice = priced.isNotEmpty;
    var pLo = 0.0;
    var pStep = 1.0;
    if (hasPrice) {
      final prices = priced.map((i) => data[i].marketPrice);
      final pMin = prices.reduce(math.min);
      final pMax = prices.reduce(math.max);
      final pad =
          (pMax - pMin) > 0 ? (pMax - pMin) * 0.15 : math.max(pMax * 0.1, 1.0);
      final lo0 = math.max(0.0, pMin - pad);
      final hi0 = pMax + pad;
      pStep = _niceStep(hi0 - lo0, n);
      pLo = (lo0 / pStep).floorToDouble() * pStep;
      var guard = 0;
      while (pLo + n * pStep < hi0 && guard++ < 20) {
        pStep = _nextNice(pStep);
        pLo = (lo0 / pStep).floorToDouble() * pStep;
      }
    }
    double toY(double p) => minY + (p - pLo) / (n * pStep) * (maxY - minY);
    double fromY(double y) => pLo + (y - minY) / (maxY - minY) * n * pStep;

    final priceSpots = <FlSpot>[
      for (final i in priced)
        FlSpot(data[i].batchAge.toDouble(), toY(data[i].marketPrice)),
    ];

    // Pre-compute the price label for every grid-line position of the
    // right axis, so the label text always matches the grid position it
    // sits on (no rounding/step mismatch).
    final rightPriceLabels = <double, String>{};
    if (hasPrice) {
      for (var k = 0; k <= n; k++) {
        final y = minY + k * yStep;
        final text = _fixed(fromY(y), pStep);
        rightPriceLabels.putIfAbsent(y, () => text);
      }
    }

    // UI: left-axis labels are green-tinted so the eye matches them with
    // the green/red bars; right-axis labels stay blue for the price line.
    final leftAxisColor = Color.lerp(muted, _profit, 0.55)!;

    // ---- Summary ----
    final latest = values.last;
    var bestI = 0;
    for (var i = 1; i < values.length; i++) {
      if (values[i] > values[bestI]) bestI = i;
    }
    final bestAge = data[bestI].batchAge;
    final bestVal = values[bestI];

    int? breakEvenAge;
    for (var i = 1; i < values.length; i++) {
      if (values[i - 1] < 0 && values[i] >= 0) {
        breakEvenAge = data[i].batchAge;
        break;
      }
    }

    String? trend;
    if (values.length >= 4) {
      final delta = latest - values[values.length - 4];
      trend = delta > 0 ? '↑ Rising' : (delta < 0 ? '↓ Falling' : '→ Stable');
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('If you sell now', style: TextStyle(color: muted, fontSize: 12)),
        const SizedBox(height: 2),
        Text(
          '${latest >= 0 ? 'Profit' : 'Loss'}  ${_money(latest.abs())}',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: latest >= 0 ? _profit : _loss,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          latest >= 0
              ? 'Batch is currently in profit'
              : 'Batch is currently in loss',
          style: TextStyle(color: muted, fontSize: 12),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 14,
          runSpacing: 4,
          children: [
            _info(
              bestVal >= 0 ? 'Best sale day' : 'Lowest-loss day',
              'Day $bestAge (${bestVal >= 0 ? 'profit' : 'loss'} ${_money(bestVal.abs())})',
              muted,
              scheme.onSurface,
            ),
            if (breakEvenAge != null)
              _info('Break-even', 'at day $breakEvenAge', muted,
                  scheme.onSurface),
            if (trend != null)
              _info('Recent trend', trend, muted, scheme.onSurface),
          ],
        ),
        if (hasEggs) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<EggType>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: EggType.all, label: Text('All eggs')),
                ButtonSegment(
                    value: EggType.hatching, label: Text('Hatching')),
                ButtonSegment(value: EggType.table, label: Text('Table')),
              ],
              selected: {type},
              onSelectionChanged: (s) => setState(() => _type = s.first),
              style:
                  const ButtonStyle(visualDensity: VisualDensity.compact),
            ),
          ),
        ],
        const SizedBox(height: 8),
        // One-line reading guide for first-time users.
        Text(
          'Bars = profit/loss, read on the LEFT axis · '
          'blue dashed line = market price, read on the RIGHT axis',
          style: TextStyle(
              color: muted, fontSize: 11, fontStyle: FontStyle.italic),
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: widget.height,
          child: Padding(
            padding: const EdgeInsets.only(top: 4),
            // RepaintBoundary keeps the chart on its own paint layer, so
            // unrelated setState() calls (e.g. the egg toggle above) do not
            // force the chart canvas to repaint.
            child: RepaintBoundary(
              child: LineChart(
                LineChartData(
                  minX: minX,
                  maxX: maxX,
                  minY: minY,
                  maxY: maxY,
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    horizontalInterval: yStep,
                    getDrawingHorizontalLine: (value) => FlLine(
                      color: scheme.outlineVariant.withValues(alpha: 0.5),
                      strokeWidth: 1,
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    show: true,
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    rightTitles: hasPrice
                        ? AxisTitles(
                            axisNameSize: 18,
                            axisNameWidget: Text(
                              'Market price (${widget.priceUnit})',
                              style:
                                  TextStyle(color: _price, fontSize: 10),
                            ),
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 40,
                              // Ticks sit on the shared grid (yStep); the
                              // label text comes from rightPriceLabels so
                              // value and position always agree.
                              interval: yStep,
                              getTitlesWidget: (value, meta) => Padding(
                                padding:
                                    const EdgeInsets.only(left: 6),
                                child: Text(
                                  rightPriceLabels.entries
                                      .reduce((a, b) =>
                                          (a.key - value).abs() <
                                                  (b.key - value).abs()
                                              ? a
                                              : b)
                                      .value,
                                  style: const TextStyle(
                                    color: _price,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            ),
                          )
                        : const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                    bottomTitles: AxisTitles(
                      axisNameSize: 20,
                      axisNameWidget:
                          Text('Batch age (days)', style: labelStyle),
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 26,
                        interval: xStep,
                        getTitlesWidget: (value, meta) {
                          if (value % 1 != 0) {
                            return const SizedBox.shrink();
                          }
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text('${value.toInt()}',
                                style: labelStyle),
                          );
                        },
                      ),
                    ),
                    leftTitles: AxisTitles(
                      axisNameSize: 18,
                      axisNameWidget: Text(
                        'Profit / Loss (৳)',
                        style:
                            TextStyle(color: leftAxisColor, fontSize: 10),
                      ),
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 44,
                        interval: yStep,
                        getTitlesWidget: (value, meta) => Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Text(
                            _compact(value),
                            style: TextStyle(
                              color: value == 0 ? muted : leftAxisColor,
                              fontSize: 11,
                              fontWeight: value == 0
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                            ),
                            textAlign: TextAlign.right,
                          ),
                        ),
                      ),
                    ),
                  ),
                  extraLinesData: ExtraLinesData(
                    horizontalLines: [
                      HorizontalLine(
                        y: 0,
                        color: scheme.outline,
                        strokeWidth: 1.4,
                        dashArray: [6, 4],
                        label: HorizontalLineLabel(
                          show: true,
                          alignment: Alignment.topRight,
                          style: TextStyle(color: muted, fontSize: 11),
                          labelResolver: (_) => 'Break-even',
                        ),
                      ),
                    ],
                    verticalLines: [
                      if (data.length >= 3)
                        VerticalLine(
                          x: bestAge.toDouble(),
                          color: _best.withValues(alpha: 0.8),
                          strokeWidth: 1.4,
                          dashArray: [3, 3],
                          label: VerticalLineLabel(
                            show: true,
                            alignment: Alignment.topRight,
                            style: TextStyle(
                              color: _best,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                            labelResolver: (_) => 'Best day',
                          ),
                        ),
                    ],
                  ),
                  lineTouchData: LineTouchData(
                    touchTooltipData: LineTouchTooltipData(
                      getTooltipItems: (touched) => touched.map((s) {
                        // Tooltip only for the profit/loss line.
                        if (s.barIndex != 0) return null;
                        final i = s.spotIndex;
                        if (i < 0 || i >= data.length) return null;
                        final d = data[i];
                        final pl = values[i];
                        final price = d.marketPrice > 0
                            ? '\nMarket price: ${_trim(d.marketPrice)} ${widget.priceUnit}'
                            : '';
                        return LineTooltipItem(
                          'Age: ${d.batchAge} days\n'
                          '${pl >= 0 ? 'Profit' : 'Loss'}: ${_money(pl.abs())}'
                          '$price',
                          const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  lineBarsData: [
                    // 0: profit/loss
                    LineChartBarData(
                      spots: spots,
                      isCurved: false, // a curved line can wrongly cross zero
                      barWidth: 2.6,
                      color: scheme.primary,
                      isStrokeCapRound: true,
                      dotData: FlDotData(show: spots.length <= 40),
                      belowBarData: BarAreaData(
                        show: true,
                        color: _profit.withValues(alpha: 0.22),
                        cutOffY: 0,
                        applyCutOffY: true,
                      ),
                      aboveBarData: BarAreaData(
                        show: true,
                        color: _loss.withValues(alpha: 0.22),
                        cutOffY: 0,
                        applyCutOffY: true,
                      ),
                    ),
                    // 1: market price (right-axis scale)
                    if (hasPrice)
                      LineChartBarData(
                        spots: priceSpots,
                        isCurved: false,
                        barWidth: 2,
                        color: _price,
                        dashArray: [6, 4],
                        dotData: const FlDotData(show: false),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Center(
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 14,
            runSpacing: 4,
            children: [
              _swatch(_profit.withValues(alpha: 0.6),
                  'Profit (left axis)', muted),
              _swatch(
                  _loss.withValues(alpha: 0.6), 'Loss (left axis)', muted),
              if (hasPrice)
                _dashed(
                  _price,
                  'Market price (${widget.priceUnit}) — right axis',
                  muted,
                ),
              if (data.length >= 3)
                _swatch(_best, 'Best day', muted, w: 3, h: 12),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------- widgets ----------------

  Widget _info(String label, String value, Color labelColor,
      Color valueColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: TextStyle(color: labelColor, fontSize: 11)),
        Text(
          value,
          style: TextStyle(
            color: valueColor,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _swatch(Color color, String text, Color textColor,
      {double w = 14, double h = 10}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: w,
          height: h,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 6),
        Text(text, style: TextStyle(color: textColor, fontSize: 12)),
      ],
    );
  }

  Widget _dashed(Color color, String text, Color textColor) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 3; i++)
          Container(
            width: 4,
            height: 2,
            margin: const EdgeInsets.only(right: 2),
            color: color,
          ),
        const SizedBox(width: 4),
        Text(text, style: TextStyle(color: textColor, fontSize: 12)),
      ],
    );
  }

  // ---------------- helpers ----------------

  /// A "nice" 1, 2, 5 × 10^n step (>= range / targetSteps).
  static double _niceStep(double range, int targetSteps) {
    if (range <= 0 || !range.isFinite) return 1;
    final raw = range / targetSteps;
    final exp = (math.log(raw) / math.ln10).floor();
    final mag = math.pow(10, exp).toDouble();
    final norm = raw / mag;
    final nice = norm <= 1 ? 1 : (norm <= 2 ? 2 : (norm <= 5 ? 5 : 10));
    return nice * mag;
  }

  /// Next step in the 1 → 2 → 5 → 10 sequence.
  static double _nextNice(double step) {
    final exp = (math.log(step) / math.ln10).floor();
    final mag = math.pow(10, exp).toDouble();
    final norm = step / mag;
    final next = norm < 1.5 ? 2 : (norm < 3.5 ? 5 : 10);
    return next * mag;
  }

  static String _trim(double x) {
    final s = x.toStringAsFixed(x >= 100 ? 0 : 1);
    return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
  }

  /// Right-axis label: decimals chosen by the price step.
  static String _fixed(double v, double step) {
    final d = step >= 1 ? 0 : (step >= 0.1 ? 1 : 2);
    return v.toStringAsFixed(d);
  }

  /// Small left-axis label: 1.5k, -2M
  static String _compact(double v) {
    final a = v.abs();
    final String body;
    if (a >= 1000000) {
      body = '${_trim(a / 1000000)}M';
    } else if (a >= 1000) {
      body = '${_trim(a / 1000)}k';
    } else {
      body = _trim(a);
    }
    return v < 0 ? '-$body' : body;
  }

  /// ৳12,345
  static String _money(double v) {
    final s = v.round().toString().replaceAllMapped(
          RegExp(r'\B(?=(\d{3})+(?!\d))'),
          (m) => ',',
        );
    return '৳$s';
  }
}
