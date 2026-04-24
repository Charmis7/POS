// lib/data/models/db_models.dart
// ─────────────────────────────────────────────────────────────
// DB row ↔ Domain entity conversion.
// Keeps all fromMap / toMap in one place.
// ─────────────────────────────────────────────────────────────

import 'package:decimal/decimal.dart';
import '../../domain/entities/entities.dart';

// ── Helpers ───────────────────────────────────────────────────

// Prices stored as INTEGER paise in DB to avoid float errors.
// Convert on the boundary only (read/write to DB).
Decimal _paiseToDecimal(int paise) =>
    (Decimal.fromInt(paise) / Decimal.fromInt(100))
        .toDecimal(scaleOnInfinitePrecision: 2);

int _decimalToPaise(Decimal d) =>
    (d * Decimal.fromInt(100)).round(scale: 0).toBigInt().toInt();

// Quantity stored as milli-units (e.g. 1 kg = 1000, 0.25 kg = 250)
Decimal _milliToDecimal(int milli) =>
    (Decimal.fromInt(milli) / Decimal.fromInt(1000))
        .toDecimal(scaleOnInfinitePrecision: 3);

int _decimalToMilli(Decimal d) =>
    (d * Decimal.fromInt(1000)).round(scale: 0).toBigInt().toInt();

// ── Category ──────────────────────────────────────────────────
class CategoryModel {
  static CategoryEntity fromMap(Map<String, dynamic> m) => CategoryEntity(
        id: m['id'] as int?,
        name: m['name'] as String,
        iconKey: m['icon_key'] as String? ?? 'grid_view',
        colorHex: m['color_hex'] as String? ?? '#1A6B3A',
        sortOrder: m['sort_order'] as int? ?? 0,
      );

  static Map<String, dynamic> toMap(CategoryEntity e) => {
        if (e.id != null) 'id': e.id,
        'name': e.name,
        'icon_key': e.iconKey,
        'color_hex': e.colorHex,
        'sort_order': e.sortOrder,
      };
}

// ── Product ───────────────────────────────────────────────────
class ProductModel {
  static ProductEntity fromMap(Map<String, dynamic> m) => ProductEntity(
        id: m['id'] as int?,
        name: m['name'] as String,
        price: _paiseToDecimal(m['price_paise'] as int),
        categoryId: m['category_id'] as int,
        unit: m['unit'] as String? ?? 'piece',
        barcode: m['barcode'] as String?,
        isWeightBased: (m['is_weight_based'] as int? ?? 0) == 1,
        imagePath: m['image_path'] as String?,
        isActive: (m['is_active'] as int? ?? 1) == 1,
        taxRateBps: m['tax_rate_bps'] as int? ?? 500,
      );

  static Map<String, dynamic> toMap(ProductEntity e) => {
        if (e.id != null) 'id': e.id,
        'name': e.name,
        'price_paise': _decimalToPaise(e.price),
        'category_id': e.categoryId,
        'unit': e.unit,
        if (e.barcode != null) 'barcode': e.barcode,
        'is_weight_based': e.isWeightBased ? 1 : 0,
        if (e.imagePath != null) 'image_path': e.imagePath,
        'is_active': e.isActive ? 1 : 0,
        'tax_rate_bps': e.taxRateBps,
      };
}

// ── Customer ───────────────────────────────────────────────────
class CustomerModel {
  static CustomerEntity fromMap(Map<String, dynamic> m) => CustomerEntity(
        id: m['id'] as int,
        name: m['name'] as String,
        mobile: m['mobile'] as String,
        createdAt: DateTime.parse(m['created_at'] as String),
      );

  static Map<String, dynamic> toMap(CustomerEntity e) => {
        'id': e.id,
        'name': e.name,
        'mobile': e.mobile,
        'created_at': e.createdAt.toIso8601String(),
      };
}

// ── Order ─────────────────────────────────────────────────────
class OrderModel {
  static OrderEntity fromMap(
    Map<String, dynamic> m,
    List<OrderItemEntity> items,
  ) =>
      OrderEntity(
        id: m['id'] as int?,
        customerId: m['customer_id'] as int?,
        items: items,
        subtotal: _paiseToDecimal(m['subtotal_paise'] as int),
        taxAmount: _paiseToDecimal(m['tax_paise'] as int? ?? 0),
        discountTotal: _paiseToDecimal(m['discount_paise'] as int? ?? 0),
        grandTotal: _paiseToDecimal(m['total_paise'] as int),
        paymentMode: m['payment_mode'] as String,
        createdAt: DateTime.parse(m['created_at'] as String),
        isVoid: (m['is_void'] as int? ?? 0) == 1,
      );

  static Map<String, dynamic> toMap(OrderEntity e) => {
        if (e.id != null) 'id': e.id,
        'customer_id': e.customerId,
        'subtotal_paise': _decimalToPaise(e.subtotal),
        'tax_paise': _decimalToPaise(e.taxAmount),
        'discount_paise': _decimalToPaise(e.discountTotal),
        'total_paise': _decimalToPaise(e.grandTotal),
        'payment_mode': e.paymentMode,
        'is_void': e.isVoid ? 1 : 0,
        'created_at': e.createdAt.toIso8601String(),
      };
}

// ── OrderItem ─────────────────────────────────────────────────
class OrderItemModel {
  static OrderItemEntity fromMap(Map<String, dynamic> m) => OrderItemEntity(
        id: m['id'] as int?,
        orderId: m['order_id'] as int,
        productId: m['product_id'] as int,
        productName: m['product_name'] as String,
        qty: _milliToDecimal(m['qty_milli'] as int),
        unitPrice: _paiseToDecimal(m['unit_price_paise'] as int),
        lineTotal: _paiseToDecimal(m['line_total_paise'] as int),
      );

  static Map<String, dynamic> toMap(OrderItemEntity e) => {
        if (e.id != null) 'id': e.id,
        'order_id': e.orderId,
        'product_id': e.productId,
        'product_name': e.productName,
        'qty_milli': _decimalToMilli(e.qty),
        'unit_price_paise': _decimalToPaise(e.unitPrice),
        'line_total_paise': _decimalToPaise(e.lineTotal),
      };
}
