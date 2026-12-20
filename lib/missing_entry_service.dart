import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'batch_sharing.dart';

/// Missing-day status for one active batch (or the result of an auto-close).
class MissingBatchStatus {
  const MissingBatchStatus({
    required this.batch,
    required this.missingDates,
    required this.consecutiveMissing,
    this.autoClosed = false,
    this.autoClosedEffectiveDate,
  });

  final Map<String, dynamic> batch;

  /// Every completed day (start_date .. yesterday) with no daily record.
  final List<DateTime> missingDates;

  /// Missing days in a row ending YESTERDAY. 0 if yesterday has a record.
  final int consecutiveMissing;

  final bool autoClosed;
  final DateTime? autoClosedEffectiveDate;

  String get batchName => (batch['name'] ?? 'Batch').toString();
  int get totalMissing => missingDates.length;
  bool get isCritical => consecutiveMissing >= 3 || autoClosed;
}

/// Finds missing daily records for ACTIVE batches and auto-closes a batch
/// (owner only) after 7 consecutive missing days counted back from YESTERDAY.
///
/// - Today is never counted as missing.
/// - An old gap followed by new entries never closes a batch.
/// - closed_date = the 7th missing day, even if the app is opened later.
/// - If a batch's records cannot be read completely, nothing is done to it.
/// - Concurrent calls share one run (no duplicate network work).
class MissingEntryService {
  MissingEntryService(this.client);

  final SupabaseClient client;

  static const int autoCloseAfterDays = 7;

  /// Supabase returns at most this many rows per request. A batch that hits
  /// it is skipped (never judged on partial data).
  static const int _rowLimit = 1000;

  final DateFormat _dateFormat = DateFormat('yyyy-MM-dd');

  Future<List<MissingBatchStatus>>? _inFlight;
  bool _anyTodayMissing = false;

  /// After [loadAndAutoClose]: true when every batch the user can edit
  /// already has TODAY's record (so tonight's reminder can be skipped).
  bool todayDone = false;

  DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
  DateTime _addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);
  String _key(DateTime d) => _dateFormat.format(d);

  /// Reads only the yyyy-MM-dd part, so timestamps never shift the day.
  DateTime? _parseDate(dynamic raw) {
    if (raw == null) return null;
    final s = raw.toString().trim();
    if (s.length < 10) return null;
    final d = DateTime.tryParse(s.substring(0, 10));
    return d == null ? null : _dateOnly(d);
  }

  Future<List<MissingBatchStatus>> loadAndAutoClose() {
    final running = _inFlight;
    if (running != null) return running;
    final f = _run().whenComplete(() => _inFlight = null);
    _inFlight = f;
    return f;
  }

  Future<List<MissingBatchStatus>> _run() async {
    if (client.auth.currentUser == null) return const [];

    final access = await loadAccessibleBatches(client);
    final active = access.batches.where((batch) {
      if (batch['id'] == null) return false;
      final status = (batch['status'] ?? 'Active').toString().toLowerCase();
      return status == 'active';
    }).toList();
    if (active.isEmpty) {
      todayDone = true;
      return const [];
    }

    final today = _dateOnly(DateTime.now());
    _anyTodayMissing = false;

    final results = await Future.wait(active.map((batch) {
      final perm = access.permissions[batch['id'].toString()];
      return _processBatch(batch, perm == 'owner', perm == 'edit', today);
    }));
    todayDone = !_anyTodayMissing;
    return results.whereType<MissingBatchStatus>().toList();
  }

  /// True when every active batch the user can edit already has TODAY's
  /// record. Used after saving/deleting an entry. On error returns false so
  /// the reminder is kept (a harmless extra notice).
  Future<bool> allDoneToday() async {
    try {
      if (client.auth.currentUser == null) return true;
      final access = await loadAccessibleBatches(client);
      final today = _dateOnly(DateTime.now());
      for (final batch in access.batches) {
        if (batch['id'] == null) continue;
        final status = (batch['status'] ?? 'Active').toString().toLowerCase();
        if (status != 'active') continue;
        final perm = access.permissions[batch['id'].toString()];
        if (perm != 'owner' && perm != 'edit') continue;
        final start = _parseDate(batch['start_date']);
        if (start == null || start.isAfter(today)) continue;
        final rows = await client
            .from('daily_records')
            .select('record_date')
            .eq('batch_id', batch['id'].toString())
            .eq('record_date', _key(today))
            .limit(1);
        if ((rows as List).isEmpty) return false;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<MissingBatchStatus?> _processBatch(
    Map<String, dynamic> batch,
    bool isOwner,
    bool canEdit,
    DateTime today,
  ) async {
    final batchId = batch['id'].toString();
    final start = _parseDate(batch['start_date']);
    if (start == null || start.isAfter(today)) return null;
    final yesterday = _addDays(today, -1);
    final needsToday = isOwner || canEdit;

    // One query per batch: a single batch never has anywhere near 1000
    // daily records (broiler ~45, layer ~550).
    final List<dynamic> rows;
    try {
      rows = await client
          .from('daily_records')
          .select('record_date')
          .eq('batch_id', batchId)
          .limit(_rowLimit);
    } catch (_) {
      if (needsToday) _anyTodayMissing = true;
      return null;
    }
    if (rows.length >= _rowLimit) {
      if (needsToday) _anyTodayMissing = true;
      return null;
    }

    final recorded = <String>{};
    for (final r in rows) {
      final d = _parseDate((r as Map)['record_date']);
      if (d != null) recorded.add(_key(d));
    }

    if (needsToday && !recorded.contains(_key(today))) {
      _anyTodayMissing = true;
    }
    if (start.isAfter(yesterday)) return null; // batch starts today

    final missing = <DateTime>[];
    for (var d = start; !d.isAfter(yesterday); d = _addDays(d, 1)) {
      if (!recorded.contains(_key(d))) missing.add(d);
    }
    if (missing.isEmpty) return null;

    // Run of missing days ending yesterday (0 if yesterday has a record).
    var trailing = 0;
    for (var d = yesterday;
        !d.isBefore(start) && !recorded.contains(_key(d));
        d = _addDays(d, -1)) {
      trailing++;
    }

    // Only the owner may close (RLS). Others still see the warning.
    if (trailing >= autoCloseAfterDays && isOwner) {
      final effective = _addDays(yesterday, -(trailing - autoCloseAfterDays));
      const closeType = 'Auto — 7 Consecutive Missing Days';
      try {
        final updated = await client
            .from('batches')
            .update({
              'status': 'Closed',
              'close_type': closeType,
              'closed_date': _key(effective),
            })
            .eq('id', batchId)
            .inFilter('status', ['Active', 'active'])
            .select('id');
        if ((updated as List).isNotEmpty) {
          return MissingBatchStatus(
            batch: {
              ...batch,
              'status': 'Closed',
              'close_type': closeType,
              'closed_date': _key(effective),
            },
            missingDates: missing,
            consecutiveMissing: trailing,
            autoClosed: true,
            autoClosedEffectiveDate: effective,
          );
        }
      } catch (_) {
        // Close failed: fall through and show it as a warning instead.
      }
    }

    return MissingBatchStatus(
      batch: batch,
      missingDates: missing,
      consecutiveMissing: trailing,
    );
  }
}
