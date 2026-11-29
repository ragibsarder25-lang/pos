import 'dart:math';
import '../models/pharmacy_models.dart';

class PurchaseRealCostResult {
  final int totalPaidBaseUnits;
  final int totalFreeBaseUnits;
  final int totalReceivedBaseUnits;
  final double totalAmountPaidOrPayable;
  final double nominalCostPerBaseUnit;
  final double realCostPerBaseUnit;

  const PurchaseRealCostResult({
    required this.totalPaidBaseUnits,
    required this.totalFreeBaseUnits,
    required this.totalReceivedBaseUnits,
    required this.totalAmountPaidOrPayable,
    required this.nominalCostPerBaseUnit,
    required this.realCostPerBaseUnit,
  });

  double get savingsPerBaseUnit => (nominalCostPerBaseUnit - realCostPerBaseUnit).clamp(0, double.infinity).toDouble();
}

class FefoAllocation {
  final MedicineBatch batch;
  final int unitsTaken;

  const FefoAllocation({
    required this.batch,
    required this.unitsTaken,
  });

  double get totalCost => unitsTaken * batch.realCostPerBaseUnit;
}

class FillMeUpSuggestion {
  final Medicine medicine;
  final UnitType unitType;
  final int quantity;
  final int baseUnits;
  final double lineTotal;

  const FillMeUpSuggestion({
    required this.medicine,
    required this.unitType,
    required this.quantity,
    required this.baseUnits,
    required this.lineTotal,
  });
}

class FillMeUpResult {
  final double budget;
  final double allocatedTotal;
  final double remainingChange;
  final List<FillMeUpSuggestion> suggestions;

  const FillMeUpResult({
    required this.budget,
    required this.allocatedTotal,
    required this.remainingChange,
    required this.suggestions,
  });
}

enum FillMode { balanced, priority }

class PharmacyEngine {
  /// Formats base units into human-readable BD pharmacy breakdown: e.g. "2 Box 3 Strip 4 Tab"
  static String formatStockBreakdown(Medicine med, int totalBaseUnits) {
    if (totalBaseUnits <= 0) return '0 ${med.baseUnitName}';
    int remaining = totalBaseUnits;
    final parts = <String>[];

    if (med.boxSize > 1 && remaining >= med.boxSize) {
      final boxes = remaining ~/ med.boxSize;
      remaining %= med.boxSize;
      parts.add('$boxes Box');
    }
    if (med.stripSize > 1 && remaining >= med.stripSize) {
      final strips = remaining ~/ med.stripSize;
      remaining %= med.stripSize;
      parts.add('$strips Strip');
    }
    if (remaining > 0 || parts.isEmpty) {
      parts.add('$remaining ${med.baseUnitName}');
    }
    return '${parts.join(' ')} ($totalBaseUnits ${med.baseUnitName})';
  }

  /// Real-cost accounting for purchases including Free Goods, Discount & VAT.
  static PurchaseRealCostResult calculatePurchaseRealCost({
    required Medicine medicine,
    required UnitType unitType,
    required int paidQty,
    required int freeQty,
    required double ratePerPaidUnit,
    double discountAmount = 0,
    double vatAmount = 0,
  }) {
    final int mult = medicine.multiplierFor(unitType);
    final int paidUnits = paidQty < 0 ? 0 : paidQty;
    final int freeUnits = freeQty < 0 ? 0 : freeQty;
    final double rate = ratePerPaidUnit < 0 ? 0.0 : ratePerPaidUnit;
    final double discount = discountAmount < 0 ? 0.0 : discountAmount;
    final double vat = vatAmount < 0 ? 0.0 : vatAmount;

    final int paidBase = paidUnits * mult;
    final int freeBase = freeUnits * mult;
    final int totalBase = paidBase + freeBase;

    final double gross = paidUnits * rate;
    final double rawNet = gross - discount + vat;
    final double netTotal = rawNet < 0 ? 0.0 : rawNet;

    final double nominal = paidBase > 0 ? (gross / paidBase) : 0.0;
    final double realCost = totalBase > 0 ? (netTotal / totalBase) : 0.0;

    return PurchaseRealCostResult(
      totalPaidBaseUnits: paidBase,
      totalFreeBaseUnits: freeBase,
      totalReceivedBaseUnits: totalBase,
      totalAmountPaidOrPayable: netTotal,
      nominalCostPerBaseUnit: nominal,
      realCostPerBaseUnit: realCost,
    );
  }

  /// FEFO (First Expired, First Out) allocation from non-expired batches.
  static List<FefoAllocation> allocateFefo({
    required List<MedicineBatch> batches,
    required int requiredBaseUnits,
    DateTime? now,
    bool allowExpired = false,
  }) {
    if (requiredBaseUnits <= 0) return [];

    final eligible = batches.where((b) {
      if (b.quantityBaseUnits <= 0) return false;
      if (!allowExpired && b.isExpired(now)) return false;
      return true;
    }).toList()
      ..sort((a, b) => a.expiryDateTime.compareTo(b.expiryDateTime));

    final totalAvailable = eligible.fold<int>(0, (sum, b) => sum + b.quantityBaseUnits);
    if (totalAvailable < requiredBaseUnits) {
      throw StateError(
        'Insufficient FEFO stock. Needed $requiredBaseUnits, available $totalAvailable.',
      );
    }

    int remaining = requiredBaseUnits;
    final allocations = <FefoAllocation>[];

    for (final batch in eligible) {
      if (remaining <= 0) break;
      final take = min(remaining, batch.quantityBaseUnits);
      allocations.add(FefoAllocation(batch: batch, unitsTaken: take));
      remaining -= take;
    }

    return allocations;
  }

  /// POS "Fill Me Up" budget optimizer:
  /// Fits single or multiple medicines into a customer's budget without exceeding available FEFO stock.
  static FillMeUpResult calculateFillMeUp({
    required double budget,
    required List<Medicine> selectedMedicines,
    required Map<String, int> availableBaseStockByMedicine,
    UnitType preferredUnit = UnitType.base,
    FillMode mode = FillMode.balanced,
  }) {
    if (budget <= 0 || selectedMedicines.isEmpty) {
      return FillMeUpResult(
        budget: max(0.0, budget),
        allocatedTotal: 0,
        remainingChange: max(0.0, budget),
        suggestions: const [],
      );
    }

    final counts = <String, int>{for (final m in selectedMedicines) m.id: 0};
    double spent = 0;

    int unitMult(Medicine m) => m.multiplierFor(preferredUnit);
    double unitPrice(Medicine m) => m.mrpForUnit(preferredUnit);

    if (mode == FillMode.priority) {
      for (final med in selectedMedicines) {
        final price = unitPrice(med);
        final mult = unitMult(med);
        if (price <= 0 || mult <= 0) continue;

        final stockUnits = (availableBaseStockByMedicine[med.id] ?? 0) ~/ mult;
        if (stockUnits <= 0) continue;

        final affordable = ((budget - spent) + 1e-9) ~/ price;
        final take = min(stockUnits, affordable);
        if (take > 0) {
          counts[med.id] = take;
          spent += take * price;
        }
      }
    } else {
      // Balanced round-robin: distributes doses evenly across selected medicines
      bool progressed = true;
      while (progressed) {
        progressed = false;
        for (final med in selectedMedicines) {
          final price = unitPrice(med);
          final mult = unitMult(med);
          if (price <= 0 || mult <= 0) continue;

          final maxUnits = (availableBaseStockByMedicine[med.id] ?? 0) ~/ mult;
          final current = counts[med.id] ?? 0;

          if (current < maxUnits && (spent + price) <= (budget + 1e-9)) {
            counts[med.id] = current + 1;
            spent += price;
            progressed = true;
          }
        }
      }
    }

    final suggestions = <FillMeUpSuggestion>[];
    for (final med in selectedMedicines) {
      final qty = counts[med.id] ?? 0;
      if (qty > 0) {
        final mult = unitMult(med);
        final price = unitPrice(med);
        suggestions.add(
          FillMeUpSuggestion(
            medicine: med,
            unitType: preferredUnit,
            quantity: qty,
            baseUnits: qty * mult,
            lineTotal: qty * price,
          ),
        );
      }
    }

    final roundedSpent = double.parse(spent.toStringAsFixed(2));
    final change = double.parse((budget - roundedSpent).clamp(0, budget).toStringAsFixed(2));

    return FillMeUpResult(
      budget: budget,
      allocatedTotal: roundedSpent,
      remainingChange: change,
      suggestions: suggestions,
    );
  }

  /// Subscription calculation:
  /// 300 BDT/month for 1st branch + 100 BDT/month for each extra active branch.
  static SubscriptionSummary calculateSubscription(int activeBranchCount) {
    if (activeBranchCount <= 0) {
      return const SubscriptionSummary(
        activeBranches: 0,
        baseBranchFee: 0,
        extraBranches: 0,
        extraBranchFee: 0,
        totalMonthlyFee: 0,
      );
    }
    const baseFee = 300.0;
    final extra = max(0, activeBranchCount - 1);
    final extraFee = extra * 100.0;
    return SubscriptionSummary(
      activeBranches: activeBranchCount,
      baseBranchFee: baseFee,
      extraBranches: extra,
      extraBranchFee: extraFee,
      totalMonthlyFee: baseFee + extraFee,
    );
  }
}
