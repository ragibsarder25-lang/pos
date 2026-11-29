import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import '../models/pharmacy_models.dart';
import '../providers/pharmacy_provider.dart';
import '../services/pharmacy_engine.dart';
import '../theme/app_theme.dart';
import '../widgets/barcode_scanner_sheet.dart';

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  String _search = '';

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
              Tab(text: 'Stock & Units'),
              Tab(text: 'Expiry & FEFO'),
              Tab(text: 'Purchase (Free Goods)'),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabCtrl,
            children: [
              _buildStockTab(provider),
              _buildExpiryTab(provider),
              _buildPurchaseTab(provider),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStockTab(PharmacyProvider provider) {
    final meds = provider.medicines.where((m) {
      if (_search.isEmpty) return true;
      final q = _search.toLowerCase();
      return m.brandName.toLowerCase().contains(q) || m.genericName.toLowerCase().contains(q);
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'Search centralized medicine DB...',
                    prefixIcon: Icon(Icons.search),
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => _search = v),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: () => _showAddMedicineDialog(context, provider),
                icon: const Icon(Icons.add),
                label: const Text('New Med'),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: meds.length,
            itemBuilder: (context, idx) {
              final m = meds[idx];
              final stock = provider.availableSellableStock(m.id);
              final isLow = stock <= m.reorderLevelBase;

              return Card(
                child: ListTile(
                  title: Row(
                    children: [
                      Expanded(child: Text(m.brandName, style: const TextStyle(fontWeight: FontWeight.bold))),
                      if (isLow)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppTheme.dangerRed.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            'Low Stock',
                            style: TextStyle(fontSize: 11, color: AppTheme.dangerRed, fontWeight: FontWeight.bold),
                          ),
                        ),
                    ],
                  ),
                  subtitle: Text(
                    '${m.genericName} (${m.strength}) • ${m.manufacturer}\n'
                    'Unit Conv: 1 Box=${m.boxSize}, 1 Strip=${m.stripSize} ${m.baseUnitName}\n'
                    'On Hand: ${PharmacyEngine.formatStockBreakdown(m, stock)}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  isThreeLine: true,
                  trailing: Text(
                    'MRP\n${CurrencyFmt.bdtCompact(m.mrpPerBaseUnit)}',
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primaryEmerald),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildExpiryTab(PharmacyProvider provider) {
    final batches = provider
        .batchesForBranch()
        .where((b) => b.quantityBaseUnits > 0)
        .toList()
      ..sort((a, b) => a.expiryDateTime.compareTo(b.expiryDateTime));

    if (batches.isEmpty) {
      return const Center(child: Text('No batches in active branch.'));
    }

    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: batches.length,
      itemBuilder: (context, idx) {
        final b = batches[idx];
        final med = provider.medicines.firstWhere(
          (m) => m.id == b.medicineId,
          orElse: () => Medicine(
            id: b.medicineId,
            brandName: 'Unknown',
            genericName: '',
            strength: '',
            dosageForm: '',
            manufacturer: '',
            category: '',
            barcode: '',
            defaultPurchaseRateBase: 0,
            mrpPerBaseUnit: b.mrpPerBaseUnit,
            updatedAt: b.receivedAt,
          ),
        );
        final days = b.daysUntilExpiry();
        Color badgeColor = AppTheme.primaryEmerald;
        String badgeText = '${days}d left';
        if (days < 0) {
          badgeColor = AppTheme.dangerRed;
          badgeText = 'EXPIRED';
        } else if (days <= 30) {
          badgeColor = AppTheme.dangerRed;
          badgeText = '${days}d (Urgent)';
        } else if (days <= 90) {
          badgeColor = AppTheme.warningAmber;
          badgeText = '${days}d (Soon)';
        }

        return Card(
          child: ListTile(
            title: Text('${med.brandName} • Batch ${b.batchNumber}', style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(
              'Expiry: ${b.expiryDate} • Qty: ${b.quantityBaseUnits} ${med.baseUnitName}\n'
              'Real Cost: ${CurrencyFmt.bdt(b.realCostPerBaseUnit)}/${med.baseUnitName} (MRP ${CurrencyFmt.bdtCompact(b.mrpPerBaseUnit)})',
              style: const TextStyle(fontSize: 12),
            ),
            isThreeLine: true,
            trailing: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(badgeText, style: TextStyle(color: badgeColor, fontWeight: FontWeight.bold, fontSize: 11)),
                ),
                const SizedBox(height: 4),
                InkWell(
                  onTap: () => _showPurchaseReturnDialog(context, provider, b, med),
                  child: const Text(
                    'Return Batch',
                    style: TextStyle(fontSize: 11, color: AppTheme.infoBlue, decoration: TextDecoration.underline),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildPurchaseTab(PharmacyProvider provider) {
    return _PurchaseForm(provider: provider);
  }

  void _showPurchaseReturnDialog(
    BuildContext context,
    PharmacyProvider provider,
    MedicineBatch batch,
    Medicine med,
  ) {
    final qtyCtrl = TextEditingController(text: '${batch.quantityBaseUnits}');
    final reasonCtrl = TextEditingController(text: 'Near expiry / damaged return to supplier');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Return Batch ${batch.batchNumber}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('${med.brandName} — Available: ${batch.quantityBaseUnits} ${med.baseUnitName}'),
            const SizedBox(height: 10),
            TextField(
              controller: qtyCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: 'Return Qty (${med.baseUnitName})'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: reasonCtrl,
              decoration: const InputDecoration(labelText: 'Reason'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              final qty = int.tryParse(qtyCtrl.text) ?? 0;
              try {
                await provider.processPurchaseReturn(
                  batch: batch,
                  medicine: med,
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
            child: const Text('Confirm Return'),
          ),
        ],
      ),
    );
  }

  void _showAddMedicineDialog(BuildContext context, PharmacyProvider provider) {
    final brandCtrl = TextEditingController();
    final genericCtrl = TextEditingController();
    final strengthCtrl = TextEditingController(text: '500mg');
    final mfgCtrl = TextEditingController(text: 'Square Pharmaceuticals');
    final barcodeCtrl = TextEditingController();
    final baseUnitCtrl = TextEditingController(text: 'Tab');
    final stripCtrl = TextEditingController(text: '10');
    final boxCtrl = TextEditingController(text: '100');
    final mrpCtrl = TextEditingController(text: '5.00');
    final costCtrl = TextEditingController(text: '3.80');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Medicine to Central Catalog'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: brandCtrl, decoration: const InputDecoration(labelText: 'Brand Name *')),
              const SizedBox(height: 8),
              TextField(controller: genericCtrl, decoration: const InputDecoration(labelText: 'Generic Name *')),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: TextField(controller: strengthCtrl, decoration: const InputDecoration(labelText: 'Strength'))),
                  const SizedBox(width: 8),
                  Expanded(child: TextField(controller: baseUnitCtrl, decoration: const InputDecoration(labelText: 'Base Unit'))),
                ],
              ),
              const SizedBox(height: 8),
              TextField(controller: mfgCtrl, decoration: const InputDecoration(labelText: 'Manufacturer')),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(controller: barcodeCtrl, decoration: const InputDecoration(labelText: 'Barcode')),
                  ),
                  IconButton(
                    icon: const Icon(Icons.qr_code_scanner),
                    onPressed: () async {
                      final code = await showModalBottomSheet<String>(
                        context: ctx,
                        isScrollControlled: true,
                        builder: (_) => const BarcodeScannerSheet(),
                      );
                      if (code != null) barcodeCtrl.text = code;
                    },
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: stripCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Tabs/Strip'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: boxCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Tabs/Box'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: costCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Cost/Base (৳)'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: mrpCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'MRP/Base (৳)'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (brandCtrl.text.trim().isEmpty || genericCtrl.text.trim().isEmpty) return;
              final med = Medicine(
                id: 'med_${const Uuid().v4().substring(0, 8)}',
                brandName: brandCtrl.text.trim(),
                genericName: genericCtrl.text.trim(),
                strength: strengthCtrl.text.trim(),
                dosageForm: 'Tablet',
                manufacturer: mfgCtrl.text.trim(),
                category: 'General',
                barcode: barcodeCtrl.text.trim(),
                baseUnitName: baseUnitCtrl.text.trim().isEmpty ? 'Tab' : baseUnitCtrl.text.trim(),
                stripSize: int.tryParse(stripCtrl.text) ?? 10,
                boxSize: int.tryParse(boxCtrl.text) ?? 100,
                defaultPurchaseRateBase: double.tryParse(costCtrl.text) ?? 1.0,
                mrpPerBaseUnit: double.tryParse(mrpCtrl.text) ?? 1.5,
                updatedAt: DateTime.now().toIso8601String(),
              );
              await provider.addMedicine(med);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save Medicine'),
          ),
        ],
      ),
    );
  }
}

class _PurchaseForm extends StatefulWidget {
  final PharmacyProvider provider;
  const _PurchaseForm({required this.provider});

  @override
  State<_PurchaseForm> createState() => _PurchaseFormState();
}

class _PurchaseFormState extends State<_PurchaseForm> {
  String? _medId;
  String? _supplierId;
  UnitType _unitType = UnitType.box;

  final _batchCtrl = TextEditingController(text: 'B-${DateTime.now().millisecondsSinceEpoch.toString().substring(8)}');
  final _expiryCtrl = TextEditingController(
    text: '${DateTime.now().year + 1}-${DateTime.now().month.toString().padLeft(2, '0')}-28',
  );
  final _paidQtyCtrl = TextEditingController(text: '10');
  final _freeQtyCtrl = TextEditingController(text: '2');
  final _rateCtrl = TextEditingController(text: '100');
  final _discountCtrl = TextEditingController(text: '0');
  final _vatCtrl = TextEditingController(text: '0');
  final _paidNowCtrl = TextEditingController(text: '1000');

  @override
  void initState() {
    super.initState();
    if (widget.provider.medicines.isNotEmpty) {
      final first = widget.provider.medicines.first;
      _medId = first.id;
      _rateCtrl.text = (first.defaultPurchaseRateBase * first.multiplierFor(_unitType)).toStringAsFixed(2);
    }
    if (widget.provider.suppliers.isNotEmpty) {
      _supplierId = widget.provider.suppliers.first.id;
    }
  }

  @override
  void dispose() {
    _batchCtrl.dispose();
    _expiryCtrl.dispose();
    _paidQtyCtrl.dispose();
    _freeQtyCtrl.dispose();
    _rateCtrl.dispose();
    _discountCtrl.dispose();
    _vatCtrl.dispose();
    _paidNowCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final meds = widget.provider.medicines;
    if (meds.isEmpty) return const Center(child: Text('Add a medicine first.'));

    final med = meds.firstWhere((m) => m.id == _medId, orElse: () => meds.first);
    final supplier = _supplierId == null
        ? null
        : widget.provider.suppliers.firstWhere((s) => s.id == _supplierId, orElse: () => widget.provider.suppliers.first);

    final paidQty = int.tryParse(_paidQtyCtrl.text) ?? 0;
    final freeQty = int.tryParse(_freeQtyCtrl.text) ?? 0;
    final rate = double.tryParse(_rateCtrl.text) ?? 0;
    final disc = double.tryParse(_discountCtrl.text) ?? 0;
    final vat = double.tryParse(_vatCtrl.text) ?? 0;

    final calc = PharmacyEngine.calculatePurchaseRealCost(
      medicine: med,
      unitType: _unitType,
      paidQty: paidQty,
      freeQty: freeQty,
      ratePerPaidUnit: rate,
      discountAmount: disc,
      vatAmount: vat,
    );

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        const Text(
          'Record Purchase (Real-Cost Accounting with Free Goods)',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          initialValue: med.id,
          decoration: const InputDecoration(labelText: 'Medicine'),
          items: meds.map((m) => DropdownMenuItem(value: m.id, child: Text('${m.brandName} (${m.genericName})'))).toList(),
          onChanged: (id) {
            if (id == null) return;
            final nextMed = meds.firstWhere((m) => m.id == id);
            setState(() {
              _medId = id;
              _rateCtrl.text = (nextMed.defaultPurchaseRateBase * nextMed.multiplierFor(_unitType)).toStringAsFixed(2);
            });
          },
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String?>(
          initialValue: _supplierId,
          decoration: const InputDecoration(labelText: 'Supplier'),
          items: [
            const DropdownMenuItem<String?>(value: null, child: Text('Direct Cash Purchase')),
            ...widget.provider.suppliers.map((s) => DropdownMenuItem<String?>(value: s.id, child: Text(s.name))),
          ],
          onChanged: (v) => setState(() => _supplierId = v),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: TextField(controller: _batchCtrl, decoration: const InputDecoration(labelText: 'Batch No'))),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(controller: _expiryCtrl, decoration: const InputDecoration(labelText: 'Expiry (YYYY-MM-DD)')),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<UnitType>(
                initialValue: _unitType,
                decoration: const InputDecoration(labelText: 'Purchase Unit'),
                items: [
                  DropdownMenuItem(value: UnitType.base, child: Text(med.baseUnitName)),
                  DropdownMenuItem(value: UnitType.strip, child: Text('Strip (${med.stripSize})')),
                  DropdownMenuItem(value: UnitType.box, child: Text('Box (${med.boxSize})')),
                ],
                onChanged: (u) {
                  if (u == null) return;
                  setState(() {
                    _unitType = u;
                    _rateCtrl.text = (med.defaultPurchaseRateBase * med.multiplierFor(u)).toStringAsFixed(2);
                  });
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _rateCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Rate / Paid Unit (৳)'),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _paidQtyCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Paid Qty'),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _freeQtyCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Free / Bonus Qty'),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _discountCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Discount (৳)'),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _vatCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'VAT / Tax (৳)'),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Real-Cost Preview Box
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppTheme.primaryEmerald.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.primaryEmerald.withValues(alpha: 0.3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Real-Cost Accounting Breakdown', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text('Total Stock Received: ${calc.totalReceivedBaseUnits} ${med.baseUnitName} (Paid ${calc.totalPaidBaseUnits} + Free ${calc.totalFreeBaseUnits})'),
              Text('Invoice Net Payable: ${CurrencyFmt.bdt(calc.totalAmountPaidOrPayable)}'),
              Text('Nominal Cost/${med.baseUnitName}: ${CurrencyFmt.bdt(calc.nominalCostPerBaseUnit)}'),
              Text(
                'REAL Cost/${med.baseUnitName}: ${CurrencyFmt.bdt(calc.realCostPerBaseUnit)} (Saves ${CurrencyFmt.bdt(calc.savingsPerBaseUnit)}/${med.baseUnitName})',
                style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primaryEmerald),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _paidNowCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Paid Now to Supplier (৳) — Leave lower for Due'),
        ),
        const SizedBox(height: 12),
        ElevatedButton.icon(
          onPressed: () async {
            if (_batchCtrl.text.trim().isEmpty || paidQty <= 0) return;
            await widget.provider.recordPurchase(
              medicine: med,
              supplier: supplier,
              batchNumber: _batchCtrl.text,
              expiryDate: _expiryCtrl.text,
              unitType: _unitType,
              paidQty: paidQty,
              freeQty: freeQty,
              ratePerUnit: rate,
              discountAmount: disc,
              vatAmount: vat,
              paidNowAmount: double.tryParse(_paidNowCtrl.text) ?? calc.totalAmountPaidOrPayable,
            );
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    'Batch saved! ${calc.totalReceivedBaseUnits} ${med.baseUnitName} @ Real Cost ${CurrencyFmt.bdt(calc.realCostPerBaseUnit)}',
                  ),
                ),
              );
            }
          },
          icon: const Icon(Icons.save_alt),
          label: const Text('Save Purchase & Add Batch'),
        ),
      ],
    );
  }
}
