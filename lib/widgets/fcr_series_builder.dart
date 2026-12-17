import 'fcr_profit_chart.dart';

/// ব্যাচের প্রতিটি রেকর্ড-করা দিনের জন্য একটি [FcrChartData] বানায়:
///   মোট আয় ("ওই দিন বাকি পাখি বিক্রি করলে" + আগের বিক্রি) − জমানো খরচ
///
/// প্রয়োজনীয় ডেটা:
///  * batch        — start_date, start_age_days, initial_birds, opening_cost
///  * dailyRecords — record_date, mortality, avg_weight_kg, total_cost (বা খাতওয়ারি খরচ)
///  * sales        — sale_date, sale_type (Bird/Egg/Manure), quantity, unit_price,
///                   weight_kg, egg_purpose, is_reversed
///  * marketPrices — price_date, category (broiler/sonali/desi/layer/table_egg/hatching_egg), price_per_unit, unit
///  * birdAdditions (ঐচ্ছিক) — additional_birds + তারিখ
///  * weights (ঐচ্ছিক)       — weight_date, average_weight_kg (আলাদা ওজন-টেবিল থাকলে)
///
/// গড় ওজন বা Bird-এর বাজারদর না থাকলে খালি তালিকা ফেরত দেয়
/// (ভুল "সব ক্ষতি" চার্ট দেখানোর চেয়ে চার্ট না দেখানো ভালো)।
List<FcrChartData> buildFcrSeries({
  required Map<String, dynamic> batch,
  required List<Map<String, dynamic>> dailyRecords,
  required List<Map<String, dynamic>> sales,
  required List<Map<String, dynamic>> marketPrices,
  required bool isLayer,
  List<Map<String, dynamic>> birdAdditions = const [],
  List<Map<String, dynamic>> weights = const [],
}) {
  final start = _day(batch['start_date']);
  if (start == null || dailyRecords.isEmpty) return const [];

  final startAge = _num(batch['start_age_days']).round();
  final initialBirds = _num(batch['initial_birds']).round();
  final openingCost = _num(batch['opening_cost']);

  // ---- দৈনিক রেকর্ড: তারিখ অনুযায়ী যোগফল ----
  final dayCost = <DateTime, double>{};
  final dayMort = <DateTime, double>{};
  final weightBuckets = <DateTime, List<double>>{};

  void addWeight(DateTime? dt, double v) {
    if (dt == null || v <= 0) return;
    (weightBuckets[dt] ??= <double>[]).add(v);
  }

  for (final r in dailyRecords) {
    final dt = _day(r['record_date']);
    if (dt == null) continue;
    dayCost[dt] = (dayCost[dt] ?? 0) + _rowCost(r);
    dayMort[dt] = (dayMort[dt] ?? 0) + _num(r['mortality']);
    addWeight(dt, _num(r['avg_weight_kg']));
  }
  for (final w in weights) {
    addWeight(_day(w['weight_date']), _num(w['average_weight_kg']));
  }

  final weightSeries = weightBuckets.entries
      .map((e) => MapEntry(e.key, e.value.reduce((a, b) => a + b) / e.value.length))
      .toList()
    ..sort((a, b) => a.key.compareTo(b.key));

  final birdPrices =
      _priceSeries(marketPrices, [_birdCategory(batch, isLayer)]);
  final tableEggPrices =
      _priceSeries(marketPrices, ['table_egg'], isEgg: true);
  final eggPrices = tableEggPrices.isNotEmpty
      ? tableEggPrices
      : _priceSeries(marketPrices, ['hatching_egg'], isEgg: true);
  if (weightSeries.isEmpty || birdPrices.isEmpty) return const [];

  // ---- বিক্রি ----
  final birdSales = <_Ev>[];
  final hatchEggs = <_Ev>[];
  final tableEggs = <_Ev>[];
  final other = <_Ev>[];

  for (final s in sales) {
    if (_isTrue(s['is_reversed'])) continue;
    final dt = _day(s['sale_date']);
    if (dt == null) continue;
    final qty = _num(s['quantity']);
    final price = _num(s['unit_price']);
    final type = (s['sale_type'] ?? '').toString().toLowerCase();

    switch (type) {
      case 'bird':
        // weight_kg থাকলে কেজি × রেট, নইলে সংখ্যা × রেট
        final kg = _num(s['weight_kg']);
        birdSales.add(_Ev(dt, qty, kg > 0 ? kg * price : qty * price));
        break;
      case 'egg':
        final purpose =
            (s['egg_purpose'] ?? s['egg_type'] ?? '').toString().toLowerCase();
        final ev = _Ev(dt, qty, qty * price);
        if (purpose.contains('hatch')) {
          hatchEggs.add(ev);
        } else {
          tableEggs.add(ev);
        }
        break;
      case 'manure':
        other.add(_Ev(dt, 0, qty * price));
        break;
    }
  }

  final adds = <_Ev>[
    for (final a in birdAdditions)
      _Ev(
        _day(a['addition_date'] ??
                a['added_date'] ??
                a['date'] ??
                a['created_at']) ??
            start,
        _num(a['additional_birds']),
        0,
      ),
  ];

  for (final list in [birdSales, hatchEggs, tableEggs, other, adds]) {
    list.sort((a, b) => a.date.compareTo(b.date));
  }

  // ---- দিন ধরে ধরে জমানো হিসাব ----
  final dates = dayCost.keys.toList()..sort();

  double cumCost = openingCost;
  double cumMort = 0, cumAdd = 0;
  double cumBirdQty = 0, cumBirdAmt = 0;
  double cumHatch = 0, cumTable = 0, cumOther = 0;
  var iBird = 0, iHatch = 0, iTable = 0, iOther = 0, iAdd = 0;

  final out = <FcrChartData>[];

  for (final d in dates) {
    cumCost += dayCost[d] ?? 0;
    cumMort += dayMort[d] ?? 0;

    while (iBird < birdSales.length && !birdSales[iBird].date.isAfter(d)) {
      cumBirdQty += birdSales[iBird].qty;
      cumBirdAmt += birdSales[iBird].amount;
      iBird++;
    }
    while (iHatch < hatchEggs.length && !hatchEggs[iHatch].date.isAfter(d)) {
      cumHatch += hatchEggs[iHatch].amount;
      iHatch++;
    }
    while (iTable < tableEggs.length && !tableEggs[iTable].date.isAfter(d)) {
      cumTable += tableEggs[iTable].amount;
      iTable++;
    }
    while (iOther < other.length && !other[iOther].date.isAfter(d)) {
      cumOther += other[iOther].amount;
      iOther++;
    }
    while (iAdd < adds.length && !adds[iAdd].date.isAfter(d)) {
      cumAdd += adds[iAdd].qty;
      iAdd++;
    }

    final weight = _weightAt(weightSeries, d);
    if (weight == null) continue; // প্রথম ওজন-এন্ট্রির আগের দিন বাদ

    final birdRate = _rateAt(birdPrices, d);
    if (birdRate <= 0) continue;

    final alive = (initialBirds + cumAdd - cumMort - cumBirdQty)
        .clamp(0, double.infinity)
        .toDouble();
    final liveValue = alive * weight * birdRate;

    out.add(FcrChartData(
      batchAge: d.difference(start).inDays + 1 + startAge,
      cost: cumCost,
      meatIncome: cumBirdAmt + liveValue + cumOther,
      hatchingEggIncome: cumHatch,
      tableEggIncome: cumTable,
      marketPrice: isLayer ? _rateAt(eggPrices, d) : birdRate,
    ));
  }

  return out;
}

// ======================================================================
// helpers
// ======================================================================

class _Ev {
  final DateTime date;
  final double qty;
  final double amount;
  _Ev(this.date, this.qty, this.amount);
}

double _num(Object? v) {
  if (v is num) return v.toDouble();
  return double.tryParse(v?.toString() ?? '') ?? 0;
}

bool _isTrue(Object? v) => v == true || v?.toString().toLowerCase() == 'true';

/// শুধু তারিখ (UTC মধ্যরাত) — সময় ও টাইমজোন ঝামেলা এড়াতে।
DateTime? _day(Object? v) {
  if (v == null) return null;
  final p = DateTime.tryParse(v.toString());
  if (p == null) return null;
  return DateTime.utc(p.year, p.month, p.day);
}

double _rowCost(Map r) {
  final stored = _num(r['total_cost']);
  if (stored > 0) return stored;
  return _num(r['feed_cost']) +
      _num(r['medicine_cost']) +
      _num(r['vaccine_cost']) +
      _num(r['labour_cost']) +
      _num(r['electricity_cost']) +
      _num(r['transport_cost']) +
      _num(r['others_cost']);
}

/// ডিমের দর প্রতি পিসে আনা (ডজন/হালি/শত হলে ভাগ করে)।
double _eggPerPiece(double rate, String unit) {
  final u = unit.toLowerCase();
  if (u.contains('dozen') || u.contains('ডজন')) return rate / 12;
  if (u.contains('hali') || u.contains('হালি')) return rate / 4;
  if (u.contains('100') || u.contains('শত')) return rate / 100;
  return rate;
}

/// ব্যাচের ধরন অনুযায়ী market_prices-এর `category` কী।
String _birdCategory(Map<String, dynamic> batch, bool isLayer) {
  if (isLayer) return 'layer';
  final c = '${batch['production_category'] ?? ''} ${batch['breed'] ?? ''}'
      .toLowerCase();
  if (c.contains('sonali')) return 'sonali';
  if (c.contains('desi')) return 'desi';
  return 'broiler';
}

/// market_prices থেকে নির্দিষ্ট category-র দর, তারিখ অনুযায়ী সাজানো।
List<MapEntry<DateTime, double>> _priceSeries(
  List<Map<String, dynamic>> rows,
  List<String> categories, {
  bool isEgg = false,
}) {
  final out = <MapEntry<DateTime, double>>[];
  for (final p in rows) {
    final cat = (p['category'] ?? '').toString().toLowerCase();
    if (!categories.contains(cat)) continue;
    final dt = _day(p['price_date']);
    if (dt == null) continue;
    var rate = _num(p['price_per_unit']) > 0
        ? _num(p['price_per_unit'])
        : _num(p['price']);
    if (rate <= 0) continue;
    if (isEgg) rate = _eggPerPiece(rate, (p['unit'] ?? '').toString());
    out.add(MapEntry(dt, rate));
  }
  out.sort((a, b) => a.key.compareTo(b.key));
  return out;
}

/// ওই তারিখ বা তার আগের সর্বশেষ দর; আগে কিছু না থাকলে প্রথম দর।
double _rateAt(List<MapEntry<DateTime, double>> series, DateTime d) {
  if (series.isEmpty) return 0;
  var rate = series.first.value;
  for (final e in series) {
    if (e.key.isAfter(d)) break;
    rate = e.value;
  }
  return rate;
}

/// দুই ওজন-এন্ট্রির মাঝে রৈখিক ইন্টারপোলেশন; শেষ এন্ট্রির পরে শেষ ওজনই
/// ধরা হয় (রক্ষণশীল); প্রথম এন্ট্রির আগে null।
double? _weightAt(List<MapEntry<DateTime, double>> w, DateTime d) {
  if (w.isEmpty || d.isBefore(w.first.key)) return null;
  if (!d.isBefore(w.last.key)) return w.last.value;
  for (var i = 0; i < w.length - 1; i++) {
    final a = w[i];
    final b = w[i + 1];
    if (!d.isBefore(a.key) && !d.isAfter(b.key)) {
      final span = b.key.difference(a.key).inDays;
      if (span <= 0) return b.value;
      final t = d.difference(a.key).inDays / span;
      return a.value + (b.value - a.value) * t;
    }
  }
  return w.last.value;
}
