/* =========================================================================
   Rately Farms — Profit / Loss · Market price · Break-even (Flutter)
   Single chart, fl_chart. Mirrors the admin console's Performance & FCR page
   so app and dashboard figures match.

   P/L model — batch-type aware:
   • Broiler / Sonali / Cockerel: revenue = bird sales (weight_kg × unit_price)
   • Layer: revenue = TABLE eggs × table rate + HATCHING eggs × hatching rate
            (hatching eggs only exist for breeder flocks; commercial layers
            produce table eggs only) + spent-hen (cull) sales at end of lay
            + manure sales. Meat weight is NOT the layer revenue driver.
   • Costs: daily_records.total_cost (feed, medicine, vaccine, labour,
            electricity, transport, others) — the exact columns
            lib/daily_record_screen.dart writes.
   • Break-even = cumulative cost ÷ cumulative sold kg (broiler)
            or per-DOZEN egg cost vs egg rate (layer).
   • Layer FCR = feed kg ÷ dozen eggs, or ÷ kg of egg mass (60 g/egg) —
            never feed ÷ meat weight for layers.

   Expected row keys (same as the Flutter app already reads):
   daily_records: record_date, batch_id, feed_kg, mortality, eggs_good,
                  eggs_damaged, feed_cost, medicine_cost, vaccine_cost,
                  labour_cost, electricity_cost, transport_cost, others_cost,
                  total_cost
   sales:         sale_date, batch_id, sale_type ('Bird'|'Egg'|'Manure'),
                  quantity, weight_kg, unit_price, egg_type ('table'|'hatching', optional)
   market_prices: price_date, price_type ('Bird'|'Egg'), price / price_per_unit, unit
   ========================================================================= */
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

/* ======================================================================= */
/*  Models                                                                  */
/* ======================================================================= */

class MonthlyPL {
  final String month;          // 'YYYY-MM'
  final double revenue;        // actual sales income
  final double cost;           // daily_records + manual expenses
  final double marketPrice;    // last-known bird rate (৳/kg) or egg rate (৳/pc)
  final double? breakEven;     // ৳/kg (broiler) — null until any kg is sold
  double get net => revenue - cost;
  const MonthlyPL({
    required this.month,
    required this.revenue,
    required this.cost,
    required this.marketPrice,
    required this.breakEven,
  });
}

/// Layer-flock economics — the layer-correct answer to "P/L".
class LayerEconomics {
  final int tableEggs;       // pieces, sale_type 'Egg' && egg_type != 'hatching'
  final int hatchingEggs;    // pieces, egg_type == 'hatching' (breeder flocks only)
  final int damagedEggs;     // eggs_damaged — counted in production, not revenue
  final double tableEggRate; // ৳/piece from market_prices
  final double hatchingEggRate; // ৳/piece; 0 when flock has none
  final double spentHenRevenue;  // cull sales: live weight × market rate
  final double manureRevenue;
  final double totalCost;        // includes amortized pullet cost (see note)
  final double pulletCost;       // initial birds × pullet price, amortized over lay
  final double feedKg;

  double get tableEggRevenue => tableEggs * tableEggRate;
  double get hatchingEggRevenue => hatchingEggs * hatchingEggRate;
  double get eggRevenue => tableEggRevenue + hatchingEggRevenue;
  double get otherRevenue => spentHenRevenue + manureRevenue;
  double get totalRevenue => eggRevenue + otherRevenue;
  double get net => totalRevenue - totalCost;

  /// Layer FCR — feed per dozen eggs (standard layer metric).
  double get fcrPerDozen => tableEggs + hatchingEggs > 0
      ? feedKg / ((tableEggs + hatchingEggs) / 12)
      : 0;

  /// Layer FCR — feed per kg of egg mass (60 g per egg).
  double get fcrPerKgEggMass => (tableEggs + hatchingEggs) > 0
      ? feedKg / ((tableEggs + hatchingEggs) * 0.060)
      : 0;

  /// Break-even egg price: cost ÷ total eggs sold (৳/piece).
  double? get breakEvenPerEgg => (tableEggs + hatchingEggs) > 0
      ? totalCost / (tableEggs + hatchingEggs)
      : null;
  const LayerEconomics({
    required this.tableEggs,
    required this.hatchingEggs,
    required this.damagedEggs,
    required this.tableEggRate,
    required this.hatchingEggRate,
    required this.spentHenRevenue,
    required this.manureRevenue,
    required this.totalCost,
    required this.pulletCost,
    required this.feedKg,
  });
}

/* ======================================================================= */
/*  Computation — same logic as admin app.js computePerfData()              */
/* ======================================================================= */

String _mkey(Object? d) => d == null ? '' : d.toString().substring(0, 7);

double _n(Object? v) {
  if (v is num) return v.toDouble();
  return double.tryParse(v?.toString() ?? '') ?? 0;
}

double _rowTotalCost(Map r) {
  final stored = _n(r['total_cost']);
  if (stored > 0) return stored;
  // Legacy rows: rebuild from buckets, same as daily_record_screen.dart
  return _n(r['feed_cost']) + _n(r['medicine_cost']) + _n(r['vaccine_cost']) +
      _n(r['labour_cost']) + _n(r['electricity_cost']) +
      _n(r['transport_cost']) + _n(r['others_cost']);
}

double _saleTotal(Map s) => _n(s['quantity']) * _n(s['unit_price']);

/// P/L per month for ONE batch (or a list of batches merged).
/// [isLayer] flips the revenue model between meat and eggs.
List<MonthlyPL> computeMonthlyPL({
  required List<Map<String, dynamic>> dailyRecords,
  required List<Map<String, dynamic>> sales,
  required List<Map<String, dynamic>> marketPrices,
  required bool isLayer,
  int monthsBack = 6,
}) {
  final keys = <String>{
    ...dailyRecords.map((r) => _mkey(r['record_date'])),
    ...sales.map((s) => _mkey(s['sale_date'])),
    ...marketPrices.map((p) => _mkey(p['price_date'])),
  }.where((k) => k.isNotEmpty).toList()..sort();
  final months = keys.length <= monthsBack ? keys : keys.sublist(keys.length - monthsBack);

  double rev = 0, cost = 0, soldKg = 0, cumCost = 0, cumKg = 0;
  double lastPrice = 0;
  final perMonth = <String, Map<String, double>>{
    for (final m in months) m: {'rev': 0, 'cost': 0, 'kg': 0, 'birdP': 0},
  };

  for (final r in dailyRecords) {
    final k = _mkey(r['record_date']);
    if (!perMonth.containsKey(k)) continue;
    perMonth[k]!['cost'] = perMonth[k]!['cost']! + _rowTotalCost(r);
  }
  for (final s in sales) {
    final k = _mkey(s['sale_date']);
    if (!perMonth.containsKey(k)) continue;
    perMonth[k]!['rev'] = perMonth[k]!['rev']! + _saleTotal(s);
    if (!isLayer && s['sale_type'] == 'Bird') {
      perMonth[k]!['kg'] = perMonth[k]!['kg']! + _n(s['weight_kg']);
    }
  }
  for (final p in marketPrices) {
    final k = _mkey(p['price_date']);
    if (!perMonth.containsKey(k)) continue;
    final rate = _n(p['price_per_unit']) > 0 ? _n(p['price_per_unit']) : _n(p['price']);
    final wantType = isLayer ? 'Egg' : 'Bird';
    if (p['price_type'] == wantType && rate > 0) {
      perMonth[k]!['birdP'] = rate; // monthly latest rate; carry-forward below
    }
  }

  final out = <MonthlyPL>[];
  for (final m in months) {
    final d = perMonth[m]!;
    rev += d['rev']!;
    cost += d['cost']!;
    cumCost += d['cost']!;
    cumKg += d['kg']!;
    if (d['birdP']! > 0) lastPrice = d['birdP']!; // carry last known price
    out.add(MonthlyPL(
      month: m,
      revenue: rev,
      cost: cost,
      marketPrice: lastPrice,
      breakEven: cumKg > 0 ? cumCost / cumKg : null,
    ));
  }
  return out;
}

/// Layer-flock P/L split: table vs hatching eggs, spent hens, manure.
LayerEconomics computeLayerEconomics({
  required List<Map<String, dynamic>> dailyRecords,
  required List<Map<String, dynamic>> sales,
  required double tableEggRate,
  double hatchingEggRate = 0,
  int initialBirds = 0,
  double pulletPricePerBird = 0,
  int layMonthsElapsed = 1,
}) {
  int table = 0, hatching = 0, damaged = 0;
  double spentHen = 0, manure = 0, feedKg = 0, dailyCost = 0;
  for (final r in dailyRecords) {
    feedKg += _n(r['feed_kg']);
    damaged += _n(r['eggs_damaged']).toInt();
    dailyCost += _rowTotalCost(r);
  }
  for (final s in sales) {
    switch (s['sale_type']) {
      case 'Egg':
        if (s['egg_type']?.toString().toLowerCase() == 'hatching') {
          hatching += _n(s['quantity']).toInt();
        } else {
          table += _n(s['quantity']).toInt();
        }
        break;
      case 'Bird': // spent hens / culls at end of lay: live kg × rate
        spentHen += _n(s['weight_kg']) * _n(s['unit_price']);
        break;
      case 'Manure':
        manure += _saleTotal(s);
        break;
    }
  }
  final pulletTotal = initialBirds * pulletPricePerBird;
  final pulletAmortized = layMonthsElapsed > 0 ? pulletTotal / layMonthsElapsed : pulletTotal;
  return LayerEconomics(
    tableEggs: table,
    hatchingEggs: hatching,
    damagedEggs: damaged,
    tableEggRate: tableEggRate,
    hatchingEggRate: hatchingEggRate,
    spentHenRevenue: spentHen,
    manureRevenue: manure,
    totalCost: dailyCost + pulletAmortized,
    pulletCost: pulletAmortized,
    feedKg: feedKg,
  );
}

/* ======================================================================= */
/*  The chart — P/L bars + market-price line + break-even line, one plot    */
/* ======================================================================= */

class ProfitLossChart extends StatelessWidget {
  final List<MonthlyPL> series;
  final Color profitColor, lossColor, priceColor, breakEvenColor;
  final String Function(double) moneyFmt;

  const ProfitLossChart({
    super.key,
    required this.series,
    this.profitColor = const Color(0xFF2E7D32),
    this.lossColor = const Color(0xFFC62828),
    this.priceColor = const Color(0xFF1565C0),
    this.breakEvenColor = const Color(0xFFF9A825),
    this.moneyFmt = _defaultMoney,
  });

  static String _defaultMoney(double v) =>
      '৳${v.abs() >= 1000 ? (v / 1000).toStringAsFixed(1) + 'k' : v.round()}';

  @override
  Widget build(BuildContext context) {
    if (series.isEmpty) {
      return const SizedBox(height: 220, child: Center(child: Text('এখনো ডেটা নেই')));
    }
    // One shared Y-scale across ALL series (same as admin console chart).
    final vals = <double>[0];
    for (final s in series) {
      vals..add(s.net)..add(s.marketPrice);
      if (s.breakEven != null) vals.add(s.breakEven!);
    }
    var yMax = vals.reduce((a, b) => a > b ? a : b);
    var yMin = vals.reduce((a, b) => a < b ? a : b);
    if (yMax == yMin) yMax = yMax.abs() + 1;
    final pad = (yMax - yMin) * 0.1;
    yMax += pad; yMin -= pad;
    final n = series.length.toDouble();

    final bars = BarChartData(
      minY: yMin, maxY: yMax,
      alignment: BarChartAlignment.center,
      gridData: const FlGridData(show: false),
      borderData: FlBorderData(show: false),
      titlesData: _axisTitles(yMin, yMax),
      barTouchData: BarTouchData(
        touchTooltipData: BarTouchTooltipData(
          getTooltipItem: (g, i, rod, j) => BarTooltipItem(
            '${_shortMonth(series[g.x.toInt()].month)}\n${moneyFmt(series[g.x.toInt()].net)}',
            const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
          ),
        ),
      ),
      barGroups: List.generate(series.length, (i) {
        final s = series[i];
        return BarChartGroupData(x: i, barRods: [
          BarChartRodData(
            toY: s.net,
            width: 22,
            borderRadius: BorderRadius.circular(4),
            color: s.net >= 0 ? profitColor : lossColor,
          ),
        ]);
      }),
    );

    // fl_chart has no native combo chart, so the two lines are an identical-
    // scale LineChart overlaid with IgnorePointer (bars keep their touch).
    final lines = LineChartData(
      minY: yMin, maxY: yMax,
      minX: -0.5, maxX: n - 0.5,
      gridData: const FlGridData(show: false),
      borderData: FlBorderData(show: false),
      titlesData: const FlTitlesData(show: false),
      lineTouchData: const LineTouchData(enabled: false),
      lineBarsData: [
        _line(series.map((s) => s.marketPrice).toList(), priceColor, dashed: false),
        _line(series.map((s) => s.breakEven).toList(), breakEvenColor, dashed: true),
      ],
    );

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(
        height: 260,
        child: Stack(children: [
          BarChart(bars),
          IgnorePointer(child: LineChart(lines)),
        ]),
      ),
      const SizedBox(height: 8),
      Wrap(spacing: 16, runSpacing: 4, children: [
        _legend(profitColor, 'লাভ (নিট)'),
        _legend(lossColor, 'ক্ষতি (নিট)'),
        _legend(priceColor, 'বাজার দর (৳/kg)'),
        _legend(breakEvenColor, 'ব্রেক-ইভেন (৳/kg)'),
      ]),
    ]);
  }

  LineChartBarData _line(List<double?> ys, Color c, {required bool dashed}) {
    final spots = <FlSpot>[];
    double? last;
    for (var i = 0; i < series.length; i++) {
      final v = ys[i] ?? last; // carry-forward, same as admin chart
      if (v != null) { spots.add(FlSpot(i.toDouble(), v)); last = v; }
    }
    return LineChartBarData(
      spots: spots,
      dashArray: dashed ? const [7, 5] : null,
      dotData: FlDotData(
        show: true,
        getDotPainter: (s, _, __, ___) => FlDotCirclePainter(radius: 3.5, color: c),
      ),
      barWidth: 2.5,
      color: c,
    );
  }

  FlTitlesData _axisTitles(double yMin, double yMax) {
    String tick(double v) => moneyFmt(v);
    return FlTitlesData(
      leftTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true, reservedSize: 52,
          getTitlesWidget: (v, _) => Text(tick(v),
              style: const TextStyle(fontSize: 10, color: Colors.grey)),
        ),
      ),
      bottomTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true, reservedSize: 26,
          getTitlesWidget: (v, _) {
            final i = v.round();
            if (i < 0 || i >= series.length) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(_shortMonth(series[i].month),
                  style: const TextStyle(fontSize: 10, color: Colors.grey)),
            );
          },
        ),
      ),
      topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
    );
  }

  static String _shortMonth(String ym) => '${ym.substring(5)}/${ym.substring(2, 4)}';

  Widget _legend(Color c, String label) => Row(mainAxisSize: MainAxisSize.min, children: [
    Container(width: 9, height: 9, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
    const SizedBox(width: 5),
    Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
  ]);
}

/* ======================================================================= */
/*  Integration — drop this into a new Performance screen                   */
/* ======================================================================= */
//
// 1) pubspec.yaml →  dependencies:  fl_chart: ^0.68.0   (already used by feed_charts.dart)
//
// 2) Fetch the three tables once (same Supabase client as the app):
//    final daily = await sb.from('daily_records').select()
//        .eq('batch_id', batchId).order('record_date');
//    final sales  = await sb.from('sales').select()
//        .eq('batch_id', batchId).order('sale_date');
//    final prices = await sb.from('market_prices').select()
//        .order('price_date', ascending: false);
//
// 3) Build & show:
//    final isLayer = batch['production_type'] == 'layer';
//    final series = computeMonthlyPL(
//        dailyRecords: daily, sales: sales, marketPrices: prices, isLayer: isLayer);
//
//    if (isLayer) {
//      final le = computeLayerEconomics(
//        dailyRecords: daily, sales: sales,
//        tableEggRate: latestEggRate,        // from market_prices, Egg
//        hatchingEggRate: latestHatchingRate,// breeder flocks only; 0 otherwise
//        initialBirds: batch['initial_birds'],
//        pulletPricePerBird: batch['pullet_price'] ?? 0,
//        layMonthsElapsed: layMonths,
//      );
//      // Header KPIs: le.fcrPerDozen, le.fcrPerKgEggMass,
//      // le.breakEvenPerEgg, le.net — NOT feed÷meat-kg for layers.
//    }
//
//    ProfitLossChart(series: series)
//
// 4) Hatching-egg support: sales rows need an `egg_type` column
//    ('table' | 'hatching'). If it is missing, run:
//      alter table sales add column if not exists egg_type text default 'table';
//    Commercial layers keep 'table'; breeder flocks log hatching sales with
//    'hatching' so the two prices stay separate.
/* ========================================================================= */
