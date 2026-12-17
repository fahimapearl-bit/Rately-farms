import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

// ======================================================================
// Model
// ======================================================================

enum EggType { all, hatching, table }

/// ব্যাচের একটি নির্দিষ্ট বয়সের (দিন) চিত্র। সব টাকার অঙ্ক ওই দিন পর্যন্ত
/// **জমানো (cumulative)** হতে হবে:
///
/// * [cost]              — ব্যাচ শুরু থেকে ওই দিন পর্যন্ত মোট খরচ
/// * [meatIncome]        — ওই দিন বাকি সব পাখি বিক্রি করলে যা পাওয়া যেত
///                         (জীবিত পাখি × গড় ওজন × বার্ড রেট) + আগে বিক্রি
///                         হওয়া পাখির আয়
/// * [hatchingEggIncome] — ওই দিন পর্যন্ত হ্যাচিং ডিম বিক্রির মোট আয়
/// * [tableEggIncome]    — ওই দিন পর্যন্ত খাবারের (টেবিল) ডিম বিক্রির মোট আয়
/// * [marketPrice]       — ওই দিনের বাজারদর (৳/কেজি বা ৳/ডিম); জানা না থাকলে 0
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

/// "ওই বয়সে বিক্রি করলে লাভ হতো না ক্ষতি?" — বয়স অনুযায়ী রেখাচিত্র।
///
/// * বাম অক্ষ: লাভ/ক্ষতি (৳)। শূন্য রেখার উপরে সবুজ, নিচে লাল।
/// * ডান অক্ষ: বাজারদর (আলাদা স্কেল, কারণ দর ছোট সংখ্যা)।
/// * সবচেয়ে ভালো বিক্রির দিন উল্লম্ব রেখায় চিহ্নিত।
class FcrProfitChart extends StatefulWidget {
  final List<FcrChartData> data;
  final double height;

  /// ডান অক্ষের একক: ব্রয়লারে '৳/কেজি', লেয়ারে '৳/ডিম'
  final String priceUnit;

  const FcrProfitChart({
    super.key,
    required this.data,
    this.height = 300,
    this.priceUnit = '৳/কেজি',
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

  /// বয়স অনুযায়ী সাজানো; একই বয়সের একাধিক এন্ট্রি থাকলে শেষটা রাখা হয়।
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
          child: Text('কোনো ডেটা নেই', style: TextStyle(color: muted)),
        ),
      );
    }

    // ডিমের আয় না থাকলে (যেমন ব্রয়লার) টগল দেখানোর দরকার নেই।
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

    // ---- বাম অক্ষ (লাভ/ক্ষতি): শূন্য সবসময় রেঞ্জে ----
    final lo = math.min(0.0, values.reduce(math.min));
    var hi = math.max(0.0, values.reduce(math.max));
    if (hi == lo) hi = lo + 1;
    final yStep = _niceStep(hi - lo, 4);
    final minY = (lo / yStep).floorToDouble() * yStep;
    final maxY = ((hi / yStep).floorToDouble() + 1) * yStep;
    final n = math.max(1, ((maxY - minY) / yStep).round());

    // ---- X অক্ষ ----
    var minX = data.first.batchAge.toDouble();
    var maxX = data.last.batchAge.toDouble();
    if (minX == maxX) {
      minX -= 1;
      maxX += 1;
    }
    final xStep = math.max(1.0, _niceStep(maxX - minX, 5).roundToDouble());

    // ---- ডান অক্ষ (বাজারদর): বাম অক্ষের একই গ্রিডে আলাদা স্কেল ----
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

    // ---- সারাংশ ----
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
      trend = delta > 0 ? '↑ বাড়ছে' : (delta < 0 ? '↓ কমছে' : '→ স্থির');
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('এখন বিক্রি করলে',
            style: TextStyle(color: muted, fontSize: 12)),
        const SizedBox(height: 2),
        Text(
          '${latest >= 0 ? 'লাভ' : 'ক্ষতি'}  ${_money(latest.abs())}',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: latest >= 0 ? _profit : _loss,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          latest >= 0 ? 'ব্যাচ এখন লাভে চলছে' : 'ব্যাচ এখন লসে চলছে',
          style: TextStyle(color: muted, fontSize: 12),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 14,
          runSpacing: 4,
          children: [
            _info(
              bestVal >= 0 ? 'সেরা বিক্রির দিন' : 'সবচেয়ে কম ক্ষতির দিন',
              '$bestAge দিন (${bestVal >= 0 ? 'লাভ' : 'ক্ষতি'} ${_money(bestVal.abs())})',
              muted,
              scheme.onSurface,
            ),
            if (breakEvenAge != null)
              _info('Break-even', '$breakEvenAge দিনে', muted, scheme.onSurface),
            if (trend != null)
              _info('সাম্প্রতিক প্রবণতা', trend, muted, scheme.onSurface),
          ],
        ),
        if (hasEggs) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<EggType>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: EggType.all, label: Text('সব ডিম')),
                ButtonSegment(value: EggType.hatching, label: Text('হ্যাচিং')),
                ButtonSegment(value: EggType.table, label: Text('টেবিল')),
              ],
              selected: {type},
              onSelectionChanged: (s) => setState(() => _type = s.first),
              style: const ButtonStyle(visualDensity: VisualDensity.compact),
            ),
          ),
        ],
        const SizedBox(height: 12),
        SizedBox(
          height: widget.height,
          child: Padding(
            padding: const EdgeInsets.only(top: 4),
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
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 40,
                            interval: yStep,
                            getTitlesWidget: (value, meta) => Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: Text(
                                _fixed(fromY(value), pStep),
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
                        Text('ব্যাচের বয়স (দিন)', style: labelStyle),
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 26,
                      interval: xStep,
                      getTitlesWidget: (value, meta) {
                        if (value % 1 != 0) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text('${value.toInt()}', style: labelStyle),
                        );
                      },
                    ),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 44,
                      interval: yStep,
                      getTitlesWidget: (value, meta) => Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Text(
                          _compact(value),
                          style: labelStyle,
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
                      ),
                  ],
                ),
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipItems: (touched) => touched.map((s) {
                      // শুধু লাভ/ক্ষতির লাইনের জন্য টুলটিপ
                      if (s.barIndex != 0) return null;
                      final i = s.spotIndex;
                      if (i < 0 || i >= data.length) return null;
                      final d = data[i];
                      final pl = values[i];
                      final price = d.marketPrice > 0
                          ? '\nবাজারদর: ${_trim(d.marketPrice)} ${widget.priceUnit}'
                          : '';
                      return LineTooltipItem(
                        'বয়স: ${d.batchAge} দিন\n'
                        '${pl >= 0 ? 'লাভ' : 'ক্ষতি'}: ${_money(pl.abs())}'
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
                  // 0: লাভ/ক্ষতি
                  LineChartBarData(
                    spots: spots,
                    isCurved: false, // বাঁকা লাইন শূন্য রেখা ভুলভাবে পার করে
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
                  // 1: বাজারদর (ডান অক্ষের স্কেলে)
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
        const SizedBox(height: 8),
        Center(
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 14,
            runSpacing: 4,
            children: [
              _swatch(_profit.withValues(alpha: 0.6), 'লাভ', muted),
              _swatch(_loss.withValues(alpha: 0.6), 'ক্ষতি', muted),
              if (hasPrice)
                _dashed(
                  _price,
                  'বাজারদর (${widget.priceUnit}) — ডান অক্ষ',
                  muted,
                ),
              if (data.length >= 3)
                _swatch(_best, 'সেরা দিন', muted, w: 3, h: 12),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------- widgets ----------------

  Widget _info(String label, String value, Color labelColor, Color valueColor) {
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

  /// 1, 2, 5 × 10^n ধাপের "সুন্দর" ব্যবধান (range / targetSteps বা তার বেশি)।
  static double _niceStep(double range, int targetSteps) {
    if (range <= 0 || !range.isFinite) return 1;
    final raw = range / targetSteps;
    final exp = (math.log(raw) / math.ln10).floor();
    final mag = math.pow(10, exp).toDouble();
    final norm = raw / mag;
    final nice = norm <= 1 ? 1 : (norm <= 2 ? 2 : (norm <= 5 ? 5 : 10));
    return nice * mag;
  }

  /// 1 → 2 → 5 → 10 ক্রমে পরের ধাপ।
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

  /// ডান অক্ষের লেবেল: ধাপ অনুযায়ী দশমিক সংখ্যা।
  static String _fixed(double v, double step) {
    final d = step >= 1 ? 0 : (step >= 0.1 ? 1 : 2);
    return v.toStringAsFixed(d);
  }

  /// বাম অক্ষের ছোট লেবেল: 1.5k, -2M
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
