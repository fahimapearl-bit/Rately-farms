// lib/performance_fcr_report_screen.dart
//
// Performance & FCR report for owner and accepted batch collaborators.
// Daily Records are the primary source for feed and average body weight.
// Shared-row visibility is enforced by Supabase RLS.

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_colors.dart';
import 'batch_sharing.dart';
import 'poultry_standards.dart';
import 'widgets/fcr_profit_chart.dart';
import 'widgets/fcr_series_builder.dart';

class PerformanceFcrReportScreen extends StatefulWidget {
  final String? initialBatchId;

  const PerformanceFcrReportScreen({super.key, this.initialBatchId});

  @override
  State<PerformanceFcrReportScreen> createState() =>
      _PerformanceFcrReportScreenState();
}

class _PerformanceFcrReportScreenState
    extends State<PerformanceFcrReportScreen> {
  final SupabaseClient _client = Supabase.instance.client;
  final NumberFormat _money = NumberFormat('#,##0.##');

  bool _loading = true;
  String? _error;

  List<Map<String, dynamic>> _batches = [];
  List<Map<String, dynamic>> _records = [];
  List<Map<String, dynamic>> _sales = [];
  List<Map<String, dynamic>> _prices = [];
  String? _selectedBatchId;

  @override
  void initState() {
    super.initState();
    _selectedBatchId = widget.initialBatchId;
    _load();
  }

  double _n(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  int _i(dynamic value) => _n(value).round();

  DateTime? _date(dynamic value) {
    if (value == null) return null;
    return DateTime.tryParse(value.toString());
  }

  DateTime _day(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final user = _client.auth.currentUser;
      if (user == null) {
        throw Exception('User not logged in');
      }

      // Includes batches owned by this account and accepted shared batches.
      final access = await loadAccessibleBatches(_client);
      final batches =
          List<Map<String, dynamic>>.from(access.batches as List);

      final batchIds = batches
          .map((batch) => batch['id']?.toString())
          .whereType<String>()
          .where((id) => id.isNotEmpty)
          .toList();

      List<Map<String, dynamic>> records = [];
      List<Map<String, dynamic>> sales = [];
      List<Map<String, dynamic>> prices = [];

      try {
        final priceRows = await _client
            .from('market_prices')
            .select('*')
            .order('price_date', ascending: false);
        prices = List<Map<String, dynamic>>.from(priceRows as List);
      } catch (_) {
        // চার্টের জন্য ঐচ্ছিক ডেটা; ব্যর্থ হলে রিপোর্ট চলবে
      }

      // Do not filter daily_records by user_id. An accepted collaborator may
      // enter records for a batch owned by another account. RLS policies
      // daily_records_shared_read / owner decide which rows are visible.
      if (batchIds.isNotEmpty) {
        final rows = await _client
            .from('daily_records')
            .select('*')
            .inFilter('batch_id', batchIds)
            .order('record_date', ascending: true);

        records = List<Map<String, dynamic>>.from(rows as List);

        try {
          final saleRows = await _client
              .from('sales')
              .select('*')
              .inFilter('batch_id', batchIds)
              .order('sale_date', ascending: true);
          sales = List<Map<String, dynamic>>.from(saleRows as List);
        } catch (_) {
          // sales না পেলেও রিপোর্ট চলবে
        }
      }

      if (!mounted) return;

      setState(() {
        _batches = batches;
        _records = records;
        _sales = sales;
        _prices = prices;

        if (_selectedBatchId == null ||
            !batches.any((b) => b['id']?.toString() == _selectedBatchId)) {
          _selectedBatchId =
              batches.isNotEmpty ? batches.first['id']?.toString() : null;
        }

        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  Map<String, dynamic>? get _selected {
    for (final batch in _batches) {
      if (batch['id']?.toString() == _selectedBatchId) return batch;
    }
    return null;
  }

  int _ageDays(Map<String, dynamic> batch) {
    final start = _date(batch['start_date']);
    if (start == null) return 0;

    final today = _day(DateTime.now());
    final startDay = _day(start);
    final days = today.difference(startDay).inDays + 1;
    return days < 0 ? 0 : days;
  }

  int _additionalBirds(Map<String, dynamic> batch) {
    // bird_additions is owner-only under the current RLS policy.
    // The database trigger maintains this aggregate on batches.
    return _i(batch['additional_birds']);
  }

  int _mortality(List<Map<String, dynamic>> records) {
    return records.fold<int>(
      0,
      (sum, record) => sum + _i(record['mortality']),
    );
  }

  bool _isLayer(Map<String, dynamic> batch) {
    final type = '${batch['production_type'] ?? ''}'.toLowerCase();
    final category = '${batch['production_category'] ?? ''}'.toLowerCase();
    final breed = '${batch['breed'] ?? ''}'.toLowerCase();

    return type.contains('layer') ||
        category.contains('layer') ||
        breed.contains('layer');
  }

  bool _looksLikeMidCycle(Map<String, dynamic> batch) {
    // Existing Add Batch flow stores pre-onboarding feed as opening_feed_kg.
    // Also compare created_at and start_date when created_at is available.
    if (_n(batch['opening_feed_kg']) > 0) return true;

    final created = _date(batch['created_at']);
    final start = _date(batch['start_date']);
    if (created != null && start != null) {
      final gap = _day(created).difference(_day(start)).inDays;
      if (gap >= 2) return true;
    }

    return false;
  }

  String? _fcrUnavailableReason({
    required Map<String, dynamic> batch,
    required int addedBirds,
    required bool midCycle,
  }) {
    if (_isLayer(batch)) {
      return 'Layer FCR-এর জন্য ডিমের মোট ওজন (egg mass) দরকার। '
          'বর্তমান Daily Records-এ egg-mass হিসাব নিশ্চিত না হওয়ায় '
          'এখানে body-weight FCR দেখানো হচ্ছে না।';
    }

    if (midCycle) {
      return 'এটি Mid-cycle batch বলে মনে হচ্ছে। '
          'শুরুর জীবিত পাখির সংখ্যা ও শুরুর গড় ওজনের নির্ভরযোগ্য baseline '
          'না থাকায় cumulative FCR দেখানো হচ্ছে না।';
    }

    if (addedBirds > 0) {
      return 'এই ব্যাচে পরে অতিরিক্ত পাখি যোগ হয়েছে। '
          'যোগের সময় তাদের সংখ্যা ও গড় ওজনের baseline সংরক্ষিত না থাকায় '
          'একটি নির্ভরযোগ্য FCR হিসাব করা যাচ্ছে না।';
    }

    return null;
  }

  _BatchMetrics? _computeMetrics(Map<String, dynamic> batch) {
    final batchId = batch['id']?.toString();
    if (batchId == null) return null;

    final records = _records
        .where((record) => record['batch_id']?.toString() == batchId)
        .toList()
      ..sort((a, b) {
        final da = _date(a['record_date']);
        final db = _date(b['record_date']);
        if (da == null && db == null) return 0;
        if (da == null) return -1;
        if (db == null) return 1;
        return da.compareTo(db);
      });

    final openingFeedKg = _n(batch['opening_feed_kg']);
    final dailyFeedKg = records.fold<double>(
      0,
      (sum, record) => sum + _n(record['feed_kg']),
    );
    final totalFeedKg = openingFeedKg + dailyFeedKg;

    // Only recorded daily feed_cost is counted. opening_cost is a general
    // opening cost balance in the Add Batch flow, not proven to be feed-only.
    final totalFeedCost = records.fold<double>(
      0,
      (sum, record) => sum + _n(record['feed_cost']),
    );

    // Daily Records are the current primary weight source.
    // Use the latest valid recorded average weight, not a future extrapolation.
    double currentAvgKg = 0;
    DateTime? latestWeightDate;

    for (final record in records) {
      final weight = _n(record['avg_weight_kg']);
      final date = _date(record['record_date']);

      if (weight <= 0 || date == null) continue;

      if (latestWeightDate == null || date.isAfter(latestWeightDate)) {
        latestWeightDate = date;
        currentAvgKg = weight;
      }
    }

    if (totalFeedKg <= 0 && currentAvgKg <= 0) return null;

    final initialBirds = _i(batch['initial_birds'] ?? batch['total_birds']);
    final addedBirds = _additionalBirds(batch);
    final totalBirds = initialBirds + addedBirds;
    final mortality = _mortality(records);
    final liveBirds = (totalBirds - mortality).clamp(0, totalBirds).toInt();

    final midCycle = _looksLikeMidCycle(batch);
    final unavailableReason = _fcrUnavailableReason(
      batch: batch,
      addedBirds: addedBirds,
      midCycle: midCycle,
    );

    double? fcr;
    double? totalGainKg;
    double? costPerKgGain;

    if (unavailableReason == null &&
        currentAvgKg > 0 &&
        liveBirds > 0 &&
        totalFeedKg > 0) {
      final category =
          '${batch['production_category'] ?? ''}'.toLowerCase();

      // Standard day-old chick baseline assumptions used by this report.
      // Sonali: 32 g; other meat breeds: 42 g.
      final startWeightKg = category.contains('sonali') ? 0.032 : 0.042;

      final gain = (currentAvgKg - startWeightKg) * liveBirds;
      if (gain > 0) {
        totalGainKg = gain;
        fcr = totalFeedKg / gain;
        if (totalFeedCost > 0) {
          costPerKgGain = totalFeedCost / gain;
        }
      }
    }

    return _BatchMetrics(
      totalFeedKg: totalFeedKg,
      totalFeedCost: totalFeedCost,
      currentAvgKg: currentAvgKg,
      totalGainKg: totalGainKg,
      fcr: fcr,
      costPerKgGain: costPerKgGain,
      ageDays: _ageDays(batch),
      totalBirds: totalBirds,
      liveBirds: liveBirds,
      mortality: mortality,
      addedBirds: addedBirds,
      fcrUnavailableReason: unavailableReason ??
          (fcr == null
              ? 'FCR হিসাবের জন্য Feed, Weight এবং জীবিত পাখির '
                  'পর্যাপ্ত রেকর্ড দরকার।'
              : null),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Performance & FCR Report'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: _load,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      _error!,
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : _batches.isEmpty
                  ? const Center(child: Text('কোনো ব্যাচ নেই'))
                  : SafeArea(
                      top: false,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                        children: [
                          DropdownButtonFormField<String>(
                            value: _selectedBatchId,
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: 'Batch নির্বাচন করুন',
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              filled: true,
                              fillColor: colors.card,
                            ),
                            items: _batches.map((batch) {
                              final name =
                                  '${batch['name'] ?? 'Unnamed Batch'}';
                              final category =
                                  '${batch['production_category'] ?? ''}';
                              final breed = '${batch['breed'] ?? ''}';
                              final subtitle = [
                                if (category.isNotEmpty) category,
                                if (breed.isNotEmpty) breed,
                              ].join(' • ');
                              final label =
                                  subtitle.isEmpty ? name : '$name ($subtitle)';

                              return DropdownMenuItem<String>(
                                value: batch['id'].toString(),
                                child: SizedBox(
                                  width: double.infinity,
                                  child: Text(
                                    label,
                                    maxLines: 1,
                                    softWrap: false,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              );
                            }).toList(),
                            selectedItemBuilder: (context) {
                              return _batches.map((batch) {
                                final name =
                                    '${batch['name'] ?? 'Unnamed Batch'}';
                                final category =
                                    '${batch['production_category'] ?? ''}';
                                final breed = '${batch['breed'] ?? ''}';
                                final subtitle = [
                                  if (category.isNotEmpty) category,
                                  if (breed.isNotEmpty) breed,
                                ].join(' • ');
                                final label = subtitle.isEmpty
                                    ? name
                                    : '$name ($subtitle)';

                                return Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    label,
                                    maxLines: 1,
                                    softWrap: false,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                );
                              }).toList();
                            },
                            onChanged: (value) {
                              setState(() => _selectedBatchId = value);
                            },
                          ),
                          const SizedBox(height: 20),
                          if (_selected != null)
                            ..._buildReport(_selected!),
                        ],
                      ),
                    ),
    );
  }

  Widget _fcrChart(Map<String, dynamic> batch) {
    final id = batch['id']?.toString();
    if (id == null) return const SizedBox.shrink();

    final isLayer =
        batch['production_type']?.toString().toLowerCase() == 'layer';

    final series = buildFcrSeries(
      batch: batch,
      dailyRecords:
          _records.where((r) => r['batch_id']?.toString() == id).toList(),
      sales: _sales.where((r) => r['batch_id']?.toString() == id).toList(),
      marketPrices: _prices,
      isLayer: isLayer,
    );

    final colors = context.colors;
    return Card(
      color: colors.card,
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'এখন বিক্রি করলে লাভ না ক্ষতি?',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            if (series.isEmpty)
              Text(
                "'এখন বিক্রি' হিসাবের জন্য গড় ওজন ও Bird মার্কেট দর লাগে। "
                'দুটোর এন্ট্রি দিলে চার্ট আসবে।',
                style: TextStyle(color: colors.muted),
              )
            else
              FcrProfitChart(
                data: series,
                priceUnit: isLayer ? '৳/ডিম' : '৳/কেজি',
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildReport(Map<String, dynamic> batch) {
    final colors = context.colors;
    final metrics = _computeMetrics(batch);
    final age = _ageDays(batch);

    final fcrEval = metrics?.fcr == null
        ? null
        : PoultryStandardsService.evaluateFcr(
            productionType: batch['production_type']?.toString(),
            productionCategory: batch['production_category']?.toString(),
            breed: batch['breed']?.toString(),
            ageDays: age,
            actualFcr: metrics!.fcr!,
          );

    return [
      Card(
        color: colors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${batch['name'] ?? 'Batch'}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${batch['production_category'] ?? ''} • '
                '${batch['breed'] ?? ''} • Age: $age days',
                style: TextStyle(color: colors.muted),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 14),
      _fcrChart(batch),
      if (metrics == null)
        Card(
          color: colors.card,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Text(
              'এই ব্যাচের জন্য Feed বা Weight-এর পর্যাপ্ত রেকর্ড নেই।',
              style: TextStyle(color: colors.muted),
            ),
          ),
        )
      else ...[
        if (fcrEval != null) ...[
          Card(
            color: colors.card,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.analytics_outlined, color: colors.brand),
                      const SizedBox(width: 8),
                      const Text(
                        'FCR Comparison',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _metricBox(
                          'Actual FCR',
                          metrics.fcr!.toStringAsFixed(2),
                          Color(fcrEval.colorHex),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _metricBox(
                          'Standard FCR',
                          fcrEval.standardFcr.toStringAsFixed(2),
                          colors.brand,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Color(fcrEval.colorHex).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          fcrEval.label,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Color(fcrEval.colorHex),
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Difference: '
                          '${fcrEval.diff >= 0 ? '+' : ''}'
                          '${fcrEval.diff.toStringAsFixed(2)}'
                          ' • ${fcrEval.benchmarkName}',
                          style: TextStyle(
                            fontSize: 12,
                            color: colors.muted,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          fcrEval.advice,
                          style: const TextStyle(fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
        ] else
          Card(
            color: colors.card,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, color: colors.muted),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      metrics.fcrUnavailableReason ??
                          'FCR বর্তমানে নির্ভরযোগ্যভাবে হিসাব করা যাচ্ছে না।',
                      style: TextStyle(color: colors.muted),
                    ),
                  ),
                ],
              ),
            ),
          ),
        Card(
          color: colors.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.payments_outlined, color: colors.brand),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Feed Cost Analysis',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _infoRow(
                  'Total Feed Consumed',
                  '${metrics.totalFeedKg.toStringAsFixed(1)} kg',
                ),
                _infoRow(
                  'Recorded Feed Cost',
                  '৳${_money.format(metrics.totalFeedCost)}',
                ),
                _infoRow(
                  'Current Avg Weight',
                  metrics.currentAvgKg > 0
                      ? '${metrics.currentAvgKg.toStringAsFixed(3)} kg'
                      : 'Not recorded',
                ),
                _infoRow('Total Birds', '${metrics.totalBirds}'),
                _infoRow('Additional Birds', '${metrics.addedBirds}'),
                _infoRow('Mortality', '${metrics.mortality}'),
                _infoRow('Current Live Birds', '${metrics.liveBirds}'),
                if (metrics.totalGainKg != null)
                  _infoRow(
                    'Estimated Live Flock Gain',
                    '${metrics.totalGainKg!.toStringAsFixed(1)} kg',
                  ),
                const Divider(height: 20),
                if (metrics.costPerKgGain != null)
                  _infoRow(
                    'Feed Cost per kg Gain',
                    '৳${metrics.costPerKgGain!.toStringAsFixed(1)}',
                    bold: true,
                  )
                else
                  Text(
                    'Feed cost per kg gain দেখানোর মতো নির্ভরযোগ্য FCR '
                    'baseline নেই।',
                    style: TextStyle(
                      color: colors.muted,
                      fontSize: 12,
                    ),
                  ),
                if (_n(batch['opening_feed_kg']) > 0) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Opening feed total feed-এর মধ্যে অন্তর্ভুক্ত। '
                    'Opening cost-কে Feed Cost হিসেবে ধরা হয়নি, কারণ '
                    'এটি feed-only cost বলে নিশ্চিত নয়।',
                    style: TextStyle(
                      color: colors.muted,
                      fontSize: 11,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    ];
  }

  Widget _metricBox(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: color.withValues(alpha: 0.9),
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: context.colors.muted),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
                fontSize: bold ? 15 : 14,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BatchMetrics {
  final double totalFeedKg;
  final double totalFeedCost;
  final double currentAvgKg;
  final double? totalGainKg;
  final double? fcr;
  final double? costPerKgGain;
  final int ageDays;
  final int totalBirds;
  final int liveBirds;
  final int mortality;
  final int addedBirds;
  final String? fcrUnavailableReason;

  const _BatchMetrics({
    required this.totalFeedKg,
    required this.totalFeedCost,
    required this.currentAvgKg,
    required this.totalGainKg,
    required this.fcr,
    required this.costPerKgGain,
    required this.ageDays,
    required this.totalBirds,
    required this.liveBirds,
    required this.mortality,
    required this.addedBirds,
    required this.fcrUnavailableReason,
  });
}
