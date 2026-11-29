import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_colors.dart';
import 'batch_sharing.dart';

/// Owner-only screen: invite other accounts to ONE batch and control what
/// each account can do. The invited account must accept before it can see
/// anything. Direct account → batch assignment, no hierarchy.
class BatchShareScreen extends StatefulWidget {
  const BatchShareScreen({
    super.key,
    required this.batchId,
    required this.batchName,
  });

  final String batchId;
  final String batchName;

  @override
  State<BatchShareScreen> createState() => _BatchShareScreenState();
}

class _BatchShareScreenState extends State<BatchShareScreen> {
  final client = Supabase.instance.client;
  final service = BatchSharingService(Supabase.instance.client);
  final emailCtrl = TextEditingController();

  List<BatchMemberInfo> members = [];
  bool loading = true;

  // Toggles for the NEW account being invited.
  bool canEditRecords = false;
  bool canAddExpenses = false;
  bool canEditSales = false;

  // Separate toggles for the member being edited (so the two forms
  // never change each other's checkboxes).
  bool editRecords = false;
  bool editExpenses = false;
  bool editSales = false;
  String? editingUserId; // null = not editing anyone

  @override
  void initState() {
    super.initState();
    loadMembers();
  }

  @override
  void dispose() {
    emailCtrl.dispose();
    super.dispose();
  }

  Future<void> loadMembers() async {
    setState(() => loading = true);
    try {
      final list = await service.listMembers(widget.batchId);
      if (!mounted) return;
      setState(() {
        members = list;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => loading = false);
      _snack('Failed to load members: $e', error: true);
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

  Future<void> addMember() async {
    final email = emailCtrl.text.trim();
    if (email.isEmpty) {
      _snack('Enter the account email', error: true);
      return;
    }
    try {
      final account = await service.lookupByEmail(
        batchId: widget.batchId,
        email: email,
      );
      if (!mounted) return;
      if (account == null) {
        _snack('No account found for $email', error: true);
        return;
      }
      final userId = account['id'].toString();
      if (userId == client.auth.currentUser!.id) {
        _snack('You already own this batch', error: true);
        return;
      }
      if (members.any((m) => m.userId == userId)) {
        _snack('Already invited — use the edit icon to change permissions',
            error: true);
        return;
      }
      await service.addMember(
        batchId: widget.batchId,
        userId: userId,
        canEditRecords: canEditRecords,
        canAddExpenses: canAddExpenses,
        canEditSales: canEditSales,
      );
      emailCtrl.clear();
      setState(() {
        canEditRecords = false;
        canAddExpenses = false;
        canEditSales = false;
      });
      _snack('Invitation sent to ${account['full_name'] ?? email}. '
          'They must accept before they can see this batch.');
      await loadMembers();
    } catch (e) {
      _snack('Invite failed: $e', error: true);
    }
  }

  Future<void> saveMember(BatchMemberInfo m) async {
    try {
      await service.updateMember(
        batchId: widget.batchId,
        userId: m.userId,
        canEditRecords: editRecords,
        canAddExpenses: editExpenses,
        canEditSales: editSales,
      );
      if (!mounted) return;
      setState(() => editingUserId = null);
      _snack('Permissions updated');
      await loadMembers();
    } catch (e) {
      _snack('Update failed: $e', error: true);
    }
  }

  Future<void> removeMember(BatchMemberInfo m) async {
    try {
      await service.removeMember(
        batchId: widget.batchId,
        userId: m.userId,
      );
      _snack(m.isPending ? 'Invitation cancelled' : 'Access removed');
      await loadMembers();
    } catch (e) {
      _snack('Remove failed: $e', error: true);
    }
  }

  void startEdit(BatchMemberInfo m) {
    setState(() {
      editingUserId = m.userId;
      editRecords = m.canEditRecords;
      editExpenses = m.canAddExpenses;
      editSales = m.canEditSales;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Scaffold(
      appBar: AppBar(title: Text('Assign — ${widget.batchName}')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text('Invite an account to this batch',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                TextField(
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(
                    labelText: 'Account email',
                    hintText: 'person@example.com',
                    suffixIcon: IconButton(
                      icon: Icon(Icons.person_search, color: colors.brand),
                      onPressed: addMember,
                    ),
                  ),
                  onSubmitted: (_) => addMember(),
                ),
                CheckboxListTile(
                  dense: true,
                  title: const Text('Can edit daily records & weights'),
                  value: canEditRecords,
                  onChanged: (v) => setState(() => canEditRecords = v ?? false),
                ),
                CheckboxListTile(
                  dense: true,
                  title: const Text('Can add expenses'),
                  value: canAddExpenses,
                  onChanged: (v) => setState(() => canAddExpenses = v ?? false),
                ),
                CheckboxListTile(
                  dense: true,
                  title: const Text('Can edit sales'),
                  value: canEditSales,
                  onChanged: (v) => setState(() => canEditSales = v ?? false),
                ),
                const Divider(height: 32),
                Text('Assigned accounts (${members.length})',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                if (members.isEmpty)
                  const Text('No accounts assigned yet.'),
                for (final m in members)
                  Card(
                    child: editingUserId == m.userId
                        ? _editTile(colors, m)
                        : _memberTile(colors, m),
                  ),
                const SizedBox(height: 24),
                Text(
                  'The invited account sees nothing until it accepts. '
                  'Assigned accounts can never delete records or close / '
                  'delete this batch — only you (the owner) can. This is '
                  'enforced in the database, not just hidden in the app.',
                  style: TextStyle(color: colors.muted, fontSize: 12),
                ),
              ],
            ),
    );
  }

  Widget _statusChip(dynamic colors, bool pending) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: pending ? colors.warningSoft : colors.successSoft,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: pending ? colors.warning : colors.brand),
        ),
        child: Text(
          pending ? 'Pending — not accepted yet' : 'Accepted',
          style: TextStyle(
            color: pending ? colors.warning : colors.brand,
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
        ),
      );

  Widget _memberTile(dynamic colors, BatchMemberInfo m) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(m.fullName ?? m.userId.substring(0, 8),
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  if (m.mobileNumber != null && m.mobileNumber!.isNotEmpty)
                    Text(m.mobileNumber!,
                        style: TextStyle(color: colors.muted, fontSize: 12)),
                  const SizedBox(height: 2),
                  Text(m.permissionLabel,
                      style: TextStyle(color: colors.muted, fontSize: 12)),
                  const SizedBox(height: 6),
                  _statusChip(colors, m.isPending),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Edit permissions',
              icon: const Icon(Icons.edit),
              onPressed: () => startEdit(m),
            ),
            IconButton(
              tooltip: m.isPending ? 'Cancel invitation' : 'Remove access',
              icon: Icon(Icons.delete_outline, color: colors.error),
              onPressed: () => removeMember(m),
            ),
          ],
        ),
      );

  Widget _editTile(dynamic colors, BatchMemberInfo m) => Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(m.fullName ?? m.userId.substring(0, 8),
                style: const TextStyle(fontWeight: FontWeight.bold)),
            CheckboxListTile(
              dense: true,
              title: const Text('Can edit daily records & weights'),
              value: editRecords,
              onChanged: (v) => setState(() => editRecords = v ?? false),
            ),
            CheckboxListTile(
              dense: true,
              title: const Text('Can add expenses'),
              value: editExpenses,
              onChanged: (v) => setState(() => editExpenses = v ?? false),
            ),
            CheckboxListTile(
              dense: true,
              title: const Text('Can edit sales'),
              value: editSales,
              onChanged: (v) => setState(() => editSales = v ?? false),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => setState(() => editingUserId = null),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => saveMember(m),
                  child: const Text('Save'),
                ),
              ],
            ),
          ],
        ),
      );
}
