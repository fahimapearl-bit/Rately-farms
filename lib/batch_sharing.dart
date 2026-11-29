import 'package:supabase_flutter/supabase_flutter.dart';

/// Account-to-account batch sharing with invitations.
///
/// A batch always belongs to its creator (`batches.user_id` = owner). The
/// owner can invite OTHER accounts to individual batches with per-user
/// permission flags stored in `batch_members`. An invited account sees
/// NOTHING until it accepts (`batch_members.status` = 'accepted').
///
/// Permission model (mirrors `batch_members` flags and the RLS policies):
///   * owner            — full control; only the owner can delete records,
///                        close/re-open a batch, delete a batch, or assign
///                        accounts. Enforced by RLS, not just hidden buttons.
///   * can_edit_records — add/edit daily records + weekly weights.
///   * can_add_expenses — add/edit expenses.
///   * can_edit_sales   — add/edit sales.
///   * can_view         — read-only.
class BatchAccess {
  BatchAccess({
    required this.batches,
    required this.permissions,
    this.ownerNames = const {},
    this.sharedCounts = const {},
    this.pendingCounts = const {},
  });

  /// Merged owned + shared batch rows (ordered by start_date desc).
  final List<Map<String, dynamic>> batches;

  /// batchId -> 'owner' | 'edit' | 'expenses' | 'sales' | 'view'
  final Map<String, String> permissions;

  /// batchId -> owner's name (only for batches shared WITH this account).
  final Map<String, String> ownerNames;

  /// batchId -> accounts that accepted (owner side).
  final Map<String, int> sharedCounts;

  /// batchId -> accounts that have not accepted yet (owner side).
  final Map<String, int> pendingCounts;

  static String permissionOf(Map<String, dynamic> member) {
    if (member['can_edit_records'] == true) return 'edit';
    if (member['can_add_expenses'] == true) return 'expenses';
    if (member['can_edit_sales'] == true) return 'sales';
    return 'view';
  }

  bool get canDeleteSomething =>
      permissions.values.any((p) => p == 'owner');
}

String describePermissions({
  required bool records,
  required bool expenses,
  required bool sales,
}) {
  final parts = <String>[];
  if (records) parts.add('Records');
  if (expenses) parts.add('Expenses');
  if (sales) parts.add('Sales');
  return parts.isEmpty ? 'View only' : parts.join(' + ');
}

/// Loads every batch the signed-in account can access:
/// batches they own plus batches they have ACCEPTED via batch_members.
Future<BatchAccess> loadAccessibleBatches(SupabaseClient client) async {
  final user = client.auth.currentUser;
  if (user == null) throw Exception('User not logged in');

  final results = await Future.wait([
    client
        .from('batches')
        .select()
        .eq('user_id', user.id)
        .order('start_date', ascending: false),
    client
        .from('batch_members')
        .select('batch_id, can_view, can_edit_records, can_add_expenses, '
            'can_edit_sales, batches(*)')
        .eq('user_id', user.id)
        .eq('status', 'accepted'),
    // Invitations I sent (owner side) -> counts for the "Shared with" chips.
    client
        .from('batch_members')
        .select('batch_id, status')
        .eq('invited_by', user.id),
  ]);

  final ownedRows = List<Map<String, dynamic>>.from(results[0] as List);
  final memberRows = List<Map<String, dynamic>>.from(results[1] as List);
  final sentRows = List<Map<String, dynamic>>.from(results[2] as List);

  final merged = <String, Map<String, dynamic>>{};
  final perms = <String, String>{};

  for (final row in ownedRows) {
    final id = row['id'].toString();
    merged[id] = row;
    perms[id] = 'owner';
  }
  for (final m in memberRows) {
    if (m['batches'] == null) continue;
    final batch = Map<String, dynamic>.from(m['batches'] as Map);
    final id = batch['id'].toString();
    if (!merged.containsKey(id)) {
      merged[id] = batch;
      perms[id] = BatchAccess.permissionOf(m);
    }
  }

  final shared = <String, int>{};
  final pending = <String, int>{};
  for (final r in sentRows) {
    final id = r['batch_id'].toString();
    if (r['status'] == 'accepted') {
      shared[id] = (shared[id] ?? 0) + 1;
    } else {
      pending[id] = (pending[id] ?? 0) + 1;
    }
  }

  // Owner names for batches shared with me (best effort; never blocks loading).
  final ownerNames = <String, String>{};
  if (memberRows.isNotEmpty) {
    try {
      final rows = await client.rpc('my_shared_batch_owners');
      for (final r in (rows as List)) {
        final m = Map<String, dynamic>.from(r as Map);
        final name = m['owner_name']?.toString();
        if (name != null && name.isNotEmpty) {
          ownerNames[m['batch_id'].toString()] = name;
        }
      }
    } catch (_) {}
  }

  final list = merged.values.toList()
    ..sort((a, b) => (b['start_date'] ?? '').toString()
        .compareTo((a['start_date'] ?? '').toString()));
  return BatchAccess(
    batches: list,
    permissions: perms,
    ownerNames: ownerNames,
    sharedCounts: shared,
    pendingCounts: pending,
  );
}

/// An invitation sent to the signed-in account that is not accepted yet.
class BatchInvite {
  final String batchId;
  final String batchName;
  final String? ownerName;
  final bool canEditRecords;
  final bool canAddExpenses;
  final bool canEditSales;

  BatchInvite({
    required this.batchId,
    required this.batchName,
    this.ownerName,
    required this.canEditRecords,
    required this.canAddExpenses,
    required this.canEditSales,
  });

  String get permissionLabel => describePermissions(
        records: canEditRecords,
        expenses: canAddExpenses,
        sales: canEditSales,
      );
}

class BatchMemberInfo {
  final String userId;
  final bool canView;
  final bool canEditRecords;
  final bool canAddExpenses;
  final bool canEditSales;
  final String status; // 'pending' | 'accepted'
  final String? fullName;
  final String? mobileNumber;

  BatchMemberInfo({
    required this.userId,
    required this.canView,
    required this.canEditRecords,
    required this.canAddExpenses,
    required this.canEditSales,
    this.status = 'accepted',
    this.fullName,
    this.mobileNumber,
  });

  bool get isPending => status != 'accepted';

  String get permissionLabel => describePermissions(
        records: canEditRecords,
        expenses: canAddExpenses,
        sales: canEditSales,
      );
}

/// Owner-side management of a batch's assignments, plus the assignee-side
/// accept / decline / leave actions.
class BatchSharingService {
  BatchSharingService(this._client);
  final SupabaseClient _client;

  Future<List<BatchMemberInfo>> listMembers(String batchId) async {
    final rows = await _client
        .rpc('list_batch_members', params: {'p_batch_id': batchId});
    return (rows as List)
        .map((r) => Map<String, dynamic>.from(r as Map))
        .map((r) => BatchMemberInfo(
              userId: r['user_id'].toString(),
              canView: r['can_view'] == true,
              canEditRecords: r['can_edit_records'] == true,
              canAddExpenses: r['can_add_expenses'] == true,
              canEditSales: r['can_edit_sales'] == true,
              status: (r['status'] ?? 'accepted').toString(),
              fullName: r['full_name']?.toString(),
              mobileNumber: r['mobile_number']?.toString(),
            ))
        .toList();
  }

  /// Looks up an account by email using the security-definer RPC.
  /// Never touches auth.users directly from the client.
  Future<Map<String, dynamic>?> lookupByEmail({
    required String batchId,
    required String email,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    final rows = await _client.rpc(
      'lookup_batch_collaborator',
      params: {
        'p_batch_id': batchId,
        'p_email': normalizedEmail,
      },
    );
    final list = (rows as List)
        .map((r) => Map<String, dynamic>.from(r as Map))
        .toList();
    return list.isEmpty ? null : list.first;
  }

  /// Creates a PENDING invitation. `status` is deliberately not sent: the
  /// database default is 'pending' and RLS rejects anything else, and an
  /// already-accepted member keeps their status when the owner re-saves.
  Future<void> addMember({
    required String batchId,
    required String userId,
    required bool canEditRecords,
    required bool canAddExpenses,
    required bool canEditSales,
  }) async {
    await _client.from('batch_members').upsert({
      'batch_id': batchId,
      'user_id': userId,
      'can_view': true,
      'can_edit_records': canEditRecords,
      'can_add_expenses': canAddExpenses,
      'can_edit_sales': canEditSales,
      'invited_by': _client.auth.currentUser!.id,
    });
  }

  Future<void> updateMember({
    required String batchId,
    required String userId,
    required bool canEditRecords,
    required bool canAddExpenses,
    required bool canEditSales,
  }) async {
    await _client
        .from('batch_members')
        .update({
          'can_edit_records': canEditRecords,
          'can_add_expenses': canAddExpenses,
          'can_edit_sales': canEditSales,
        })
        .eq('batch_id', batchId)
        .eq('user_id', userId);
  }

  /// Owner: cancels a pending invitation or removes an accepted account.
  Future<void> removeMember({
    required String batchId,
    required String userId,
  }) async {
    await _client
        .from('batch_members')
        .delete()
        .eq('batch_id', batchId)
        .eq('user_id', userId);
  }

  // ---- Assignee side ----------------------------------------------------

  Future<List<BatchInvite>> listInvitations() async {
    final rows = await _client.rpc('my_batch_invitations');
    return (rows as List)
        .map((r) => Map<String, dynamic>.from(r as Map))
        .map((r) => BatchInvite(
              batchId: r['batch_id'].toString(),
              batchName: (r['batch_name'] ?? 'Batch').toString(),
              ownerName: r['owner_name']?.toString(),
              canEditRecords: r['can_edit_records'] == true,
              canAddExpenses: r['can_add_expenses'] == true,
              canEditSales: r['can_edit_sales'] == true,
            ))
        .toList();
  }

  Future<void> acceptInvite(String batchId) async {
    await _client.rpc('accept_batch_invite', params: {'p_batch_id': batchId});
  }

  /// Decline a pending invitation, or leave a batch already accepted.
  Future<void> leaveBatch(String batchId) async {
    await _client.rpc('leave_batch', params: {'p_batch_id': batchId});
  }
}
