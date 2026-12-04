import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_colors.dart';
import 'batch_sharing.dart';
import 'batch_share_screen.dart';
import 'ai_assistant_sheet.dart';
import 'services/ai_advisor_service.dart';

class AddBirdsResult {
  final int quantity;
  final double pricePerBird;
  final String source;
  const AddBirdsResult(this.quantity, this.pricePerBird, this.source);
}

class BatchListScreenNew extends StatefulWidget {
  const BatchListScreenNew({super.key});

  @override
  State<BatchListScreenNew> createState() => _BatchListScreenNewState();
}

class _BatchListScreenNewState extends State<BatchListScreenNew> {
  final client = Supabase.instance.client;
  final service = BatchSharingService(Supabase.instance.client);
  List<Map<String, dynamic>> batches = [];
  // batchId -> 'owner' | 'edit' | 'expenses' | 'sales' | 'view'
  Map<String, String> permissions = {};
  Map<String, String> ownerNames = {};
  Map<String, int> sharedCounts = {};
  Map<String, int> pendingCounts = {};
  List<BatchInvite> invites = [];
  bool loading = true;
  String selectedFilter = 'All'; // 'All', 'Active', 'Closed'

  @override
  void initState() {
    super.initState();
    loadBatches();
  }

  Future<void> loadBatches() async {
    setState(() => loading = true);
    try {
      final user = client.auth.currentUser;
      if (user == null) throw Exception('User not logged in');

      // Owned batches + batches assigned to this account (RLS-scoped).
      final access = await loadAccessibleBatches(client);

      // Invitations waiting for this account's answer (best effort).
      var inv = <BatchInvite>[];
      try {
        inv = await service.listInvitations();
      } catch (_) {}

      if (!mounted) return;
      setState(() {
        batches = access.batches;
        permissions = access.permissions;
        ownerNames = access.ownerNames;
        sharedCounts = access.sharedCounts;
        pendingCounts = access.pendingCounts;
        invites = inv;
      });
    } catch (e) {
      if (mounted) {
        final colors = context.colors;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load batches: $e'), backgroundColor: colors.error),
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    final colors = context.colors;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: error ? colors.error : colors.brand,
      ),
    );
  }

  Future<void> acceptInvite(BatchInvite inv) async {
    try {
      await service.acceptInvite(inv.batchId);
      await loadBatches();
      _snack('You can now access "${inv.batchName}"');
    } catch (e) {
      _snack('Accept failed: $e', error: true);
    }
  }

  Future<void> declineInvite(BatchInvite inv) async {
    final ok = await _confirm(
      'Decline invitation?',
      'You will not get access to "${inv.batchName}".',
      'Decline',
    );
    if (ok != true) return;
    try {
      await service.leaveBatch(inv.batchId);
      await loadBatches();
      _snack('Invitation declined');
    } catch (e) {
      _snack('Decline failed: $e', error: true);
    }
  }

  Future<void> confirmLeaveBatch(Map<String, dynamic> batch) async {
    final ok = await _confirm(
      'Leave batch?',
      'You will lose access to "${batch['name']}". The owner can invite you again.',
      'Leave',
    );
    if (ok != true) return;
    try {
      await service.leaveBatch(batch['id'].toString());
      await loadBatches();
      _snack('You left the batch');
    } catch (e) {
      _snack('Leave failed: $e', error: true);
    }
  }

  Future<bool?> _confirm(String title, String message, String action) {
    final colors = context.colors;
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: colors.warning),
            child: Text(action),
          ),
        ],
      ),
    );
  }

  String _permText(String p) {
    switch (p) {
      case 'edit':
        return 'Can edit';
      case 'expenses':
        return 'Expenses';
      case 'sales':
        return 'Sales';
      default:
        return 'View only';
    }
  }

  Widget _infoChip(dynamic colors, IconData icon, String text,
      {bool warn = false}) {
    final c = warn ? colors.warning : colors.brand;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: c),
          const SizedBox(width: 4),
          Text(text,
              style: TextStyle(
                  color: c, fontWeight: FontWeight.bold, fontSize: 12)),
        ],
      ),
    );
  }

  Widget _buildInvites(dynamic colors) => Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 4),
        constraints: const BoxConstraints(maxHeight: 280),
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 4),
              child: Text(
                'Invitations (${invites.length})',
                style: TextStyle(
                    fontWeight: FontWeight.bold, color: colors.warning),
              ),
            ),
            for (final inv in invites)
              Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: colors.warning),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${inv.ownerName ?? 'An account'} invited you to '
                        '"${inv.batchName}"',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      Text('Access: ${inv.permissionLabel}',
                          style:
                              TextStyle(color: colors.muted, fontSize: 12)),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton(
                            onPressed: () => declineInvite(inv),
                            child: const Text('Decline'),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            style: FilledButton.styleFrom(
                                backgroundColor: colors.brand),
                            onPressed: () => acceptInvite(inv),
                            child: const Text('Accept'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );

  Future<void> addBirdsToBatch(Map<String, dynamic> batch, AddBirdsResult result) async {
    try {
      final user = client.auth.currentUser;
      if (user == null) throw Exception('User not logged in');

      final batchId = batch['id'].toString();

      // add_number: next in the add1, add2, add3... sequence.
      final last = await client
          .from('bird_additions')
          .select('add_number')
          .eq('batch_id', batchId)
          .order('add_number', ascending: false)
          .limit(1);
      final nextAdd = last.isEmpty
          ? 1
          : _int(last.first['add_number']) + 1;

      await client.from('bird_additions').insert({
        'user_id': user.id,
        'batch_id': batchId,
        'add_number': nextAdd,
        'add_date': DateTime.now().toIso8601String().split('T').first,
        'quantity': result.quantity,
        'price_per_bird': result.pricePerBird,
        'source': result.source,
      });

      // batches.additional_birds is re-synced by the DB trigger
      // sync_batch_additional_birds().
      await loadBatches();

      if (mounted) {
        final colors = context.colors;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Added ${result.quantity} birds (add$nextAdd) to "${batch['name']}"',
            ),
            backgroundColor: colors.brand,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        final colors = context.colors;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to add birds: $e'),
            backgroundColor: colors.error,
          ),
        );
      }
    }
  }

  int _int(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse('${v ?? ''}') ?? 0;
  }

  Future<void> showAddBirdsDialog(Map<String, dynamic> batch) async {
    final colors = context.colors;
    final qtyCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    final sourceCtrl = TextEditingController(text: 'Hatchery');
    final formKey = GlobalKey<FormState>();
    final alreadyAdded = _int(batch['additional_birds']);

    final result = await showDialog<AddBirdsResult>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Add Birds — ${batch['name']}'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Added so far: $alreadyAdded pcs',
                style: TextStyle(color: colors.muted, fontSize: 12),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: qtyCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Number of birds *',
                  hintText: '100',
                ),
                validator: (v) {
                  final n = int.tryParse(v?.trim() ?? '');
                  if (n == null || n <= 0) return 'Enter a count greater than 0';
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: priceCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Price / bird',
                  hintText: '50.00',
                  prefixText: '৳ ',
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return null;
                  final p = double.tryParse(v.trim());
                  if (p == null || p < 0) return 'Enter a valid price';
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: sourceCtrl,
                decoration: const InputDecoration(
                  labelText: 'Source',
                  hintText: 'Hatchery',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: colors.brand),
            onPressed: () {
              if (!formKey.currentState!.validate()) return;
              Navigator.pop(
                context,
                AddBirdsResult(
                  int.parse(qtyCtrl.text.trim()),
                  double.tryParse(priceCtrl.text.trim()) ?? 0,
                  sourceCtrl.text.trim().isEmpty
                      ? 'Hatchery'
                      : sourceCtrl.text.trim(),
                ),
              );
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );

    if (result != null) {
      await addBirdsToBatch(batch, result);
    }
  }

  Future<void> updateBatchStatus(String batchId, String newStatus, {String? closeType}) async {
    try {
      final updateData = <String, dynamic>{
        'status': newStatus,
        'close_type': newStatus == 'Closed' ? (closeType ?? 'Manual') : null,
        'closed_date': newStatus == 'Closed' ? DateTime.now().toIso8601String().split('T').first : null,
      };

      await client.from('batches').update(updateData).eq('id', batchId);
      await loadBatches();

      if (mounted) {
        final colors = context.colors;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(newStatus == 'Closed' ? 'Batch closed ($closeType)' : 'Batch re-opened'),
            backgroundColor: colors.brand,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        final colors = context.colors;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to update status: $e'), backgroundColor: colors.error),
        );
      }
    }
  }

  Future<void> confirmCloseBatch(Map<String, dynamic> batch) async {
    final colors = context.colors;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Close Batch?'),
        content: Text('Do you want to manually close batch "${batch['name']}"?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: colors.warning),
            child: const Text('Confirm Close'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await updateBatchStatus(batch['id'].toString(), 'Closed', closeType: 'Manual');
    }
  }

  Future<void> deleteBatch(Map<String, dynamic> batch) async {
    final colors = context.colors;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Batch?'),
        content: Text('Deleting "${batch['name']}" will remove all its records! Are you sure?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: colors.error),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await client.from('batches').delete().eq('id', batch['id']);
        setState(() => batches.removeWhere((b) => b['id'] == batch['id']));
      } catch (e) {
        if (mounted) {
          final colors = context.colors;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Delete failed: $e'), backgroundColor: colors.error),
          );
        }
      }
    }
  }

  List<Map<String, dynamic>> get filteredBatches {
    if (selectedFilter == 'Active') {
      return batches.where((b) => (b['status'] ?? 'Active') == 'Active').toList();
    } else if (selectedFilter == 'Closed') {
      return batches.where((b) => (b['status'] ?? 'Active') == 'Closed').toList();
    }
    return batches;
  }

  void _openAiAnalysis() {
    openAiAssistant(
      context,
      screenContext: AiScreenContext.batchList(
        batches: filteredBatches,
        filter: selectedFilter,
      ),
    );
  }

  Widget _buildStatusChip(Map<String, dynamic> batch) {
    final status = (batch['status'] ?? 'Active').toString();
    final closeType = (batch['close_type'] ?? '').toString();
    final colors = context.colors;

    if (status == 'Active') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: colors.successSoft,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colors.brand),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle, size: 14, color: colors.brand),
            const SizedBox(width: 4),
            Text('Active', style: TextStyle(color: colors.brand, fontWeight: FontWeight.bold, fontSize: 12)),
          ],
        ),
      );
    } else {
      final isAuto = closeType.toLowerCase() == 'auto';
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: isAuto ? colors.surfaceAlt : colors.warningSoft,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: isAuto ? colors.hint : colors.warning),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(isAuto ? Icons.auto_mode : Icons.lock_clock, size: 14, color: isAuto ? colors.inkAlt : colors.warning),
            const SizedBox(width: 4),
            Text(
              isAuto ? 'Auto Closed' : 'Manual Closed',
              style: TextStyle(color: isAuto ? colors.ink : colors.warning, fontWeight: FontWeight.bold, fontSize: 12),
            ),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Batch List'),
        actions: [
          IconButton(
            tooltip: 'AI Analysis',
            icon: const Icon(Icons.auto_awesome),
            onPressed: _openAiAnalysis,
          ),
          IconButton(onPressed: loadBatches, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: Column(
        children: [
          // Filter Tabs
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'All', label: Text('All')),
                ButtonSegment(value: 'Active', label: Text('Active')),
                ButtonSegment(value: 'Closed', label: Text('Closed')),
              ],
              selected: {selectedFilter},
              onSelectionChanged: (newVal) {
                setState(() => selectedFilter = newVal.first);
              },
            ),
          ),
          if (invites.isNotEmpty) _buildInvites(colors),
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : filteredBatches.isEmpty
                    ? Center(child: Text('No $selectedFilter batches found.'))
                    : ListView.separated(
                        padding: const EdgeInsets.all(12),
                        itemCount: filteredBatches.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final batch = filteredBatches[index];
                          final isActive = (batch['status'] ?? 'Active') == 'Active';
                          final batchKey = batch['id'].toString();
                          final perm = permissions[batchKey] ?? 'view';
                          final isOwner = perm == 'owner';
                          final sharedN = sharedCounts[batchKey] ?? 0;
                          final pendingN = pendingCounts[batchKey] ?? 0;
                          final ownerName = ownerNames[batchKey];

                          return Card(
                            elevation: 1.5,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          batch['name'] ?? 'Unnamed Batch',
                                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                        ),
                                      ),
                                      _buildStatusChip(batch),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text('Type: ${batch['production_type'] ?? '-'} (${batch['production_category'] ?? '-'})'),
                                  Text('Breed: ${batch['breed'] ?? '-'} | Birds: ${batch['initial_birds'] ?? 0}'
                                      '${_int(batch['additional_birds']) > 0 ? ' + ${_int(batch['additional_birds'])} added' : ''}'),
                                  Text('Started: ${batch['start_date'] ?? '-'}'),
                                  if (!isActive && batch['closed_date'] != null)
                                    Text('Closed: ${batch['closed_date']}', style: TextStyle(color: colors.muted)),
                                  if (isOwner && (sharedN + pendingN) > 0)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Wrap(
                                        spacing: 6,
                                        runSpacing: 6,
                                        children: [
                                          if (sharedN > 0)
                                            _infoChip(colors, Icons.group,
                                                'Shared with $sharedN'),
                                          if (pendingN > 0)
                                            _infoChip(colors, Icons.hourglass_empty,
                                                '$pendingN pending',
                                                warn: true),
                                        ],
                                      ),
                                    ),
                                  if (!isOwner)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Wrap(
                                        spacing: 6,
                                        runSpacing: 6,
                                        children: [
                                          _infoChip(colors, Icons.person,
                                              'Assigned to you · ${_permText(perm)}'),
                                          if (ownerName != null)
                                            _infoChip(colors, Icons.badge_outlined,
                                                'Owner: $ownerName'),
                                        ],
                                      ),
                                    ),
                                  const Divider(height: 16),
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.center,
                                    children: [
                                      // Front: the everyday actions. Wrap lets them
                                      // flow to a second line on narrow screens.
                                      Expanded(
                                        child: Wrap(
                                          spacing: 8,
                                          runSpacing: 4,
                                          children: [
                                            if (!isOwner)
                                              OutlinedButton.icon(
                                                icon: Icon(Icons.logout, size: 16, color: colors.warning),
                                                label: Text('Leave', style: TextStyle(color: colors.warning)),
                                                onPressed: () => confirmLeaveBatch(batch),
                                              ),
                                            if (isOwner)
                                              OutlinedButton.icon(
                                                icon: Icon(Icons.group_add, size: 16, color: colors.brand),
                                                label: Text('Assign', style: TextStyle(color: colors.brand)),
                                                onPressed: () async {
                                                  await Navigator.push(
                                                    context,
                                                    MaterialPageRoute(
                                                      builder: (_) => BatchShareScreen(
                                                        batchId: batch['id'].toString(),
                                                        batchName: (batch['name'] ?? 'Batch').toString(),
                                                      ),
                                                    ),
                                                  );
                                                  loadBatches();
                                                },
                                              ),
                                            if (isActive && isOwner)
                                              OutlinedButton.icon(
                                                icon: Icon(Icons.add_circle_outline, size: 16, color: colors.brand),
                                                label: Text('Add Birds', style: TextStyle(color: colors.brand)),
                                                onPressed: () => showAddBirdsDialog(batch),
                                              ),
                                          ],
                                        ),
                                      ),
                                      // Right side: Close / Re-open / Delete behind a
                                      // three-dots menu. OWNER ONLY (RLS enforces it
                                      // even if the menu were shown).
                                      if (isOwner)
                                        PopupMenuButton<String>(
                                          tooltip: 'More',
                                          icon: Icon(Icons.more_vert, color: colors.muted),
                                          onSelected: (v) {
                                            switch (v) {
                                              case 'close':
                                                confirmCloseBatch(batch);
                                                break;
                                              case 'reopen':
                                                updateBatchStatus(batch['id'].toString(), 'Active');
                                                break;
                                              case 'delete':
                                                deleteBatch(batch);
                                                break;
                                            }
                                          },
                                          itemBuilder: (_) => <PopupMenuEntry<String>>[
                                            if (isActive)
                                              PopupMenuItem<String>(
                                                value: 'close',
                                                child: Row(
                                                  children: [
                                                    Icon(Icons.check_box_outlined, size: 18, color: colors.warning),
                                                    const SizedBox(width: 12),
                                                    const Text('Close Batch'),
                                                  ],
                                                ),
                                              )
                                            else
                                              PopupMenuItem<String>(
                                                value: 'reopen',
                                                child: Row(
                                                  children: [
                                                    Icon(Icons.replay, size: 18, color: colors.brand),
                                                    const SizedBox(width: 12),
                                                    const Text('Re-open'),
                                                  ],
                                                ),
                                              ),
                                            const PopupMenuDivider(),
                                            PopupMenuItem<String>(
                                              value: 'delete',
                                              child: Row(
                                                children: [
                                                  Icon(Icons.delete_outline, size: 18, color: colors.error),
                                                  const SizedBox(width: 12),
                                                  Text('Delete', style: TextStyle(color: colors.error)),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
