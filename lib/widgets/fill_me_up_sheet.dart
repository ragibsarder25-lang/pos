import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/pharmacy_models.dart';
import '../providers/pharmacy_provider.dart';
import '../services/pharmacy_engine.dart';
import '../theme/app_theme.dart';

class FillMeUpSheet extends StatefulWidget {
  const FillMeUpSheet({super.key});

  @override
  State<FillMeUpSheet> createState() => _FillMeUpSheetState();
}

class _FillMeUpSheetState extends State<FillMeUpSheet> {
  final TextEditingController _budgetCtrl = TextEditingController(text: '200');
  final List<String> _selectedMedicineIds = [];
  FillMode _mode = FillMode.balanced;
  UnitType _preferredUnit = UnitType.base;
  String _search = '';

  @override
  void initState() {
    super.initState();
    final provider = context.read<PharmacyProvider>();
    // Pre-select medicines already in POS cart for instant "Fill Me Up"
    for (final item in provider.cart) {
      if (!_selectedMedicineIds.contains(item.medicine.id)) {
        _selectedMedicineIds.add(item.medicine.id);
      }
    }
  }

  @override
  void dispose() {
    _budgetCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PharmacyProvider>();
    final budget = double.tryParse(_budgetCtrl.text) ?? 0;

    final selectedMeds = _selectedMedicineIds
        .map((id) => provider.medicines.firstWhere((m) => m.id == id))
        .toList();

    final stockMap = <String, int>{
      for (final m in selectedMeds) m.id: provider.availableSellableStock(m.id),
    };

    final result = PharmacyEngine.calculateFillMeUp(
      budget: budget,
      selectedMedicines: selectedMeds,
      availableBaseStockByMedicine: stockMap,
      preferredUnit: _preferredUnit,
      mode: _mode,
    );

    final filteredCatalog = provider.medicines.where((m) {
      final stock = provider.availableSellableStock(m.id);
      if (stock <= 0) return false;
      if (_search.isEmpty) return true;
      final q = _search.toLowerCase();
      return m.brandName.toLowerCase().contains(q) || m.genericName.toLowerCase().contains(q);
    }).toList();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.88,
      maxChildSize: 0.96,
      minChildSize: 0.55,
      builder: (context, scrollCtrl) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryEmerald.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.auto_awesome, color: AppTheme.primaryEmerald),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '"Fill Me Up" Budget POS',
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                        ),
                        Text(
                          'Auto-fit doses into customer fixed budget using live FEFO stock',
                          style: TextStyle(fontSize: 12, color: Colors.black54),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _budgetCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Customer Budget (৳)',
                        prefixText: '৳ ',
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: DropdownButtonFormField<FillMode>(
                      initialValue: _mode,
                      decoration: const InputDecoration(labelText: 'Fill Strategy'),
                      items: const [
                        DropdownMenuItem(value: FillMode.balanced, child: Text('Balanced')),
                        DropdownMenuItem(value: FillMode.priority, child: Text('Priority')),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _mode = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: DropdownButtonFormField<UnitType>(
                      initialValue: _preferredUnit,
                      decoration: const InputDecoration(labelText: 'Unit'),
                      items: const [
                        DropdownMenuItem(value: UnitType.base, child: Text('Tab/Pcs')),
                        DropdownMenuItem(value: UnitType.strip, child: Text('Strip')),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _preferredUnit = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                decoration: const InputDecoration(
                  hintText: 'Search & tap medicines to include...',
                  prefixIcon: Icon(Icons.search),
                  isDense: true,
                ),
                onChanged: (v) => setState(() => _search = v),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 115,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  itemCount: filteredCatalog.length,
                  itemBuilder: (context, idx) {
                    final med = filteredCatalog[idx];
                    final selected = _selectedMedicineIds.contains(med.id);
                    final stock = provider.availableSellableStock(med.id);
                    return GestureDetector(
                      onTap: () {
                        setState(() {
                          if (selected) {
                            _selectedMedicineIds.remove(med.id);
                          } else {
                            _selectedMedicineIds.add(med.id);
                          }
                        });
                      },
                      child: Container(
                        width: 155,
                        margin: const EdgeInsets.only(right: 8),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: selected ? AppTheme.primaryEmerald.withValues(alpha: 0.1) : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: selected ? AppTheme.primaryEmerald : Colors.grey.shade300,
                            width: selected ? 1.8 : 1,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    med.brandName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                  ),
                                ),
                                Icon(
                                  selected ? Icons.check_circle : Icons.add_circle_outline,
                                  size: 18,
                                  color: selected ? AppTheme.primaryEmerald : Colors.grey,
                                ),
                              ],
                            ),
                            Text(
                              med.genericName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11, color: Colors.black54),
                            ),
                            Text(
                              '${CurrencyFmt.bdtCompact(med.mrpPerBaseUnit)}/${med.baseUnitName} • Stk $stock',
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.primaryEmerald.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Allocated Total', style: TextStyle(fontSize: 12, color: Colors.black54)),
                        Text(
                          CurrencyFmt.bdt(result.allocatedTotal),
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primaryEmerald,
                          ),
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Text('Change Left', style: TextStyle(fontSize: 12, color: Colors.black54)),
                        Text(
                          CurrencyFmt.bdt(result.remainingChange),
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: result.suggestions.isEmpty
                    ? const Center(
                        child: Text(
                          'Select at least 1 medicine and enter a budget to compute doses.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.black54),
                        ),
                      )
                    : ListView.builder(
                        controller: scrollCtrl,
                        itemCount: result.suggestions.length,
                        itemBuilder: (context, idx) {
                          final s = result.suggestions[idx];
                          return ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: CircleAvatar(
                              backgroundColor: AppTheme.primaryEmerald.withValues(alpha: 0.12),
                              child: Text(
                                '${s.quantity}',
                                style: const TextStyle(
                                  color: AppTheme.primaryEmerald,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            title: Text(s.medicine.brandName, style: const TextStyle(fontWeight: FontWeight.w600)),
                            subtitle: Text(
                              '${s.quantity} ${s.medicine.unitDisplayName(s.unitType)} (${s.baseUnits} ${s.medicine.baseUnitName})',
                            ),
                            trailing: Text(
                              CurrencyFmt.bdt(s.lineTotal),
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          );
                        },
                      ),
              ),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: result.suggestions.isEmpty
                      ? null
                      : () {
                          provider.applyFillMeUpResult(result);
                          Navigator.pop(context);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Added ${result.suggestions.length} item(s) fitting ${CurrencyFmt.bdt(result.allocatedTotal)} into POS cart.',
                              ),
                            ),
                          );
                        },
                  icon: const Icon(Icons.shopping_cart_checkout),
                  label: const Text('Load Into POS Cart'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
