import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/pharmacy_models.dart';
import '../providers/pharmacy_provider.dart';
import '../theme/app_theme.dart';

class ReportsEmployeesScreen extends StatefulWidget {
  const ReportsEmployeesScreen({super.key});

  @override
  State<ReportsEmployeesScreen> createState() => _ReportsEmployeesScreenState();
}

class _ReportsEmployeesScreenState extends State<ReportsEmployeesScreen> with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  int _windowDays = 30;
  bool _allBranches = false;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PharmacyProvider>();

    return Column(
      children: [
        Material(
          color: Colors.white,
          child: TabBar(
            controller: _tabCtrl,
            labelColor: AppTheme.primaryEmerald,
            indicatorColor: AppTheme.primaryEmerald,
            tabs: const [
              Tab(text: 'Financials & P&L'),
              Tab(text: 'Expenses'),
              Tab(text: 'Employees'),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabCtrl,
            children: [
              _buildFinancialTab(provider),
              _buildExpensesTab(provider),
              _buildEmployeesTab(provider),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFinancialTab(PharmacyProvider provider) {
    final report = provider.buildFinancialReport(
      branchId: _allBranches ? null : provider.activeBranchId,
      lastDays: _windowDays == 0 ? null : _windowDays,
    );

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<int>(
                initialValue: _windowDays,
                decoration: const InputDecoration(labelText: 'Period', isDense: true),
                items: const [
                  DropdownMenuItem(value: 1, child: Text('Today')),
                  DropdownMenuItem(value: 7, child: Text('Last 7 Days')),
                  DropdownMenuItem(value: 30, child: Text('Last 30 Days')),
                  DropdownMenuItem(value: 0, child: Text('All Time')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _windowDays = v);
                },
              ),
            ),
            const SizedBox(width: 8),
            FilterChip(
              selected: _allBranches,
              label: const Text('All Branches'),
              onSelected: (v) => setState(() => _allBranches = v),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Profit & Loss Statement (Real-Cost Accounting)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                const Divider(),
                _finRow('Gross Sales', CurrencyFmt.bdt(report.grossSales)),
                _finRow('Discounts Given', '- ${CurrencyFmt.bdt(report.totalDiscounts)}'),
                _finRow('Sales Returns', '- ${CurrencyFmt.bdt(report.salesReturns)}'),
                _finRow('Net Sales Revenue', CurrencyFmt.bdt(report.netSales), bold: true),
                _finRow('Real-Cost COGS (incl. Free Goods)', '- ${CurrencyFmt.bdt(report.totalCogs)}'),
                const Divider(),
                _finRow(
                  'Gross Profit (${report.grossMarginPercent.toStringAsFixed(1)}%)',
                  CurrencyFmt.bdt(report.grossProfit),
                  bold: true,
                  color: AppTheme.infoBlue,
                ),
                _finRow('Operating Expenses & Salaries', '- ${CurrencyFmt.bdt(report.totalExpenses)}'),
                const Divider(),
                _finRow(
                  'Net Profit',
                  CurrencyFmt.bdt(report.netProfit),
                  bold: true,
                  color: report.netProfit >= 0 ? AppTheme.primaryEmerald : AppTheme.dangerRed,
                ),
              ],
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Cash Flow & Balance Summary', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                const Divider(),
                _finRow('POS Cash/Mobile Collected', CurrencyFmt.bdt(report.cashCollected)),
                _finRow('Customer Due Collected', CurrencyFmt.bdt(report.dueCollected)),
                _finRow('New Customer Due Created', CurrencyFmt.bdt(report.dueCreated)),
                _finRow('Payments to Suppliers', CurrencyFmt.bdt(report.supplierPayments)),
                const Divider(),
                _finRow('Stock Value (Real Cost)', CurrencyFmt.bdt(report.inventoryValueRealCost), bold: true),
                _finRow('Stock Value (Retail MRP)', CurrencyFmt.bdt(report.inventoryValueMrp), bold: true),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _finRow(String label, String val, {bool bold = false, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
          Text(val, style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.w600, color: color)),
        ],
      ),
    );
  }

  Widget _buildExpensesTab(PharmacyProvider provider) {
    final branchExpenses = provider.expenses.where((e) => e.branchId == provider.activeBranchId).toList();
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddExpenseDialog(context, provider),
        icon: const Icon(Icons.add),
        label: const Text('Add Expense'),
      ),
      body: branchExpenses.isEmpty
          ? const Center(child: Text('No expenses recorded in this branch.'))
          : ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: branchExpenses.length,
              itemBuilder: (context, idx) {
                final e = branchExpenses[idx];
                return Card(
                  child: ListTile(
                    leading: const CircleAvatar(child: Icon(Icons.receipt_long)),
                    title: Text(e.title, style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('${e.category} • ${e.spentAt.substring(0, 10)}'),
                    trailing: Text(
                      CurrencyFmt.bdt(e.amount),
                      style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.dangerRed),
                    ),
                  ),
                );
              },
            ),
    );
  }

  Widget _buildEmployeesTab(PharmacyProvider provider) {
    final branchEmps = provider.employees.where((e) => e.branchId == provider.activeBranchId).toList();
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddEmployeeDialog(context, provider),
        icon: const Icon(Icons.person_add),
        label: const Text('Add Staff'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          ...branchEmps.map((emp) => Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: AppTheme.primaryEmerald.withValues(alpha: 0.12),
                            child: Text(emp.name[0], style: const TextStyle(color: AppTheme.primaryEmerald)),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(emp.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                                Text('${emp.role} • ${emp.phone}', style: const TextStyle(fontSize: 12, color: Colors.black54)),
                              ],
                            ),
                          ),
                          Text(
                            '${CurrencyFmt.bdtCompact(emp.monthlySalary)}/mo',
                            style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primaryEmerald),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          OutlinedButton.icon(
                            onPressed: () async {
                              await provider.markAttendance(emp, 'Present');
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('Marked Present: ${emp.name}')),
                                );
                              }
                            },
                            icon: const Icon(Icons.how_to_reg, size: 16),
                            label: const Text('Check In'),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            onPressed: () async {
                              await provider.payEmployeeSalary(emp);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('Recorded salary expense for ${emp.name}')),
                                );
                              }
                            },
                            icon: const Icon(Icons.payments, size: 16),
                            label: const Text('Pay Salary'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              )),
          if (provider.attendanceLogs.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Text('Recent Attendance Logs', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            ...provider.attendanceLogs.take(10).map((log) => ListTile(
                  dense: true,
                  leading: const Icon(Icons.access_time, size: 18),
                  title: Text('${log.employeeName} — ${log.status}'),
                  trailing: Text('${log.shiftDate} ${log.checkInTime}'),
                )),
          ],
        ],
      ),
    );
  }

  void _showAddExpenseDialog(BuildContext context, PharmacyProvider provider) {
    final titleCtrl = TextEditingController();
    final amtCtrl = TextEditingController();
    String category = 'Utilities';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Record Operating Expense'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: category,
              decoration: const InputDecoration(labelText: 'Category'),
              items: const [
                DropdownMenuItem(value: 'Rent', child: Text('Shop Rent')),
                DropdownMenuItem(value: 'Utilities', child: Text('Electricity / Internet')),
                DropdownMenuItem(value: 'Staff Salary', child: Text('Staff Salary')),
                DropdownMenuItem(value: 'Logistics', child: Text('Transport / Misc')),
              ],
              onChanged: (v) => category = v ?? 'Utilities',
            ),
            const SizedBox(height: 8),
            TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Description *')),
            const SizedBox(height: 8),
            TextField(
              controller: amtCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Amount (৳) *'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              final amt = double.tryParse(amtCtrl.text) ?? 0;
              if (titleCtrl.text.trim().isEmpty || amt <= 0) return;
              await provider.addExpense(category: category, title: titleCtrl.text, amount: amt);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _showAddEmployeeDialog(BuildContext context, PharmacyProvider provider) {
    final nameCtrl = TextEditingController();
    final roleCtrl = TextEditingController(text: 'Salesman');
    final phoneCtrl = TextEditingController();
    final salCtrl = TextEditingController(text: '16000');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Employee'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Full Name *')),
            const SizedBox(height: 8),
            TextField(controller: roleCtrl, decoration: const InputDecoration(labelText: 'Role (e.g. Pharmacist)')),
            const SizedBox(height: 8),
            TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'Phone')),
            const SizedBox(height: 8),
            TextField(
              controller: salCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Monthly Salary (৳)'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (nameCtrl.text.trim().isEmpty) return;
              await provider.addEmployee(
                name: nameCtrl.text,
                role: roleCtrl.text,
                phone: phoneCtrl.text,
                monthlySalary: double.tryParse(salCtrl.text) ?? 0,
              );
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save Staff'),
          ),
        ],
      ),
    );
  }
}
