import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/pharmacy_models.dart';
import '../providers/pharmacy_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/barcode_scanner_sheet.dart';
import '../widgets/fill_me_up_sheet.dart';

class PosScreen extends StatefulWidget {
  const PosScreen({super.key});

  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _scanBarcode(PharmacyProvider provider) async {
    final code = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const BarcodeScannerSheet(),
    );
    if (code == null || !mounted) return;

    final med = provider.findMedicineByBarcode(code);
    if (med == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No medicine found with barcode: $code')),
      );
      return;
    }
    try {
      provider.addToCart(med, unitType: UnitType.base, quantity: 1);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Added ${med.brandName} via barcode')),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  void _openCheckoutSheet(PharmacyProvider provider) {
    final discountCtrl = TextEditingController(text: provider.cartDiscount.toStringAsFixed(0));
    final paidCtrl = TextEditingController(text: provider.cartNetTotal.toStringAsFixed(2));
    String selectedMethod = provider.paymentMethod;
    Customer? customer = provider.selectedCustomer;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final discount = double.tryParse(discountCtrl.text) ?? 0;
          final netTotal = (provider.cartSubtotal - discount).clamp(0.0, double.infinity).toDouble();
          final paid = double.tryParse(paidCtrl.text) ?? 0;
          final due = (netTotal - paid).clamp(0.0, double.infinity).toDouble();

          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
              left: 16,
              right: 16,
              top: 16,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Complete POS Sale (FEFO)', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String?>(
                    initialValue: customer?.id,
                    decoration: const InputDecoration(labelText: 'Customer Account (Required for Due)'),
                    items: [
                      const DropdownMenuItem<String?>(value: null, child: Text('Walk-in Customer (Cash)')),
                      ...provider.customers.map(
                        (c) => DropdownMenuItem<String?>(
                          value: c.id,
                          child: Text('${c.name} (${c.phone}) • Due: ${CurrencyFmt.bdtCompact(c.dueBalance)}'),
                        ),
                      ),
                    ],
                    onChanged: (id) {
                      setModalState(() {
                        customer = id == null ? null : provider.customers.firstWhere((c) => c.id == id);
                      });
                    },
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: discountCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'Bill Discount (৳)'),
                          onChanged: (_) {
                            final d = double.tryParse(discountCtrl.text) ?? 0;
                            final nextNet = (provider.cartSubtotal - d).clamp(0.0, double.infinity).toDouble();
                            paidCtrl.text = nextNet.toStringAsFixed(2);
                            setModalState(() {});
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: selectedMethod,
                          decoration: const InputDecoration(labelText: 'Payment Method'),
                          items: const [
                            DropdownMenuItem(value: 'Cash', child: Text('Cash')),
                            DropdownMenuItem(value: 'bKash', child: Text('bKash')),
                            DropdownMenuItem(value: 'Nagad', child: Text('Nagad')),
                            DropdownMenuItem(value: 'Card', child: Text('Card')),
                          ],
                          onChanged: (v) {
                            if (v != null) setModalState(() => selectedMethod = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: paidCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Paid Now (৳) — Edit for Partial Payment',
                      prefixIcon: Icon(Icons.payments),
                    ),
                    onChanged: (_) => setModalState(() {}),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.bgSurface,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: [
                        _row('Subtotal', CurrencyFmt.bdt(provider.cartSubtotal)),
                        _row('Discount', '- ${CurrencyFmt.bdt(discount)}'),
                        _row('Net Payable', CurrencyFmt.bdt(netTotal), bold: true),
                        _row(
                          'Due / Remaining',
                          CurrencyFmt.bdt(due),
                          color: due > 0 ? AppTheme.dangerRed : AppTheme.primaryEmerald,
                          bold: true,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        provider.cartDiscount = discount;
                        provider.selectedCustomer = customer;
                        provider.paymentMethod = selectedMethod;
                        try {
                          final sale = await provider.completeSale(paidAmount: paid);
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Saved ${sale.invoiceNo} • Net ${CurrencyFmt.bdt(sale.netTotal)} • COGS ${CurrencyFmt.bdt(sale.totalCogs)}',
                                ),
                              ),
                            );
                          }
                        } catch (e) {
                          if (ctx.mounted) {
                            ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(e.toString())));
                          }
                        }
                      },
                      icon: const Icon(Icons.check_circle),
                      label: Text('Confirm Sale • ${CurrencyFmt.bdt(netTotal)}'),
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

  Widget _row(String k, String v, {bool bold = false, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k, style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
          Text(v, style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.w600, color: color)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PharmacyProvider>();

    final filteredMeds = provider.medicines.where((m) {
      if (_query.isEmpty) return true;
      final q = _query.toLowerCase();
      return m.brandName.toLowerCase().contains(q) ||
          m.genericName.toLowerCase().contains(q) ||
          m.barcode.contains(q);
    }).toList();

    return Column(
      children: [
        // Top Search + Barcode + Fill Me Up
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchCtrl,
                      decoration: InputDecoration(
                        hintText: 'Search brand, generic or barcode...',
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: _query.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  setState(() => _query = '');
                                },
                              )
                            : null,
                        isDense: true,
                      ),
                      onChanged: (v) => setState(() => _query = v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: () => _scanBarcode(provider),
                    style: IconButton.styleFrom(backgroundColor: AppTheme.primaryEmerald),
                    icon: const Icon(Icons.qr_code_scanner, color: Colors.white),
                    tooltip: 'Scan Barcode',
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => showModalBottomSheet(
                        context: context,
                        isScrollControlled: true,
                        builder: (_) => const FillMeUpSheet(),
                      ),
                      icon: const Icon(Icons.auto_awesome, color: AppTheme.primaryEmerald),
                      label: const Text('"Fill Me Up" Budget Mode'),
                    ),
                  ),
                  if (provider.cart.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    TextButton.icon(
                      onPressed: provider.clearCart,
                      icon: const Icon(Icons.delete_sweep, color: AppTheme.dangerRed),
                      label: const Text('Clear', style: TextStyle(color: AppTheme.dangerRed)),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),

        // Catalog + Cart Split
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              if (provider.cart.isNotEmpty) ...[
                const Text('Active Cart (FEFO Auto-Batch)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                const SizedBox(height: 4),
                ...provider.cart.asMap().entries.map((entry) {
                  final idx = entry.key;
                  final item = entry.value;
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(item.medicine.brandName, style: const TextStyle(fontWeight: FontWeight.bold)),
                                    Text(
                                      '${CurrencyFmt.bdt(item.unitPrice)} / ${item.medicine.unitDisplayName(item.unitType)} • ${item.totalBaseUnits} ${item.medicine.baseUnitName}',
                                      style: const TextStyle(fontSize: 12, color: Colors.black54),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                CurrencyFmt.bdt(item.netTotal),
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              SegmentedButton<UnitType>(
                                showSelectedIcon: false,
                                style: const ButtonStyle(visualDensity: VisualDensity.compact),
                                segments: [
                                  ButtonSegment(value: UnitType.base, label: Text(item.medicine.baseUnitName)),
                                  if (item.medicine.stripSize > 1)
                                    const ButtonSegment(value: UnitType.strip, label: Text('Strip')),
                                  if (item.medicine.boxSize > item.medicine.stripSize)
                                    const ButtonSegment(value: UnitType.box, label: Text('Box')),
                                ],
                                selected: {item.unitType},
                                onSelectionChanged: (set) {
                                  try {
                                    provider.updateCartItem(idx, unitType: set.first);
                                  } catch (e) {
                                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
                                  }
                                },
                              ),
                              const Spacer(),
                              IconButton(
                                icon: const Icon(Icons.remove_circle_outline),
                                onPressed: () => provider.updateCartItem(idx, quantity: item.quantity - 1),
                              ),
                              Text('${item.quantity}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                              IconButton(
                                icon: const Icon(Icons.add_circle_outline, color: AppTheme.primaryEmerald),
                                onPressed: () {
                                  try {
                                    provider.updateCartItem(idx, quantity: item.quantity + 1);
                                  } catch (e) {
                                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
                                  }
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 10),
              ],

              const Text('Medicine Catalog', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              const SizedBox(height: 4),
              ...filteredMeds.map((med) {
                final stock = provider.availableSellableStock(med.id);
                final batches = provider.batchesForMedicine(med.id).where((b) => !b.isExpired()).toList();
                final nextExp = batches.isNotEmpty ? batches.first.expiryDate : 'No Stock';

                return Card(
                  child: ListTile(
                    title: Text(med.brandName, style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text(
                      '${med.genericName} • ${med.manufacturer}\n'
                      'Stock: $stock ${med.baseUnitName} • Next Exp: $nextExp',
                      style: const TextStyle(fontSize: 12),
                    ),
                    isThreeLine: true,
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '${CurrencyFmt.bdtCompact(med.mrpPerBaseUnit)}/${med.baseUnitName}',
                          style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primaryEmerald),
                        ),
                        const SizedBox(height: 4),
                        SizedBox(
                          height: 28,
                          child: ElevatedButton(
                            onPressed: stock <= 0
                                ? null
                                : () {
                                    try {
                                      provider.addToCart(med);
                                    } catch (e) {
                                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
                                    }
                                  },
                            style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10)),
                            child: const Text('Add', style: TextStyle(fontSize: 12)),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ],
          ),
        ),

        // Bottom Checkout Bar
        if (provider.cart.isNotEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 8, offset: const Offset(0, -2))],
            ),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('${provider.cart.length} item(s) in cart', style: const TextStyle(fontSize: 12, color: Colors.black54)),
                        Text(
                          CurrencyFmt.bdt(provider.cartSubtotal),
                          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: AppTheme.primaryEmerald),
                        ),
                      ],
                    ),
                  ),
                  ElevatedButton.icon(
                    onPressed: () => _openCheckoutSheet(provider),
                    icon: const Icon(Icons.payments),
                    label: const Text('Checkout'),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
