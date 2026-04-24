// lib/data/repositories/repositories.dart
// ─────────────────────────────────────────────────────────────
// Abstract interfaces (IProductRepository, IOrderRepository)
// + their SQLite implementations.
//
// UI / Riverpod providers depend on the INTERFACE, not the impl.
// This lets you swap SQLite for anything else without touching UI.
// ─────────────────────────────────────────────────────────────

import 'package:sqflite/sqflite.dart';
import '../../domain/entities/entities.dart';
import '../database/database_helper.dart';
import '../models/db_models.dart';

// ─────────────────────────────────────────────────────────────
//  ABSTRACT INTERFACES
// ─────────────────────────────────────────────────────────────

abstract class ICategoryRepository {
  Future<List<CategoryEntity>> getAll();
}

abstract class IProductRepository {
  Future<List<ProductEntity>> getByCategory(int categoryId);
  Future<List<ProductEntity>> getAll({bool activeOnly = true});
  Future<List<ProductEntity>> search(String query);
  Future<ProductEntity?> getByBarcode(String barcode);
  Future<int> save(ProductEntity product);
  Future<void> setActive(int id, bool active);
}

abstract class ICustomerRepository {
  Future<int> upsertByMobile({required String name, required String mobile});
  Future<CustomerEntity?> findByMobile(String mobile);
}

abstract class IOrderRepository {
  Future<OrderEntity> saveOrder({
    required OrderEntity order,
    required List<OrderItemEntity> items,
  });
  Future<List<OrderEntity>> getRecent({int limit = 50});
  Future<List<OrderEntity>> getByCustomer(int customerId, {int limit = 50});
  Future<OrderEntity?> getById(int id);
  Future<void> voidOrder(int id);
}

// ─────────────────────────────────────────────────────────────
//  SQLITE IMPLEMENTATIONS
// ─────────────────────────────────────────────────────────────

class SqliteCategoryRepository implements ICategoryRepository {
  final DatabaseHelper _db = DatabaseHelper.instance;

  @override
  Future<List<CategoryEntity>> getAll() async {
    final rows = await _db.query('categories', orderBy: 'sort_order ASC');
    return rows.map(CategoryModel.fromMap).toList();
  }
}

class SqliteCustomerRepository implements ICustomerRepository {
  final DatabaseHelper _db = DatabaseHelper.instance;

  static String _normalizeMobile(String mobile) =>
      mobile.replaceAll(RegExp(r'[\s-]'), '');

  @override
  Future<int> upsertByMobile({
    required String name,
    required String mobile,
  }) async {
    final key = _normalizeMobile(mobile);
    if (key.isEmpty) {
      throw ArgumentError('mobile must not be empty');
    }
    final db = await _db.database;
    final now = DateTime.now().toIso8601String();
    final existing = await db.query(
      'customers',
      where: 'mobile = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (existing.isEmpty) {
      return db.insert('customers', {
        'name': name,
        'mobile': key,
        'created_at': now,
      });
    }
    final id = existing.first['id'] as int;
    await db.update(
      'customers',
      {'name': name},
      where: 'id = ?',
      whereArgs: [id],
    );
    return id;
  }

  @override
  Future<CustomerEntity?> findByMobile(String mobile) async {
    final key = _normalizeMobile(mobile);
    if (key.isEmpty) return null;
    final rows = await _db.query(
      'customers',
      where: 'mobile = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return CustomerModel.fromMap(rows.first);
  }
}

class SqliteProductRepository implements IProductRepository {
  final DatabaseHelper _db = DatabaseHelper.instance;

  @override
  Future<List<ProductEntity>> getAll({bool activeOnly = true}) async {
    final rows = await _db.query(
      'products',
      where: activeOnly ? 'is_active = 1' : null,
      orderBy: 'name ASC',
    );
    return rows.map(ProductModel.fromMap).toList();
  }

  @override
  Future<List<ProductEntity>> getByCategory(int categoryId) async {
    final rows = await _db.query(
      'products',
      where: 'category_id = ? AND is_active = 1',
      whereArgs: [categoryId],
      orderBy: 'name ASC',
    );
    return rows.map(ProductModel.fromMap).toList();
  }

  @override
  Future<List<ProductEntity>> search(String query) async {
    if (query.trim().isEmpty) return getAll();
    final like = '%${query.trim()}%';
    final rows = await _db.rawQuery(
      '''SELECT * FROM products
         WHERE is_active = 1
           AND (name LIKE ? OR barcode LIKE ?)
         ORDER BY name ASC
         LIMIT 100''',
      [like, like],
    );
    return rows.map(ProductModel.fromMap).toList();
  }

  @override
  Future<ProductEntity?> getByBarcode(String barcode) async {
    final rows = await _db.query(
      'products',
      where: 'barcode = ? AND is_active = 1',
      whereArgs: [barcode],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return ProductModel.fromMap(rows.first);
  }

  @override
  Future<int> save(ProductEntity product) async {
    final map = ProductModel.toMap(product);
    if (product.id == null) {
      return _db.insert('products', map);
    } else {
      await _db.update('products', map,
          where: 'id = ?', whereArgs: [product.id]);
      return product.id!;
    }
  }

  @override
  Future<void> setActive(int id, bool active) async {
    await _db.update('products', {'is_active': active ? 1 : 0},
        where: 'id = ?', whereArgs: [id]);
  }
}

class SqliteOrderRepository implements IOrderRepository {
  final DatabaseHelper _db = DatabaseHelper.instance;

  @override
  Future<OrderEntity> saveOrder({
    required OrderEntity order,
    required List<OrderItemEntity> items,
  }) async {
    return _db.transaction<OrderEntity>((txn) async {
      // 1. Insert order row
      final orderId = await txn.insert(
        'orders',
        OrderModel.toMap(order),
        conflictAlgorithm: ConflictAlgorithm.fail,
      );

      // 2. Insert all items with the new orderId
      for (final item in items) {
        final updatedItem = OrderItemEntity(
          orderId: orderId,
          productId: item.productId,
          productName: item.productName,
          qty: item.qty,
          unitPrice: item.unitPrice,
          lineTotal: item.lineTotal,
        );
        await txn.insert('order_items', OrderItemModel.toMap(updatedItem));
      }

      // 3. Return order with the assigned ID
      return OrderEntity(
        id: orderId,
        customerId: order.customerId,
        items: items,
        subtotal: order.subtotal,
        taxAmount: order.taxAmount,
        discountTotal: order.discountTotal,
        grandTotal: order.grandTotal,
        paymentMode: order.paymentMode,
        createdAt: order.createdAt,
      );
    });
  }

  @override
  Future<List<OrderEntity>> getByCustomer(int customerId, {int limit = 50}) async {
    final orderRows = await _db.query(
      'orders',
      where: 'is_void = 0 AND customer_id = ?',
      whereArgs: [customerId],
      orderBy: 'created_at DESC',
      limit: limit,
    );

    final result = <OrderEntity>[];
    for (final row in orderRows) {
      final id = row['id'] as int;
      final itemRows = await _db.query(
        'order_items',
        where: 'order_id = ?',
        whereArgs: [id],
      );
      final orderItems = itemRows.map(OrderItemModel.fromMap).toList();
      result.add(OrderModel.fromMap(row, orderItems));
    }
    return result;
  }

  @override
  Future<List<OrderEntity>> getRecent({int limit = 50}) async {
    final orderRows = await _db.query(
      'orders',
      where: 'is_void = 0',
      orderBy: 'created_at DESC',
      limit: limit,
    );

    final result = <OrderEntity>[];
    for (final row in orderRows) {
      final id = row['id'] as int;
      final itemRows = await _db.query(
        'order_items',
        where: 'order_id = ?',
        whereArgs: [id],
      );
      final items = itemRows.map(OrderItemModel.fromMap).toList();
      result.add(OrderModel.fromMap(row, items));
    }
    return result;
  }

  @override
  Future<OrderEntity?> getById(int id) async {
    final rows = await _db.query('orders', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    final itemRows =
        await _db.query('order_items', where: 'order_id = ?', whereArgs: [id]);
    final items = itemRows.map(OrderItemModel.fromMap).toList();
    return OrderModel.fromMap(rows.first, items);
  }

  @override
  Future<void> voidOrder(int id) async {
    await _db.update('orders', {'is_void': 1},
        where: 'id = ?', whereArgs: [id]);
  }
}
