import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../state/providers.dart';
import '../theme/app_theme.dart';

// ─────────────────────────────────────────────────────────────
//  PRINTER STATUS CHIP (SAFE VERSION)
// ─────────────────────────────────────────────────────────────

class PrinterStatusChip extends ConsumerWidget {
  const PrinterStatusChip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final printer = ref.watch(printerProvider);

    // ✅ Only use what definitely exists
    final bool isConnected = printer.isConnected;

    Color color;
    String label;
    IconData icon;

    if (isConnected) {
      color = Colors.green;
      label = 'Connected';
      icon  = Icons.check_circle_rounded;
    } else {
      color = Colors.red;
      label = 'Disconnected';
      icon  = Icons.error_rounded;
    }

    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  PRODUCT CARD (SAFE VERSION)
// ─────────────────────────────────────────────────────────────

class ProductCard extends ConsumerWidget {
  final dynamic product;
  final Color accentColor;
  final IconData categoryIcon;

  const ProductCard({
    super.key,
    required this.product,
    required this.accentColor,
    required this.categoryIcon,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasImage = product.imagePath != null && product.imagePath.isNotEmpty;
    
    return GestureDetector(
      onTap: () {
        ref.read(cartProvider.notifier).addProduct(product);
      },
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border),
        ),
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Product image or icon
            Container(
              height: 80,
              width: double.infinity,
              decoration: BoxDecoration(
                color: accentColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(6),
              ),
              child: hasImage
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Image.asset(
                        product.imagePath,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => Center(
                          child: Icon(categoryIcon, color: accentColor, size: 28),
                        ),
                      ),
                    )
                  : Center(
                      child: Icon(categoryIcon, color: accentColor, size: 28),
                    ),
            ),

            const SizedBox(height: 8),

            // Name
            Text(
              product.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),

            const Spacer(),

            // Price + add
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '₹${product.price}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: accentColor,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: accentColor,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Icon(Icons.add, size: 14, color: Colors.white),
                )
              ],
            )
          ],
        ),
      ),
    );
  }
}