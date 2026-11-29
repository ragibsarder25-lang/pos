import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacare_bd/models/pharmacy_models.dart';
import 'package:pharmacare_bd/services/pharmacy_engine.dart';

void main() {
  final napa = Medicine(
    id: 'med_napa',
    brandName: 'Napa 500mg',
    genericName: 'Paracetamol',
    strength: '500mg',
    dosageForm: 'Tablet',
    manufacturer: 'Beximco',
    category: 'Analgesic',
    barcode: '8901000001011',
    baseUnitName: 'Tab',
    stripSize: 10,
    boxSize: 100,
    defaultPurchaseRateBase: 0.90,
    mrpPerBaseUnit: 1.20,
    updatedAt: '2026-01-01T00:00:00Z',
  );

  final seclo = Medicine(
    id: 'med_seclo',
    brandName: 'Seclo 20mg',
    genericName: 'Omeprazole',
    strength: '20mg',
    dosageForm: 'Capsule',
    manufacturer: 'Square',
    category: 'PPI',
    barcode: '8901000001035',
    baseUnitName: 'Cap',
    stripSize: 10,
    boxSize: 100,
    defaultPurchaseRateBase: 4.80,
    mrpPerBaseUnit: 6.00,
    updatedAt: '2026-01-01T00:00:00Z',
  );

  test('Real-cost purchase accounting divides net invoice across paid + free goods', () {
    // Buy 10 boxes @ 105 BDT + 2 boxes FREE, discount 50 BDT => Net 1000 BDT for 1200 Tabs => 0.8333 BDT/tab
    final res = PharmacyEngine.calculatePurchaseRealCost(
      medicine: napa,
      unitType: UnitType.box,
      paidQty: 10,
      freeQty: 2,
      ratePerPaidUnit: 105.0,
      discountAmount: 50.0,
      vatAmount: 0.0,
    );

    expect(res.totalPaidBaseUnits, 1000);
    expect(res.totalFreeBaseUnits, 200);
    expect(res.totalReceivedBaseUnits, 1200);
    expect(res.totalAmountPaidOrPayable, closeTo(1000.0, 0.001));
    expect(res.realCostPerBaseUnit, closeTo(1000.0 / 1200.0, 0.0001));
  });

  test('FEFO skips expired batches and picks earliest non-expired batch first', () {
    final now = DateTime(2026, 11, 29);
    final batches = [
      MedicineBatch(
        id: 'b_expired',
        branchId: 'br_1',
        medicineId: 'med_napa',
        batchNumber: 'EXP-01',
        expiryDate: '2026-11-01',
        quantityBaseUnits: 50,
        realCostPerBaseUnit: 0.80,
        mrpPerBaseUnit: 1.20,
        receivedAt: '2026-01-01',
      ),
      MedicineBatch(
        id: 'b_later',
        branchId: 'br_1',
        medicineId: 'med_napa',
        batchNumber: 'LAT-02',
        expiryDate: '2027-06-01',
        quantityBaseUnits: 100,
        realCostPerBaseUnit: 0.90,
        mrpPerBaseUnit: 1.20,
        receivedAt: '2026-01-01',
      ),
      MedicineBatch(
        id: 'b_soon',
        branchId: 'br_1',
        medicineId: 'med_napa',
        batchNumber: 'SOON-03',
        expiryDate: '2027-01-15',
        quantityBaseUnits: 30,
        realCostPerBaseUnit: 0.85,
        mrpPerBaseUnit: 1.20,
        receivedAt: '2026-01-01',
      ),
    ];

    final allocations = PharmacyEngine.allocateFefo(
      batches: batches,
      requiredBaseUnits: 45,
      now: now,
    );

    expect(allocations.length, 2);
    expect(allocations[0].batch.batchNumber, 'SOON-03');
    expect(allocations[0].unitsTaken, 30);
    expect(allocations[1].batch.batchNumber, 'LAT-02');
    expect(allocations[1].unitsTaken, 15);
  });

  test('Fill Me Up fits medicines into fixed BDT budget without exceeding stock', () {
    final res = PharmacyEngine.calculateFillMeUp(
      budget: 50.0,
      selectedMedicines: [napa, seclo],
      availableBaseStockByMedicine: {'med_napa': 100, 'med_seclo': 100},
      preferredUnit: UnitType.base,
      mode: FillMode.balanced,
    );

    expect(res.allocatedTotal <= 50.0, isTrue);
    expect(res.allocatedTotal + res.remainingChange, closeTo(50.0, 0.01));
    expect(res.suggestions.length, 2);
  });

  test('Subscription pricing: 300 BDT first branch + 100 BDT per extra branch', () {
    expect(PharmacyEngine.calculateSubscription(1).totalMonthlyFee, 300.0);
    expect(PharmacyEngine.calculateSubscription(2).totalMonthlyFee, 400.0);
    expect(PharmacyEngine.calculateSubscription(5).totalMonthlyFee, 700.0);
  });
}
