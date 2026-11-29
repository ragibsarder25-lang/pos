import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';
import '../database/database_helper.dart';
import '../models/pharmacy_models.dart';
import '../services/pharmacy_engine.dart';
import '../services/sync_service.dart';

class PharmacyProvider extends ChangeNotifier {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;
  final SyncService syncService = SyncService();
  final Uuid _uuid = const Uuid();

  bool isLoading = true;
  bool isOnline = false;
  bool isSyncing = false;
  int pendingSyncCount = 0;

  String activeBranchId = 'br_main';
  List<Branch> branches = [];
  List<Medicine> medicines = [];
  List<MedicineBatch> allBatches = [];
  List<Customer> customers = [];
  List<Supplier> suppliers = [];
  List<Sale> sales = [];
  List<Purchase> purchases = [];
  List<LedgerTransaction> ledgerTransactions = [];
  List<ReturnRecord> returns = [];
  List<Expense> expenses = [];
  List<Employee> employees = [];
  List<AttendanceLog> attendanceLogs = [];
  List<SyncQueueItem> syncQueue = [];

  // Active POS Cart State
  final List<CartItem> cart = [];
  Customer? selectedCustomer;
  double cartDiscount = 0;
  String paymentMethod = 'Cash';

  Future<void> initialize() async {
    isLoading = true;
    notifyListeners();

    await syncService.init(
      onStatusChanged: (online) async {
        isOnline = online;
        notifyListeners();
        if (online && pendingSyncCount > 0) {
          await runSync();
        }
      },
    );

    await refreshAll();
    isLoading = false;
    notifyListeners();
  }

  Future<void> refreshAll() async {
    final db = await _dbHelper.database;
    branches = (await db.query('branches', orderBy: 'created_at ASC')).map(Branch.fromMap).toList();
    if (branches.isNotEmpty && !branches.any((b) => b.id == activeBranchId)) {
      activeBranchId = branches.first.id;
    }

    medicines = (await db.query('medicines', orderBy: 'brand_name ASC')).map(Medicine.fromMap).toList();
    allBatches = (await db.query('medicine_batches', orderBy: 'expiry_date ASC')).map(MedicineBatch.fromMap).toList();
    customers = (await db.query('customers', orderBy: 'name ASC')).map(Customer.fromMap).toList();
    suppliers = (await db.query('suppliers', orderBy: 'name ASC')).map(Supplier.fromMap).toList();
    sales = (await db.query('sales', orderBy: 'sold_at DESC')).map(Sale.fromMap).toList();
    purchases = (await db.query('purchases', orderBy: 'purchased_at DESC')).map(Purchase.fromMap).toList();
    ledgerTransactions =
        (await db.query('ledger_transactions', orderBy: 'created_at DESC', limit: 150))
            .map(LedgerTransaction.fromMap)
            .toList();
    returns = (await db.query('returns', orderBy: 'returned_at DESC', limit: 100)).map(ReturnRecord.fromMap).toList();
    expenses = (await db.query('expenses', orderBy: 'spent_at DESC')).map(Expense.fromMap).toList();
    employees = (await db.query('employees', orderBy: 'name ASC')).map(Employee.fromMap).toList();
    attendanceLogs =
        (await db.query('attendance_logs', orderBy: 'shift_date DESC, check_in_time DESC', limit: 100))
            .map(AttendanceLog.fromMap)
            .toList();
    syncQueue = (await db.query('sync_queue', orderBy: 'created_at DESC', limit: 100)).map(SyncQueueItem.fromMap).toList();

    final countRes = await db.rawQuery('SELECT COUNT(*) AS cnt FROM sync_queue WHERE synced = 0');
    pendingSyncCount = (Sqflite.firstIntValue(countRes)) ?? 0;
    notifyListeners();
  }

  Branch get activeBranch =>
      branches.firstWhere((b) => b.id == activeBranchId, orElse: () => branches.first);

  void switchBranch(String branchId) {
    if (activeBranchId == branchId) return;
    activeBranchId = branchId;
    cart.clear();
    cartDiscount = 0;
    notifyListeners();
  }

  List<MedicineBatch> batchesForBranch([String? branchId]) {
    final target = branchId ?? activeBranchId;
    return allBatches.where((b) => b.branchId == target).toList();
  }

  List<MedicineBatch> batchesForMedicine(String medicineId, {String? branchId}) {
    final target = branchId ?? activeBranchId;
    return allBatches
        .where((b) => b.branchId == target && b.medicineId == medicineId && b.quantityBaseUnits > 0)
        .toList()
      ..sort((a, b) => a.expiryDateTime.compareTo(b.expiryDateTime));
  }

  int availableSellableStock(String medicineId, {String? branchId}) {
    final target = branchId ?? activeBranchId;
    return allBatches
        .where((b) => b.branchId == target && b.medicineId == medicineId && b.quantityBaseUnits > 0 && !b.isExpired())
        .fold<int>(0, (sum, b) => sum + b.quantityBaseUnits);
  }

  Medicine? findMedicineByBarcode(String barcode) {
    final code = barcode.trim();
    for (final m in medicines) {
      if (m.barcode == code) return m;
    }
    return null;
  }

  // ---------------- POS CART ----------------

  void addToCart(Medicine medicine, {UnitType unitType = UnitType.base, int quantity = 1}) {
    final available = availableSellableStock(medicine.id);
    final existingIdx = cart.indexWhere((c) => c.medicine.id == medicine.id && c.unitType == unitType);
    final currentlyInCartForMed =
        cart.where((c) => c.medicine.id == medicine.id).fold<int>(0, (s, c) => s + c.totalBaseUnits);

    final neededNew = quantity * medicine.multiplierFor(unitType);
    if (currentlyInCartForMed + neededNew > available) {
      throw StateError('Only $available ${medicine.baseUnitName} available in non-expired FEFO stock.');
    }

    if (existingIdx >= 0) {
      cart[existingIdx].quantity += quantity;
    } else {
      cart.add(CartItem(medicine: medicine, unitType: unitType, quantity: quantity));
    }
    notifyListeners();
  }

  void updateCartItem(int index, {UnitType? unitType, int? quantity, double? itemDiscount}) {
    final item = cart[index];
    final nextUnit = unitType ?? item.unitType;
    final nextQty = quantity ?? item.quantity;

    if (nextQty <= 0) {
      cart.removeAt(index);
      notifyListeners();
      return;
    }

    final otherUnits = cart
        .asMap()
        .entries
        .where((e) => e.key != index && e.value.medicine.id == item.medicine.id)
        .fold<int>(0, (s, e) => s + e.value.totalBaseUnits);

    final proposedUnits = nextQty * item.medicine.multiplierFor(nextUnit);
    final available = availableSellableStock(item.medicine.id);
    if (otherUnits + proposedUnits > available) {
      throw StateError('Exceeds available non-expired stock ($available ${item.medicine.baseUnitName}).');
    }

    item.unitType = nextUnit;
    item.quantity = nextQty;
    if (itemDiscount != null) {
      item.itemDiscount = itemDiscount.clamp(0, item.grossTotal).toDouble();
    }
    notifyListeners();
  }

  void applyFillMeUpResult(FillMeUpResult result) {
    cart.clear();
    for (final s in result.suggestions) {
      cart.add(CartItem(
        medicine: s.medicine,
        unitType: s.unitType,
        quantity: s.quantity,
      ));
    }
    notifyListeners();
  }

  void clearCart() {
    cart.clear();
    cartDiscount = 0;
    selectedCustomer = null;
    notifyListeners();
  }

  double get cartSubtotal => cart.fold<double>(0, (s, c) => s + c.netTotal);
  double get cartNetTotal => (cartSubtotal - cartDiscount).clamp(0, double.infinity).toDouble();

  // ---------------- CHECKOUT (FEFO + PARTIAL PAYMENT + SYNC) ----------------

  Future<Sale> completeSale({required double paidAmount}) async {
    if (cart.isEmpty) throw StateError('Cart is empty.');

    final db = await _dbHelper.database;
    final nowIso = DateTime.now().toIso8601String();
    final saleId = _uuid.v4();
    final invoiceNo = 'INV-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';

    final subtotal = double.parse(cartSubtotal.toStringAsFixed(2));
    final discount = double.parse(cartDiscount.clamp(0, subtotal).toStringAsFixed(2));
    final netTotal = double.parse((subtotal - discount).toStringAsFixed(2));
    final safePaid = double.parse(paidAmount.clamp(0, netTotal).toStringAsFixed(2));
    final dueAmount = double.parse((netTotal - safePaid).toStringAsFixed(2));

    if (dueAmount > 0 && selectedCustomer == null) {
      throw StateError('Please select a Customer account to record Due / Partial payment.');
    }

    late Sale createdSale;

    await db.transaction((txn) async {
      double totalCogs = 0;
      final saleItemMaps = <Map<String, dynamic>>[];

      for (final item in cart) {
        final batchRows = await txn.query(
          'medicine_batches',
          where: 'branch_id = ? AND medicine_id = ? AND quantity_base_units > 0',
          whereArgs: [activeBranchId, item.medicine.id],
        );
        final medBatches = batchRows.map(MedicineBatch.fromMap).toList();
        final allocations = PharmacyEngine.allocateFefo(
          batches: medBatches,
          requiredBaseUnits: item.totalBaseUnits,
        );

        for (final alloc in allocations) {
          final updatedQty = alloc.batch.quantityBaseUnits - alloc.unitsTaken;
          await txn.update(
            'medicine_batches',
            {'quantity_base_units': updatedQty},
            where: 'id = ?',
            whereArgs: [alloc.batch.id],
          );

          final ratio = alloc.unitsTaken / item.totalBaseUnits;
          final lineDiscount = double.parse((item.itemDiscount * ratio).toStringAsFixed(2));
          final lineTotal = double.parse(((alloc.unitsTaken * item.medicine.mrpPerBaseUnit) - lineDiscount).toStringAsFixed(2));
          totalCogs += alloc.totalCost;

          final si = SaleItem(
            id: _uuid.v4(),
            saleId: saleId,
            medicineId: item.medicine.id,
            medicineName: item.medicine.brandName,
            batchId: alloc.batch.id,
            batchNumber: alloc.batch.batchNumber,
            unitType: item.unitType.name,
            baseUnitsSold: alloc.unitsTaken,
            unitMrpBase: item.medicine.mrpPerBaseUnit,
            realCostBase: alloc.batch.realCostPerBaseUnit,
            lineDiscount: lineDiscount,
            lineTotal: lineTotal,
          );
          saleItemMaps.add(si.toMap());
          await txn.insert('sale_items', si.toMap());
        }
      }

      createdSale = Sale(
        id: saleId,
        invoiceNo: invoiceNo,
        branchId: activeBranchId,
        customerId: selectedCustomer?.id,
        customerName: selectedCustomer?.name ?? 'Walk-in Customer',
        subtotal: subtotal,
        discount: discount,
        netTotal: netTotal,
        paidAmount: safePaid,
        dueAmount: dueAmount,
        totalCogs: double.parse(totalCogs.toStringAsFixed(2)),
        paymentMethod: paymentMethod,
        soldAt: nowIso,
      );

      await txn.insert('sales', createdSale.toMap());

      if (dueAmount > 0 && selectedCustomer != null) {
        final newDue = selectedCustomer!.dueBalance + dueAmount;
        await txn.update(
          'customers',
          {'due_balance': newDue},
          where: 'id = ?',
          whereArgs: [selectedCustomer!.id],
        );
        await txn.insert(
          'ledger_transactions',
          LedgerTransaction(
            id: _uuid.v4(),
            partyType: 'customer',
            partyId: selectedCustomer!.id,
            partyName: selectedCustomer!.name,
            branchId: activeBranchId,
            txType: 'sale_due',
            amount: dueAmount,
            note: 'Invoice $invoiceNo due',
            createdAt: nowIso,
          ).toMap(),
        );
      }

      await syncService.enqueue(
        txn,
        entity: 'sale',
        recordId: saleId,
        operation: 'create',
        payload: {
          'sale': createdSale.toMap(),
          'items': saleItemMaps,
        },
      );
    });

    clearCart();
    await refreshAll();
    return createdSale;
  }

  // ---------------- CATALOG & PURCHASES (REAL COST + FREE GOODS) ----------------

  Future<void> addMedicine(Medicine medicine) async {
    final db = await _dbHelper.database;
    await db.transaction((txn) async {
      await txn.insert('medicines', medicine.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
      await syncService.enqueue(
        txn,
        entity: 'medicine',
        recordId: medicine.id,
        operation: 'upsert',
        payload: medicine.toMap(),
      );
    });
    await refreshAll();
  }

  Future<void> recordPurchase({
    required Medicine medicine,
    required Supplier? supplier,
    required String batchNumber,
    required String expiryDate,
    required UnitType unitType,
    required int paidQty,
    required int freeQty,
    required double ratePerUnit,
    required double discountAmount,
    required double vatAmount,
    required double paidNowAmount,
  }) async {
    final db = await _dbHelper.database;
    final nowIso = DateTime.now().toIso8601String();
    final purchaseId = _uuid.v4();
    final batchId = _uuid.v4();
    final purchaseNo = 'PUR-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';

    final calc = PharmacyEngine.calculatePurchaseRealCost(
      medicine: medicine,
      unitType: unitType,
      paidQty: paidQty,
      freeQty: freeQty,
      ratePerPaidUnit: ratePerUnit,
      discountAmount: discountAmount,
      vatAmount: vatAmount,
    );

    final totalAmt = double.parse(calc.totalAmountPaidOrPayable.toStringAsFixed(2));
    final safePaid = double.parse(paidNowAmount.clamp(0, totalAmt).toStringAsFixed(2));
    final dueAmt = double.parse((totalAmt - safePaid).toStringAsFixed(2));

    await db.transaction((txn) async {
      final batch = MedicineBatch(
        id: batchId,
        branchId: activeBranchId,
        medicineId: medicine.id,
        batchNumber: batchNumber.trim(),
        expiryDate: expiryDate,
        quantityBaseUnits: calc.totalReceivedBaseUnits,
        realCostPerBaseUnit: calc.realCostPerBaseUnit,
        mrpPerBaseUnit: medicine.mrpPerBaseUnit,
        supplierId: supplier?.id,
        receivedAt: nowIso,
      );
      await txn.insert('medicine_batches', batch.toMap());

      final purchase = Purchase(
        id: purchaseId,
        purchaseNo: purchaseNo,
        branchId: activeBranchId,
        supplierId: supplier?.id,
        supplierName: supplier?.name ?? 'Cash Purchase',
        totalAmount: totalAmt,
        paidAmount: safePaid,
        dueAmount: dueAmt,
        purchasedAt: nowIso,
      );
      await txn.insert('purchases', purchase.toMap());

      await txn.insert('purchase_items', {
        'id': _uuid.v4(),
        'purchase_id': purchaseId,
        'medicine_id': medicine.id,
        'medicine_name': medicine.brandName,
        'batch_id': batchId,
        'unit_type': unitType.name,
        'paid_qty': paidQty,
        'free_qty': freeQty,
        'total_base_units': calc.totalReceivedBaseUnits,
        'rate_per_unit': ratePerUnit,
        'discount_amount': discountAmount,
        'vat_amount': vatAmount,
        'real_cost_per_base_unit': calc.realCostPerBaseUnit,
        'line_total': totalAmt,
      });

      if (dueAmt > 0 && supplier != null) {
        await txn.update(
          'suppliers',
          {'due_balance': supplier.dueBalance + dueAmt},
          where: 'id = ?',
          whereArgs: [supplier.id],
        );
        await txn.insert(
          'ledger_transactions',
          LedgerTransaction(
            id: _uuid.v4(),
            partyType: 'supplier',
            partyId: supplier.id,
            partyName: supplier.name,
            branchId: activeBranchId,
            txType: 'purchase_due',
            amount: dueAmt,
            note: 'Purchase $purchaseNo due (Free qty: $freeQty)',
            createdAt: nowIso,
          ).toMap(),
        );
      }

      await syncService.enqueue(
        txn,
        entity: 'purchase',
        recordId: purchaseId,
        operation: 'create',
        payload: {'purchase': purchase.toMap(), 'batch': batch.toMap()},
      );
    });

    await refreshAll();
  }

  // ---------------- CUSTOMERS, SUPPLIERS & PARTIAL PAYMENTS ----------------

  Future<void> addCustomer(String name, String phone, String address) async {
    final db = await _dbHelper.database;
    final customer = Customer(
      id: _uuid.v4(),
      name: name.trim(),
      phone: phone.trim(),
      address: address.trim(),
      dueBalance: 0,
      createdAt: DateTime.now().toIso8601String(),
    );
    await db.transaction((txn) async {
      await txn.insert('customers', customer.toMap());
      await syncService.enqueue(
        txn,
        entity: 'customer',
        recordId: customer.id,
        operation: 'create',
        payload: customer.toMap(),
      );
    });
    await refreshAll();
  }

  Future<void> collectCustomerDue(Customer customer, double amount, String note) async {
    if (amount <= 0) return;
    final db = await _dbHelper.database;
    final safeAmt = amount.clamp(0.0, customer.dueBalance).toDouble();
    final nowIso = DateTime.now().toIso8601String();

    await db.transaction((txn) async {
      await txn.update(
        'customers',
        {'due_balance': customer.dueBalance - safeAmt},
        where: 'id = ?',
        whereArgs: [customer.id],
      );
      final tx = LedgerTransaction(
        id: _uuid.v4(),
        partyType: 'customer',
        partyId: customer.id,
        partyName: customer.name,
        branchId: activeBranchId,
        txType: 'collection',
        amount: safeAmt,
        note: note.isEmpty ? 'Customer due collection' : note,
        createdAt: nowIso,
      );
      await txn.insert('ledger_transactions', tx.toMap());
      await syncService.enqueue(
        txn,
        entity: 'customer_collection',
        recordId: tx.id,
        operation: 'create',
        payload: tx.toMap(),
      );
    });
    await refreshAll();
  }

  Future<void> addSupplier(String name, String contactPerson, String phone) async {
    final db = await _dbHelper.database;
    final supplier = Supplier(
      id: _uuid.v4(),
      name: name.trim(),
      contactPerson: contactPerson.trim(),
      phone: phone.trim(),
      dueBalance: 0,
      createdAt: DateTime.now().toIso8601String(),
    );
    await db.transaction((txn) async {
      await txn.insert('suppliers', supplier.toMap());
      await syncService.enqueue(
        txn,
        entity: 'supplier',
        recordId: supplier.id,
        operation: 'create',
        payload: supplier.toMap(),
      );
    });
    await refreshAll();
  }

  Future<void> paySupplierDue(Supplier supplier, double amount, String note) async {
    if (amount <= 0) return;
    final db = await _dbHelper.database;
    final safeAmt = amount.clamp(0.0, supplier.dueBalance).toDouble();
    final nowIso = DateTime.now().toIso8601String();

    await db.transaction((txn) async {
      await txn.update(
        'suppliers',
        {'due_balance': supplier.dueBalance - safeAmt},
        where: 'id = ?',
        whereArgs: [supplier.id],
      );
      final tx = LedgerTransaction(
        id: _uuid.v4(),
        partyType: 'supplier',
        partyId: supplier.id,
        partyName: supplier.name,
        branchId: activeBranchId,
        txType: 'payment',
        amount: safeAmt,
        note: note.isEmpty ? 'Supplier payment' : note,
        createdAt: nowIso,
      );
      await txn.insert('ledger_transactions', tx.toMap());
      await syncService.enqueue(
        txn,
        entity: 'supplier_payment',
        recordId: tx.id,
        operation: 'create',
        payload: tx.toMap(),
      );
    });
    await refreshAll();
  }

  // ---------------- RETURNS ----------------

  Future<List<SaleItem>> getSaleItems(String saleId) async {
    final db = await _dbHelper.database;
    final rows = await db.query('sale_items', where: 'sale_id = ?', whereArgs: [saleId]);
    return rows.map(SaleItem.fromMap).toList();
  }

  Future<void> processSaleReturn({
    required Sale sale,
    required SaleItem item,
    required int returnBaseUnits,
    required String reason,
  }) async {
    if (returnBaseUnits <= 0 || returnBaseUnits > item.returnableUnits) {
      throw StateError('Invalid return quantity.');
    }

    final db = await _dbHelper.database;
    final nowIso = DateTime.now().toIso8601String();
    final ratio = returnBaseUnits / item.baseUnitsSold;
    final refundAmount = double.parse((item.lineTotal * ratio).toStringAsFixed(2));

    await db.transaction((txn) async {
      // Restore stock to original FEFO batch
      final bRows = await txn.query('medicine_batches', where: 'id = ?', whereArgs: [item.batchId]);
      if (bRows.isNotEmpty) {
        final currentQty = bRows.first['quantity_base_units'] as int;
        await txn.update(
          'medicine_batches',
          {'quantity_base_units': currentQty + returnBaseUnits},
          where: 'id = ?',
          whereArgs: [item.batchId],
        );
      }

      await txn.update(
        'sale_items',
        {'returned_base_units': item.returnedBaseUnits + returnBaseUnits},
        where: 'id = ?',
        whereArgs: [item.id],
      );

      final rec = ReturnRecord(
        id: _uuid.v4(),
        returnType: 'sale',
        referenceId: sale.invoiceNo,
        branchId: sale.branchId,
        medicineId: item.medicineId,
        medicineName: item.medicineName,
        batchId: item.batchId,
        quantityBaseUnits: returnBaseUnits,
        amount: refundAmount,
        reason: reason.isEmpty ? 'Customer return' : reason,
        returnedAt: nowIso,
      );
      await txn.insert('returns', rec.toMap());

      if (sale.customerId != null) {
        final custRows = await txn.query('customers', where: 'id = ?', whereArgs: [sale.customerId]);
        if (custRows.isNotEmpty) {
          final currentDue = (custRows.first['due_balance'] as num).toDouble();
          if (currentDue > 0) {
            final adj = refundAmount.clamp(0.0, currentDue).toDouble();
            await txn.update(
              'customers',
              {'due_balance': currentDue - adj},
              where: 'id = ?',
              whereArgs: [sale.customerId],
            );
            await txn.insert(
              'ledger_transactions',
              LedgerTransaction(
                id: _uuid.v4(),
                partyType: 'customer',
                partyId: sale.customerId!,
                partyName: sale.customerName,
                branchId: sale.branchId,
                txType: 'return_adj',
                amount: adj,
                note: 'Return credit on ${sale.invoiceNo}',
                createdAt: nowIso,
              ).toMap(),
            );
          }
        }
      }

      await syncService.enqueue(
        txn,
        entity: 'sale_return',
        recordId: rec.id,
        operation: 'create',
        payload: rec.toMap(),
      );
    });
    await refreshAll();
  }

  Future<void> processPurchaseReturn({
    required MedicineBatch batch,
    required Medicine medicine,
    required int returnBaseUnits,
    required String reason,
  }) async {
    if (returnBaseUnits <= 0 || returnBaseUnits > batch.quantityBaseUnits) {
      throw StateError('Return quantity exceeds batch stock.');
    }

    final db = await _dbHelper.database;
    final nowIso = DateTime.now().toIso8601String();
    final returnValue = double.parse((returnBaseUnits * batch.realCostPerBaseUnit).toStringAsFixed(2));

    await db.transaction((txn) async {
      await txn.update(
        'medicine_batches',
        {'quantity_base_units': batch.quantityBaseUnits - returnBaseUnits},
        where: 'id = ?',
        whereArgs: [batch.id],
      );

      final rec = ReturnRecord(
        id: _uuid.v4(),
        returnType: 'purchase',
        referenceId: batch.batchNumber,
        branchId: batch.branchId,
        medicineId: medicine.id,
        medicineName: medicine.brandName,
        batchId: batch.id,
        quantityBaseUnits: returnBaseUnits,
        amount: returnValue,
        reason: reason.isEmpty ? 'Supplier return / near expiry' : reason,
        returnedAt: nowIso,
      );
      await txn.insert('returns', rec.toMap());

      if (batch.supplierId != null) {
        final sRows = await txn.query('suppliers', where: 'id = ?', whereArgs: [batch.supplierId]);
        if (sRows.isNotEmpty) {
          final currentDue = (sRows.first['due_balance'] as num).toDouble();
          final sName = sRows.first['name'] as String;
          if (currentDue > 0) {
            final adj = returnValue.clamp(0.0, currentDue).toDouble();
            await txn.update(
              'suppliers',
              {'due_balance': currentDue - adj},
              where: 'id = ?',
              whereArgs: [batch.supplierId],
            );
            await txn.insert(
              'ledger_transactions',
              LedgerTransaction(
                id: _uuid.v4(),
                partyType: 'supplier',
                partyId: batch.supplierId!,
                partyName: sName,
                branchId: batch.branchId,
                txType: 'return_adj',
                amount: adj,
                note: 'Purchase return batch ${batch.batchNumber}',
                createdAt: nowIso,
              ).toMap(),
            );
          }
        }
      }

      await syncService.enqueue(
        txn,
        entity: 'purchase_return',
        recordId: rec.id,
        operation: 'create',
        payload: rec.toMap(),
      );
    });
    await refreshAll();
  }

  // ---------------- EXPENSES, EMPLOYEES & BRANCHES ----------------

  Future<void> addExpense({
    required String category,
    required String title,
    required double amount,
  }) async {
    final db = await _dbHelper.database;
    final exp = Expense(
      id: _uuid.v4(),
      branchId: activeBranchId,
      category: category,
      title: title.trim(),
      amount: amount,
      spentAt: DateTime.now().toIso8601String(),
    );
    await db.transaction((txn) async {
      await txn.insert('expenses', exp.toMap());
      await syncService.enqueue(
        txn,
        entity: 'expense',
        recordId: exp.id,
        operation: 'create',
        payload: exp.toMap(),
      );
    });
    await refreshAll();
  }

  Future<void> addEmployee({
    required String name,
    required String role,
    required String phone,
    required double monthlySalary,
  }) async {
    final db = await _dbHelper.database;
    final now = DateTime.now();
    final emp = Employee(
      id: _uuid.v4(),
      branchId: activeBranchId,
      name: name.trim(),
      role: role.trim(),
      phone: phone.trim(),
      monthlySalary: monthlySalary,
      joinedAt: '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}',
    );
    await db.transaction((txn) async {
      await txn.insert('employees', emp.toMap());
      await syncService.enqueue(
        txn,
        entity: 'employee',
        recordId: emp.id,
        operation: 'create',
        payload: emp.toMap(),
      );
    });
    await refreshAll();
  }

  Future<void> markAttendance(Employee emp, String status) async {
    final db = await _dbHelper.database;
    final now = DateTime.now();
    final dateStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final timeStr = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    final log = AttendanceLog(
      id: _uuid.v4(),
      employeeId: emp.id,
      employeeName: emp.name,
      branchId: emp.branchId,
      shiftDate: dateStr,
      status: status,
      checkInTime: timeStr,
    );

    await db.insert('attendance_logs', log.toMap());
    await refreshAll();
  }

  Future<void> payEmployeeSalary(Employee emp) async {
    await addExpense(
      category: 'Staff Salary',
      title: 'Salary - ${emp.name} (${emp.role})',
      amount: emp.monthlySalary,
    );
  }

  Future<void> addBranch(String name, String address, String phone) async {
    final db = await _dbHelper.database;
    final br = Branch(
      id: 'br_${DateTime.now().millisecondsSinceEpoch}',
      name: name.trim(),
      address: address.trim(),
      phone: phone.trim(),
      isActive: true,
      createdAt: DateTime.now().toIso8601String(),
    );
    await db.transaction((txn) async {
      await txn.insert('branches', br.toMap());
      await syncService.enqueue(
        txn,
        entity: 'branch',
        recordId: br.id,
        operation: 'create',
        payload: br.toMap(),
      );
    });
    await refreshAll();
  }

  Future<void> toggleBranchActive(Branch branch) async {
    final activeCount = branches.where((b) => b.isActive).length;
    if (branch.isActive && activeCount <= 1) {
      throw StateError('At least 1 active branch is required.');
    }
    final db = await _dbHelper.database;
    await db.update(
      'branches',
      {'is_active': branch.isActive ? 0 : 1},
      where: 'id = ?',
      whereArgs: [branch.id],
    );
    await refreshAll();
  }

  // ---------------- FINANCIAL & OWNER ANALYTICS ----------------

  SubscriptionSummary get subscriptionSummary =>
      PharmacyEngine.calculateSubscription(branches.where((b) => b.isActive).length);

  FinancialReport buildFinancialReport({String? branchId, int? lastDays}) {
    final now = DateTime.now();
    bool inWindow(String iso) {
      if (lastDays == null) return true;
      final dt = DateTime.tryParse(iso);
      if (dt == null) return true;
      final cutoff = DateTime(now.year, now.month, now.day).subtract(Duration(days: lastDays - 1));
      return !dt.isBefore(cutoff);
    }

    final filteredSales = sales.where((s) {
      if (branchId != null && s.branchId != branchId) return false;
      return inWindow(s.soldAt);
    });

    final grossSales = filteredSales.fold<double>(0, (s, e) => s + e.subtotal);
    final discounts = filteredSales.fold<double>(0, (s, e) => s + e.discount);
    final cashCollected = filteredSales.fold<double>(0, (s, e) => s + e.paidAmount);
    final dueCreated = filteredSales.fold<double>(0, (s, e) => s + e.dueAmount);
    final totalCogs = filteredSales.fold<double>(0, (s, e) => s + e.totalCogs);

    final saleReturns = returns
        .where((r) => r.returnType == 'sale' && (branchId == null || r.branchId == branchId) && inWindow(r.returnedAt))
        .fold<double>(0, (s, r) => s + r.amount);

    final netSales = (grossSales - discounts - saleReturns).clamp(0.0, double.infinity).toDouble();
    final grossProfit = netSales - totalCogs;

    final totalExpenses = expenses
        .where((e) => (branchId == null || e.branchId == branchId) && inWindow(e.spentAt))
        .fold<double>(0, (s, e) => s + e.amount);

    final dueCollected = ledgerTransactions
        .where((t) => t.txType == 'collection' && (branchId == null || t.branchId == branchId) && inWindow(t.createdAt))
        .fold<double>(0, (s, t) => s + t.amount);

    final supplierPay = ledgerTransactions
        .where((t) => t.txType == 'payment' && (branchId == null || t.branchId == branchId) && inWindow(t.createdAt))
        .fold<double>(0, (s, t) => s + t.amount);

    final branchBatches = allBatches.where((b) => branchId == null || b.branchId == branchId);
    final invRealCost = branchBatches.fold<double>(0, (s, b) => s + (b.quantityBaseUnits * b.realCostPerBaseUnit));
    final invMrp = branchBatches.fold<double>(0, (s, b) => s + (b.quantityBaseUnits * b.mrpPerBaseUnit));

    return FinancialReport(
      grossSales: grossSales,
      totalDiscounts: discounts,
      salesReturns: saleReturns,
      netSales: netSales,
      totalCogs: totalCogs,
      grossProfit: grossProfit,
      totalExpenses: totalExpenses,
      netProfit: grossProfit - totalExpenses,
      cashCollected: cashCollected,
      dueCreated: dueCreated,
      dueCollected: dueCollected,
      supplierPayments: supplierPay,
      inventoryValueRealCost: invRealCost,
      inventoryValueMrp: invMrp,
    );
  }

  int expiringSoonCount({int days = 90, String? branchId}) {
    return allBatches
        .where((b) =>
            (branchId == null || b.branchId == branchId) &&
            b.quantityBaseUnits > 0 &&
            b.daysUntilExpiry() <= days)
        .length;
  }

  int lowStockCount({String? branchId}) {
    final targetBranch = branchId ?? activeBranchId;
    int count = 0;
    for (final med in medicines) {
      final qty = availableSellableStock(med.id, branchId: targetBranch);
      if (qty > 0 && qty <= med.reorderLevelBase) {
        count++;
      }
    }
    return count;
  }

  Future<SyncResult> runSync() async {
    isSyncing = true;
    notifyListeners();
    final db = await _dbHelper.database;
    final res = await syncService.syncPending(db);
    isSyncing = false;
    await refreshAll();
    return res;
  }

  @override
  void dispose() {
    syncService.dispose();
    super.dispose();
  }
}
