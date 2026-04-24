// lib/domain/logic/billing_logic.dart
// ─────────────────────────────────────────────────────────────
// ALL money calculations live here. No UI, no DB.
// Uses Decimal (not double) to avoid floating point errors.
// GST is computed per line using product.taxRateBps (basis points).
// ─────────────────────────────────────────────────────────────

import 'package:decimal/decimal.dart';
import '../entities/entities.dart';

class BillingResult {
  final Decimal subtotal;
  final Decimal discountTotal;
  final Decimal taxableLineTotal;
  final Decimal taxAmount;
  final Decimal grandTotal;
  /// Average effective tax rate as a fraction (e.g. 0.05 = 5%) for cart summary label.
  final double effectiveTaxFraction;

  const BillingResult({
    required this.subtotal,
    required this.discountTotal,
    required this.taxableLineTotal,
    required this.taxAmount,
    required this.grandTotal,
    required this.effectiveTaxFraction,
  });

  String get subtotalStr => '₹${subtotal.toStringAsFixed(2)}';
  String get discountStr => '₹${discountTotal.toStringAsFixed(2)}';
  String get taxStr => '₹${taxAmount.toStringAsFixed(2)}';
  String get grandTotalStr => '₹${grandTotal.toStringAsFixed(2)}';
  String get grandTotalShort => '₹${grandTotal.toStringAsFixed(0)}';

  static BillingResult zero() => BillingResult(
        subtotal: Decimal.zero,
        discountTotal: Decimal.zero,
        taxableLineTotal: Decimal.zero,
        taxAmount: Decimal.zero,
        grandTotal: Decimal.zero,
        effectiveTaxFraction: 0,
      );
}

class BillingLogic {
  BillingLogic._();

  /// Per-line GST from [CartItemEntity.product.taxRateBps], then sum.
  static BillingResult calculate(
    List<CartItemEntity> items, {
    bool taxEnabled = true,
  }) {
    if (items.isEmpty) return BillingResult.zero();

    Decimal subtotal = Decimal.zero;
    Decimal discountTotal = Decimal.zero;

    for (final item in items) {
      final gross = item.product.price * item.quantity;
      subtotal += gross;
      discountTotal += item.discount;
    }

    Decimal taxableLineTotal = Decimal.zero;
    for (final item in items) {
      taxableLineTotal += item.lineTotal;
    }

    Decimal taxAmount = Decimal.zero;
    if (taxEnabled) {
      for (final item in items) {
        final bps = item.product.taxRateBps;
        final raw = item.lineTotal * Decimal.fromInt(bps) / Decimal.fromInt(10000);
        final lineTax =
            raw.toDecimal(scaleOnInfinitePrecision: 6).round(scale: 2);
        taxAmount += lineTax;
      }
    }

    final grandTotal = taxableLineTotal + taxAmount;

    double effectiveTaxFraction = 0;
    if (taxEnabled && taxableLineTotal > Decimal.zero && taxAmount > Decimal.zero) {
      final ratio = taxAmount / taxableLineTotal;
      effectiveTaxFraction = double.tryParse(ratio.toString()) ?? 0;
    }

    return BillingResult(
      subtotal: subtotal,
      discountTotal: discountTotal,
      taxableLineTotal: taxableLineTotal,
      taxAmount: taxAmount,
      grandTotal: grandTotal,
      effectiveTaxFraction: effectiveTaxFraction,
    );
  }

  static Decimal changeAmount(Decimal tendered, Decimal grandTotal) {
    if (tendered >= grandTotal) return tendered - grandTotal;
    return Decimal.zero;
  }

  static String? validateCheckout(List<CartItemEntity> items) {
    if (items.isEmpty) return 'Cart is empty. Add products first.';
    for (final item in items) {
      if (item.quantity <= Decimal.zero) return 'Invalid quantity for ${item.product.name}';
      if (item.product.price <= Decimal.zero) return 'Invalid price for ${item.product.name}';
    }
    return null;
  }

  static List<OrderItemEntity> toOrderItems(
    List<CartItemEntity> cartItems,
    int orderId,
  ) {
    return cartItems
        .map((c) => OrderItemEntity(
              orderId: orderId,
              productId: c.product.id!,
              productName: c.product.name,
              qty: c.quantity,
              unitPrice: c.product.price,
              lineTotal: c.lineTotal,
            ))
        .toList();
  }
}
