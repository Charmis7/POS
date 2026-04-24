// lib/ui/pos/receipt_preview_screen.dart
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/constants.dart';
import '../../domain/entities/entities.dart';
import '../../state/providers.dart';

class ReceiptPreviewScreen extends ConsumerWidget {
  const ReceiptPreviewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart       = ref.watch(cartProvider);
    final billing    = ref.watch(billingProvider);
    final custName   = ref.watch(customerNameProvider).trim();
    final custMobile = ref.watch(customerMobileProvider).trim();

    return Scaffold(
      backgroundColor: const Color(0xFF1A1A2E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1A1A2E),
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Receipt Preview',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TextButton.icon(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close_rounded, size: 18, color: Colors.white54),
              label: const Text('Close', style: TextStyle(color: Colors.white54)),
            ),
          ),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
          child: Column(
            children: [
              _ThermalReceipt(
                cart: cart,
                billing: billing,
                customerName: custName,
                customerMobile: custMobile,
              ),
              const SizedBox(height: 20),
              const Text(
                'This is how your receipt will print',
                style: TextStyle(color: Colors.white38, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  THERMAL RECEIPT WIDGET
// ─────────────────────────────────────────────────────────────

class _ThermalReceipt extends StatelessWidget {
  final List<CartItemEntity> cart;
  final dynamic billing;
  final String customerName;
  final String customerMobile;

  const _ThermalReceipt({
    required this.cart,
    required this.billing,
    required this.customerName,
    required this.customerMobile,
  });

  @override
  Widget build(BuildContext context) {
    final dateStr = DateFormat('dd MMM yyyy  hh:mm a').format(DateTime.now());

    return Container(
      width: 300,
      decoration: BoxDecoration(
        color: const Color(0xFFFFFDF5),
        borderRadius: BorderRadius.circular(4),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.45),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          _TornEdge(isTop: true),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── Header ──────────────────────────────
                _centeredBold(AppConstants.shopName.toUpperCase(), fontSize: 17),
                if (AppConstants.shopAddress.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  _centeredNormal(AppConstants.shopAddress),
                ],
                if (AppConstants.shopPhone.isNotEmpty) ...[
                  const SizedBox(height: 1),
                  _centeredNormal('Ph: ${AppConstants.shopPhone}'),
                ],
                if (AppConstants.shopGST.isNotEmpty) ...[
                  const SizedBox(height: 1),
                  _centeredNormal('GST: ${AppConstants.shopGST}'),
                ],

                _fullLine(),

                _centeredNormal('Order #PREVIEW'),
                _centeredNormal(dateStr),
                _centeredNormal('Payment: CASH / UPI / CARD'),

                if (customerName.isNotEmpty || customerMobile.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  _centeredNormal(_customerLine()),
                ],

                _fullLine(),

                // ── Column headers ───────────────────────
                _headerRow(),
                _thinLine(),

                // ── Items ────────────────────────────────
                if (cart.isEmpty)
                  _centeredNormal('(no items in cart)')
                else
                  ...cart.map((item) => _cartItemRow(item)),

                _fullLine(),

                // ── Totals ───────────────────────────────
                _twoColRow('Subtotal', billing.subtotalStr),

                if (billing.discountTotal > Decimal.zero)
                  _twoColRow('Discount', '-${billing.discountStr}'),

                if (billing.taxAmount > Decimal.zero)
                  _twoColRow('Tax', billing.taxStr),

                _fullLine(),

                _grandTotalRow(billing.grandTotalStr),

                _fullLine(),

                const SizedBox(height: 8),
                _centeredBold('Thank you!', fontSize: 13),
                const SizedBox(height: 2),
                _centeredNormal('Visit again  🙏'),
                const SizedBox(height: 16),
              ],
            ),
          ),

          _TornEdge(isTop: false),
        ],
      ),
    );
  }

  // ── Helpers ───────────────────────────────────────────────

  String _customerLine() {
    if (customerName.isNotEmpty && customerMobile.isNotEmpty)
      return 'Customer: $customerName ($customerMobile)';
    if (customerName.isNotEmpty) return 'Customer: $customerName';
    return 'Mobile: $customerMobile';
  }

  Widget _centeredBold(String text, {double fontSize = 12}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 1),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'Courier',
            fontSize: fontSize,
            fontWeight: FontWeight.w900,
            color: const Color(0xFF1A1A1A),
            letterSpacing: 0.5,
          ),
        ),
      );

  Widget _centeredNormal(String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 1),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: 'Courier',
            fontSize: 10,
            color: Color(0xFF3D3D3D),
          ),
        ),
      );

  /// Full-width solid divider — spans edge to edge of content area
  Widget _fullLine() => Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Container(height: 0.8, color: const Color(0xFFBBBBBB)),
      );

  Widget _thinLine() => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Container(height: 0.5, color: const Color(0xFFCCCCCC)),
      );

  Widget _headerRow() {
    const style = TextStyle(
      fontFamily: 'Courier',
      fontSize: 10,
      fontWeight: FontWeight.w900,
      color: Color(0xFF1A1A1A),
    );
    return Row(
      children: [
        Expanded(flex: 5, child: Text('Item', style: style)),
        SizedBox(width: 28, child: Text('Qty',   style: style, textAlign: TextAlign.right)),
        SizedBox(width: 42, child: Text('Price', style: style, textAlign: TextAlign.right)),
        SizedBox(width: 46, child: Text('Total', style: style, textAlign: TextAlign.right)),
      ],
    );
  }

  Widget _cartItemRow(CartItemEntity item) {
    final name  = item.product.name;
    final qty   = item.quantity.toStringAsFixed(0);
    final price = item.product.price.toStringAsFixed(0);
    final total = item.lineTotal.toStringAsFixed(2);

    const metaStyle = TextStyle(
      fontFamily: 'Courier',
      fontSize: 10,
      color: Color(0xFF444444),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            name.length > 24 ? '${name.substring(0, 23)}…' : name,
            style: const TextStyle(
              fontFamily: 'Courier',
              fontSize: 10,
              color: Color(0xFF1A1A1A),
            ),
          ),
          Row(
            children: [
              const Expanded(flex: 5, child: SizedBox()),
              SizedBox(width: 28, child: Text(qty,   style: metaStyle, textAlign: TextAlign.right)),
              SizedBox(width: 42, child: Text(price, style: metaStyle, textAlign: TextAlign.right)),
              SizedBox(
                width: 46,
                child: Text(
                  total,
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    fontFamily: 'Courier',
                    fontSize: 10,
                    color: Color(0xFF1A1A1A),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _twoColRow(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontFamily: 'Courier',
                  fontSize: 10,
                  color: Color(0xFF555555),
                ),
              ),
            ),
            Text(
              value,
              style: const TextStyle(
                fontFamily: 'Courier',
                fontSize: 10,
                color: Color(0xFF1A1A1A),
              ),
            ),
          ],
        ),
      );

  Widget _grandTotalRow(String total) => Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          const Expanded(
            child: Text(
              'TOTAL',
              style: TextStyle(
                fontFamily: 'Courier',
                fontSize: 14,
                fontWeight: FontWeight.w900,
                color: Color(0xFF1A1A1A),
                letterSpacing: 1,
              ),
            ),
          ),
          Text(
            total,
            style: const TextStyle(
              fontFamily: 'Courier',
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: Color(0xFF1A1A1A),
              letterSpacing: -0.5,
            ),
          ),
        ],
      );
}

// ─────────────────────────────────────────────────────────────
//  TORN EDGE
// ─────────────────────────────────────────────────────────────

class _TornEdge extends StatelessWidget {
  final bool isTop;
  const _TornEdge({required this.isTop});

  @override
  Widget build(BuildContext context) {
    return Transform.scale(
      scaleY: isTop ? 1 : -1,
      child: CustomPaint(
        size: const Size(double.infinity, 10),
        painter: _TornEdgePainter(),
      ),
    );
  }
}

class _TornEdgePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFFFFDF5)
      ..style = PaintingStyle.fill;

    final path = Path();
    path.moveTo(0, size.height);

    const steps = 20;
    final stepW = size.width / steps;
    for (int i = 0; i < steps; i++) {
      final x    = i * stepW;
      final peak = (i % 2 == 0) ? 0.0 : size.height * 0.55;
      path.lineTo(x + stepW / 2, peak);
      path.lineTo(x + stepW, size.height);
    }
    path.lineTo(size.width, size.height);
    path.close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_) => false;
}