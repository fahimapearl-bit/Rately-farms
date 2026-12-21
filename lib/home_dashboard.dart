import "average_weight_screen.dart";
import 'ai_advisor_screen.dart';
import 'package:flutter/material.dart';
import 'supabase_config.dart';
import 'add_batch_screen.dart';
import 'batch_list_screen.dart';
import 'daily_record_screen.dart';
import 'sales_screen.dart';
import 'expense_screen.dart';
import 'cloud_lists_screen.dart';
import 'cloud_summary_screens.dart';
import 'market_price_screen.dart';
import 'layer_performance_screen.dart';
import 'layer_snapshot_card.dart';
import 'performance_fcr_report_screen.dart';
import 'user_manual_screen.dart';
import 'app_colors.dart';
import 'missing_entry_service.dart';
import 'reminder_service.dart';

class HomeDashboardPage extends StatefulWidget {
  const HomeDashboardPage({super.key});

  @override
  State<HomeDashboardPage> createState() => _HomeDashboardPageState();
}

class _HomeDashboardPageState extends State<HomeDashboardPage>
    with WidgetsBindingObserver {
  /// Distance of the floating tab from the bottom edge. Raise it if it
  /// overlaps the AI assistant button.
  static const double _fabClearance = 150;

  final MissingEntryService _missingService =
      MissingEntryService(SupabaseConfig.client);
  List<MissingBatchStatus> _missingBatches = const [];
  bool _missingLoading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadMissingEntries();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    final last = _lastMissingLoad;
    if (last == null ||
        DateTime.now().difference(last) > const Duration(seconds: 60)) {
      _loadMissingEntries();
    }
  }

  DateTime? _lastMissingLoad;

  Future<void> _loadMissingEntries() async {
    _lastMissingLoad = DateTime.now();
    try {
      final statuses = await _missingService.loadAndAutoClose();
      if (!mounted) return;
      setState(() {
        _missingBatches = statuses;
        _missingLoading = false;
      });
      // Not awaited: scheduling reminders must never block the screen.
      ReminderService.instance.refresh(todayDone: _missingService.todayDone);
    } catch (_) {
      if (mounted) setState(() => _missingLoading = false);
    }
  }

  /// Floating alert tab (sits above the AI assistant FAB).
  Widget _missingFloatingTab(BuildContext context, AppColors colors) {
    final critical = _missingBatches.any((s) => s.isCritical);
    final count = _missingBatches.fold<int>(
      0,
      (sum, status) => sum + (status.autoClosed ? 0 : status.totalMissing),
    );
    final color = critical ? colors.error : colors.warning;
    return Material(
      elevation: 6,
      color: color,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: () => _showMissingLog(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                critical ? Icons.error_outline : Icons.edit_calendar,
                size: 18,
                color: colors.onError,
              ),
              const SizedBox(width: 6),
              Text(
                count > 0 ? '$count missing' : 'Batch closed',
                style: TextStyle(
                  color: colors.onError,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showMissingLog(BuildContext context) async {
    final colors = context.colors;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Missing Daily Entries',
                style: Theme.of(sheetContext).textTheme.titleLarge,
              ),
              const SizedBox(height: 6),
              Text(
                'Review batches that have no daily record for completed days.',
                style: TextStyle(color: colors.muted, fontSize: 12),
              ),
              const SizedBox(height: 12),
              ..._missingBatches.map((status) {
                final name = status.batchName;
                final isAutoClosed = status.autoClosed;
                final accent = isAutoClosed ? colors.error : colors.warning;
                final shownDates = status.missingDates.length > 7
                    ? status.missingDates.sublist(status.missingDates.length - 7)
                    : status.missingDates;
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              isAutoClosed ? Icons.lock : Icons.warning_amber,
                              color: accent,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                name,
                                style: const TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ),
                            Text(
                              isAutoClosed
                                  ? 'Auto-closed'
                                  : (status.consecutiveMissing > 0
                                      ? '${status.consecutiveMissing} day${status.consecutiveMissing == 1 ? '' : 's'}'
                                      : '${status.totalMissing} earlier'),
                              style: TextStyle(
                                color: accent,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 7),
                        Text(
                          isAutoClosed
                              ? 'Closed after 7 consecutive missing days.'
                              : status.consecutiveMissing > 0
                                  ? '${status.consecutiveMissing} consecutive daily entr${status.consecutiveMissing == 1 ? 'y is' : 'ies are'} missing.'
                                  : '${status.totalMissing} earlier day${status.totalMissing == 1 ? ' has' : 's have'} no daily entry.',
                          style: TextStyle(fontSize: 12, color: colors.inkAlt),
                        ),
                        if (!isAutoClosed && status.consecutiveMissing >= 3)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              'Auto-closes after 7 consecutive missing days.',
                              style: TextStyle(
                                fontSize: 11,
                                color: colors.error,
                              ),
                            ),
                          ),
                        if (!isAutoClosed && shownDates.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 0,
                            children: [
                              for (final d in shownDates)
                                ActionChip(
                                  visualDensity: VisualDensity.compact,
                                  label: Text(
                                    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  onPressed: () {
                                    Navigator.pop(sheetContext);
                                    _openDailyRecord(status, d);
                                  },
                                ),
                            ],
                          ),
                          if (status.missingDates.length > shownDates.length)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                '+${status.missingDates.length - shownDates.length} earlier missing day(s) — tap Review.',
                                style: TextStyle(fontSize: 11, color: colors.muted),
                              ),
                            ),
                        ],
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerRight,
                          child: OutlinedButton.icon(
                            icon: Icon(isAutoClosed ? Icons.list_alt : Icons.edit_calendar, size: 16),
                            label: Text(isAutoClosed ? 'View Batch' : 'Review'),
                            onPressed: () {
                              Navigator.pop(sheetContext);
                              _openDailyRecord(
                                status,
                                isAutoClosed || status.missingDates.isEmpty
                                    ? null
                                    : status.missingDates.first,
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
              if (_missingBatches.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(18),
                  child: Center(child: Text('No missing entries.')),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _openDailyRecord(MissingBatchStatus status, DateTime? date) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DailyRecordPageNew(
          initialBatchId: status.batch['id'].toString(),
          initialDate: date,
        ),
      ),
    ).then((_) => _loadMissingEntries());
  }

  void _confirmLogout(BuildContext context) {
    final colors = context.colors;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.logout, color: colors.error),
            const SizedBox(width: 8),
            const Text("Logout Confirmation"),
          ],
        ),
        content: const Text("Are you sure you want to log out from Rately Farms?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("Cancel"),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: colors.error),
            onPressed: () {
              Navigator.pop(ctx);
              SupabaseConfig.client.auth.signOut();
            },
            child: const Text("Logout"),
          ),
        ],
      ),
    );
  }

  void _showComingSoon(BuildContext context, String title) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text("$title — Coming soon"),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final user = SupabaseConfig.client.auth.currentUser;
    final farmName = user?.userMetadata?['farm_name']?.toString() ?? 'Rately Farms';
    final userName = user?.userMetadata?['name']?.toString() ?? 'Farmer';

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Rately Farms',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            tooltip: 'Menu',
            onSelected: (value) {
              switch (value) {
                case 'manual':
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const UserManualScreen()),
                  );
                  break;
                case 'about':
                  _showComingSoon(context, 'About Rately Farms');
                  break;
                case 'logout':
                  _confirmLogout(context);
                  break;
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'manual',
                child: Row(
                  children: [
                    Icon(Icons.menu_book_outlined, size: 20),
                    SizedBox(width: 12),
                    Text('User Guide'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'about',
                child: Row(
                  children: [
                    Icon(Icons.info_outline, size: 20),
                    SizedBox(width: 12),
                    Text('About'),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              PopupMenuItem(
                value: 'logout',
                child: Row(
                  children: [
                    Icon(Icons.logout, size: 20, color: colors.error),
                    const SizedBox(width: 12),
                    Text('Logout', style: TextStyle(color: colors.error)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: Stack(
        children: [
          SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Farm Welcome Header Card
            Card(
              elevation: 0,
              color: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.35),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.2)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.18),
                      child: Icon(Icons.agriculture, color: Theme.of(context).colorScheme.primary, size: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            farmName,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            "Logged in as $userName",
                            style: TextStyle(fontSize: 12, color: colors.inkAlt),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),

            LayerSnapshotCard(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const LayerPerformanceScreen()),
              ),
            ),
            const SizedBox(height: 14),

            // AI Advisor Card
            InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AiAdvisorScreen()),
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [colors.accent, colors.accent],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: colors.accent.withValues(alpha: 0.25),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: colors.onAccent.withValues(alpha: 0.18),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.psychology, color: colors.card, size: 28),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "AI & Batch Advisor",
                            style: TextStyle(
                              color: colors.card,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            "Live Break-Even, Valuation & Health Advice",
                            style: TextStyle(
                              color: colors.onAccentMuted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.arrow_forward_ios, color: colors.onAccentMuted, size: 16),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),

            // Section 1: Batches
            _buildSectionHeader(context, "Batches", Icons.inventory_2, colors.accent),
            _buildGrid([
              _DashboardItem(
                title: "Add Batch",
                subtitle: "Create new batch",
                icon: Icons.add_business,
                color: colors.accent,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AddBatchPageNew()),
                ),
              ),
              _DashboardItem(
                title: "Batch List",
                subtitle: "Active & closed",
                icon: Icons.format_list_bulleted,
                color: colors.info,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const BatchListScreenNew()),
                ),
              ),
            ]),
            const SizedBox(height: 18),

            // Section 2: Daily Operations
            _buildSectionHeader(context, "Daily Records", Icons.edit_calendar, colors.info),
            _buildGrid([
              _DashboardItem(
                title: "Daily Record",
                subtitle: "Feed, water, eggs",
                icon: Icons.edit_note,
                color: colors.info,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const DailyRecordPageNew()),
                ),
              ),
              _DashboardItem(
                title: "Records List",
                subtitle: "Daily entry history",
                icon: Icons.history,
                color: colors.info,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const CloudDailyRecordsScreen()),
                ),
              ),
              _DashboardItem(
                title: "Average Weight",
                subtitle: "Weight monitoring",
                icon: Icons.scale,
                color: colors.purple,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AverageWeightScreen()),
                ),
              ),
            ]),
            const SizedBox(height: 18),

            // Section 3: Finance
            _buildSectionHeader(context, "Finance", Icons.account_balance, colors.brand),
            _buildGrid([
              _DashboardItem(
                title: "Sales",
                subtitle: "Birds, eggs & litter",
                icon: Icons.point_of_sale,
                color: colors.brand,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SalesScreenV2()),
                ),
              ),
              _DashboardItem(
                title: "Cost & Revenue",
                subtitle: "Batch cost, sales & stock",
                icon: Icons.analytics_outlined,
                color: colors.warning,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ExpenseScreenNew()),
                ),
              ),
              _DashboardItem(
                title: "Performance & FCR",
                subtitle: "Standard vs Actual + Feed cost",
                icon: Icons.analytics_outlined,
                color: colors.purple,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const PerformanceFcrReportScreen(),
                  ),
                ),
              ),
              _DashboardItem(
                title: "Market Price",
                subtitle: "Daily market rates",
                icon: Icons.trending_up,
                color: colors.warning,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const MarketPriceScreen()),
                ),
              ),
            ]),
            const SizedBox(height: 18),

            // Section 4: Reports & Analytics
            _buildSectionHeader(context, "Reports & Analytics", Icons.bar_chart, colors.purple),
            _buildGrid([
              _DashboardItem(
                title: "Date Range Summary",
                subtitle: "Periodic farm report",
                icon: Icons.date_range,
                color: colors.inkAlt,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const CloudDateRangeSummaryPage()),
                ),
              ),
              _DashboardItem(
                title: "Batch Summary",
                subtitle: "Batch P&L & stats",
                icon: Icons.analytics,
                color: colors.purple,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const CloudBatchSummaryPage()),
                ),
              ),
              _DashboardItem(
                title: 'Layer Performance',
                subtitle: 'HDP and egg stats',
                icon: Icons.egg_outlined,
                color: colors.warning,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const LayerPerformanceScreen()),
                ),
              ),
            ]),
            const SizedBox(height: 24),
          ],
        ),
      ),
          if (!_missingLoading && _missingBatches.isNotEmpty)
            Positioned(
              right: 16,
              bottom: _fabClearance,
              child: _missingFloatingTab(context, colors),
            ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(BuildContext context, String title, IconData icon, Color color) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Icon(icon, size: 16, color: color),
          ),
          const SizedBox(width: 8),
          Text(
            title,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: colors.ink,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGrid(List<_DashboardItem> items) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 1.28,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) => _buildCard(context, items[index]),
    );
  }

  Widget _buildCard(BuildContext context, _DashboardItem item) {
    final colors = context.colors;
    return Material(
      color: AppColors.transparent,
      child: InkWell(
        onTap: item.onTap,
        borderRadius: BorderRadius.circular(12),
        child: Ink(
          decoration: BoxDecoration(
            color: item.color.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: item.color.withValues(alpha: 0.22), width: 1.2),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: item.color.withValues(alpha: 0.18),
                child: Icon(item.icon, color: item.color, size: 21),
              ),
              const SizedBox(height: 8),
              Text(
                item.title,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 12.5,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                item.subtitle,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  color: colors.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashboardItem {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  _DashboardItem({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.onTap,
  });
}
