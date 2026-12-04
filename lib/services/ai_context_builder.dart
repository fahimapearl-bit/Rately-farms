import 'dart:math' as math;

import 'package:supabase_flutter/supabase_flutter.dart';

import 'ai_advisor_service.dart';

/// স্ক্রিনের বাস্তব রেকর্ড পড়ে AI-কে দেওয়ার মতো facts বানায়।
/// সংখ্যাগুলো অ্যাপের নিজের হিসাব-নিয়মেই (Chat/Advisor স্ক্রিনের সাথে মিলবে)।
class AiContextBuilder {
  AiContextBuilder(this._db);
  final SupabaseClient _db;

  Future<AiScreenContext> batchDetail(String batchId) async {
    final facts = await _batchFacts(batchId);
    final name = '${facts['batch_name'] ?? 'Batch'}';
    return AiScreenContext(
      screen: AiScreen.batchDetail,
      title: 'ব্যাচ: $name',
      batchId: batchId,
      batchName: name,
      facts: facts,
      quickPrompts: const <String>[
        'এই ব্যাচের সবচেয়ে বড় ঝুঁকি কী?',
        'মড়ক কেন বেশি, কী করবো?',
        'এখন বিক্রি করলে লাভ-ক্ষতি কত?',
      ],
    );
  }

  Future<AiScreenContext> expenses(String batchId) async {
    final facts = await _batchFacts(batchId);

    final all = await _db
        .from('expenses')
        .select('expense_type, amount')
        .eq('batch_id', batchId);

    final byType = <String, double>{};
    for (final row in all) {
      final type = '${row['expense_type'] ?? 'Other'}';
      byType[type] = (byType[type] ?? 0) + _asDouble(row['amount']);
    }
    byType.forEach((k, v) => byType[k] = _r2(v));
    facts['expense_by_type_bdt'] = byType;

    final recent = await _db
        .from('expenses')
        .select('expense_date, expense_type, description, amount')
        .eq('batch_id', batchId)
        .order('expense_date', ascending: false)
        .limit(15);
    facts['last_15_expenses'] = recent
        .map((r) => <String, dynamic>{
              'date': '${r['expense_date'] ?? ''}',
              'type': '${r['expense_type'] ?? ''}',
              'description': '${r['description'] ?? ''}',
              'amount_bdt': _r2(_asDouble(r['amount'])),
            })
        .toList(growable: false);

    final name = '${facts['batch_name'] ?? 'Batch'}';
    return AiScreenContext(
      screen: AiScreen.expense,
      title: 'খরচ ও লাভ: $name',
      batchId: batchId,
      batchName: name,
      facts: facts,
      quickPrompts: const <String>[
        'কোন খাতে টাকা সবচেয়ে বেশি নষ্ট হচ্ছে?',
        'প্রতি কেজি খরচ কমাতে কী করবো?',
        'ব্রেক-ইভেন দাম কত হওয়া উচিত?',
      ],
    );
  }

  Future<AiScreenContext> dailyLog(String batchId) async {
    final facts = await _batchFacts(batchId);

    final recent = await _db
        .from('daily_records')
        .select('record_date, feed_kg, water_litre, mortality, eggs_collected, avg_weight_kg')
        .eq('batch_id', batchId)
        .order('record_date', ascending: false)
        .limit(7);

    facts['last_7_daily_records'] = recent
        .map((r) => <String, dynamic>{
              'date': '${r['record_date'] ?? ''}',
              'feed_kg': _r2(_asDouble(r['feed_kg'])),
              'water_litre': _r2(_asDouble(r['water_litre'])),
              'mortality': _asInt(r['mortality']),
              'eggs': _asInt(r['eggs_collected']),
              'sample_avg_weight_kg': _asDouble(r['avg_weight_kg']) == 0
                  ? null
                  : _r3(_asDouble(r['avg_weight_kg'])),
            })
        .toList(growable: false);

    final name = '${facts['batch_name'] ?? 'Batch'}';
    return AiScreenContext(
      screen: AiScreen.dailyLog,
      title: 'দৈনিক লগ: $name',
      batchId: batchId,
      batchName: name,
      facts: facts,
      quickPrompts: const <String>[
        'আজকের এন্ট্রিতে কিছু ভুল আছে কি?',
        'খাদ্য ও পানির অনুপাত ঠিক আছে?',
        'গত ৭ দিনের ট্রেন্ড বলো',
      ],
    );
  }

  /// ব্যয়/বিক্রয়/লগ/ওজন সব একসাথে — `ai_advisor_screen.dart`-এর হিসাবের হুবহু অনুকরণ।
  Future<Map<String, dynamic>> _batchFacts(String batchId) async {
    final batch =
        await _db.from('batches').select().eq('id', batchId).single();

    final start = DateTime.tryParse('${batch['start_date'] ?? ''}');
    final ageDays = start == null
        ? 0
        : DateTime.now()
                .difference(DateTime(start.year, start.month, start.day))
                .inDays +
            1;

    final productionType = '${batch['production_type'] ?? ''}';
    final isLayer = productionType.toLowerCase().contains('egg');

    final initialBirds = _asInt(batch['initial_birds']);
    final addedBirds = _asInt(batch['additional_birds']);

    var mortality = 0;
    var eggs = 0;
    var latestDayEggs = 0;

    if (isLayer) {
      final logs = await _db
          .from('layer_daily_logs')
          .select('log_date, mortality_count, culling_count, total_eggs, good_eggs')
          .eq('batch_id', batchId)
          .order('log_date', ascending: true);
      for (final row in logs) {
        mortality += _asInt(row['mortality_count']) + _asInt(row['culling_count']);
        final day = _asInt(row['total_eggs'] ?? row['good_eggs']);
        eggs += day;
        latestDayEggs = day;
      }
    }

    var feedKg = 0.0;
    var waterL = 0.0;
    var latestWeight = 0.0;
    String? latestWeightDate;

    final daily = await _db
        .from('daily_records')
        .select('record_date, mortality, feed_kg, water_litre, avg_weight_kg')
        .eq('batch_id', batchId)
        .order('record_date', ascending: true);

    for (final row in daily) {
      if (!isLayer) mortality += _asInt(row['mortality']);
      feedKg += _asDouble(row['feed_kg']);
      waterL += _asDouble(row['water_litre']);
      final w = _asDouble(row['avg_weight_kg']);
      if (w > 0) {
        latestWeight = w;
        latestWeightDate = '${row['record_date'] ?? ''}';
      }
    }

    final sales = await _db
        .from('sales')
        .select('sale_type, quantity, weight_kg, unit_price, is_reversed')
        .eq('batch_id', batchId);

    var revenue = 0.0;
    var birdsSold = 0;
    for (final s in sales) {
      if (s['is_reversed'] == true) continue; // এডিট হওয়া বিক্রয় বাদ
      final qty = _asDouble(s['quantity']);
      final price = _asDouble(s['unit_price']);
      final weight = s['weight_kg'] == null ? null : _asDouble(s['weight_kg']);
      if ('${s['sale_type'] ?? ''}' == 'Bird' && weight != null && weight > 0) {
        revenue += weight * price;
      } else {
        revenue += qty * price;
      }
      if ('${s['sale_type'] ?? ''}' == 'Bird') birdsSold += qty.toInt();
    }

    final expenseRows =
        await _db.from('expenses').select('amount').eq('batch_id', batchId);
    var spend = 0.0;
    for (final row in expenseRows) {
      spend += _asDouble(row['amount']);
    }

    // মিড-সাইকেল ব্যাচ: opening_cost আসল খরচ; নাহলে চুজার দাম যোগ হবে।
    final openingCost = _asDouble(batch['opening_cost']);
    final startAgeDays = _asInt(batch['start_age_days']);
    final isMidCycle = openingCost > 0 || startAgeDays > 0;
    if (!isMidCycle) {
      final chickPrice = _asDouble(batch['chick_price']);
      if (chickPrice > 0 && initialBirds > 0) spend += chickPrice * initialBirds;
    }
    spend += openingCost;

    final liveBirds =
        math.max(0, initialBirds + addedBirds - mortality - birdsSold);
    final totalLiveWeight = latestWeight > 0 ? liveBirds * latestWeight : 0.0;

    return <String, dynamic>{
      'batch_name': '${batch['name'] ?? ''}',
      'production_type': productionType,
      'breed': '${batch['breed'] ?? ''}',
      'shed': '${batch['shed'] ?? ''}',
      'status': '${batch['status'] ?? ''}',
      'start_date': '${batch['start_date'] ?? ''}',
      'flock_age_days': ageDays,
      'birds_in_total': initialBirds + addedBirds,
      'birds_added_later': addedBirds,
      'mortality_and_culled': mortality,
      'mortality_rate_pct': (initialBirds + addedBirds) == 0
          ? null
          : _r2(mortality / (initialBirds + addedBirds) * 100),
      'birds_sold': birdsSold,
      'live_birds_now': liveBirds,
      'total_feed_kg': _r1(feedKg),
      'feed_per_live_bird_kg': liveBirds == 0 ? null : _r3(feedKg / liveBirds),
      'total_water_litre': _r1(waterL),
      'total_eggs_collected': eggs,
      'latest_day_eggs': latestDayEggs,
      'latest_sample_avg_weight_kg': latestWeight == 0 ? null : _r3(latestWeight),
      'latest_weight_date': latestWeightDate,
      'total_live_weight_kg': totalLiveWeight == 0 ? null : _r2(totalLiveWeight),
      'total_expenses_bdt': _r2(spend),
      'total_sales_bdt': _r2(revenue),
      'net_cashflow_bdt': _r2(revenue - spend),
      'cost_per_live_bird_bdt': liveBirds == 0 ? null : _r2(spend / liveBirds),
      'cost_per_kg_bdt':
          totalLiveWeight > 0 ? _r2(spend / totalLiveWeight) : null,
      'amount_still_to_recover_bdt': _r2(math.max(0, spend - revenue)),
      'mid_cycle_entry': isMidCycle,
    };
  }
}

int _asInt(dynamic v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse('${v ?? ''}') ?? 0;
}

double _asDouble(dynamic v) {
  if (v is num) return v.toDouble();
  return double.tryParse('${v ?? ''}') ?? 0;
}

double _r1(double v) => double.parse(v.toStringAsFixed(1));
double _r2(double v) => double.parse(v.toStringAsFixed(2));
double _r3(double v) => double.parse(v.toStringAsFixed(3));
