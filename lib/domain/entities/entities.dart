// lib/domain/entities/entities.dart
// ─────────────────────────────────────────────────────────────
// Pure domain entities. No Flutter, no sqflite, no Riverpod.
// These are the objects your business logic works with.
// ─────────────────────────────────────────────────────────────

import 'package:decimal/decimal.dart';

// ── Category ──────────────────────────────────────────────────
class CategoryEntity {
  final int? id;
  final String name;
  final int sortOrder;
  final String iconKey;   // maps to icon in UI layer
  final String colorHex;  // maps to color in UI layer

  const CategoryEntity({
    this.id,
    required this.name,
    required this.sortOrder,
    required this.iconKey,
    required this.colorHex,
  });

  CategoryEntity copyWith({int? id, String? name, int? sortOrder, String? iconKey, String? colorHex}) {
    return CategoryEntity(
      id: id ?? this.id,
      name: name ?? this.name,
      sortOrder: sortOrder ?? this.sortOrder,
      iconKey: iconKey ?? this.iconKey,
      colorHex: colorHex ?? this.colorHex,
    );
  }

  @override
  bool operator ==(Object other) => other is CategoryEntity && other.id == id;
  @override
  int get hashCode => id.hashCode;
}

// ── Product ───────────────────────────────────────────────────
class ProductEntity {
  final int? id;
  final String name;
  final Decimal price;     // Decimal, never double, for money
  final int categoryId;
  final String unit;       // piece | kg | gram | liter | ml | packet
  final String? barcode;
  final bool isWeightBased;// true for sweets/paneer sold per gram/kg
  final String? imagePath; // local file path or null
  final bool isActive;
  /// GST rate in basis points (500 = 5%, 1200 = 12%).
  final int taxRateBps;

  const ProductEntity({
    this.id,
    required this.name,
    required this.price,
    required this.categoryId,
    required this.unit,
    this.barcode,
    this.isWeightBased = false,
    this.imagePath,
    this.isActive = true,
    this.taxRateBps = 500,
  });

  ProductEntity copyWith({
    int? id,
    String? name,
    Decimal? price,
    int? categoryId,
    String? unit,
    String? barcode,
    bool? isWeightBased,
    String? imagePath,
    bool? isActive,
    int? taxRateBps,
  }) {
    return ProductEntity(
      id: id ?? this.id,
      name: name ?? this.name,
      price: price ?? this.price,
      categoryId: categoryId ?? this.categoryId,
      unit: unit ?? this.unit,
      barcode: barcode ?? this.barcode,
      isWeightBased: isWeightBased ?? this.isWeightBased,
      imagePath: imagePath ?? this.imagePath,
      isActive: isActive ?? this.isActive,
      taxRateBps: taxRateBps ?? this.taxRateBps,
    );
  }

  @override
  bool operator ==(Object other) => other is ProductEntity && other.id == id;
  @override
  int get hashCode => id.hashCode;
}

// ── CartItem ──────────────────────────────────────────────────
// Lives in memory only. Never persisted directly in a "cart" table.
// (Cart is derived from pending order, or just kept in Riverpod state)
class CartItemEntity {
  final ProductEntity product;
  final Decimal quantity;     // Decimal for weight-based (e.g. 0.250 kg)
  final Decimal discount;     // per-item flat discount

  CartItemEntity({
    required this.product,
    required this.quantity,
    Decimal? discount,
  }) : discount = discount ?? Decimal.zero;

  // Derived fields — computed here, not stored
  Decimal get lineTotal {
    final gross = product.price * quantity;
    return gross - discount;
  }

  CartItemEntity copyWith({Decimal? quantity, Decimal? discount}) {
    return CartItemEntity(
      product: product,
      quantity: quantity ?? this.quantity,
      discount: discount ?? this.discount,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is CartItemEntity && other.product.id == product.id;
  @override
  int get hashCode => product.id.hashCode;
}

// ── Customer ──────────────────────────────────────────────────
class CustomerEntity {
  final int id;
  final String name;
  final String mobile;
  final DateTime createdAt;

  const CustomerEntity({
    required this.id,
    required this.name,
    required this.mobile,
    required this.createdAt,
  });
}

// ── Order ─────────────────────────────────────────────────────
class OrderEntity {
  final int? id;
  final int? customerId;
  final List<OrderItemEntity> items;
  final Decimal subtotal;
  final Decimal taxAmount;
  final Decimal discountTotal;
  final Decimal grandTotal;
  final String paymentMode; // CASH | CARD | UPI
  final DateTime createdAt;
  final bool isVoid;        // soft-delete: never hard-delete orders

  const OrderEntity({
    this.id,
    this.customerId,
    required this.items,
    required this.subtotal,
    required this.taxAmount,
    required this.discountTotal,
    required this.grandTotal,
    required this.paymentMode,
    required this.createdAt,
    this.isVoid = false,
  });
}

// ── OrderItem ─────────────────────────────────────────────────
class OrderItemEntity {
  final int? id;
  final int orderId;
  final int productId;
  final String productName;  // snapshot at time of sale (price can change later)
  final Decimal qty;
  final Decimal unitPrice;   // snapshot
  final Decimal lineTotal;

  const OrderItemEntity({
    this.id,
    required this.orderId,
    required this.productId,
    required this.productName,
    required this.qty,
    required this.unitPrice,
    required this.lineTotal,
  });
}
