// lib/ui/widgets/pos_widgets.dart
// ─────────────────────────────────────────────────────────────
// All reusable POS widgets. Each is a ConsumerWidget
// that reads from providers — never receives raw data
// passed down through many layers.
// ─────────────────────────────────────────────────────────────

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../core/constants.dart';
import '../../device/printer/printer_service.dart';
import '../../domain/entities/entities.dart';
import '../../state/providers.dart';
import '../theme/app_theme.dart';
import '../pos/receipt_preview_screen.dart';
import '../printer/printer_connect_screen.dart';

// ─────────────────────────────────────────────────────────────
//  PRODUCT CARD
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
    ref.watch(cartProvider);
    final cartQty   = ref.read(cartProvider.notifier).quantityOf(product.id!);
    final inCart    = cartQty > 0;

    return GestureDetector(
      onTap: () => ref.read(cartProvider.notifier).addProduct(product),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: AppColors.cardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: inCart ? accentColor.withOpacity(0.6) : AppColors.border,
            width: inCart ? 1.5 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: inCart
                  ? accentColor.withOpacity(0.15)
                  : Colors.black.withOpacity(0.04),
              blurRadius: inCart ? 8 : 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Image area ──────────────────────────────
            Expanded(
              flex: 5,
              child: Stack(
                children: [
                  _ProductImage(product: product, accentColor: accentColor, icon: categoryIcon),
                  if (inCart)
                    Positioned(
                      top: 6, right: 6,
                      child: _CartBadge(qty: cartQty, color: accentColor),
                    ),
                  if (product.isWeightBased)
                    Positioned(
                      top: 6, left: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text('WT', style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w700)),
                      ),
                    ),
                ],
              ),
            ),
            // ── Info area ───────────────────────────────
            Expanded(
              flex: 3,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.name,
                      style: AppText.productName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const Spacer(),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '₹${product.price.toStringAsFixed(0)}',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: accentColor,
                                ),
                              ),
                              Text(
                                product.unit,
                                style: TextStyle(fontSize: 9, color: AppColors.textHint),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          width: AppConstants.touchTargetMin * 0.65,
                          height: AppConstants.touchTargetMin * 0.65,
                          decoration: BoxDecoration(
                            color: accentColor,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(Icons.add_rounded, color: Colors.white, size: 18),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Separate widget so image loading doesn't trigger card rebuild
class _ProductImage extends StatelessWidget {
  final ProductEntity product;
  final Color accentColor;
  final IconData icon;

  const _ProductImage({required this.product, required this.accentColor, required this.icon});

  @override
  Widget build(BuildContext context) {
    if (product.imagePath != null && product.imagePath!.isNotEmpty) {
      // Asset image
      if (product.imagePath!.startsWith('assets/')) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(11)),
          child: Container(
            color: Colors.white,
            padding: const EdgeInsets.all(10),
            child: Image.asset(
              product.imagePath!,
              fit: BoxFit.contain,
              alignment: Alignment.center,
              width: double.infinity,
              filterQuality: FilterQuality.high,
              errorBuilder: (_, __, ___) => _Placeholder(color: accentColor, icon: icon),
            ),
          ),
        );
      }
      // Local file image (from image_picker)
      if (product.imagePath!.startsWith('/') || product.imagePath!.startsWith('file://')) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(11)),
          child: Container(
            color: Colors.white,
            padding: const EdgeInsets.all(10),
            child: Image.file(
              File(product.imagePath!),
              fit: BoxFit.contain,
              alignment: Alignment.center,
              width: double.infinity,
              filterQuality: FilterQuality.high,
              errorBuilder: (_, __, ___) => _Placeholder(color: accentColor, icon: icon),
            ),
          ),
        );
      }
      // Network image (fallback / dev)
      return ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(11)),
        child: CachedNetworkImage(
          imageUrl: product.imagePath!,
          width: double.infinity,
          memCacheWidth: 240,
          fadeInDuration: const Duration(milliseconds: 120),
          placeholder: (_, __) => _LoadingPlaceholder(color: accentColor),
          errorWidget: (_, __, ___) => _Placeholder(color: accentColor, icon: icon),
          imageBuilder: (_, img) => Container(
            color: Colors.white,
            padding: const EdgeInsets.all(10),
            child: Image(
              image: img,
              fit: BoxFit.contain,
              alignment: Alignment.center,
              filterQuality: FilterQuality.high,
            ),
          ),
        ),
      );
    }
    return _Placeholder(color: accentColor, icon: icon);
  }
}

class _Placeholder extends StatelessWidget {
  final Color color;
  final IconData icon;
  const _Placeholder({required this.color, required this.icon});
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: const BorderRadius.vertical(top: Radius.circular(11)),
    child: Container(
      color: color.withOpacity(0.08),
      child: Center(child: Icon(icon, size: 36, color: color.withOpacity(0.4))),
    ),
  );
}

class _LoadingPlaceholder extends StatelessWidget {
  final Color color;
  const _LoadingPlaceholder({required this.color});
  @override
  Widget build(BuildContext context) => Container(
    color: color.withOpacity(0.06),
    child: Center(child: SizedBox(
      width: 20, height: 20,
      child: CircularProgressIndicator(strokeWidth: 2, color: color),
    )),
  );
}

class _CartBadge extends StatelessWidget {
  final int qty;
  final Color color;
  const _CartBadge({required this.qty, required this.color});
  @override
  Widget build(BuildContext context) => Container(
    width: 22, height: 22,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 1.5)),
    child: Center(
      child: Text('$qty', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800)),
    ),
  );
}

// ─────────────────────────────────────────────────────────────
//  CATEGORY TILE
// ─────────────────────────────────────────────────────────────

class CategoryTile extends StatelessWidget {
  final CategoryEntity category;
  final bool isSelected;
  final bool isAllProducts;
  final Color color;
  final IconData icon;
  final VoidCallback onTap;

  const CategoryTile({
    super.key,
    required this.category,
    required this.isSelected,
    required this.isAllProducts,
    required this.color,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? color.withOpacity(0.12) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? color.withOpacity(0.4) : Colors.transparent,
            width: 1.2,
          ),
        ),
        child: Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 40, height: 40,
              decoration: BoxDecoration(
                color: isSelected ? color : color.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 19,
                  color: isSelected ? Colors.white : color),
            ),
            const SizedBox(height: 5),
            Text(
              isAllProducts ? 'All' : category.name,
              style: AppText.categoryLabel.copyWith(
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w400,
                color: isSelected ? color : AppColors.textSecondary,
              ),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  CART ITEM ROW
// ─────────────────────────────────────────────────────────────

class CartItemRow extends ConsumerWidget {
  final CartItemEntity cartItem;

  const CartItemRow({super.key, required this.cartItem});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(cartProvider.notifier);
    final product  = cartItem.product;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.06),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          // Small product thumbnail
          _MiniThumb(product: product),
          const SizedBox(width: 8),
          // Name + unit price
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(product.name, style: AppText.cartItemName, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text('₹${product.price.toStringAsFixed(0)} × ${cartItem.quantity.toStringAsFixed(0)}',
                    style: AppText.cartItemMeta),
              ],
            ),
          ),
          // Qty controls
          _QtyControl(
            qty: cartItem.quantity.round(scale: 0).toBigInt().toInt(),
            onDecrement: () => notifier.decrement(product.id!),
            onIncrement: () => notifier.increment(product.id!),
          ),
          const SizedBox(width: 8),
          // Line total
          Text(
            '₹${cartItem.lineTotal.toStringAsFixed(0)}',
            style: const TextStyle(color: AppColors.cartTotalGreen, fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _MiniThumb extends StatelessWidget {
  final ProductEntity product;
  const _MiniThumb({required this.product});

  @override
  Widget build(BuildContext context) {
    final path = product.imagePath;
    if (path != null && path.isNotEmpty) {
      if (path.startsWith('assets/')) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Image.asset(
            path,
            width: 36,
            height: 36,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => _thumbPlaceholder(),
          ),
        );
      }
      if (path.startsWith('/') || path.startsWith('file://')) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Image.file(File(path), width: 36, height: 36, fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _thumbPlaceholder()),
        );
      }
      return ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: CachedNetworkImage(
          imageUrl: path,
          width: 36,
          height: 36,
          fit: BoxFit.cover,
          memCacheWidth: 72,
          placeholder: (_, __) => _thumbPlaceholder(),
          errorWidget: (_, __, ___) => _thumbPlaceholder(),
        ),
      );
    }
    return _thumbPlaceholder();
  }

  Widget _thumbPlaceholder() => Container(
    width: 36, height: 36,
    decoration: BoxDecoration(
      color: Colors.white.withOpacity(0.1),
      borderRadius: BorderRadius.circular(6),
    ),
    child: const Icon(Icons.fastfood_outlined, size: 16, color: Colors.white30),
  );
}

class _QtyControl extends StatelessWidget {
  final int qty;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;

  const _QtyControl({required this.qty, required this.onDecrement, required this.onIncrement});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _QtyBtn(icon: Icons.remove, onTap: onDecrement),
        Container(
          width: 28,
          alignment: Alignment.center,
          child: Text('$qty', style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
        ),
        _QtyBtn(icon: Icons.add, onTap: onIncrement),
      ],
    );
  }
}

class _QtyBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _QtyBtn({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      width: AppConstants.touchTargetMin * 0.55,
      height: AppConstants.touchTargetMin * 0.55,
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Icon(icon, size: 14, color: Colors.white70),
    ),
  );
}

// ─────────────────────────────────────────────────────────────
//  PAYMENT BUTTON
// ─────────────────────────────────────────────────────────────

class PaymentButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final bool loading;

  const PaymentButton({
    super.key,
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) => Expanded(
    child: GestureDetector(
      onTap: loading ? null : onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 100),
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          color: loading ? color.withOpacity(0.5) : color,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Column(
          children: [
            loading
                ? const SizedBox(
                    width: 16, height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : Icon(icon, color: Colors.white, size: 17),
            const SizedBox(height: 3),
            Text(label,
                style: const TextStyle(
                    color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────
//  PRINTER STATUS CHIP
// ─────────────────────────────────────────────────────────────

class PrinterStatusChip extends ConsumerWidget {
  const PrinterStatusChip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final printer = ref.watch(printerProvider);

    Color chipColor;
    String label;
    IconData chipIcon;

    switch (printer.status) {
      case PrinterStatus.connected:
      case PrinterStatus.printing:
        chipColor = AppColors.success;
        label     = printer.deviceName ?? 'Printer';
        chipIcon  = Icons.print_rounded;
        break;
      case PrinterStatus.connecting:
        chipColor = AppColors.warning;
        label     = 'Connecting…';
        chipIcon  = Icons.bluetooth_searching_rounded;
        break;
      case PrinterStatus.error:
        chipColor = AppColors.danger;
        label     = 'Print Error';
        chipIcon  = Icons.print_disabled_rounded;
        break;
      default:
        chipColor = AppColors.textHint;
        label     = 'No Printer';
        chipIcon  = Icons.print_outlined;
    }

    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const PrinterConnectScreen()),
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: chipColor.withOpacity(0.12),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: chipColor.withOpacity(0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(chipIcon, size: 14, color: chipColor),
            const SizedBox(width: 5),
            Text(label,
                style: TextStyle(fontSize: 11, color: chipColor, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

class _PrinterPickerDialog extends StatefulWidget {
  final WidgetRef ref;
  const _PrinterPickerDialog({required this.ref});

  @override
  State<_PrinterPickerDialog> createState() => _PrinterPickerDialogState();
}

class _PrinterPickerDialogState extends State<_PrinterPickerDialog> {
  List<Map<String, String>> _devices = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadDevices();
  }

  Future<bool> _ensureBtPermissions() async {
    final connect = await Permission.bluetoothConnect.request();
    final scan = await Permission.bluetoothScan.request();
    return connect.isGranted && scan.isGranted;
  }

  Future<void> _loadDevices() async {
    setState(() {
      _loading = true;
      _error = null;
      _devices = [];
    });
    try {
      final ok = await _ensureBtPermissions();
      if (!ok) {
        setState(() {
          _error = 'Bluetooth permission denied. Allow it in Settings and try again.';
          _loading = false;
        });
        return;
      }
      final devices = await BluetoothPrinterService.instance.getPairedDevices();
      devices.sort((a, b) => (a['name'] ?? '').compareTo(b['name'] ?? ''));
      setState(() {
        _devices = devices;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = 'Failed to load paired devices: $e';
        _loading = false;
      });
    }
  }

  Future<void> _connect(Map<String, String> d) async {
    final name = d['name'] ?? 'Printer';
    final address = d['address'];
    if (address == null || address.isEmpty) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final ok = await _ensureBtPermissions();
      if (!ok) {
        setState(() => _error = 'Bluetooth permission denied.');
        return;
      }

      widget.ref.read(printerProvider.notifier).setConnecting();
      await BluetoothPrinterService.instance.connect(address);
      widget.ref.read(printerProvider.notifier).setConnected(name, address);
      if (!mounted) return;
      Navigator.pop(context);
    } catch (e) {
      widget.ref.read(printerProvider.notifier).setError('Connect failed: $e');
      setState(() => _error = 'Connect failed: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Select Bluetooth Printer'),
      content: _loading
          ? const SizedBox(
              height: 80,
              child: Center(child: CircularProgressIndicator()),
            )
          : _error != null
              ? Text(_error!)
              : _devices.isEmpty
              ? const Text('No paired devices found.\nPair your printer in Bluetooth settings first.')
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: _devices.map((d) => ListTile(
                    leading: const Icon(Icons.print_rounded),
                    title: Text(d['name']!),
                    subtitle: Text(d['address']!, style: const TextStyle(fontSize: 11)),
                    onTap: _loading ? null : () => _connect(d),
                  )).toList(),
                ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  EMPTY CART PLACEHOLDER
// ─────────────────────────────────────────────────────────────

class EmptyCartPlaceholder extends StatelessWidget {
  const EmptyCartPlaceholder({super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.shopping_cart_outlined, size: 44, color: Colors.white.withOpacity(0.18)),
        const SizedBox(height: 10),
        Text('No items', style: TextStyle(color: Colors.white.withOpacity(0.3), fontSize: 13)),
        const SizedBox(height: 4),
        Text('Tap any product to add', style: TextStyle(color: Colors.white.withOpacity(0.18), fontSize: 11)),
      ],
    ),
  );
}