import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/pharmacy_models.dart';
import '../providers/pharmacy_provider.dart';
import '../theme/app_theme.dart';

class OwnerDashboardScreen extends StatelessWidget {
  final VoidCallback onOpenPos;
  final VoidCallback onOpenInventory;

  const OwnerDashboardScreen({
    super.key,
    required this.onOpenPos,
    required this.onOpenInventory,
  });

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PharmacyProvider>();
    final todayBranchReport = provider.buildFinancialReport(branchId: provider.activeBranchId, lastDays: 1);
    final monthAllReport = provider.buildFinancialReport(lastDays: 30);
    final sub = provider.subscriptionSummary;

    final totalCustomerDue = provider.customers.fold<double>(0, (s, c) => s + c.dueBalance);
    final totalSupplierDue = provider.suppliers.fold<double>(0, (s, e) => s + e.dueBalance);
    final expiringCount = provider.expiringSoonCount(days: 90, branchId: provider.activeBranchId);
    final lowStock = provider.lowStockCount(branchId: provider.activeBranchId);

    return RefreshIndicator(
      onRefresh: provider.refreshAll,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          // Offline/Sync Status Card
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: provider.isOnline ? const Color(0xFFECFDF5) : const Color(0xFFFFFBEB),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: provider.isOnline ? AppTheme.primaryEmerald.withValues(alpha: 0.4) : AppTheme.warningAmber,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  provider.isOnline ? Icons.cloud_done : Icons.cloud_off,
                  color: provider.isOnline ? AppTheme.primaryEmerald : AppTheme.warningAmber,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        provider.isOnline ? 'Online • SQLite + Cloud Sync Ready' : 'Offline Mode • Local SQLite Active',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                      Text(
                        '${provider.pendingSyncCount} pending change(s) in offline queue',
                        style: const TextStyle(fontSize: 12, color: Colors.black54),
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: provider.isSyncing
                      ? null
                      : () async {
                          final res = await provider.runSync();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res.message)));
                          }
                        },
                  icon: provider.isSyncing
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.sync, size: 18),
                  label: const Text('Sync'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Quick Actions
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: onOpenPos,
                  icon: const Icon(Icons.point_of_sale),
                  label: const Text('Open POS Counter'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onOpenInventory,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.inventory_2),
                  label: const Text('Stock & Purchase'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          Text(
            'Today — ${provider.activeBranch.name}',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 6),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            childAspectRatio: 1.65,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
            children: [
              _kpiCard(
                'Today Net Sales',
                CurrencyFmt.bdt(todayBranchReport.netSales),
                'Cash: ${CurrencyFmt.bdtCompact(todayBranchReport.cashCollected)}',
                AppTheme.primaryEmerald,
                Icons.payments,
              ),
              _kpiCard(
                'Today Gross Profit',
                CurrencyFmt.bdt(todayBranchReport.grossProfit),
                'Margin: ${todayBranchReport.grossMarginPercent.toStringAsFixed(1)}%',
                AppTheme.infoBlue,
                Icons.trending_up,
              ),
              _kpiCard(
                'Customer Receivable',
                CurrencyFmt.bdt(totalCustomerDue),
                'Supplier Due: ${CurrencyFmt.bdtCompact(totalSupplierDue)}',
                AppTheme.warningAmber,
                Icons.account_balance_wallet,
              ),
              _kpiCard(
                'Stock & Expiry Alerts',
                '$expiringCount Expiring (90d)',
                '$lowStock item(s) low stock',
                expiringCount > 0 ? AppTheme.dangerRed : AppTheme.accentTeal,
                Icons.warning_amber_rounded,
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Multi-branch Owner Overview
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Owner 30-Day Consolidated (All Branches)',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                      Chip(
                        label: Text('${provider.branches.where((b) => b.isActive).length} Active'),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _metricRow('Net Sales', CurrencyFmt.bdt(monthAllReport.netSales)),
                  _metricRow('Real-Cost COGS (incl. Free Goods)', CurrencyFmt.bdt(monthAllReport.totalCogs)),
                  _metricRow('Operating Expenses', CurrencyFmt.bdt(monthAllReport.totalExpenses)),
                  const Divider(),
                  _metricRow(
                    'Net Profit (30d)',
                    CurrencyFmt.bdt(monthAllReport.netProfit),
                    bold: true,
                    color: monthAllReport.netProfit >= 0 ? AppTheme.primaryEmerald : AppTheme.dangerRed,
                  ),
                  _metricRow('Stock Valuation (Real Cost)', CurrencyFmt.bdt(monthAllReport.inventoryValueRealCost)),
                  _metricRow('Stock Valuation (MRP)', CurrencyFmt.bdt(monthAllReport.inventoryValueMrp)),
                  const SizedBox(height: 10),
                  const Text('Branch Breakdown (30d)', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                  const SizedBox(height: 6),
                  ...provider.branches.map((br) {
                    final r = provider.buildFinancialReport(branchId: br.id, lastDays: 30);
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        Icons.storefront,
                        color: br.isActive ? AppTheme.primaryEmerald : Colors.grey,
                      ),
                      title: Text(br.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text('Stock Cost: ${CurrencyFmt.bdtCompact(r.inventoryValueRealCost)}'),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(CurrencyFmt.bdt(r.netSales), style: const TextStyle(fontWeight: FontWeight.bold)),
                          Text(
                            'Profit ${CurrencyFmt.bdtCompact(r.netProfit)}',
                            style: const TextStyle(fontSize: 11, color: Colors.black54),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),

          // Subscription & Branch Pricing Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.workspace_premium, color: AppTheme.primaryEmerald),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'PharmaCare BD Subscription Plan',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                      ),
                      Text(
                        '${CurrencyFmt.bdtCompact(sub.totalMonthlyFee)}/mo',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 17,
                          color: AppTheme.primaryEmerald,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '1st Branch: ৳300/month • Each Extra Branch: +৳100/month\n'
                    'Active Branches: ${sub.activeBranches} (Base ৳${sub.baseBranchFee.toInt()} + ${sub.extraBranches} extra × ৳100)',
                    style: const TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _showAddBranchDialog(context, provider),
                          icon: const Icon(Icons.add_business),
                          label: const Text('Add Branch (+৳100/mo)'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: () => _showSyncSettingsDialog(context, provider),
                        icon: const Icon(Icons.settings_ethernet),
                        label: const Text('Sync URL'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: provider.branches.map((br) {
                      return FilterChip(
                        selected: br.isActive,
                        label: Text('${br.name} (${br.isActive ? 'Active' : 'Paused'})'),
                        onSelected: (_) async {
                          try {
                            await provider.toggleBranchActive(br);
                          } catch (e) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
                            }
                          }
                        },
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _kpiCard(String title, String value, String sub, Color color, IconData icon) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(icon, size: 17, color: color),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: Colors.black54, fontWeight: FontWeight.w500),
                  ),
                ),
              ],
            ),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color),
            ),
            Text(
              sub,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: Colors.black54),
            ),
          ],
        ),
      ),
    );
  }

  Widget _metricRow(String label, String value, {bool bold = false, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
          Text(
            value,
            style: TextStyle(
              fontWeight: bold ? FontWeight.bold : FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  void _showAddBranchDialog(BuildContext context, PharmacyProvider provider) {
    final nameCtrl = TextEditingController();
    final addrCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add New Pharmacy Branch'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Extra branch adds ৳100/month to your subscription.',
              style: TextStyle(fontSize: 12, color: Colors.black54),
            ),
            const SizedBox(height: 10),
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Branch Name')),
            const SizedBox(height: 8),
            TextField(controller: addrCtrl, decoration: const InputDecoration(labelText: 'Address')),
            const SizedBox(height: 8),
            TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'Phone')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (nameCtrl.text.trim().isEmpty) return;
              await provider.addBranch(nameCtrl.text, addrCtrl.text, phoneCtrl.text);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Create Branch'),
          ),
        ],
      ),
    );
  }

  void _showSyncSettingsDialog(BuildContext context, PharmacyProvider provider) {
    final ctrl = TextEditingController(text: provider.syncService.syncEndpoint);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cloud Sync API Endpoint'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Leave blank for offline-first + local cloud simulation, or enter your REST POST endpoint to push queued changes.',
              style: TextStyle(fontSize: 12, color: Colors.black54),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: ctrl,
              decoration: const InputDecoration(
                labelText: 'Sync Endpoint URL',
                hintText: 'https://api.yourpharmacy.com/sync',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              await provider.syncService.setSyncEndpoint(ctrl.text);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}
