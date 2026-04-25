import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants.dart';
import '../../domain/entities/entities.dart';
import '../../state/providers.dart';
import '../theme/app_theme.dart';
import '../printer/printer_connect_screen.dart';
import '../../device/printer/printer_service.dart';

// ─────────────────────────────────────────────────────────────
// PRODUCT IMAGE
// ─────────────────────────────────────────────────────────────

class ProductImage extends StatelessWidget {
  final ProductEntity product;
  final Color accentColor;
  final IconData icon;

  const ProductImage({
    super.key,
    required this.product,
    required this.accentColor,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final path = product.imagePath;

    Widget fallback() => Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                accentColor.withOpacity(0.2),
                accentColor.withOpacity(0.05),
              ],
            ),
          ),
          child: Center(
            child: Icon(icon, size: 26, color: accentColor.withOpacity(0.6)),
          ),
        );

    if (path == null || path.isEmpty) return fallback();

    if (path.startsWith('assets/')) {
      return Image.asset(path, fit: BoxFit.cover, errorBuilder: (_, __, ___) => fallback());
    }

    if (path.startsWith('/') || path.startsWith('file://')) {
      return Image.file(File(path), fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => fallback());
    }

    return CachedNetworkImage(
      imageUrl: path,
      fit: BoxFit.cover,
      placeholder: (_, __) => fallback(),
      errorWidget: (_, __, ___) => fallback(),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// PRODUCT CARD
// ─────────────────────────────────────────────────────────────

class ProductCard extends ConsumerWidget {
  final ProductEntity product;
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
    final cartQty = ref.read(cartProvider.notifier).quantityOf(product.id!);
    final inCart = cartQty > 0;

    return GestureDetector(
      onTap: () => ref.read(cartProvider.notifier).addProduct(product),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        decoration: BoxDecoration(
          color: AppColors.cardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: inCart ? accentColor.withOpacity(0.6) : AppColors.border,
          ),
        ),
        child: Column(
          children: [
            Expanded(
              flex: 5,
              child: Stack(
                children: [
                  ProductImage(
                    product: product,
                    accentColor: accentColor,
                    icon: categoryIcon,
                  ),
                  if (product.isWeightBased)
                    Positioned(
                      top: 6,
                      left: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text('WT',
                            style: TextStyle(color: Colors.white, fontSize: 9)),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              flex: 3,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(product.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.productName),
                    const Spacer(),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('₹${product.price.toStringAsFixed(0)}',
                                  style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: accentColor)),
                              Text(product.unit,
                                  style: const TextStyle(fontSize: 9)),
                            ],
                          ),
                        ),
                        Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: accentColor,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(Icons.add, color: Colors.white),
                        ),
                      ],
                    )
                  ],
                ),
              ),
            )
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// 🖨️ THIS WAS MISSING — FIXED HERE
// ─────────────────────────────────────────────────────────────

class PrinterStatusChip extends ConsumerWidget {
  const PrinterStatusChip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final printer = ref.watch(printerProvider);

    Color color;
    String label;
    IconData icon;

    switch (printer.status) {
      case PrinterStatus.connected:
      case PrinterStatus.printing:
        color = AppColors.success;
        label = printer.deviceName ?? "Printer";
        icon = Icons.print_rounded;
        break;

      case PrinterStatus.connecting:
        color = AppColors.warning;
        label = "Connecting...";
        icon = Icons.bluetooth_searching;
        break;

      case PrinterStatus.error:
        color = AppColors.danger;
        label = "Error";
        icon = Icons.print_disabled;
        break;

      default:
        color = AppColors.textHint;
        label = "No Printer";
        icon = Icons.print_outlined;
    }

    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const PrinterConnectScreen()),
        );
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: color.withOpacity(0.12),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withOpacity(0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 5),
            Text(label,
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: color)),
          ],
        ),
      ),
    );
  }
}