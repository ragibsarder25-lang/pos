import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class DatabaseHelper {
  DatabaseHelper._internal();
  static final DatabaseHelper instance = DatabaseHelper._internal();

  static const _dbName = 'pharmacare_bd_v1.db';
  static const _dbVersion = 1;

  Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final fullPath = p.join(dbPath, _dbName);
    return openDatabase(
      fullPath,
      version: _dbVersion,
      onCreate: _onCreate,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE branches (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        address TEXT,
        phone TEXT,
        is_active INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE medicines (
        id TEXT PRIMARY KEY,
        brand_name TEXT NOT NULL,
        generic_name TEXT NOT NULL,
        strength TEXT,
        dosage_form TEXT,
        manufacturer TEXT,
        category TEXT,
        barcode TEXT,
        base_unit_name TEXT NOT NULL DEFAULT 'Tab',
        strip_size INTEGER NOT NULL DEFAULT 10,
        box_size INTEGER NOT NULL DEFAULT 100,
        default_purchase_rate_base REAL NOT NULL,
        mrp_per_base_unit REAL NOT NULL,
        reorder_level_base INTEGER NOT NULL DEFAULT 50,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE medicine_batches (
        id TEXT PRIMARY KEY,
        branch_id TEXT NOT NULL,
        medicine_id TEXT NOT NULL,
        batch_number TEXT NOT NULL,
        expiry_date TEXT NOT NULL,
        quantity_base_units INTEGER NOT NULL,
        real_cost_per_base_unit REAL NOT NULL,
        mrp_per_base_unit REAL NOT NULL,
        supplier_id TEXT,
        received_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE customers (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        phone TEXT,
        address TEXT,
        due_balance REAL NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE suppliers (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        contact_person TEXT,
        phone TEXT,
        due_balance REAL NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE sales (
        id TEXT PRIMARY KEY,
        invoice_no TEXT NOT NULL,
        branch_id TEXT NOT NULL,
        customer_id TEXT,
        customer_name TEXT,
        subtotal REAL NOT NULL,
        discount REAL NOT NULL,
        net_total REAL NOT NULL,
        paid_amount REAL NOT NULL,
        due_amount REAL NOT NULL,
        total_cogs REAL NOT NULL,
        payment_method TEXT,
        sold_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE sale_items (
        id TEXT PRIMARY KEY,
        sale_id TEXT NOT NULL,
        medicine_id TEXT NOT NULL,
        medicine_name TEXT NOT NULL,
        batch_id TEXT NOT NULL,
        batch_number TEXT NOT NULL,
        unit_type TEXT NOT NULL,
        base_units_sold INTEGER NOT NULL,
        returned_base_units INTEGER NOT NULL DEFAULT 0,
        unit_mrp_base REAL NOT NULL,
        real_cost_base REAL NOT NULL,
        line_discount REAL NOT NULL,
        line_total REAL NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE purchases (
        id TEXT PRIMARY KEY,
        purchase_no TEXT NOT NULL,
        branch_id TEXT NOT NULL,
        supplier_id TEXT,
        supplier_name TEXT NOT NULL,
        total_amount REAL NOT NULL,
        paid_amount REAL NOT NULL,
        due_amount REAL NOT NULL,
        purchased_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE purchase_items (
        id TEXT PRIMARY KEY,
        purchase_id TEXT NOT NULL,
        medicine_id TEXT NOT NULL,
        medicine_name TEXT NOT NULL,
        batch_id TEXT NOT NULL,
        unit_type TEXT NOT NULL,
        paid_qty INTEGER NOT NULL,
        free_qty INTEGER NOT NULL,
        total_base_units INTEGER NOT NULL,
        rate_per_unit REAL NOT NULL,
        discount_amount REAL NOT NULL,
        vat_amount REAL NOT NULL,
        real_cost_per_base_unit REAL NOT NULL,
        line_total REAL NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE ledger_transactions (
        id TEXT PRIMARY KEY,
        party_type TEXT NOT NULL,
        party_id TEXT NOT NULL,
        party_name TEXT NOT NULL,
        branch_id TEXT NOT NULL,
        tx_type TEXT NOT NULL,
        amount REAL NOT NULL,
        note TEXT,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE returns (
        id TEXT PRIMARY KEY,
        return_type TEXT NOT NULL,
        reference_id TEXT NOT NULL,
        branch_id TEXT NOT NULL,
        medicine_id TEXT NOT NULL,
        medicine_name TEXT NOT NULL,
        batch_id TEXT NOT NULL,
        quantity_base_units INTEGER NOT NULL,
        amount REAL NOT NULL,
        reason TEXT,
        returned_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE expenses (
        id TEXT PRIMARY KEY,
        branch_id TEXT NOT NULL,
        category TEXT NOT NULL,
        title TEXT NOT NULL,
        amount REAL NOT NULL,
        spent_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE employees (
        id TEXT PRIMARY KEY,
        branch_id TEXT NOT NULL,
        name TEXT NOT NULL,
        role TEXT NOT NULL,
        phone TEXT,
        monthly_salary REAL NOT NULL,
        joined_at TEXT NOT NULL,
        is_active INTEGER NOT NULL DEFAULT 1
      )
    ''');

    await db.execute('''
      CREATE TABLE attendance_logs (
        id TEXT PRIMARY KEY,
        employee_id TEXT NOT NULL,
        employee_name TEXT NOT NULL,
        branch_id TEXT NOT NULL,
        shift_date TEXT NOT NULL,
        status TEXT NOT NULL,
        check_in_time TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE sync_queue (
        id TEXT PRIMARY KEY,
        entity TEXT NOT NULL,
        record_id TEXT NOT NULL,
        operation TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        created_at TEXT NOT NULL,
        synced INTEGER NOT NULL DEFAULT 0,
        retry_count INTEGER NOT NULL DEFAULT 0,
        last_error TEXT
      )
    ''');

    await db.execute('CREATE INDEX idx_batches_branch_med ON medicine_batches(branch_id, medicine_id)');
    await db.execute('CREATE INDEX idx_sales_branch_date ON sales(branch_id, sold_at)');
    await db.execute('CREATE INDEX idx_sync_pending ON sync_queue(synced, created_at)');

    await _seedInitialData(db);
  }

  Future<void> _seedInitialData(Database db) async {
    final now = DateTime.now();
    final nowIso = now.toIso8601String();
    String datePlusDays(int days) {
      final d = now.add(Duration(days: days));
      return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    }

    final batch = db.batch();

    // 1. Seed Branches
    batch.insert('branches', {
      'id': 'br_main',
      'name': 'Main Branch - Dhanmondi',
      'address': 'House 18, Satmasjid Road, Dhanmondi, Dhaka',
      'phone': '01711-000111',
      'is_active': 1,
      'created_at': nowIso,
    });
    batch.insert('branches', {
      'id': 'br_mirpur',
      'name': 'Mirpur-10 Branch',
      'address': 'Plot 4, Rokeya Sarani, Mirpur-10, Dhaka',
      'phone': '01711-000222',
      'is_active': 1,
      'created_at': nowIso,
    });

    // 2. Seed Centralized Bangladesh Medicine Catalog
    final medicines = [
      {
        'id': 'med_napa_500',
        'brand_name': 'Napa 500mg',
        'generic_name': 'Paracetamol',
        'strength': '500mg',
        'dosage_form': 'Tablet',
        'manufacturer': 'Beximco Pharmaceuticals',
        'category': 'Analgesic & Antipyretic',
        'barcode': '8901000001011',
        'base_unit_name': 'Tab',
        'strip_size': 10,
        'box_size': 500,
        'default_purchase_rate_base': 0.92,
        'mrp_per_base_unit': 1.20,
        'reorder_level_base': 200,
        'updated_at': nowIso,
      },
      {
        'id': 'med_napa_extra',
        'brand_name': 'Napa Extra',
        'generic_name': 'Paracetamol + Caffeine',
        'strength': '500mg + 65mg',
        'dosage_form': 'Tablet',
        'manufacturer': 'Beximco Pharmaceuticals',
        'category': 'Analgesic',
        'barcode': '8901000001028',
        'base_unit_name': 'Tab',
        'strip_size': 10,
        'box_size': 200,
        'default_purchase_rate_base': 1.95,
        'mrp_per_base_unit': 2.50,
        'reorder_level_base': 100,
        'updated_at': nowIso,
      },
      {
        'id': 'med_seclo_20',
        'brand_name': 'Seclo 20mg',
        'generic_name': 'Omeprazole',
        'strength': '20mg',
        'dosage_form': 'Capsule',
        'manufacturer': 'Square Pharmaceuticals',
        'category': 'Gastrointestinal (PPI)',
        'barcode': '8901000001035',
        'base_unit_name': 'Cap',
        'strip_size': 10,
        'box_size': 120,
        'default_purchase_rate_base': 4.80,
        'mrp_per_base_unit': 6.00,
        'reorder_level_base': 100,
        'updated_at': nowIso,
      },
      {
        'id': 'med_sergel_20',
        'brand_name': 'Sergel 20mg',
        'generic_name': 'Esomeprazole',
        'strength': '20mg',
        'dosage_form': 'Capsule',
        'manufacturer': 'Healthcare Pharmaceuticals',
        'category': 'Gastrointestinal (PPI)',
        'barcode': '8901000001042',
        'base_unit_name': 'Cap',
        'strip_size': 10,
        'box_size': 100,
        'default_purchase_rate_base': 5.40,
        'mrp_per_base_unit': 7.00,
        'reorder_level_base': 100,
        'updated_at': nowIso,
      },
      {
        'id': 'med_maxpro_20',
        'brand_name': 'Maxpro 20mg',
        'generic_name': 'Esomeprazole',
        'strength': '20mg',
        'dosage_form': 'MUPS Tablet',
        'manufacturer': 'Renata Limited',
        'category': 'Gastrointestinal (PPI)',
        'barcode': '8901000001059',
        'base_unit_name': 'Tab',
        'strip_size': 14,
        'box_size': 140,
        'default_purchase_rate_base': 5.50,
        'mrp_per_base_unit': 7.00,
        'reorder_level_base': 70,
        'updated_at': nowIso,
      },
      {
        'id': 'med_monas_10',
        'brand_name': 'Monas 10mg',
        'generic_name': 'Montelukast',
        'strength': '10mg',
        'dosage_form': 'Tablet',
        'manufacturer': 'ACME Laboratories',
        'category': 'Respiratory',
        'barcode': '8901000001066',
        'base_unit_name': 'Tab',
        'strip_size': 10,
        'box_size': 50,
        'default_purchase_rate_base': 13.80,
        'mrp_per_base_unit': 17.50,
        'reorder_level_base': 50,
        'updated_at': nowIso,
      },
      {
        'id': 'med_fexo_120',
        'brand_name': 'Fexo 120mg',
        'generic_name': 'Fexofenadine',
        'strength': '120mg',
        'dosage_form': 'Tablet',
        'manufacturer': 'Square Pharmaceuticals',
        'category': 'Antihistamine',
        'barcode': '8901000001073',
        'base_unit_name': 'Tab',
        'strip_size': 10,
        'box_size': 50,
        'default_purchase_rate_base': 7.10,
        'mrp_per_base_unit': 9.00,
        'reorder_level_base': 50,
        'updated_at': nowIso,
      },
      {
        'id': 'med_alatrol_10',
        'brand_name': 'Alatrol 10mg',
        'generic_name': 'Cetirizine',
        'strength': '10mg',
        'dosage_form': 'Tablet',
        'manufacturer': 'Square Pharmaceuticals',
        'category': 'Antihistamine',
        'barcode': '8901000001080',
        'base_unit_name': 'Tab',
        'strip_size': 10,
        'box_size': 100,
        'default_purchase_rate_base': 2.25,
        'mrp_per_base_unit': 3.00,
        'reorder_level_base': 80,
        'updated_at': nowIso,
      },
      {
        'id': 'med_azithrocin_500',
        'brand_name': 'Azithrocin 500mg',
        'generic_name': 'Azithromycin',
        'strength': '500mg',
        'dosage_form': 'Tablet',
        'manufacturer': 'Square Pharmaceuticals',
        'category': 'Antibiotic',
        'barcode': '8901000001097',
        'base_unit_name': 'Tab',
        'strip_size': 6,
        'box_size': 18,
        'default_purchase_rate_base': 27.50,
        'mrp_per_base_unit': 35.00,
        'reorder_level_base': 30,
        'updated_at': nowIso,
      },
      {
        'id': 'med_comet_500',
        'brand_name': 'Comet 500mg',
        'generic_name': 'Metformin HCl',
        'strength': '500mg',
        'dosage_form': 'Tablet',
        'manufacturer': 'Square Pharmaceuticals',
        'category': 'Antidiabetic',
        'barcode': '8901000001103',
        'base_unit_name': 'Tab',
        'strip_size': 10,
        'box_size': 100,
        'default_purchase_rate_base': 3.10,
        'mrp_per_base_unit': 4.00,
        'reorder_level_base': 100,
        'updated_at': nowIso,
      },
      {
        'id': 'med_bizoran_5_20',
        'brand_name': 'Bizoran 5/20',
        'generic_name': 'Amlodipine + Olmesartan',
        'strength': '5mg + 20mg',
        'dosage_form': 'Tablet',
        'manufacturer': 'Beximco Pharmaceuticals',
        'category': 'Cardiovascular',
        'barcode': '8901000001110',
        'base_unit_name': 'Tab',
        'strip_size': 10,
        'box_size': 30,
        'default_purchase_rate_base': 14.20,
        'mrp_per_base_unit': 18.00,
        'reorder_level_base': 40,
        'updated_at': nowIso,
      },
      {
        'id': 'med_orsaline_n',
        'brand_name': 'Orsaline-N',
        'generic_name': 'Oral Rehydration Salts',
        'strength': '10.25g',
        'dosage_form': 'Sachet',
        'manufacturer': 'SMC Enterprise',
        'category': 'Electrolytes',
        'barcode': '8901000001127',
        'base_unit_name': 'Sachet',
        'strip_size': 1,
        'box_size': 25,
        'default_purchase_rate_base': 4.70,
        'mrp_per_base_unit': 6.00,
        'reorder_level_base': 50,
        'updated_at': nowIso,
      },
    ];

    for (final med in medicines) {
      batch.insert('medicines', med);
    }

    // 3. Seed Suppliers & Customers
    batch.insert('suppliers', {
      'id': 'sup_square',
      'name': 'Square Pharma Depot (Dhaka)',
      'contact_person': 'Kamrul Hasan',
      'phone': '01712-445566',
      'due_balance': 4500.0,
      'created_at': nowIso,
    });
    batch.insert('suppliers', {
      'id': 'sup_beximco',
      'name': 'Beximco Distributors Ltd.',
      'contact_person': 'Tariqul Islam',
      'phone': '01819-778899',
      'due_balance': 2200.0,
      'created_at': nowIso,
    });

    batch.insert('customers', {
      'id': 'cust_rahim',
      'name': 'Md. Abdur Rahim',
      'phone': '01715-334455',
      'address': 'Road 7A, Dhanmondi',
      'due_balance': 350.0,
      'created_at': nowIso,
    });
    batch.insert('customers', {
      'id': 'cust_nusrat',
      'name': 'Nusrat Jahan',
      'phone': '01911-223344',
      'address': 'Kalabagan, Dhaka',
      'due_balance': 0.0,
      'created_at': nowIso,
    });

    // 4. Seed Multi-Batch Inventory with FEFO & Near-Expiry Examples
    final batches = [
      // Napa 500mg (two batches to demonstrate FEFO!)
      {
        'id': 'bat_napa_1',
        'branch_id': 'br_main',
        'medicine_id': 'med_napa_500',
        'batch_number': 'NP-2409A',
        'expiry_date': datePlusDays(22), // Expiring soon! FEFO picks this first
        'quantity_base_units': 140,
        'real_cost_per_base_unit': 0.85,
        'mrp_per_base_unit': 1.20,
        'supplier_id': 'sup_beximco',
        'received_at': nowIso,
      },
      {
        'id': 'bat_napa_2',
        'branch_id': 'br_main',
        'medicine_id': 'med_napa_500',
        'batch_number': 'NP-2506B',
        'expiry_date': datePlusDays(420),
        'quantity_base_units': 600,
        'real_cost_per_base_unit': 0.88,
        'mrp_per_base_unit': 1.20,
        'supplier_id': 'sup_beximco',
        'received_at': nowIso,
      },
      {
        'id': 'bat_seclo_1',
        'branch_id': 'br_main',
        'medicine_id': 'med_seclo_20',
        'batch_number': 'SC-8812',
        'expiry_date': datePlusDays(75), // Within 90 days
        'quantity_base_units': 240,
        'real_cost_per_base_unit': 4.40, // reflects bonus goods
        'mrp_per_base_unit': 6.00,
        'supplier_id': 'sup_square',
        'received_at': nowIso,
      },
      {
        'id': 'bat_sergel_1',
        'branch_id': 'br_main',
        'medicine_id': 'med_sergel_20',
        'batch_number': 'SG-3101',
        'expiry_date': datePlusDays(310),
        'quantity_base_units': 300,
        'real_cost_per_base_unit': 5.10,
        'mrp_per_base_unit': 7.00,
        'supplier_id': 'sup_square',
        'received_at': nowIso,
      },
      {
        'id': 'bat_monas_1',
        'branch_id': 'br_main',
        'medicine_id': 'med_monas_10',
        'batch_number': 'MN-1092',
        'expiry_date': datePlusDays(260),
        'quantity_base_units': 120,
        'real_cost_per_base_unit': 13.50,
        'mrp_per_base_unit': 17.50,
        'supplier_id': 'sup_square',
        'received_at': nowIso,
      },
      {
        'id': 'bat_comet_1',
        'branch_id': 'br_main',
        'medicine_id': 'med_comet_500',
        'batch_number': 'CM-5521',
        'expiry_date': datePlusDays(390),
        'quantity_base_units': 250,
        'real_cost_per_base_unit': 2.95,
        'mrp_per_base_unit': 4.00,
        'supplier_id': 'sup_square',
        'received_at': nowIso,
      },
      {
        'id': 'bat_bizoran_1',
        'branch_id': 'br_main',
        'medicine_id': 'med_bizoran_5_20',
        'batch_number': 'BZ-2110',
        'expiry_date': datePlusDays(240),
        'quantity_base_units': 90,
        'real_cost_per_base_unit': 13.80,
        'mrp_per_base_unit': 18.00,
        'supplier_id': 'sup_beximco',
        'received_at': nowIso,
      },
      {
        'id': 'bat_azithro_1',
        'branch_id': 'br_main',
        'medicine_id': 'med_azithrocin_500',
        'batch_number': 'AZ-902',
        'expiry_date': datePlusDays(180),
        'quantity_base_units': 24, // Low stock (< 30)
        'real_cost_per_base_unit': 26.50,
        'mrp_per_base_unit': 35.00,
        'supplier_id': 'sup_square',
        'received_at': nowIso,
      },
      {
        'id': 'bat_orsaline_1',
        'branch_id': 'br_main',
        'medicine_id': 'med_orsaline_n',
        'batch_number': 'OR-7741',
        'expiry_date': datePlusDays(500),
        'quantity_base_units': 150,
        'real_cost_per_base_unit': 4.50,
        'mrp_per_base_unit': 6.00,
        'supplier_id': 'sup_square',
        'received_at': nowIso,
      },
      // Mirpur Branch Stock
      {
        'id': 'bat_mirpur_napa',
        'branch_id': 'br_mirpur',
        'medicine_id': 'med_napa_500',
        'batch_number': 'NP-M102',
        'expiry_date': datePlusDays(360),
        'quantity_base_units': 500,
        'real_cost_per_base_unit': 0.88,
        'mrp_per_base_unit': 1.20,
        'supplier_id': 'sup_beximco',
        'received_at': nowIso,
      },
      {
        'id': 'bat_mirpur_seclo',
        'branch_id': 'br_mirpur',
        'medicine_id': 'med_seclo_20',
        'batch_number': 'SC-M201',
        'expiry_date': datePlusDays(280),
        'quantity_base_units': 180,
        'real_cost_per_base_unit': 4.60,
        'mrp_per_base_unit': 6.00,
        'supplier_id': 'sup_square',
        'received_at': nowIso,
      },
    ];

    for (final b in batches) {
      batch.insert('medicine_batches', b);
    }

    // 5. Seed Employees
    batch.insert('employees', {
      'id': 'emp_owner',
      'branch_id': 'br_main',
      'name': 'Dr. Tanvir Ahmed',
      'role': 'Owner / Chief Pharmacist',
      'phone': '01711-112233',
      'monthly_salary': 45000.0,
      'joined_at': datePlusDays(-365),
      'is_active': 1,
    });
    batch.insert('employees', {
      'id': 'emp_sales1',
      'branch_id': 'br_main',
      'name': 'Mahmudul Hasan',
      'role': 'Senior Salesman',
      'phone': '01812-334455',
      'monthly_salary': 18000.0,
      'joined_at': datePlusDays(-180),
      'is_active': 1,
    });
    batch.insert('employees', {
      'id': 'emp_sales2',
      'branch_id': 'br_mirpur',
      'name': 'Farhana Akter',
      'role': 'Pharmacist',
      'phone': '01611-998877',
      'monthly_salary': 22000.0,
      'joined_at': datePlusDays(-90),
      'is_active': 1,
    });

    // 6. Seed Sample Expense
    batch.insert('expenses', {
      'id': 'exp_1',
      'branch_id': 'br_main',
      'category': 'Utilities',
      'title': 'Shop Electricity & AC Bill',
      'amount': 3200.0,
      'spent_at': nowIso,
    });

    await batch.commit(noResult: true);
  }
}
