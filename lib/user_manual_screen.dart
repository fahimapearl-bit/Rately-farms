import 'package:flutter/material.dart';
import 'app_colors.dart';

class UserManualScreen extends StatelessWidget {
  const UserManualScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Scaffold(
      appBar: AppBar(
        title: const Text('User Guide', style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          // Header
          Card(
            elevation: 0,
            color: colors.brandSoft,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Rately Farms User Manual',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: colors.ink,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Version 1.0  •  Last reviewed: 23 November 2026',
                    style: TextStyle(fontSize: 12, color: colors.muted),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'This guide explains how to use Rately Farms for daily farm operations, batch management, sales, reports, and the AI Advisor.',
                    style: TextStyle(fontSize: 13, color: colors.inkAlt, height: 1.4),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          _section(
            context,
            title: '1. About This Manual',
            children: [
              _para('This manual explains how to use the Rately Farms application to record poultry-farm operations, monitor batches, manage sales and costs, review production reports, and consult the built-in batch advisor.'),
              _para('Rately Farms is organized around a batch. A batch represents one flock or production group. Daily records, expenses, sales, weights, market prices, and reports are connected to a selected batch.'),
              _important('Create a batch before entering daily records, expenses, weights, or sales. Most operational screens require at least one batch.'),
            ],
          ),

          _section(
            context,
            title: '2. What You Can Do',
            children: [
              _bullet('Create and manage meat or egg-production batches'),
              _bullet('Track starting birds, mid-cycle flocks, breeds, sheds, sources, and notes'),
              _bullet('Record daily feed, water, mortality, egg collection, weights, prices, medicines, vaccines, labour, electricity, and transport'),
              _bullet('Record sales of birds, table eggs, hatching eggs, damaged eggs, and poultry litter'),
              _bullet('Monitor active and closed batch performance'),
              _bullet('Review date-range and batch-wise summaries'),
              _bullet('Monitor average weight and growth against poultry standards'),
              _bullet('Review layer performance, laying rate, egg quality, feed use, and mortality'),
              _bullet('Enter and review market prices'),
              _bullet('Ask the AI Advisor questions about a selected batch using recorded data'),
              _para('All monetary values are displayed in Bangladeshi taka (৳/TK) unless the screen indicates another unit.'),
            ],
          ),

          _section(
            context,
            title: '3. Signing Up and Signing In',
            children: [
              _subHeader('Create an Account'),
              _numbered([
                'Open Rately Farms.',
                'On the authentication screen, choose the account-creation option.',
                'Enter your Full name, Mobile number, Farm name, and Email.',
                'Create a password with at least eight characters.',
                'Select Create account and complete any email confirmation.',
              ]),
              _subHeader('Sign In'),
              _numbered([
                'Enter your registered email and password.',
                'Select Sign in.',
                'After successful authentication, the Home Dashboard opens.',
              ]),
              _subHeader('Reset Forgotten Password'),
              _numbered([
                'On the sign-in screen, select Forgot password?',
                'Enter your registered email and select Send link.',
                'Open the link from your email, set a new password, and continue.',
              ]),
              _subHeader('Log Out'),
              _para('Open the three-dot menu (⋮) on the Home screen → select Logout → confirm.'),
            ],
          ),

          _section(
            context,
            title: '4. Home Dashboard',
            children: [
              _para('The Home Dashboard is the main navigation screen. It provides an overview of the farm and shortcuts to the main modules.'),
              _subHeader('Top Menu (⋮)'),
              _bullet('User Guide — This manual'),
              _bullet('About — App information'),
              _bullet('Logout — Sign out of the application'),
              _subHeader('Main Cards & Shortcuts'),
              _bullet('Layer Snapshot — Shows live HDP, eggs, feed/egg for active layer batches (if any)'),
              _bullet('AI & Batch Advisor — Opens the advisor for break-even, valuation, and health advice'),
              _bullet('Add Batch / Batch List'),
              _bullet('Daily Record / Records List / Average Weight'),
              _bullet('Sales / Cost & Revenue / Performance & FCR / Market Price'),
              _bullet('Date Range Summary / Batch Summary / Layer Performance'),
              _para('Many screens include a refresh icon in the top-right corner. Use it after another user or device has added data.'),
            ],
          ),

          _section(
            context,
            title: '5. Creating a New Batch',
            children: [
              _para('Open Home Dashboard → Add Batch.'),
              _subHeader('Batch Identity'),
              _bullet('Batch name (unique, e.g. Broiler-2026-01)'),
              _bullet('Production type: Meat or Eggs'),
              _bullet('Category and Breed / strain'),
              _subHeader('Flock and Cost'),
              _bullet('Start date and Initial birds'),
              _bullet('Price per bird'),
              _para('For mid-cycle batches, turn on “Mid-cycle batch” and enter current birds alive, age, feed used so far, and cost incurred so far.'),
              _subHeader('Save'),
              _para('Review the summary and select Create batch. Wait for the confirmation message.'),
            ],
          ),

          _section(
            context,
            title: '6. Batch List and Lifecycle',
            children: [
              _para('Open Home Dashboard → Batch List.'),
              _bullet('Filter: All / Active / Closed'),
              _bullet('Add Birds — Add more birds to an active batch'),
              _bullet('Close Batch — Mark production cycle as complete'),
              _bullet('Re-open — Make a closed batch active again'),
              _bullet('Delete — Permanently remove a batch and its related records (use with caution)'),
            ],
          ),

          _section(
            context,
            title: '7. Daily Records',
            children: [
              _para('Open Home Dashboard → Daily Record. Select batch and date first.'),
              _subHeader('What you can enter'),
              _bullet('Feed (kg + unit price), Water (litre), Mortality'),
              _bullet('Egg collection (Good + Damaged) for egg batches'),
              _bullet('Bird weight sample (sample size + average weight)'),
              _bullet('Market prices (live bird / egg) for estimated flock value'),
              _bullet('Medicine, Vaccine, Other direct costs'),
              _bullet('Labour, Electricity, Transport'),
              _para('Review calculated totals and select Save. To edit later, use Records List.'),
            ],
          ),

          _section(
            context,
            title: '8–15. Other Main Screens',
            children: [
              _bullet('Records List — Cloud history of daily records with filters and edit/delete'),
              _bullet('Average Weight — Record sample weights and compare with poultry standards'),
              _bullet('Sales — Record bird, egg, and litter sales with payment tracking'),
              _bullet('Cost & Revenue — Active and Closed batch analysis (cost, valuation, FCR, P&L)'),
              _bullet('Market Price — Daily market rates (may require PIN)'),
              _bullet('Date Range Summary — Production + cash flow for a period'),
              _bullet('Batch Summary — Deep dive into one batch'),
              _bullet('Layer Performance — HDP, egg quality, feed use analysis for layers'),
            ],
          ),

          _section(
            context,
            title: '16. AI & Batch Advisor',
            children: [
              _para('Open Home Dashboard → AI & Batch Advisor (or the AI card).'),
              _bullet('Select an active batch'),
              _bullet('Review live birds, mortality, weight, expenses, sales, break-even, and estimated surplus/deficit'),
              _bullet('Enter a negotiating price to recalculate break-even'),
              _bullet('Open AI Window to ask questions about the selected batch'),
              _para('Advice is based on recorded data and should support management decisions — it does not replace professional veterinary or financial advice.'),
            ],
          ),

          _section(
            context,
            title: '17. Data Entry Guidelines',
            children: [
              _bullet('Create one batch per distinct flock'),
              _bullet('Use correct production type (Meat / Eggs)'),
              _bullet('Record operations on the actual date'),
              _bullet('Use kg for feed/weight, litres for water, pieces for eggs'),
              _bullet('Record mortality on the day it occurs'),
              _bullet('Do not sell more than available stock'),
              _bullet('Avoid duplicate egg entries between Daily Records and Layer Performance'),
              _bullet('Refresh reports after saving new data'),
            ],
          ),

          _section(
            context,
            title: '18. Common Problems',
            children: [
              _problem('No batch found', 'Create a batch first from Add Batch.'),
              _problem('Record cannot be saved', 'Check required fields, valid numbers, and stock limits.'),
              _problem('Report appears empty', 'Check date range, batch filter, then Refresh.'),
              _problem('Market price locked', 'Enter the configured 4-digit PIN.'),
              _problem('Cost per kg / valuation missing', 'Enter average weight and current market price.'),
              _problem('AI advice incomplete', 'Add more daily records, weights, sales, and expenses, then refresh.'),
            ],
          ),

          _section(
            context,
            title: '19. Important Definitions',
            children: [
              _bullet('Batch — A flock or production group managed as one unit'),
              _bullet('Active / Closed batch — Currently running vs completed'),
              _bullet('HDP — Hen-Day Production (laying rate)'),
              _bullet('FCR — Feed Conversion Ratio'),
              _bullet('Break-even cost — Cost level where revenue covers recorded cost'),
              _bullet('Cash flow — Recorded receipts minus recorded expenses'),
              _bullet('Live valuation — Estimated value of unsold stock using market rate'),
            ],
          ),

          _section(
            context,
            title: '20. Recommended Daily Workflow',
            children: [
              _numbered([
                'Sign in',
                'Confirm the correct batch is active',
                'Open Daily Record and enter today’s data',
                'Save the daily record',
                'Record any completed sales',
                'Review Cost & Revenue',
                'Review Layer Performance (for egg batches)',
                'Open AI Advisor when you need batch-level insight',
                'Refresh summary screens before making decisions',
              ]),
            ],
          ),

          const SizedBox(height: 12),
          Center(
            child: Text(
              'End of User Guide',
              style: TextStyle(fontSize: 12, color: colors.muted),
            ),
          ),
        ],
      ),
    );
  }

  // ---------- Helpers ----------

  Widget _section(BuildContext context, {required String title, required List<Widget> children}) {
    final colors = context.colors;
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.line),
      ),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
        children: children,
      ),
    );
  }

  Widget _para(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(text, style: const TextStyle(fontSize: 13.5, height: 1.45)),
    );
  }

  Widget _subHeader(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 4),
      child: Text(text, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
    );
  }

  Widget _bullet(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('•  ', style: TextStyle(fontSize: 13.5)),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13.5, height: 1.4))),
        ],
      ),
    );
  }

  Widget _numbered(List<String> items) {
    return Column(
      children: List.generate(items.length, (i) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${i + 1}.  ', style: const TextStyle(fontSize: 13.5)),
              Expanded(child: Text(items[i], style: const TextStyle(fontSize: 13.5, height: 1.4))),
            ],
          ),
        );
      }),
    );
  }

  Widget _important(String text) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7ED),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE9C46A)),
      ),
      child: Text(text, style: const TextStyle(fontSize: 13, height: 1.4)),
    );
  }

  Widget _problem(String title, String solution) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
          Text(solution, style: const TextStyle(fontSize: 13.2, height: 1.35)),
        ],
      ),
    );
  }
}
