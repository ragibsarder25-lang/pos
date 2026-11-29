import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/pharmacy_models.dart';
import '../providers/pharmacy_provider.dart';
import '../theme/app_theme.dart';

class AccountsScreen extends StatefulWidget {
  const AccountsScreen({super.key});

  @override
  State<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends State<AccountsScreen> with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;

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
              Tab(text: 'Customers'),
              Tab(text: 'Suppliers'),
              Tab(text: 'Invoices & Returns'),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabCtrl,
            children: [
              _buildCustomersTab(provider),
              _buildSuppliersTab(provider),
              _buildSalesReturnsTab(provider),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCustomersTab(PharmacyProvider provider) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddCustomerDialog(context, provider),
        icon: const Icon(Icons.person_add),
        label: const Text('Add Customer'),
      ),
      body: ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: provider.customers.length,
        itemBuilder: (context, idx) {
          final c = provider.customers[idx];
          return Card(
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: AppTheme.primaryEmerald.withValues(alpha: 0.12),
                child: Text(c.name[0].toUpperCase(), style: const TextStyle(color: AppTheme.primaryEmerald)),
              ),
              title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('${c.phone} • ${c.address}'),
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    CurrencyFmt.bdt(c.dueBalance),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: c.dueBalance > 0 ? AppTheme.dangerRed : AppTheme.primaryEmerald,
                    ),
                  ),
                  if (c.dueBalance > 0)
                    InkWell(
                      onTap: () => _showCollectionDialog(context, provider, c),
                      child: const Text(
                        'Collect Due',
                        style: TextStyle(fontSize: 12, color: AppTheme.infoBlue, fontWeight: FontWeight.w600),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSuppliersTab(PharmacyProvider provider) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddSupplierDialog(context, provider),
        icon: const Icon(Icons.local_shipping),
        label: const Text('Add Supplier'),
      ),
      body: ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: provider.suppliers.length,
        itemBuilder: (context, idx) {
          final s = provider.suppliers[idx];
          return Card(
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: AppTheme.warningAmber.withValues(alpha: 0.14),
                child: const Icon(Icons.business, color: AppTheme.warningAmber),
              ),
              title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('${s.contactPerson} • ${s.phone}'),
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    CurrencyFmt.bdt(s.dueBalance),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: s.dueBalance > 0 ? AppTheme.warningAmber : AppTheme.primaryEmerald,
                    ),
                  ),
                  if (s.dueBalance > 0)
                    InkWell(
                      onTap: () => _showSupplierPayDialog(context, provider, s),
                      child: const Text(
                        'Pay Due',
                        style: TextStyle(fontSize: 12, color: AppTheme.infoBlue, fontWeight: FontWeight.w600),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSalesReturnsTab(PharmacyProvider provider) {
    final branchSales = provider.sales.where((s) => s.branchId == provider.activeBranchId).toList();
    if (branchSales.isEmpty) {
      return const Center(child: Text('No sales invoices recorded in this branch yet.'));
    }

    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: branchSales.length,
      itemBuilder: (context, idx) {
        final s = branchSales[idx];
        return Card(
          child: ListTile(
            title: Text('${s.invoiceNo} • ${s.customerName}', style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(
              'Net: ${CurrencyFmt.bdt(s.netTotal)} | Paid: ${CurrencyFmt.bdt(s.paidAmount)} | Due: ${CurrencyFmt.bdt(s.dueAmount)}\n'
              'Profit: ${CurrencyFmt.bdt(s.grossProfit)} (${s.paymentMethod})',
              style: const TextStyle(fontSize: 12),
            ),
            isThreeLine: true,
            trailing: OutlinedButton(
              onPressed: () => _showSaleReturnDialog(context, provider, s),
              child: const Text('Return'),
            ),
          ),
        );
      },
    );
  }

  void _showAddCustomerDialog(BuildContext context, PharmacyProvider provider) {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final addrCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Customer'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Full Name *')),
            const SizedBox(height: 8),
            TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'Phone')),
            const SizedBox(height: 8),
            TextField(controller: addrCtrl, decoration: const InputDecoration(labelText: 'Address')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (nameCtrl.text.trim().isEmpty) return;
              await provider.addCustomer(nameCtrl.text, phoneCtrl.text, addrCtrl.text);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _showAddSupplierDialog(BuildContext context, PharmacyProvider provider) {
    final nameCtrl = TextEditingController();
    final contactCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Supplier / Depot'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Company / Depot Name *')),
            const SizedBox(height: 8),
            TextField(controller: contactCtrl, decoration: const InputDecoration(labelText: 'Contact Person')),
            const SizedBox(height: 8),
            TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'Phone')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (nameCtrl.text.trim().isEmpty) return;
              await provider.addSupplier(nameCtrl.text, contactCtrl.text, phoneCtrl.text);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _showCollectionDialog(BuildContext context, PharmacyProvider provider, Customer c) {
    final amtCtrl = TextEditingController(text: c.dueBalance.toStringAsFixed(0));
    final noteCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Collect Due — ${c.name}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Current Due: ${CurrencyFmt.bdt(c.dueBalance)}'),
            const SizedBox(height: 8),
            TextField(
              controller: amtCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Amount Collected (৳)'),
            ),
            const SizedBox(height: 8),
            TextField(controller: noteCtrl, decoration: const InputDecoration(labelText: 'Note (Optional)')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              final amt = double.tryParse(amtCtrl.text) ?? 0;
              await provider.collectCustomerDue(c, amt, noteCtrl.text);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Record Payment'),
          ),
        ],
      ),
    );
  }

  void _showSupplierPayDialog(BuildContext context, PharmacyProvider provider, Supplier s) {
    final amtCtrl = TextEditingController(text: s.dueBalance.toStringAsFixed(0));
    final noteCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Pay Supplier — ${s.name}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Current Payable: ${CurrencyFmt.bdt(s.dueBalance)}'),
            const SizedBox(height: 8),
            TextField(
              controller: amtCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Amount Paid (৳)'),
            ),
            const SizedBox(height: 8),
            TextField(controller: noteCtrl, decoration: const InputDecoration(labelText: 'Note (Optional)')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              final amt = double.tryParse(amtCtrl.text) ?? 0;
              await provider.paySupplierDue(s, amt, noteCtrl.text);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Record Payment'),
          ),
        ],
      ),
    );
  }

  Future<void> _showSaleReturnDialog(BuildContext context, PharmacyProvider provider, Sale sale) async {
    final items = await provider.getSaleItems(sale.id);
    if (!context.mounted) return;
    if (items.isEmpty) return;

    SaleItem selected = items.firstWhere((i) => i.returnableUnits > 0, orElse: () => items.first);
    final qtyCtrl = TextEditingController(text: '${selected.returnableUnits}');
    final reasonCtrl = TextEditingController(text: 'Customer return');

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Return Items (${sale.invoiceNo})'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: selected.id,
                decoration: const InputDecoration(labelText: 'Sold Batch Item'),
                items: items
                    .map(
                      (i) => DropdownMenuItem(
                        value: i.id,
                        child: Text('${i.medicineName} (${i.batchNumber}) • Left: ${i.returnableUnits}'),
                      ),
                    )
                    .toList(),
                onChanged: (id) {
                  if (id == null) return;
                  setDialogState(() {
                    selected = items.firstWhere((i) => i.id == id);
                    qtyCtrl.text = '${selected.returnableUnits}';
                  });
                },
              ),
              const SizedBox(height: 8),
              TextField(
                controller: qtyCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Return Base Units (Tab/Cap)'),
              ),
              const SizedBox(height: 8),
              TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason')),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: selected.returnableUnits <= 0
                  ? null
                  : () async {
                      final qty = int.tryParse(qtyCtrl.text) ?? 0;
                      try {
                        await provider.processSaleReturn(
                          sale: sale,
                          item: selected,
                          returnBaseUnits: qty,
                          reason: reasonCtrl.text,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                      } catch (e) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(e.toString())));
                        }
                      }
                    },
              child: const Text('Process Return'),
            ),
          ],
        ),
      ),
    );
  }
}
