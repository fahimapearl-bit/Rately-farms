import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';

import 'poultry_standards.dart';

import 'app_colors.dart';
import 'batch_sharing.dart';
import 'daily_record_screen.dart';

class AverageWeightScreen extends StatefulWidget {
  /// Opens directly on this batch (passed from the Daily Records screen).
  final String? initialBatchId;

  const AverageWeightScreen({super.key, this.initialBatchId});

  @override
  State<AverageWeightScreen> createState() => _AverageWeightScreenState();
}

class _AverageWeightScreenState extends State<AverageWeightScreen> {
  final SupabaseClient _supabase = Supabase.instance.client;

  bool _isLoading = true;
  List<Map<String, dynamic>> _batches = [];
  Map<String, dynamic>? _selectedBatch;

  // Weight history loaded from daily_records (rows that have avg_weight_kg).
  // Normalized to: id, weight_date, average_weight_kg, sample_count, remarks
  List<Map<String, dynamic>> _weightHistory = [];

  @override
  void initState() {
    super.initState();
    _loadBatches();
  }

  Future<void> _loadBatches() async {
    setState(() => _isLoading = true);
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) {
        if (mounted) setState(() => _isLoading = false);
        return;
      }

      // Owned + assigned batches (RLS scopes the rows).
      final access = await loadAccessibleBatches(_supabase);

      final List<Map<String, dynamic>> list = access.batches;
      if (mounted) {
        setState(() {
          _batches = list;
          // Prefer active batch first
          Map<String, dynamic> preferred = {};
          if (widget.initialBatchId != null) {
            for (final b in list) {
              if (b['id'].toString() == widget.initialBatchId) {
                preferred = b;
                break;
              }
            }
          }
          _selectedBatch = preferred.isNotEmpty
              ? preferred
              : list.firstWhere(
                  (b) =>
                      (b['status'] ?? 'Active').toString().toLowerCase() ==
                      'active',
                  orElse: () => list.isNotEmpty ? list.first : {},
                );
          if (_selectedBatch!.isEmpty) _selectedBatch = null;
          _isLoading = false;
        });

        if (_selectedBatch != null) {
          _loadWeightHistory(_selectedBatch!['id']);
        }
      }
    } catch (e) {
      if (mounted) {
        final colors = context.colors;
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error loading batches: $e'),
            backgroundColor: colors.error,
          ),
        );
      }
    }
  }

  /// Loads weight samples from daily_records (single source of truth).
  /// Only rows that have a positive avg_weight_kg are included.
  /// Fields are normalized so the rest of the UI can keep using
  /// weight_date / average_weight_kg / sample_count.
  Future<void> _loadWeightHistory(String batchId) async {
    try {
      final data = await _supabase
          .from('daily_records')
          .select(
            'id, record_date, avg_weight_kg, sample_size, remarks, session',
          )
          .eq('batch_id', batchId)
          .not('avg_weight_kg', 'is', null)
          .gt('avg_weight_kg', 0)
          .order('record_date', ascending: true);

      final List<Map<String, dynamic>> normalized = [];
      for (final row in List<Map<String, dynamic>>.from(data)) {
        final kg = double.tryParse('${row['avg_weight_kg'] ?? 0}') ?? 0;
        if (kg <= 0) continue;
        normalized.add({
          'id': row['id'],
          'weight_date': row['record_date'],
          'average_weight_kg': kg,
          'sample_count': row['sample_size'] ?? 0,
          'remarks': row['remarks'],
          'session': row['session'],
        });
      }

      if (mounted) {
        setState(() {
          _weightHistory = normalized;
        });
      }
    } catch (e) {
      debugPrint('Error loading weights from daily_records: $e');
    }
  }

  int _calculateAgeDays(DateTime startDate, DateTime onDate) {
    // Day 1 = start_date (same convention as the daily record screen).
    final diff = onDate.difference(startDate).inDays + 1;
    return diff < 1 ? 1 : diff;
  }

  /// Clears the weight fields on a daily_records row (does not delete the
  /// whole daily entry — feed / mortality / eggs stay intact).
  Future<void> _clearWeightOnRecord(String id) async {
    final colors = context.colors;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear Weight Sample?'),
        content: const Text(
          'This will remove the average weight from this daily record. '
          'Feed, mortality and other data on the same day will stay.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.error,
              foregroundColor: colors.card,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear Weight'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await _supabase
          .from('daily_records')
          .update({
            'avg_weight_kg': null,
            'sample_size': null,
          })
          .eq('id', id);
      if (_selectedBatch != null) {
        _loadWeightHistory(_selectedBatch!['id']);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Weight sample cleared')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not clear weight: $e'),
            backgroundColor: colors.error,
          ),
        );
      }
    }
  }

  Future<void> _openDailyRecords() async {
    if (_selectedBatch == null) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DailyRecordPageNew(
          initialBatchId: _selectedBatch!['id']?.toString(),
        ),
      ),
    );
    // Refresh after returning — user may have added/edited a weight.
    if (_selectedBatch != null && mounted) {
      _loadWeightHistory(_selectedBatch!['id']);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Scaffold(
      backgroundColor: colors.surfaceAlt,
      appBar: AppBar(
        title: const Text(
          'Average Weight & Growth',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
        ),
        backgroundColor: colors.brand,
        foregroundColor: colors.card,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _selectedBatch != null
                ? () => _loadWeightHistory(_selectedBatch!['id'])
                : null,
          ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: colors.brand))
          : _batches.isEmpty
          ? _buildNoBatchesView()
          : RefreshIndicator(
              color: colors.brand,
              onRefresh: () async {
                if (_selectedBatch != null) {
                  await _loadWeightHistory(_selectedBatch!['id']);
                }
              },
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildBatchSelectorCard(),
                    const SizedBox(height: 12),
                    _buildBentoKPIGrid(),
                    const SizedBox(height: 14),
                    _buildGrowthChartCard(),
                    const SizedBox(height: 14),
                    _buildAddWeightCta(),
                    const SizedBox(height: 14),
                    _buildHistoryList(),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildNoBatchesView() {
    final colors = context.colors;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.inventory_2_outlined, size: 64, color: colors.hint),
          const SizedBox(height: 12),
          const Text(
            'No Batches Found',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          Text(
            'Please add a batch first to record average weights.',
            style: TextStyle(color: colors.muted),
          ),
        ],
      ),
    );
  }

  Widget _buildBatchSelectorCard() {
    final colors = context.colors;
    final startDateStr = _selectedBatch?['start_date']?.toString();
    DateTime? startDate;
    if (startDateStr != null) startDate = DateTime.tryParse(startDateStr);
    final ageDays = startDate != null
        ? _calculateAgeDays(startDate, DateTime.now())
        : 0;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.line),
        boxShadow: [
          BoxShadow(
            color: colors.shadow,
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: colors.brand.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(Icons.scale, color: colors.brand, size: 18),
              ),
              const SizedBox(width: 8),
              Text(
                'SELECT BATCH',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: colors.muted,
                  letterSpacing: 0.8,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: colors.brandSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Day $ageDays',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: colors.brand,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: _selectedBatch?['id'],
            isExpanded: true,
            decoration: InputDecoration(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: colors.line),
              ),
              filled: true,
              fillColor: colors.surfaceAlt,
            ),
            items: _batches.map((b) {
              final name = b['name'] ?? 'Unnamed';
              final type = b['production_type'] ?? '';
              final breed = b['breed'] ?? '';
              final status = b['status'] ?? 'Active';
              return DropdownMenuItem<String>(
                value: b['id'],
                child: Text(
                  '$name ($type - $breed) • $status',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              );
            }).toList(),
            onChanged: (val) {
              if (val != null) {
                final match = _batches.firstWhere((b) => b['id'] == val);
                setState(() {
                  _selectedBatch = match;
                });
                _loadWeightHistory(val);
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildBentoKPIGrid() {
    final colors = context.colors;
    // 1. Calculate latest weight
    double? latestKg;
    DateTime? latestDate;
    if (_weightHistory.isNotEmpty) {
      final last = _weightHistory.last;
      latestKg = double.tryParse(last['average_weight_kg']?.toString() ?? '0');
      if (last['weight_date'] != null) {
        latestDate = DateTime.tryParse(last['weight_date'].toString());
      }
    }

    final startDateStr = _selectedBatch?['start_date']?.toString();
    DateTime? startDate;
    if (startDateStr != null) startDate = DateTime.tryParse(startDateStr);
    final int currentAgeDays = (startDate != null && latestDate != null)
        ? _calculateAgeDays(startDate, latestDate)
        : (startDate != null
              ? _calculateAgeDays(startDate, DateTime.now())
              : 0);

    // 2. Standards evaluation
    final evaluation = PoultryStandardsService.evaluate(
      productionType: _selectedBatch?['production_type']?.toString(),
      productionCategory: _selectedBatch?['production_category']?.toString(),
      breed: _selectedBatch?['breed']?.toString(),
      ageDays: currentAgeDays,
      actualWeightKg: latestKg ?? 0.0,
    );

    // 3. Average Daily Gain (ADG)
    double? adgGrams;
    if (_weightHistory.length >= 2) {
      final last = _weightHistory.last;
      final prev = _weightHistory[_weightHistory.length - 2];
      final wLastKg =
          double.tryParse(last['average_weight_kg']?.toString() ?? '0') ?? 0;
      final wPrevKg =
          double.tryParse(prev['average_weight_kg']?.toString() ?? '0') ?? 0;
      final dLast = DateTime.tryParse(last['weight_date'].toString());
      final dPrev = DateTime.tryParse(prev['weight_date'].toString());
      if (dLast != null && dPrev != null) {
        final days = dLast.difference(dPrev).inDays;
        if (days > 0) {
          adgGrams = ((wLastKg - wPrevKg) * 1000.0) / days;
        }
      }
    }

    final double latestGrams = (latestKg ?? 0.0) * 1000.0;
    final double targetGrams = evaluation.targetWeightGrams;
    final bool hasWeight = latestKg != null && latestKg > 0;

    return Column(
      children: [
        Row(
          children: [
            // Card 1: Latest Average Weight
            Expanded(
              child: _buildKPICard(
                title: 'LATEST WEIGHT',
                mainValue: hasWeight
                    ? '${latestGrams.toStringAsFixed(0)} g'
                    : '--',
                subtitle: hasWeight
                    ? '(${latestKg.toStringAsFixed(3)} kg)'
                    : 'No records yet',
                icon: Icons.scale_rounded,
                accentColor: colors.brand,
                bgColor: colors.brandSoft,
              ),
            ),
            const SizedBox(width: 10),
            // Card 2: Target Standard
            Expanded(
              child: _buildKPICard(
                title: 'TARGET (DAY $currentAgeDays)',
                mainValue: targetGrams > 0
                    ? '${targetGrams.toStringAsFixed(0)} g'
                    : '--',
                subtitle: evaluation.breedBenchmarkName,
                icon: Icons.flag_circle_outlined,
                accentColor: colors.info,
                bgColor: colors.accentSoft,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            // Card 3: Growth Variance / Deviation
            Expanded(
              child: _buildKPICard(
                title: 'VARIANCE',
                mainValue: hasWeight
                    ? '${evaluation.diffPercent > 0 ? '+' : ''}${evaluation.diffPercent.toStringAsFixed(1)}%'
                    : '--',
                subtitle: hasWeight
                    ? (evaluation.diffGrams >= 0
                          ? '+${evaluation.diffGrams.toStringAsFixed(0)} g ahead'
                          : '${evaluation.diffGrams.toStringAsFixed(0)} g behind')
                    : 'Awaiting weigh-in',
                icon: evaluation.status == GrowthStatus.ahead
                    ? Icons.trending_up
                    : (evaluation.status == GrowthStatus.behind
                          ? Icons.trending_down
                          : Icons.check_circle_outline),
                accentColor: evaluation.status == GrowthStatus.ahead
                    ? colors.brand
                    : (evaluation.status == GrowthStatus.behind
                          ? colors.error
                          : colors.warning),
                bgColor: evaluation.status == GrowthStatus.ahead
                    ? colors.brandSoft
                    : (evaluation.status == GrowthStatus.behind
                          ? colors.errorSoft
                          : colors.warningSoft),
              ),
            ),
            const SizedBox(width: 10),
            // Card 4: Average Daily Gain (ADG)
            Expanded(
              child: _buildKPICard(
                title: 'DAILY GAIN (ADG)',
                mainValue: adgGrams != null
                    ? '${adgGrams > 0 ? '+' : ''}${adgGrams.toStringAsFixed(1)} g/d'
                    : '--',
                subtitle: adgGrams != null
                    ? 'Gain rate per bird'
                    : 'Need 2+ entries',
                icon: Icons.speed_rounded,
                accentColor: colors.purple,
                bgColor: colors.purpleSoft,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildKPICard({
    required String title,
    required String mainValue,
    required String subtitle,
    required IconData icon,
    required Color accentColor,
    required Color bgColor,
  }) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.line),
        boxShadow: [
          BoxShadow(
            color: colors.shadow,
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(icon, color: accentColor, size: 14),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: colors.muted,
                    letterSpacing: 0.5,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            mainValue,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w900,
              color: accentColor,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: colors.muted,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildGrowthChartCard() {
    final colors = context.colors;
    if (_weightHistory.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: colors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: colors.line),
        ),
        child: Center(
          child: Column(
            children: [
              Icon(Icons.show_chart_rounded, size: 40, color: colors.line),
              const SizedBox(height: 6),
              const Text(
                'Weight Growth Chart',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
              const SizedBox(height: 2),
              Text(
                'Add a weight sample in Daily Records to see the growth chart.',
                style: TextStyle(color: colors.muted, fontSize: 11),
              ),
            ],
          ),
        ),
      );
    }

    final startDateStr = _selectedBatch?['start_date']?.toString();
    DateTime? startDate;
    if (startDateStr != null) startDate = DateTime.tryParse(startDateStr);

    // Prepare actual and target points
    final List<ChartPoint> actualPoints = [];
    final List<ChartPoint> targetPoints = [];

    for (var row in _weightHistory) {
      final dateStr = row['weight_date']?.toString();
      final kg =
          double.tryParse(row['average_weight_kg']?.toString() ?? '0') ?? 0;
      if (dateStr != null && kg > 0) {
        final d = DateTime.tryParse(dateStr);
        if (d != null && startDate != null) {
          final age = _calculateAgeDays(startDate, d);
          final actualGrams = kg * 1000.0;
          actualPoints.add(ChartPoint(age: age, grams: actualGrams, date: d));

          // Get target standard for this age
          final ev = PoultryStandardsService.evaluate(
            productionType: _selectedBatch?['production_type']?.toString(),
            productionCategory: _selectedBatch?['production_category']
                ?.toString(),
            breed: _selectedBatch?['breed']?.toString(),
            ageDays: age,
            actualWeightKg: kg,
          );
          targetPoints.add(
            ChartPoint(age: age, grams: ev.targetWeightGrams, date: d),
          );
        }
      }
    }

    actualPoints.sort((a, b) => a.date.compareTo(b.date));
    targetPoints.sort((a, b) => a.date.compareTo(b.date));

    if (actualPoints.isEmpty) {
      final colors = context.colors;
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: colors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: colors.line),
        ),
        child: const Center(
          child: Text('Valid start date and weight records are required.'),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.line),
        boxShadow: [
          BoxShadow(
            color: colors.shadow,
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: colors.brand.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.show_chart_rounded,
                  color: colors.brand,
                  size: 16,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'GROWTH CURVE (ACTUAL vs TARGET)',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: colors.ink,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Legend
          Row(
            children: [
              _buildLegendItem('Actual Weight', colors.brand, isDashed: false),
              const SizedBox(width: 14),
              _buildLegendItem('Breed Target', colors.info, isDashed: true),
            ],
          ),
          const SizedBox(height: 14),
          // Custom Canvas Chart
          SizedBox(
            height: 160,
            width: double.infinity,
            child: CustomPaint(
              painter: WeightCurvePainter(
                actualPoints: actualPoints,
                targetPoints: targetPoints,
                colors: colors,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLegendItem(String label, Color color, {required bool isDashed}) {
    final colors = context.colors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CustomPaint(
          size: const Size(16, 3),
          painter: _LegendLinePainter(color: color, dashed: isDashed),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: colors.inkAlt,
          ),
        ),
      ],
    );
  }

  /// CTA: weight entry now lives only in Daily Records.
  Widget _buildAddWeightCta() {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.line),
        boxShadow: [
          BoxShadow(
            color: colors.shadow,
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: colors.brand.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.edit_note_rounded,
                  color: colors.brand,
                  size: 16,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'ADD / EDIT WEIGHT SAMPLE',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: colors.ink,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Weight is recorded inside Daily Records together with feed, '
            'mortality and costs. Open Daily Records to add or update a sample.',
            style: TextStyle(fontSize: 12, color: colors.muted, height: 1.35),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 44,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.brand,
                foregroundColor: colors.card,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                elevation: 1,
              ),
              onPressed: _selectedBatch == null ? null : _openDailyRecords,
              icon: const Icon(Icons.open_in_new, size: 18),
              label: const Text(
                'Open Daily Records',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryList() {
    final colors = context.colors;
    final reversed = _weightHistory.reversed.toList();
    final startDateStr = _selectedBatch?['start_date']?.toString();
    DateTime? startDate;
    if (startDateStr != null) startDate = DateTime.tryParse(startDateStr);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.line),
        boxShadow: [
          BoxShadow(
            color: colors.shadow,
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: colors.inkAlt.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(Icons.history, color: colors.inkAlt, size: 16),
              ),
              const SizedBox(width: 8),
              Text(
                'WEIGHT LOG HISTORY',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: colors.ink,
                  letterSpacing: 0.5,
                ),
              ),
              const Spacer(),
              Text(
                '${reversed.length} records',
                style: TextStyle(
                  fontSize: 11,
                  color: colors.muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (reversed.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text(
                  'No weight samples yet. Add them from Daily Records.',
                  style: TextStyle(color: colors.muted, fontSize: 12),
                  textAlign: TextAlign.center,
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: reversed.length,
              separatorBuilder: (ctx, i) =>
                  Divider(height: 1, color: colors.line),
              itemBuilder: (ctx, idx) {
                final row = reversed[idx];
                final id = row['id']?.toString() ?? '';
                final dateStr = row['weight_date']?.toString() ?? '';
                final dateObj = DateTime.tryParse(dateStr);
                final age = (dateObj != null && startDate != null)
                    ? _calculateAgeDays(startDate, dateObj)
                    : null;
                final kg =
                    double.tryParse(
                      row['average_weight_kg']?.toString() ?? '0',
                    ) ??
                    0;
                final grams = kg * 1000.0;
                final sample = row['sample_count'] ?? 1;
                final remarks = row['remarks']?.toString();

                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: colors.brandSoft,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: colors.brandSoft),
                        ),
                        child: Column(
                          children: [
                            Text(
                              age != null ? 'Day $age' : 'Log',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: colors.brand,
                              ),
                            ),
                            Text(
                              dateObj != null
                                  ? DateFormat('dd/MM').format(dateObj)
                                  : '',
                              style: TextStyle(
                                fontSize: 9,
                                color: colors.inkAlt,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  '${grams.toStringAsFixed(0)} g',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: colors.ink,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '(${kg.toStringAsFixed(3)} kg)',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: colors.muted,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Sample: $sample birds${remarks != null && remarks.isNotEmpty ? ' • $remarks' : ''}',
                              style: TextStyle(
                                fontSize: 11,
                                color: colors.muted,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.delete_outline,
                          size: 18,
                          color: colors.error,
                        ),
                        tooltip: 'Clear weight sample',
                        onPressed: id.isNotEmpty
                            ? () => _clearWeightOnRecord(id)
                            : null,
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _LegendLinePainter extends CustomPainter {
  final Color color;
  final bool dashed;

  _LegendLinePainter({required this.color, required this.dashed});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = size.height
      ..strokeCap = StrokeCap.round;

    if (!dashed) {
      canvas.drawLine(Offset.zero, Offset(size.width, 0), paint);
      return;
    }

    const dashWidth = 4.0;
    const gap = 2.0;
    var x = 0.0;
    while (x < size.width) {
      final end = (x + dashWidth).clamp(0.0, size.width).toDouble();
      canvas.drawLine(Offset(x, 0), Offset(end, 0), paint);
      x += dashWidth + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _LegendLinePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.dashed != dashed;
}

// -------------------------------------------------------------
// Data model for custom canvas chart
// -------------------------------------------------------------
class ChartPoint {
  final int age;
  final double grams;
  final DateTime date;
  ChartPoint({required this.age, required this.grams, required this.date});
}

// -------------------------------------------------------------
// Flutter CustomPainter for interactive & fast weight curve
// -------------------------------------------------------------
class WeightCurvePainter extends CustomPainter {
  final List<ChartPoint> actualPoints;
  final List<ChartPoint> targetPoints;

  /// Palette handed in by the widget: a CustomPainter has no BuildContext.
  final AppColors colors;

  WeightCurvePainter({
    required this.actualPoints,
    required this.targetPoints,
    required this.colors,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (actualPoints.isEmpty) return;

    final margin = const EdgeInsets.only(
      left: 32,
      right: 14,
      top: 12,
      bottom: 24,
    );
    final chartWidth = size.width - margin.left - margin.right;
    final chartHeight = size.height - margin.top - margin.bottom;

    // Find min and max
    double maxGrams = 100.0;
    int minAge = actualPoints.first.age;
    int maxAge = actualPoints.last.age;

    for (var p in actualPoints) {
      if (p.grams > maxGrams) maxGrams = p.grams;
      if (p.age < minAge) minAge = p.age;
      if (p.age > maxAge) maxAge = p.age;
    }
    for (var p in targetPoints) {
      if (p.grams > maxGrams) maxGrams = p.grams;
      if (p.age > maxAge) maxAge = p.age;
    }

    if (maxAge == minAge) maxAge = minAge + 7;
    maxGrams = (maxGrams * 1.15); // Add 15% top padding

    // Grid lines
    final gridPaint = Paint()
      ..color = colors.line
      ..strokeWidth = 1;

    final textPainter = TextPainter(textDirection: ui.TextDirection.ltr);

    // Draw horizontal grid & Y-axis labels
    const gridCount = 3;
    for (int i = 0; i <= gridCount; i++) {
      final y = margin.top + (chartHeight / gridCount) * i;
      canvas.drawLine(
        Offset(margin.left, y),
        Offset(margin.left + chartWidth, y),
        gridPaint,
      );

      final val = maxGrams - (maxGrams / gridCount) * i;
      textPainter.text = TextSpan(
        text: '${val.toInt()}g',
        style: TextStyle(
          fontSize: 9,
          color: colors.muted,
          fontWeight: FontWeight.w500,
        ),
      );
      textPainter.layout();
      textPainter.paint(
        canvas,
        Offset(margin.left - textPainter.width - 4, y - 6),
      );
    }

    // Helper functions for mapping coordinates
    double getX(int age) {
      final ratio = (age - minAge) / (maxAge - minAge);
      return margin.left + ratio * chartWidth;
    }

    double getY(double grams) {
      final ratio = grams / maxGrams;
      return margin.top + (1 - ratio) * chartHeight;
    }

    // 1. Draw Target Line (Dotted / Dashed Blue)
    if (targetPoints.length >= 2) {
      final targetPaint = Paint()
        ..color = colors.info.withValues(alpha: 0.85)
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke;

      final targetPath = Path();
      targetPath.moveTo(
        getX(targetPoints.first.age),
        getY(targetPoints.first.grams),
      );
      for (int i = 1; i < targetPoints.length; i++) {
        targetPath.lineTo(
          getX(targetPoints[i].age),
          getY(targetPoints[i].grams),
        );
      }
      canvas.drawPath(targetPath, targetPaint);
    }

    // 2. Draw Actual Line (Smooth Solid Green)
    final actualPaint = Paint()
      ..color = colors.brand
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final actualDotPaint = Paint()
      ..color = colors.brand
      ..style = PaintingStyle.fill;

    final actualDotBorder = Paint()
      ..color = colors.card
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    if (actualPoints.length == 1) {
      final pt = actualPoints.first;
      final offset = Offset(getX(pt.age), getY(pt.grams));
      canvas.drawCircle(offset, 5, actualDotPaint);
      canvas.drawCircle(offset, 5, actualDotBorder);
    } else {
      final path = Path();
      path.moveTo(getX(actualPoints.first.age), getY(actualPoints.first.grams));
      for (int i = 1; i < actualPoints.length; i++) {
        path.lineTo(getX(actualPoints[i].age), getY(actualPoints[i].grams));
      }
      canvas.drawPath(path, actualPaint);

      // Draw points with labels
      for (var pt in actualPoints) {
        final offset = Offset(getX(pt.age), getY(pt.grams));
        canvas.drawCircle(offset, 4.5, actualDotPaint);
        canvas.drawCircle(offset, 4.5, actualDotBorder);
      }
    }

    // X-axis age markers
    for (var pt in actualPoints) {
      final x = getX(pt.age);
      textPainter.text = TextSpan(
        text: 'D${pt.age}',
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.bold,
          color: colors.muted,
        ),
      );
      textPainter.layout();
      textPainter.paint(
        canvas,
        Offset(x - textPainter.width / 2, size.height - 14),
      );
    }
  }

  @override
  bool shouldRepaint(covariant WeightCurvePainter oldDelegate) {
    return oldDelegate.actualPoints != actualPoints ||
        oldDelegate.targetPoints != targetPoints ||
        oldDelegate.colors != colors;
  }
}
