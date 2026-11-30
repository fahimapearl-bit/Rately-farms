// lib/performance_fcr_report_screen.dart
// Usage: Push this screen with an optional initialBatchId to pre-select a batch.
// Requires: app_colors.dart, batch_sharing.dart, poultry_standards.dart, sales_screen.dart

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_colors.dart';
import 'batch_sharing.dart';
import 'poultry_standards.dart';
import 'sales_screen.dart' show WeightPoint, InterpWeight, interpolateWeight;

class PerformanceFcrReportScreen extends StatefulWidget {
  final String? initialBatchId;

  const PerformanceFcrReportScreen({super.key, this.initialBatchId});

  @override
  State<PerformanceFcrReportScreen> createState() =>
      _PerformanceFcrReportScreenState();
}

class _PerformanceFcrReportScreenState
    extends State<PerformanceFcrReportScreen> {
  final _client = Supabase.instance.client;
  final _money = NumberFormat('#,##0.##');

  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _batches = [];
  List<Map<String, dynamic>> _records = [];
  List<Map<String, dynamic>> _weights = [];
  List<Map<String, dynamic>> _birdAdditions = [];
  String? _selectedBatchId;

  @override
  void initState() {
    super.initState();
    _selectedBatchId = widget.initialBatchId;
    _load();
  }

  double _n(dynamic v) =>
      v is num ? v.toDouble() : double.tryParse('$v') ?? 0;
  int _i(dynamic v) => _n(v).round();
  DateTime? _date(dynamic v) => DateTime.tryParse('$v');

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final user = _client.auth.currentUser;
      if (user == null) throw Exception('User not logged in');

      final access = await loadAccessibleBatches(_client);
      final results = await Future.wait([
        Future.value(access.batches),
        _client
            .from('daily_records')
            .select('*')
            .eq('user_id', user.id)
            .order('record_date', ascending: true),
        _client
            .from('weekly_weights')
            .select('*')
            .eq('user_id', user.id)
            .order('weight_date', ascending: true),
      ]);

      List<Map<String, dynamic>> additions = [];
      try {
        final rows = await _client
            .from('bird_additions')
            .select('batch_id, quantity')
            .eq('user_id', user.id);
        additions = List<Map<String, dynamic>>.from(rows as List);
      } catch (_) {}

      if (!mounted) return;
      final batches = List<Map<String, dynamic>>.from(results[0] as List);
      setState(() {
        _batches = batches;
        _records = List<Map<String, dynamic>>.from(results[1] as List);
        _weights = List<Map<String, dynamic>>.from(results[2] as List);
        _birdAdditions = additions;
        if (_selectedBatchId == null ||
            !batches.any((b) => '${b['id']}' == _selectedBatchId)) {
          _selectedBatchId =
              batches.isNotEmpty ? '${batches.first['id']}' : null;
        }
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = '$e';
        });
      }
    }
  }

  Map<String, dynamic>? get _selected {
    for (final b in _batches) {
      if ('${b['id']}' == _selectedBatchId) return b;
    }
    return null;
  }

  int _ageDays(Map<String, dynamic> b) {
    final start = _date(b['start_date']);
    if (start == null) return 0;
    return DateTime.now().difference(start).inDays + 1;
  }

  int _additionalBirds(Map<String, dynamic> b) {
    final id = '${b['id']}';
    return _birdAdditions
        .where((r) => '${r['batch_id']}' == id)
        .fold<int>(0, (s, r) => s + _i(r['quantity']));
  }

  /// Cumulative FCR + feed cost for a batch
  _BatchMetrics? _computeMetrics(Map<String, dynamic> b) {
    final id = '${b['id']}';
    final records = _records.where((r) => '${r['batch_id']}' == id).toList()
      ..sort((a, c) {
        final da = _date(a['record_date']);
        final dc = _date(c['record_date']);
        if (da == null || dc == null) return 0;
        return da.compareTo(dc);
      });

    final openingFeed = _n(b['opening_feed_kg']);

    double totalFeedKg = openingFeed;
    double totalFeedCost = 0;

    // Approximate opening feed cost using latest known feed price
    double latestFeedPrice = 0;
    for (final r in records.reversed) {
      final cost = _n(r['feed_cost']);
      final kg = _n(r['feed_kg']);
      if (kg > 0 && cost > 0) {
        latestFeedPrice = cost / kg;
        break;
      }
    }
    if (openingFeed > 0 && latestFeedPrice > 0) {
      totalFeedCost += openingFeed * latestFeedPrice;
    }

    for (final r in records) {
      totalFeedKg += _n(r['feed_kg']);
      totalFeedCost += _n(r['feed_cost']);
    }

    // Weight points
    final weekly = _weights.where((w) => '${w['batch_id']}' == id).toList();
    List<WeightPoint> points = [];
    for (final w in weekly) {
      final d = _date(w['weight_date']);
      final kg = _n(w['average_weight_kg']);
      if (d != null && kg > 0) points.add(WeightPoint(d, kg));
    }
    if (points.isEmpty) {
      for (final r in records) {
        final d = _date(r['record_date']);
        final kg = _n(r['avg_weight_kg']);
        if (d != null && kg > 0) points.add(WeightPoint(d, kg));
      }
    }

    final interp = interpolateWeight(points, DateTime.now());
    final currentAvgKg = interp?.kg ?? 0;

    final cat = '${b['production_category'] ?? ''}'.toLowerCase();
    final startWeightKg = cat.contains('sonali') ? 0.032 : 0.042;

    final totalBirds = _i(b['initial_birds']) + _additionalBirds(b);
    final liveBirds = totalBirds;

    final totalGainKg = (currentAvgKg - startWeightKg) * liveBirds;
    if (totalGainKg <= 0 || totalFeedKg <= 0) return null;

    final fcr = totalFeedKg / totalGainKg;
    final costPerKgGain =
        totalGainKg > 0 ? totalFeedCost / totalGainKg : 0.0;

    return _BatchMetrics(
      totalFeedKg: totalFeedKg,
      totalFeedCost: totalFeedCost,
      currentAvgKg: currentAvgKg,
      totalGainKg: totalGainKg,
      fcr: fcr,
      costPerKgGain: costPerKgGain,
      ageDays: _ageDays(b),
      liveBirds: liveBirds,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Performance & FCR Report'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
              : _batches.isEmpty
                  ? const Center(child: Text('কোনো ব্যাচ নেই'))
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        DropdownButtonFormField<String>(
                          // FIX: was "initialValue" → correct param is "value"
                          value: _selectedBatchId,
                          decoration: InputDecoration(
                            labelText: 'Batch নির্বাচন করুন',
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            filled: true,
                            fillColor: colors.card,
                          ),
                          items: _batches.map((b) {
                            final name = '${b['name'] ?? ''}';
                            final cat = '${b['production_category'] ?? ''}';
                            final breed = '${b['breed'] ?? ''}';
                            return DropdownMenuItem(
                              value: '${b['id']}',
                              child: Text(
                                '$name ($cat • $breed)',
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }).toList(),
                          onChanged: (v) =>
                              setState(() => _selectedBatchId = v),
                        ),
                        const SizedBox(height: 20),
                        if (_selected != null) ..._buildReport(_selected!),
                      ],
                    ),
    );
  }

  List<Widget> _buildReport(Map<String, dynamic> b) {
    final colors = context.colors;
    final metrics = _computeMetrics(b);
    final age = _ageDays(b);

    final fcrEval = metrics == null
        ? null
        : PoultryStandardsService.evaluateFcr(
            productionType: b['production_type']?.toString(),
            productionCategory: b['production_category']?.toString(),
            breed: b['breed']?.toString(),
            ageDays: age,
            actualFcr: metrics.fcr,
          );

    return [
      Card(
        color: colors.card,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${b['name'] ?? 'Batch'}',
                style: const TextStyle(
                    fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                '${b['production_category'] ?? ''} • ${b['breed'] ?? ''} • Age: $age days',
                style: TextStyle(color: colors.muted),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 14),
      if (fcrEval != null && metrics != null) ...[
        Card(
          color: colors.card,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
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
                          fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _metricBox(
                        'Actual FCR',
                        metrics.fcr.toStringAsFixed(2),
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
                      // FIX: broken string interpolation → proper Dart template
                      Text(
                        'Difference: ${fcrEval.diff >= 0 ? '+' : ''}${fcrEval.diff.toStringAsFixed(2)}  •  ${fcrEval.benchmarkName}',
                        style: TextStyle(fontSize: 12, color: colors.muted),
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
        Card(
          color: colors.card,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.payments_outlined, color: colors.brand),
                    const SizedBox(width: 8),
                    const Text(
                      'Feed Cost Analysis',
                      style: TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _infoRow(
                  'Total Feed Consumed',
                  '${metrics.totalFeedKg.toStringAsFixed(1)} kg',
                ),
                _infoRow(
                  'Total Feed Cost',
                  '৳${_money.format(metrics.totalFeedCost)}',
                ),
                _infoRow(
                  'Current Avg Weight',
                  '${metrics.currentAvgKg.toStringAsFixed(3)} kg',
                ),
                _infoRow(
                  'Estimated Total Gain',
                  '${metrics.totalGainKg.toStringAsFixed(1)} kg',
                ),
                const Divider(height: 20),
                _infoRow(
                  'Feed Cost per kg Gain',
                  '৳${metrics.costPerKgGain.toStringAsFixed(1)}',
                  bold: true,
                ),
              ],
            ),
          ),
        ),
      ] else
        Card(
          color: colors.card,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Text(
              'এই ব্যাচের জন্য যথেষ্ট ডেটা নেই (ফিড + ওজন রেকর্ড দরকার)।',
              style: TextStyle(color: colors.muted),
            ),
          ),
        ),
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
            style: TextStyle(
                fontSize: 12, color: color.withValues(alpha: 0.9)),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(color: context.colors.muted)),
          Text(
            value,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              fontSize: bold ? 15 : 14,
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
  final double totalGainKg;
  final double fcr;
  final double costPerKgGain;
  final int ageDays;
  final int liveBirds;

  _BatchMetrics({
    required this.totalFeedKg,
    required this.totalFeedCost,
    required this.currentAvgKg,
    required this.totalGainKg,
    required this.fcr,
    required this.costPerKgGain,
    required this.ageDays,
    required this.liveBirds,
  });
}
