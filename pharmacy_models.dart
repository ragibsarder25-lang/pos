enum UnitType {
  base,
  strip,
  box;

  String get label {
    switch (this) {
      case UnitType.base:
        return 'Base';
      case UnitType.strip:
        return 'Strip';
      case UnitType.box:
        return 'Box';
    }
  }

  static UnitType fromString(String value) {
    return UnitType.values.firstWhere(
      (e) => e.name == value,
      orElse: () => UnitType.base,
    );
  }
}

class Branch {
  final String id;
  final String name;
  final String address;
  final String phone;
  final bool isActive;
  final String createdAt;

  const Branch({
    required this.id,
    required this.name,
    required this.address,
    required this.phone,
    this.isActive = true,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'address': address,
        'phone': phone,
        'is_active': isActive ? 1 : 0,
        'created_at': createdAt,
      };

  factory Branch.fromMap(Map<String, dynamic> m) => Branch(
        id: m['id'] as String,
        name: m['name'] as String,
        address: (m['address'] as String?) ?? '',
        phone: (m['phone'] as String?) ?? '',
        isActive: (m['is_active'] as int? ?? 1) == 1,
        createdAt: m['created_at'] as String,
      );
}

class Medicine {
  final String id;
  final String brandName;
  final String genericName;
  final String strength;
  final String dosageForm;
  final String manufacturer;
  final String category;
  final String barcode;
  final String baseUnitName;
  final int stripSize;
  final int boxSize;
  final double defaultPurchaseRateBase;
  final double mrpPerBaseUnit;
  final int reorderLevelBase;
  final String updatedAt;

  const Medicine({
    required this.id,
    required this.brandName,
    required this.genericName,
    required this.strength,
    required this.dosageForm,
    required this.manufacturer,
    required this.category,
    required this.barcode,
    this.baseUnitName = 'Tab',
    this.stripSize = 10,
    this.boxSize = 100,
    required this.defaultPurchaseRateBase,
    required this.mrpPerBaseUnit,
    this.reorderLevelBase = 50,
    required this.updatedAt,
  });

  int multiplierFor(UnitType type) {
    switch (type) {
      case UnitType.base:
        return 1;
      case UnitType.strip:
        return stripSize > 0 ? stripSize : 1;
      case UnitType.box:
        return boxSize > 0 ? boxSize : 1;
    }
  }

  String unitDisplayName(UnitType type) {
    switch (type) {
      case UnitType.base:
        return baseUnitName;
      case UnitType.strip:
        return 'Strip ($stripSize)';
      case UnitType.box:
        return 'Box ($boxSize)';
    }
  }

  double mrpForUnit(UnitType type) => mrpPerBaseUnit * multiplierFor(type);

  Map<String, dynamic> toMap() => {
        'id': id,
        'brand_name': brandName,
        'generic_name': genericName,
        'strength': strength,
        'dosage_form': dosageForm,
        'manufacturer': manufacturer,
        'category': category,
        'barcode': barcode,
        'base_unit_name': baseUnitName,
        'strip_size': stripSize,
        'box_size': boxSize,
        'default_purchase_rate_base': defaultPurchaseRateBase,
        'mrp_per_base_unit': mrpPerBaseUnit,
        'reorder_level_base': reorderLevelBase,
        'updated_at': updatedAt,
      };

  factory Medicine.fromMap(Map<String, dynamic> m) => Medicine(
        id: m['id'] as String,
        brandName: m['brand_name'] as String,
        genericName: m['generic_name'] as String,
        strength: (m['strength'] as String?) ?? '',
        dosageForm: (m['dosage_form'] as String?) ?? 'Tablet',
        manufacturer: (m['manufacturer'] as String?) ?? '',
        category: (m['category'] as String?) ?? 'General',
        barcode: (m['barcode'] as String?) ?? '',
        baseUnitName: (m['base_unit_name'] as String?) ?? 'Tab',
        stripSize: (m['strip_size'] as int?) ?? 10,
        boxSize: (m['box_size'] as int?) ?? 100,
        defaultPurchaseRateBase: (m['default_purchase_rate_base'] as num).toDouble(),
        mrpPerBaseUnit: (m['mrp_per_base_unit'] as num).toDouble(),
        reorderLevelBase: (m['reorder_level_base'] as int?) ?? 50,
        updatedAt: m['updated_at'] as String,
      );
}

class MedicineBatch {
  final String id;
  final String branchId;
  final String medicineId;
  final String batchNumber;
  final String expiryDate; // yyyy-MM-dd
  final int quantityBaseUnits;
  final double realCostPerBaseUnit;
  final double mrpPerBaseUnit;
  final String? supplierId;
  final String receivedAt;

  const MedicineBatch({
    required this.id,
    required this.branchId,
    required this.medicineId,
    required this.batchNumber,
    required this.expiryDate,
    required this.quantityBaseUnits,
    required this.realCostPerBaseUnit,
    required this.mrpPerBaseUnit,
    this.supplierId,
    required this.receivedAt,
  });

  DateTime get expiryDateTime => DateTime.tryParse(expiryDate) ?? DateTime.now().add(const Duration(days: 365));

  int daysUntilExpiry([DateTime? now]) {
    final ref = now ?? DateTime.now();
    final today = DateTime(ref.year, ref.month, ref.day);
    final exp = DateTime(expiryDateTime.year, expiryDateTime.month, expiryDateTime.day);
    return exp.difference(today).inDays;
  }

  bool isExpired([DateTime? now]) => daysUntilExpiry(now) < 0;

  Map<String, dynamic> toMap() => {
        'id': id,
        'branch_id': branchId,
        'medicine_id': medicineId,
        'batch_number': batchNumber,
        'expiry_date': expiryDate,
        'quantity_base_units': quantityBaseUnits,
        'real_cost_per_base_unit': realCostPerBaseUnit,
        'mrp_per_base_unit': mrpPerBaseUnit,
        'supplier_id': supplierId,
        'received_at': receivedAt,
      };

  factory MedicineBatch.fromMap(Map<String, dynamic> m) => MedicineBatch(
        id: m['id'] as String,
        branchId: m['branch_id'] as String,
        medicineId: m['medicine_id'] as String,
        batchNumber: m['batch_number'] as String,
        expiryDate: m['expiry_date'] as String,
        quantityBaseUnits: m['quantity_base_units'] as int,
        realCostPerBaseUnit: (m['real_cost_per_base_unit'] as num).toDouble(),
        mrpPerBaseUnit: (m['mrp_per_base_unit'] as num).toDouble(),
        supplierId: m['supplier_id'] as String?,
        receivedAt: m['received_at'] as String,
      );
}

class CartItem {
  final Medicine medicine;
  UnitType unitType;
  int quantity;
  double itemDiscount;

  CartItem({
    required this.medicine,
    this.unitType = UnitType.base,
    this.quantity = 1,
    this.itemDiscount = 0,
  });

  int get totalBaseUnits => quantity * medicine.multiplierFor(unitType);
  double get unitPrice => medicine.mrpForUnit(unitType);
  double get grossTotal => unitPrice * quantity;
  double get netTotal => (grossTotal - itemDiscount).clamp(0, double.infinity).toDouble();
}

class Customer {
  final String id;
  final String name;
  final String phone;
  final String address;
  final double dueBalance;
  final String createdAt;

  const Customer({
    required this.id,
    required this.name,
    required this.phone,
    this.address = '',
    this.dueBalance = 0,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'phone': phone,
        'address': address,
        'due_balance': dueBalance,
        'created_at': createdAt,
      };

  factory Customer.fromMap(Map<String, dynamic> m) => Customer(
        id: m['id'] as String,
        name: m['name'] as String,
        phone: (m['phone'] as String?) ?? '',
        address: (m['address'] as String?) ?? '',
        dueBalance: (m['due_balance'] as num?)?.toDouble() ?? 0.0,
        createdAt: m['created_at'] as String,
      );
}

class Supplier {
  final String id;
  final String name;
  final String contactPerson;
  final String phone;
  final double dueBalance;
  final String createdAt;

  const Supplier({
    required this.id,
    required this.name,
    this.contactPerson = '',
    required this.phone,
    this.dueBalance = 0,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'contact_person': contactPerson,
        'phone': phone,
        'due_balance': dueBalance,
        'created_at': createdAt,
      };

  factory Supplier.fromMap(Map<String, dynamic> m) => Supplier(
        id: m['id'] as String,
        name: m['name'] as String,
        contactPerson: (m['contact_person'] as String?) ?? '',
        phone: (m['phone'] as String?) ?? '',
        dueBalance: (m['due_balance'] as num?)?.toDouble() ?? 0.0,
        createdAt: m['created_at'] as String,
      );
}

class Sale {
  final String id;
  final String invoiceNo;
  final String branchId;
  final String? customerId;
  final String customerName;
  final double subtotal;
  final double discount;
  final double netTotal;
  final double paidAmount;
  final double dueAmount;
  final double totalCogs;
  final String paymentMethod;
  final String soldAt;

  const Sale({
    required this.id,
    required this.invoiceNo,
    required this.branchId,
    this.customerId,
    required this.customerName,
    required this.subtotal,
    required this.discount,
    required this.netTotal,
    required this.paidAmount,
    required this.dueAmount,
    required this.totalCogs,
    required this.paymentMethod,
    required this.soldAt,
  });

  double get grossProfit => netTotal - totalCogs;

  Map<String, dynamic> toMap() => {
        'id': id,
        'invoice_no': invoiceNo,
        'branch_id': branchId,
        'customer_id': customerId,
        'customer_name': customerName,
        'subtotal': subtotal,
        'discount': discount,
        'net_total': netTotal,
        'paid_amount': paidAmount,
        'due_amount': dueAmount,
        'total_cogs': totalCogs,
        'payment_method': paymentMethod,
        'sold_at': soldAt,
      };

  factory Sale.fromMap(Map<String, dynamic> m) => Sale(
        id: m['id'] as String,
        invoiceNo: m['invoice_no'] as String,
        branchId: m['branch_id'] as String,
        customerId: m['customer_id'] as String?,
        customerName: (m['customer_name'] as String?) ?? 'Walk-in Customer',
        subtotal: (m['subtotal'] as num).toDouble(),
        discount: (m['discount'] as num).toDouble(),
        netTotal: (m['net_total'] as num).toDouble(),
        paidAmount: (m['paid_amount'] as num).toDouble(),
        dueAmount: (m['due_amount'] as num).toDouble(),
        totalCogs: (m['total_cogs'] as num).toDouble(),
        paymentMethod: (m['payment_method'] as String?) ?? 'Cash',
        soldAt: m['sold_at'] as String,
      );
}

class SaleItem {
  final String id;
  final String saleId;
  final String medicineId;
  final String medicineName;
  final String batchId;
  final String batchNumber;
  final String unitType;
  final int baseUnitsSold;
  final int returnedBaseUnits;
  final double unitMrpBase;
  final double realCostBase;
  final double lineDiscount;
  final double lineTotal;

  const SaleItem({
    required this.id,
    required this.saleId,
    required this.medicineId,
    required this.medicineName,
    required this.batchId,
    required this.batchNumber,
    required this.unitType,
    required this.baseUnitsSold,
    this.returnedBaseUnits = 0,
    required this.unitMrpBase,
    required this.realCostBase,
    required this.lineDiscount,
    required this.lineTotal,
  });

  int get returnableUnits => (baseUnitsSold - returnedBaseUnits).clamp(0, baseUnitsSold).toInt();

  Map<String, dynamic> toMap() => {
        'id': id,
        'sale_id': saleId,
        'medicine_id': medicineId,
        'medicine_name': medicineName,
        'batch_id': batchId,
        'batch_number': batchNumber,
        'unit_type': unitType,
        'base_units_sold': baseUnitsSold,
        'returned_base_units': returnedBaseUnits,
        'unit_mrp_base': unitMrpBase,
        'real_cost_base': realCostBase,
        'line_discount': lineDiscount,
        'line_total': lineTotal,
      };

  factory SaleItem.fromMap(Map<String, dynamic> m) => SaleItem(
        id: m['id'] as String,
        saleId: m['sale_id'] as String,
        medicineId: m['medicine_id'] as String,
        medicineName: m['medicine_name'] as String,
        batchId: m['batch_id'] as String,
        batchNumber: m['batch_number'] as String,
        unitType: m['unit_type'] as String,
        baseUnitsSold: m['base_units_sold'] as int,
        returnedBaseUnits: (m['returned_base_units'] as int?) ?? 0,
        unitMrpBase: (m['unit_mrp_base'] as num).toDouble(),
        realCostBase: (m['real_cost_base'] as num).toDouble(),
        lineDiscount: (m['line_discount'] as num).toDouble(),
        lineTotal: (m['line_total'] as num).toDouble(),
      );
}

class Purchase {
  final String id;
  final String purchaseNo;
  final String branchId;
  final String? supplierId;
  final String supplierName;
  final double totalAmount;
  final double paidAmount;
  final double dueAmount;
  final String purchasedAt;

  const Purchase({
    required this.id,
    required this.purchaseNo,
    required this.branchId,
    this.supplierId,
    required this.supplierName,
    required this.totalAmount,
    required this.paidAmount,
    required this.dueAmount,
    required this.purchasedAt,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'purchase_no': purchaseNo,
        'branch_id': branchId,
        'supplier_id': supplierId,
        'supplier_name': supplierName,
        'total_amount': totalAmount,
        'paid_amount': paidAmount,
        'due_amount': dueAmount,
        'purchased_at': purchasedAt,
      };

  factory Purchase.fromMap(Map<String, dynamic> m) => Purchase(
        id: m['id'] as String,
        purchaseNo: m['purchase_no'] as String,
        branchId: m['branch_id'] as String,
        supplierId: m['supplier_id'] as String?,
        supplierName: m['supplier_name'] as String,
        totalAmount: (m['total_amount'] as num).toDouble(),
        paidAmount: (m['paid_amount'] as num).toDouble(),
        dueAmount: (m['due_amount'] as num).toDouble(),
        purchasedAt: m['purchased_at'] as String,
      );
}

class LedgerTransaction {
  final String id;
  final String partyType; // 'customer' | 'supplier'
  final String partyId;
  final String partyName;
  final String branchId;
  final String txType; // 'sale_due' | 'collection' | 'purchase_due' | 'payment' | 'return_adj'
  final double amount;
  final String note;
  final String createdAt;

  const LedgerTransaction({
    required this.id,
    required this.partyType,
    required this.partyId,
    required this.partyName,
    required this.branchId,
    required this.txType,
    required this.amount,
    required this.note,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'party_type': partyType,
        'party_id': partyId,
        'party_name': partyName,
        'branch_id': branchId,
        'tx_type': txType,
        'amount': amount,
        'note': note,
        'created_at': createdAt,
      };

  factory LedgerTransaction.fromMap(Map<String, dynamic> m) => LedgerTransaction(
        id: m['id'] as String,
        partyType: m['party_type'] as String,
        partyId: m['party_id'] as String,
        partyName: m['party_name'] as String,
        branchId: m['branch_id'] as String,
        txType: m['tx_type'] as String,
        amount: (m['amount'] as num).toDouble(),
        note: (m['note'] as String?) ?? '',
        createdAt: m['created_at'] as String,
      );
}

class ReturnRecord {
  final String id;
  final String returnType; // 'sale' | 'purchase'
  final String referenceId;
  final String branchId;
  final String medicineId;
  final String medicineName;
  final String batchId;
  final int quantityBaseUnits;
  final double amount;
  final String reason;
  final String returnedAt;

  const ReturnRecord({
    required this.id,
    required this.returnType,
    required this.referenceId,
    required this.branchId,
    required this.medicineId,
    required this.medicineName,
    required this.batchId,
    required this.quantityBaseUnits,
    required this.amount,
    required this.reason,
    required this.returnedAt,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'return_type': returnType,
        'reference_id': referenceId,
        'branch_id': branchId,
        'medicine_id': medicineId,
        'medicine_name': medicineName,
        'batch_id': batchId,
        'quantity_base_units': quantityBaseUnits,
        'amount': amount,
        'reason': reason,
        'returned_at': returnedAt,
      };

  factory ReturnRecord.fromMap(Map<String, dynamic> m) => ReturnRecord(
        id: m['id'] as String,
        returnType: m['return_type'] as String,
        referenceId: m['reference_id'] as String,
        branchId: m['branch_id'] as String,
        medicineId: m['medicine_id'] as String,
        medicineName: m['medicine_name'] as String,
        batchId: m['batch_id'] as String,
        quantityBaseUnits: m['quantity_base_units'] as int,
        amount: (m['amount'] as num).toDouble(),
        reason: (m['reason'] as String?) ?? '',
        returnedAt: m['returned_at'] as String,
      );
}

class Expense {
  final String id;
  final String branchId;
  final String category;
  final String title;
  final double amount;
  final String spentAt;

  const Expense({
    required this.id,
    required this.branchId,
    required this.category,
    required this.title,
    required this.amount,
    required this.spentAt,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'branch_id': branchId,
        'category': category,
        'title': title,
        'amount': amount,
        'spent_at': spentAt,
      };

  factory Expense.fromMap(Map<String, dynamic> m) => Expense(
        id: m['id'] as String,
        branchId: m['branch_id'] as String,
        category: m['category'] as String,
        title: m['title'] as String,
        amount: (m['amount'] as num).toDouble(),
        spentAt: m['spent_at'] as String,
      );
}

class Employee {
  final String id;
  final String branchId;
  final String name;
  final String role;
  final String phone;
  final double monthlySalary;
  final String joinedAt;
  final bool isActive;

  const Employee({
    required this.id,
    required this.branchId,
    required this.name,
    required this.role,
    required this.phone,
    required this.monthlySalary,
    required this.joinedAt,
    this.isActive = true,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'branch_id': branchId,
        'name': name,
        'role': role,
        'phone': phone,
        'monthly_salary': monthlySalary,
        'joined_at': joinedAt,
        'is_active': isActive ? 1 : 0,
      };

  factory Employee.fromMap(Map<String, dynamic> m) => Employee(
        id: m['id'] as String,
        branchId: m['branch_id'] as String,
        name: m['name'] as String,
        role: m['role'] as String,
        phone: (m['phone'] as String?) ?? '',
        monthlySalary: (m['monthly_salary'] as num).toDouble(),
        joinedAt: m['joined_at'] as String,
        isActive: (m['is_active'] as int? ?? 1) == 1,
      );
}

class AttendanceLog {
  final String id;
  final String employeeId;
  final String employeeName;
  final String branchId;
  final String shiftDate;
  final String status; // Present, Late, Leave
  final String checkInTime;

  const AttendanceLog({
    required this.id,
    required this.employeeId,
    required this.employeeName,
    required this.branchId,
    required this.shiftDate,
    required this.status,
    required this.checkInTime,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'employee_id': employeeId,
        'employee_name': employeeName,
        'branch_id': branchId,
        'shift_date': shiftDate,
        'status': status,
        'check_in_time': checkInTime,
      };

  factory AttendanceLog.fromMap(Map<String, dynamic> m) => AttendanceLog(
        id: m['id'] as String,
        employeeId: m['employee_id'] as String,
        employeeName: m['employee_name'] as String,
        branchId: m['branch_id'] as String,
        shiftDate: m['shift_date'] as String,
        status: m['status'] as String,
        checkInTime: m['check_in_time'] as String,
      );
}

class SyncQueueItem {
  final String id;
  final String entity;
  final String recordId;
  final String operation;
  final String payloadJson;
  final String createdAt;
  final int synced;
  final int retryCount;
  final String? lastError;

  const SyncQueueItem({
    required this.id,
    required this.entity,
    required this.recordId,
    required this.operation,
    required this.payloadJson,
    required this.createdAt,
    this.synced = 0,
    this.retryCount = 0,
    this.lastError,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'entity': entity,
        'record_id': recordId,
        'operation': operation,
        'payload_json': payloadJson,
        'created_at': createdAt,
        'synced': synced,
        'retry_count': retryCount,
        'last_error': lastError,
      };

  factory SyncQueueItem.fromMap(Map<String, dynamic> m) => SyncQueueItem(
        id: m['id'] as String,
        entity: m['entity'] as String,
        recordId: m['record_id'] as String,
        operation: m['operation'] as String,
        payloadJson: m['payload_json'] as String,
        createdAt: m['created_at'] as String,
        synced: (m['synced'] as int?) ?? 0,
        retryCount: (m['retry_count'] as int?) ?? 0,
        lastError: m['last_error'] as String?,
      );
}

class SubscriptionSummary {
  final int activeBranches;
  final double baseBranchFee;
  final int extraBranches;
  final double extraBranchFee;
  final double totalMonthlyFee;

  const SubscriptionSummary({
    required this.activeBranches,
    required this.baseBranchFee,
    required this.extraBranches,
    required this.extraBranchFee,
    required this.totalMonthlyFee,
  });
}

class FinancialReport {
  final double grossSales;
  final double totalDiscounts;
  final double salesReturns;
  final double netSales;
  final double totalCogs;
  final double grossProfit;
  final double totalExpenses;
  final double netProfit;
  final double cashCollected;
  final double dueCreated;
  final double dueCollected;
  final double supplierPayments;
  final double inventoryValueRealCost;
  final double inventoryValueMrp;

  const FinancialReport({
    required this.grossSales,
    required this.totalDiscounts,
    required this.salesReturns,
    required this.netSales,
    required this.totalCogs,
    required this.grossProfit,
    required this.totalExpenses,
    required this.netProfit,
    required this.cashCollected,
    required this.dueCreated,
    required this.dueCollected,
    required this.supplierPayments,
    required this.inventoryValueRealCost,
    required this.inventoryValueMrp,
  });

  double get grossMarginPercent => netSales <= 0 ? 0 : (grossProfit / netSales) * 100;
}
