// lib/data/database/database_helper.dart
// ─────────────────────────────────────────────────────────────
// Owns the SQLite connection. Nothing else opens the DB.
// All schema changes go through _onUpgrade.

import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../../core/constants.dart';
import '../product_tax_rates.dart';

class DatabaseHelper {
  DatabaseHelper._();
  static final DatabaseHelper instance = DatabaseHelper._();

  Database? _db;

  Future<Database> get database async {
    _db ??= await _initDb();
    return _db!;
  }

  Future<Database> _initDb() async {
    final path = join(await getDatabasesPath(), AppConstants.dbName);
    return openDatabase(
      path,
      version: AppConstants.dbVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.transaction((txn) async {
      // ── categories ──────────────────────────────────────────
      await txn.execute('''
        CREATE TABLE categories (
          id         INTEGER PRIMARY KEY AUTOINCREMENT,
          name       TEXT    NOT NULL,
          icon_key   TEXT    NOT NULL DEFAULT 'grid_view',
          color_hex  TEXT    NOT NULL DEFAULT '#1A6B3A',
          sort_order INTEGER NOT NULL DEFAULT 0
        )
      ''');

      // ── customers ────────────────────────────────────────────
      await txn.execute('''
        CREATE TABLE customers (
          id         INTEGER PRIMARY KEY AUTOINCREMENT,
          name       TEXT    NOT NULL,
          mobile     TEXT    NOT NULL UNIQUE,
          created_at TEXT    NOT NULL
        )
      ''');

      // ── products ─────────────────────────────────────────────
      await txn.execute('''
        CREATE TABLE products (
          id              INTEGER PRIMARY KEY AUTOINCREMENT,
          name            TEXT    NOT NULL,
          price_paise     INTEGER NOT NULL,
          category_id     INTEGER NOT NULL,
          unit            TEXT    NOT NULL DEFAULT 'piece',
          barcode         TEXT,
          is_weight_based INTEGER NOT NULL DEFAULT 0,
          image_path      TEXT,
          is_active       INTEGER NOT NULL DEFAULT 1,
          tax_rate_bps    INTEGER NOT NULL DEFAULT 500,
          FOREIGN KEY (category_id) REFERENCES categories(id)
        )
      ''');

      await txn.execute('CREATE INDEX idx_products_category ON products(category_id)');
      await txn.execute('CREATE INDEX idx_products_barcode  ON products(barcode)');
      await txn.execute('CREATE INDEX idx_products_name     ON products(name)');
      await txn.execute('CREATE INDEX idx_products_active   ON products(is_active)');

      // ── orders ───────────────────────────────────────────────
      await txn.execute('''
        CREATE TABLE orders (
          id             INTEGER PRIMARY KEY AUTOINCREMENT,
          customer_id    INTEGER REFERENCES customers(id),
          subtotal_paise INTEGER NOT NULL,
          tax_paise      INTEGER NOT NULL DEFAULT 0,
          discount_paise INTEGER NOT NULL DEFAULT 0,
          total_paise    INTEGER NOT NULL,
          payment_mode   TEXT    NOT NULL,
          is_void        INTEGER NOT NULL DEFAULT 0,
          created_at     TEXT    NOT NULL
        )
      ''');

      await txn.execute('CREATE INDEX idx_orders_created  ON orders(created_at)');
      await txn.execute('CREATE INDEX idx_orders_customer ON orders(customer_id)');
      await txn.execute('CREATE INDEX idx_orders_void     ON orders(is_void)');

      // ── order_items ──────────────────────────────────────────
      await txn.execute('''
        CREATE TABLE order_items (
          id               INTEGER PRIMARY KEY AUTOINCREMENT,
          order_id         INTEGER NOT NULL,
          product_id       INTEGER NOT NULL,
          product_name     TEXT    NOT NULL,
          qty_milli        INTEGER NOT NULL,
          unit_price_paise INTEGER NOT NULL,
          line_total_paise INTEGER NOT NULL,
          FOREIGN KEY (order_id) REFERENCES orders(id)
        )
      ''');

      await txn.execute('CREATE INDEX idx_order_items_order ON order_items(order_id)');

      await _seedData(txn);
    });
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute(
        'ALTER TABLE products ADD COLUMN tax_rate_bps INTEGER NOT NULL DEFAULT 500',
      );
      await db.execute('''
        CREATE TABLE customers (
          id         INTEGER PRIMARY KEY AUTOINCREMENT,
          name       TEXT    NOT NULL,
          mobile     TEXT    NOT NULL UNIQUE,
          created_at TEXT    NOT NULL
        )
      ''');
      await db.execute('CREATE INDEX idx_customers_mobile ON customers(mobile)');
      await db.execute(
        'ALTER TABLE orders ADD COLUMN customer_id INTEGER REFERENCES customers(id)',
      );
      await db.execute('CREATE INDEX idx_orders_customer ON orders(customer_id)');

      final rows = await db.query('products', columns: ['name']);
      for (final row in rows) {
        final name = row['name'] as String;
        final bps = taxRateBpsForProductName(name);
        await db.update(
          'products',
          {'tax_rate_bps': bps},
          where: 'name = ?',
          whereArgs: [name],
        );
      }
    }

    if (oldVersion < 3) {
      // Backfill images for existing installs
      final rows = await db.query('products', columns: ['id', 'name', 'image_path']);
      for (final row in rows) {
        final id   = row['id'] as int;
        final name = row['name'] as String;
        final cur  = row['image_path'] as String?;
        if (cur != null && cur.isNotEmpty) continue;
        final path = imageUrlForProduct(name);
        if (path == null) continue;
        await db.update('products', {'image_path': path}, where: 'id = ?', whereArgs: [id]);
      }
    }

    if (oldVersion < 4) {
      // Replace old asset:// paths with new asset paths
      final rows = await db.query('products', columns: ['id', 'name', 'image_path']);
      for (final row in rows) {
        final id   = row['id'] as int;
        final name = row['name'] as String;
        final cur  = row['image_path'] as String?;
        final isSeedAsset = cur != null && cur.startsWith('assets/images/products/');
        if (!isSeedAsset) continue;
        final path = imageUrlForProduct(name);
        if (path == null) continue;
        await db.update('products', {'image_path': path}, where: 'id = ?', whereArgs: [id]);
      }
    }

    if (oldVersion < 5) {
      // Fill any remaining NULL image_path rows
      final rows = await db.query('products', columns: ['id', 'name', 'image_path']);
      for (final row in rows) {
        final id   = row['id'] as int;
        final name = row['name'] as String;
        final cur  = row['image_path'] as String?;
        if (cur != null && cur.isNotEmpty) continue;
        final path = imageUrlForProduct(name);
        if (path == null) continue;
        await db.update('products', {'image_path': path}, where: 'id = ?', whereArgs: [id]);
      }
    }

    // ── v6: Replace ALL old network URLs with local asset paths ──────────
    // This fixes the "images not showing" bug on devices without internet.
    if (oldVersion < 6) {
      final rows = await db.query('products', columns: ['id', 'name', 'image_path']);
      for (final row in rows) {
        final id   = row['id'] as int;
        final name = row['name'] as String;
        final cur  = row['image_path'] as String?;
        // Replace any http/https URL or missing image with a local asset path
        final isNetworkUrl = cur != null && (cur.startsWith('http://') || cur.startsWith('https://'));
        final isMissing    = cur == null || cur.isEmpty;
        if (!isNetworkUrl && !isMissing) continue;
        final assetPath = imageUrlForProduct(name);
        if (assetPath == null) continue;
        await db.update('products', {'image_path': assetPath}, where: 'id = ?', whereArgs: [id]);
      }
    }

    // ── v7: Update asset filenames to current set ───────────────────────
    if (oldVersion < 7) {
      final rows = await db.query('products', columns: ['id', 'name']);
      for (final row in rows) {
        final id = row['id'] as int;
        final name = row['name'] as String;
        final assetPath = imageUrlForProduct(name);
        if (assetPath == null) continue;
        await db.update('products', {'image_path': assetPath}, where: 'id = ?', whereArgs: [id]);
      }
    }
  }

  // ─────────────────────────────────────────────────────────────
  //  IMAGE MAP
  //  • Returns local Flutter asset paths (assets/images/products/*)
  //  • Works OFFLINE — no internet required.
  //  • You must add the images to your assets/ folder and declare
  //    them in pubspec.yaml (see instructions below).
  //  • Made public so product_repository can call it when saving
  //    a new product that has no image yet.
  //
  //  HOW TO ADD THE IMAGES:
  //  1. Create folder: assets/images/products/
  //  2. Add one PNG/JPG per product with the filename shown below.
  //  3. In pubspec.yaml under flutter: assets: add:
  //       - assets/images/products/
  //  4. Run: flutter pub get
  //  5. Bump AppConstants.dbVersion to 6 in constants.dart
  // ─────────────────────────────────────────────────────────────
  static String? imageUrlForProduct(String name) {
    const base = 'assets/images/products';

    switch (name) {
      // ── Milk & Buttermilk ───────────────────────────────────
      case 'Full Cream Milk 500ml':  return '$base/full_cream_milk_500ml.png';
      case 'UHT Milk 1L':            return '$base/uht_milk_1l.png';
      case 'Skimmed Milk Powder':    return '$base/skimmed_milk_powder.png';
      case 'Buttermilk 200ml':       return '$base/buttermilk_200ml.png';

      // ── Curd, Paneer & Cream ────────────────────────────────
      case 'Fresh Curd 400g':        return '$base/fresh_curd_400g.png';
      case 'Paneer 200g':            return '$base/paneer_200g.png';
      case 'Fresh Cream 200ml':      return '$base/fresh_cream_200ml.png';

      // ── Butter, Cheese & Ghee ───────────────────────────────
      case 'Salted Butter 100g':     return '$base/salted_butter_100g.png';
      case 'Processed Cheese 200g':  return '$base/processed_cheese_200g.png';
      case 'Pure Ghee 500ml':        return '$base/pure_ghee_500ml.png';

      // ── Flavored Milk & Drinks ──────────────────────────────
      case 'Mango Lassi 300ml':      return '$base/mango_lassi_300ml.png';
      case 'Choco Milkshake 300ml':  return '$base/choco_milkshake_300ml.png';
      case 'Cold Coffee 250ml':      return '$base/cold_coffee_250ml.png';
      case 'Whey Drink 200ml':       return '$base/whey_drink_200ml.png';
      case 'LIVO Health Drink':      return '$base/livo_health_drink.png';

      // ── Sweets (Milk-Based) ─────────────────────────────────
      case 'Peda 250g':              return '$base/peda_250g.png';
      case 'Kalakand 250g':          return '$base/kalakand_250g.png';
      case 'Gulab Jamun 250g':       return '$base/gulab_jamun_250g.png';

      // ── Ice Cream & Frozen ──────────────────────────────────
      case 'Vanilla Ice Cream':      return '$base/vanilla_ice_cream.png';
      case 'Choco Ice Cream':        return '$base/choco_ice_cream.png';
      case 'Kulfi 60ml':             return '$base/kulfi_60ml.png';
      case 'Frozen Dessert 100ml':   return '$base/frozen_dessert_100ml.png';

      // ── Bakery & Bread ──────────────────────────────────────
      case 'White Bread 400g':       return '$base/white_bread_400g.png';
      case 'Brown Bread 400g':       return '$base/brown_bread_400g.png';
      case 'Milk Bun':               return '$base/milk_bun.png';

      // ── Dry Fruits ──────────────────────────────────────────
      case 'Almonds 250g':           return '$base/almonds_250g.png';
      case 'Cashews 250g':           return '$base/cashews_250g.png';
      case 'Pistachios 250g':        return '$base/pistachios_250g.png';

      // ── Add-ons & Others ────────────────────────────────────
      case 'Probiotic Drink 200ml':  return '$base/probiotic_drink_200ml.png';

      default: return null;
    }
  }

  Future<void> _seedData(Transaction txn) async {
    final catData = [
      {'name': 'Milk & Buttermilk',      'icon_key': 'water_drop',      'color_hex': '#2196F3', 'sort_order': 1},
      {'name': 'Curd, Paneer & Cream',   'icon_key': 'set_meal',        'color_hex': '#F57C00', 'sort_order': 2},
      {'name': 'Butter, Cheese & Ghee',  'icon_key': 'bakery_dining',   'color_hex': '#E91E63', 'sort_order': 3},
      {'name': 'Flavored Milk & Drinks', 'icon_key': 'local_drink',     'color_hex': '#9C27B0', 'sort_order': 4},
      {'name': 'Sweets (Milk-Based)',    'icon_key': 'cake',            'color_hex': '#FF5722', 'sort_order': 5},
      {'name': 'Ice Cream & Frozen',     'icon_key': 'icecream',        'color_hex': '#00BCD4', 'sort_order': 6},
      {'name': 'Bakery & Bread',         'icon_key': 'breakfast_dining','color_hex': '#795548', 'sort_order': 7},
      {'name': 'Dry Fruits',             'icon_key': 'spa',             'color_hex': '#607D8B', 'sort_order': 8},
      {'name': 'Add-ons & Others',       'icon_key': 'add_circle',      'color_hex': '#455A64', 'sort_order': 9},
    ];

    final catIds = <String, int>{};
    for (final cat in catData) {
      final id = await txn.insert('categories', cat);
      catIds[cat['name'] as String] = id;
    }

    int p(double rupees) => (rupees * 100).round();

    final products = [
      // ── Milk & Buttermilk ─────────────────────────────────
      {'name': 'Full Cream Milk 500ml', 'price_paise': p(28),  'category_id': catIds['Milk & Buttermilk'],      'unit': 'packet'},
      {'name': 'UHT Milk 1L',           'price_paise': p(42),  'category_id': catIds['Milk & Buttermilk'],      'unit': 'packet'},
      {'name': 'Skimmed Milk Powder',   'price_paise': p(120), 'category_id': catIds['Milk & Buttermilk'],      'unit': 'packet'},
      {'name': 'Buttermilk 200ml',      'price_paise': p(18),  'category_id': catIds['Milk & Buttermilk'],      'unit': 'packet'},
      // ── Curd, Paneer & Cream ──────────────────────────────
      {'name': 'Fresh Curd 400g',       'price_paise': p(35),  'category_id': catIds['Curd, Paneer & Cream'],   'unit': 'piece'},
      {'name': 'Paneer 200g',           'price_paise': p(85),  'category_id': catIds['Curd, Paneer & Cream'],   'unit': 'piece', 'is_weight_based': 1},
      {'name': 'Fresh Cream 200ml',     'price_paise': p(55),  'category_id': catIds['Curd, Paneer & Cream'],   'unit': 'piece'},
      // ── Butter, Cheese & Ghee ─────────────────────────────
      {'name': 'Salted Butter 100g',    'price_paise': p(55),  'category_id': catIds['Butter, Cheese & Ghee'],  'unit': 'piece'},
      {'name': 'Processed Cheese 200g', 'price_paise': p(95),  'category_id': catIds['Butter, Cheese & Ghee'],  'unit': 'piece'},
      {'name': 'Pure Ghee 500ml',       'price_paise': p(220), 'category_id': catIds['Butter, Cheese & Ghee'],  'unit': 'piece'},
      // ── Flavored Milk & Drinks ────────────────────────────
      {'name': 'Mango Lassi 300ml',     'price_paise': p(45),  'category_id': catIds['Flavored Milk & Drinks'], 'unit': 'piece'},
      {'name': 'Choco Milkshake 300ml', 'price_paise': p(65),  'category_id': catIds['Flavored Milk & Drinks'], 'unit': 'piece'},
      {'name': 'Cold Coffee 250ml',     'price_paise': p(55),  'category_id': catIds['Flavored Milk & Drinks'], 'unit': 'piece'},
      {'name': 'Whey Drink 200ml',      'price_paise': p(30),  'category_id': catIds['Flavored Milk & Drinks'], 'unit': 'piece'},
      {'name': 'LIVO Health Drink',     'price_paise': p(75),  'category_id': catIds['Flavored Milk & Drinks'], 'unit': 'piece'},
      // ── Sweets ────────────────────────────────────────────
      {'name': 'Peda 250g',             'price_paise': p(160), 'category_id': catIds['Sweets (Milk-Based)'],    'unit': 'piece', 'is_weight_based': 1},
      {'name': 'Kalakand 250g',         'price_paise': p(180), 'category_id': catIds['Sweets (Milk-Based)'],    'unit': 'piece', 'is_weight_based': 1},
      {'name': 'Gulab Jamun 250g',      'price_paise': p(120), 'category_id': catIds['Sweets (Milk-Based)'],    'unit': 'piece'},
      // ── Ice Cream & Frozen ────────────────────────────────
      {'name': 'Vanilla Ice Cream',     'price_paise': p(55),  'category_id': catIds['Ice Cream & Frozen'],     'unit': 'piece'},
      {'name': 'Choco Ice Cream',       'price_paise': p(60),  'category_id': catIds['Ice Cream & Frozen'],     'unit': 'piece'},
      {'name': 'Kulfi 60ml',            'price_paise': p(35),  'category_id': catIds['Ice Cream & Frozen'],     'unit': 'piece'},
      {'name': 'Frozen Dessert 100ml',  'price_paise': p(45),  'category_id': catIds['Ice Cream & Frozen'],     'unit': 'piece'},
      // ── Bakery & Bread ────────────────────────────────────
      {'name': 'White Bread 400g',      'price_paise': p(35),  'category_id': catIds['Bakery & Bread'],         'unit': 'piece'},
      {'name': 'Brown Bread 400g',      'price_paise': p(42),  'category_id': catIds['Bakery & Bread'],         'unit': 'piece'},
      {'name': 'Milk Bun',              'price_paise': p(15),  'category_id': catIds['Bakery & Bread'],         'unit': 'piece'},
      // ── Dry Fruits ────────────────────────────────────────
      {'name': 'Almonds 250g',          'price_paise': p(180), 'category_id': catIds['Dry Fruits'],             'unit': 'packet'},
      {'name': 'Cashews 250g',          'price_paise': p(220), 'category_id': catIds['Dry Fruits'],             'unit': 'packet'},
      {'name': 'Pistachios 250g',       'price_paise': p(280), 'category_id': catIds['Dry Fruits'],             'unit': 'packet'},
      // ── Add-ons & Others ──────────────────────────────────
      {'name': 'Probiotic Drink 200ml', 'price_paise': p(55),  'category_id': catIds['Add-ons & Others'],       'unit': 'piece'},
    ];

    for (final product in products) {
      final name      = product['name'] as String;
      final assetPath = imageUrlForProduct(name);
      final row = {
        'name':            name,
        'price_paise':     product['price_paise'],
        'category_id':     product['category_id'],
        'unit':            product['unit'] ?? 'piece',
        'is_weight_based': product['is_weight_based'] ?? 0,
        'is_active':       1,
        'tax_rate_bps':    taxRateBpsForProductName(name),
        if (assetPath != null) 'image_path': assetPath,
      };
      await txn.insert('products', row);
    }
  }

  // ── Raw access (only used by repositories) ───────────────────

  Future<List<Map<String, dynamic>>> query(
    String table, {
    String? where,
    List<dynamic>? whereArgs,
    String? orderBy,
    int? limit,
    int? offset,
  }) async {
    final db = await database;
    return db.query(table,
        where: where, whereArgs: whereArgs,
        orderBy: orderBy, limit: limit, offset: offset);
  }

  Future<int> insert(String table, Map<String, dynamic> values) async {
    final db = await database;
    return db.insert(table, values);
  }

  Future<int> update(
    String table,
    Map<String, dynamic> values, {
    String? where,
    List<dynamic>? whereArgs,
  }) async {
    final db = await database;
    return db.update(table, values, where: where, whereArgs: whereArgs);
  }

  Future<List<Map<String, dynamic>>> rawQuery(String sql, [List<dynamic>? args]) async {
    final db = await database;
    return db.rawQuery(sql, args);
  }

  Future<T> transaction<T>(Future<T> Function(Transaction txn) action) async {
    final db = await database;
    return db.transaction(action);
  }
}