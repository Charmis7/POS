// lib/ui/pos/pos_screen.dart
// ─────────────────────────────────────────────────────────────
// The POS home screen. Pure UI only.
// Zero DB calls. Zero business logic.
// Everything goes through providers.
// ─────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:decimal/decimal.dart';
import 'package:intl/intl.dart';
import 'package:flutter/services.dart';
import '../../core/constants.dart';
import '../../domain/entities/entities.dart';
import '../../domain/logic/billing_logic.dart';
import '../../state/providers.dart';
import '../theme/app_theme.dart';
import '../theme/category_mapper.dart';
import '../widgets/pos_widgets.dart';
import '../../device/printer/printer_service.dart';
import 'package:usb_serial/usb_serial.dart';
import '../printer/printer_connect_screen.dart';

class POSScreen extends ConsumerStatefulWidget {
  const POSScreen({super.key});

  @override
  ConsumerState<POSScreen> createState() => _POSScreenState();
}

class _POSScreenState extends ConsumerState<POSScreen> {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Listen for checkout status changes to show snackbars + trigger print
    ref.listen<CheckoutState>(checkoutProvider, (prev, next) {
      _handleCheckoutStateChange(next);
    });

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: Column(
        children: [
          _TopBar(searchController: _searchController),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                // Prevent layout assertions on narrow widths (e.g. phone, split-screen).
                final maxW = constraints.maxWidth;
                var cartW = AppConstants.cartPanelWidth;
                var sideW = AppConstants.categorySidebarW;

                // Ensure we always leave a minimum width for the grid.
                const minGridW = 200.0;
                if (maxW - cartW - sideW < minGridW) {
                  // First shrink cart, then hide sidebar if still tight.
                  cartW = (maxW * 0.45).clamp(220.0, AppConstants.cartPanelWidth);
                  if (maxW - cartW - sideW < minGridW) {
                    sideW = 0;
                  }
                }

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _CartPanel(width: cartW),
                    if (sideW > 0) _CategorySidebar(width: sideW),
                    const Expanded(child: _ProductGrid()),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _handleCheckoutStateChange(CheckoutState state) {
    switch (state.status) {
      case CheckoutStatus.success:
        _showSuccess(state.lastOrder!);
        ref.read(checkoutProvider.notifier).reset();
        break;
      case CheckoutStatus.error:
        if (state.errorMessage != null) {
          _showError(state.errorMessage!);
          ref.read(checkoutProvider.notifier).reset();
        }
        break;
      default:
        break;
    }
  }

  void _showSuccess(OrderEntity order) {
    final messenger = ScaffoldMessenger.of(context);
    final custName = ref.read(customerNameProvider).trim();
    final custMobile = ref.read(customerMobileProvider).trim();
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle_rounded, color: Colors.white, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Order #${order.id} saved  •  '
                '${order.grandTotal.toStringAsFixed(2)} via ${order.paymentMode}',
              ),
            ),
            TextButton(
              onPressed: () {
                messenger.hideCurrentSnackBar();
                _printOrder(order, customerName: custName, customerMobile: custMobile);
              },
              child: const Text('REPRINT', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
        backgroundColor: AppColors.success,
        duration: const Duration(seconds: 4),
      ),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final printerState = ref.read(printerProvider);
      if (printerState.isConnected && printerState.deviceAddress != null) {
        await _printOrder(order, customerName: custName, customerMobile: custMobile);
      }
    });

    // Prepare the UI for the next customer (cart already clears in checkout notifier)
    ref.read(customerNameProvider.notifier).state = '';
    ref.read(customerMobileProvider.notifier).state = '';
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppColors.danger,
        duration: const Duration(seconds: 4),
      ),
    );
  }

  Future<void> _printOrder(
    OrderEntity order, {
    String? customerName,
    String? customerMobile,
  }) async {
    final printerState = ref.read(printerProvider);
    if (!printerState.isConnected || printerState.deviceAddress == null) {
      _showError('Printer not connected. Tap the printer chip to connect.');
      return;
    }

    ref.read(printerProvider.notifier).setPrinting();
    final result = await BluetoothPrinterService.instance.printOrder(
      order,
      printerState.deviceAddress!,
      customerName: customerName,
      customerMobile: customerMobile,
    );
    ref.read(printerProvider.notifier).setIdle();

    if (!result.success) {
      _showError('Print failed: ${result.error}');
    }
  }
}

// ─────────────────────────────────────────────────────────────
//  CUSTOMER (name + mobile — saved with order; history by mobile)
// ─────────────────────────────────────────────────────────────

class _CustomerFields extends ConsumerStatefulWidget {
  const _CustomerFields();

  @override
  ConsumerState<_CustomerFields> createState() => _CustomerFieldsState();
}

class _CustomerFieldsState extends ConsumerState<_CustomerFields> {
  late final TextEditingController _name;
  late final TextEditingController _mobile;
  ProviderSubscription<String>? _nameSub;
  ProviderSubscription<String>? _mobileSub;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController();
    _mobile = TextEditingController();

    // Initialize with current provider state (important after hot restart)
    _name.text = ref.read(customerNameProvider);
    _mobile.text = ref.read(customerMobileProvider);

    // Keep controllers in sync with provider state (e.g. cleared after checkout),
    // but register listeners only once to avoid duplicate subscriptions + crashes.
    _nameSub = ref.listenManual<String>(customerNameProvider, (_, next) {
      if (!mounted) return;
      if (_name.text == next) return;
      _name.value = _name.value.copyWith(
        text: next,
        selection: TextSelection.collapsed(offset: next.length),
        composing: TextRange.empty,
      );
    });
    _mobileSub = ref.listenManual<String>(customerMobileProvider, (_, next) {
      if (!mounted) return;
      if (_mobile.text == next) return;
      _mobile.value = _mobile.value.copyWith(
        text: next,
        selection: TextSelection.collapsed(offset: next.length),
        composing: TextRange.empty,
      );
    });
  }

  @override
  void dispose() {
    _nameSub?.close();
    _mobileSub?.close();
    _name.dispose();
    _mobile.dispose();
    super.dispose();
  }

  Future<void> _openHistory() async {
    final mobile = _mobile.text.trim().replaceAll(RegExp(r'\s'), '');
    if (mobile.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter mobile number to see order history'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }
    final cust = await ref.read(customerRepositoryProvider).findByMobile(mobile);
    if (!mounted) return;
    if (cust == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No saved orders for this number yet'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }
    final orders = await ref.read(orderRepositoryProvider).getByCustomer(cust.id);
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0F172A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => _OrderHistorySheet(
        cust: cust,
        orders: orders,
        onReprint: (order) => _printOrder(
          order,
          customerName: cust.name,
          customerMobile: cust.mobile,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 108,
          height: 36,
          child: TextField(
            controller: _name,
            style: const TextStyle(fontSize: 12),
            decoration: const InputDecoration(
              isDense: true,
              hintText: 'Name',
              contentPadding:
                  EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              border: OutlineInputBorder(),
            ),
            onChanged: (v) =>
                ref.read(customerNameProvider.notifier).state = v,
          ),
        ),
        const SizedBox(width: 6),
        SizedBox(
          width: 108,
          height: 36,
          child: TextField(
            controller: _mobile,
            keyboardType: TextInputType.phone,
            style: const TextStyle(fontSize: 12),
            decoration: const InputDecoration(
              isDense: true,
              hintText: 'Mobile',
              contentPadding:
                  EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              border: OutlineInputBorder(),
            ),
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(10),
            ],
            onChanged: (v) =>
                ref.read(customerMobileProvider.notifier).state = v,
          ),
        ),
        IconButton(
          icon: const Icon(Icons.history_rounded, size: 22),
          color: AppColors.textSecondary,
          tooltip: 'Customer order history',
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          onPressed: _openHistory,
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  TOP BAR
// ─────────────────────────────────────────────────────────────

class _TopBar extends ConsumerWidget {
  final TextEditingController searchController;
  const _TopBar({required this.searchController});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final products     = ref.watch(productsProvider);
    final productCount = products.when(data: (p) => p.length, loading: () => 0, error: (_, __) => 0);

    return Container(
      height: 56,
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: AppColors.border)),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 4, offset: const Offset(0, 2))],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: [
          // Logo
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.storefront_rounded, color: Colors.white, size: 16),
                const SizedBox(width: 6),
                Text(
                  AppConstants.shopName.toUpperCase(),
                  style: const TextStyle(
                    color: Colors.white, fontWeight: FontWeight.w700,
                    fontSize: 11, letterSpacing: 0.8,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          const _CustomerFields(),
          const SizedBox(width: 10),

          // Search bar
          Expanded(
            flex: 3,
            child: SizedBox(
              height: 38,
              child: TextField(
                controller: searchController,
                onChanged: (v) => ref.read(searchQueryProvider.notifier).state = v,
                style: const TextStyle(fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'Search product or scan barcode…',
                  hintStyle: const TextStyle(color: AppColors.textHint, fontSize: 12),
                  prefixIcon: const Icon(Icons.search_rounded, size: 17, color: AppColors.textHint),
                  suffixIcon: searchController.text.isNotEmpty
                      ? GestureDetector(
                          onTap: () {
                            searchController.clear();
                            ref.read(searchQueryProvider.notifier).state = '';
                          },
                          child: const Icon(Icons.close_rounded, size: 16, color: AppColors.textHint),
                        )
                      : null,
                  border: InputBorder.none,
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
                  ),
                  filled: true,
                  fillColor: AppColors.surface,
                  contentPadding: const EdgeInsets.symmetric(vertical: 0),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),

          // Product count
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.primaryLight,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'Products ($productCount)',
              style: const TextStyle(color: AppColors.primary, fontSize: 11, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 10),

          // Printer status chip
          const PrinterStatusChip(),
          const SizedBox(width: 10),

          // Date
          Text(
            _dateStr(),
            style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
          ),
          const SizedBox(width: 10),
          IconButton(
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const PrinterConnectScreen()),
              );
            },
            icon: const Icon(Icons.print_rounded, size: 19),
            color: AppColors.textSecondary,
            tooltip: 'Bluetooth Printer',
          ),
        ],
      ),
    );
  }

  String _dateStr() {
    final now = DateTime.now();
    const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    final h = now.hour > 12 ? now.hour - 12 : now.hour == 0 ? 12 : now.hour;
    final m = now.minute.toString().padLeft(2, '0');
    final ampm = now.hour >= 12 ? 'PM' : 'AM';
    return '${now.day} ${months[now.month - 1]} ${now.year}  $h:$m $ampm';
  }
}

// ─────────────────────────────────────────────────────────────
//  CART PANEL
// ─────────────────────────────────────────────────────────────

class _CartPanel extends ConsumerWidget {
  final double width;
  const _CartPanel({required this.width});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart     = ref.watch(cartProvider);
    final billing  = ref.watch(billingProvider);
    final checkout = ref.watch(checkoutProvider);
    final isLoading = checkout.status == CheckoutStatus.loading;

    return Container(
      width: width,
      decoration: BoxDecoration(
        color: AppColors.cartBg,
        border: Border(right: BorderSide(color: AppColors.cartBorder)),
      ),
      child: Column(
        children: [
          // Header
          Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: AppColors.cartSurface,
              border: Border(bottom: BorderSide(color: AppColors.cartBorder)),
            ),
            child: Row(
              children: [
                const Icon(Icons.receipt_long_rounded, color: Colors.white, size: 17),
                const SizedBox(width: 8),
                const Text('Current Order',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13)),
                const Spacer(),
                if (cart.isNotEmpty)
                  GestureDetector(
                    onTap: () => _confirmClear(context, ref),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.red.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text('Clear',
                          style: TextStyle(color: Colors.redAccent, fontSize: 11, fontWeight: FontWeight.w600)),
                    ),
                  ),
              ],
            ),
          ),

          // Items
          Expanded(
            child: cart.isEmpty
                ? const EmptyCartPlaceholder()
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    itemCount: cart.length,
                    itemBuilder: (_, i) {
                      final item = cart[i];
                      return Row(
                        children: [
                          Expanded(child: CartItemRow(cartItem: item)),
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: GestureDetector(
                              onTap: () => ref
                                  .read(cartProvider.notifier)
                                  .remove(item.product.id!),
                              child: Container(
                                width: 26,
                                height: 26,
                                decoration: BoxDecoration(
                                  color: Colors.red.withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(7),
                                ),
                                child: const Icon(
                                  Icons.close_rounded,
                                  size: 14,
                                  color: Colors.redAccent,
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
          ),

          // Totals + payment
          _CartFooter(billing: billing, isLoading: isLoading),
        ],
      ),
    );
  }

  void _confirmClear(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Clear cart?'),
        content: const Text('All items will be removed from the current order.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () {
              ref.read(cartProvider.notifier).clear();
              Navigator.pop(context);
            },
            child: const Text('Clear', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}

class _CartFooter extends ConsumerWidget {
  final BillingResult billing;
  final bool isLoading;
  const _CartFooter({required this.billing, required this.isLoading});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cartCount = ref.watch(cartItemCountProvider);

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
      decoration: BoxDecoration(
        color: AppColors.cartSurface,
        border: Border(top: BorderSide(color: AppColors.cartBorder)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Summary
          _Row('Items',    '$cartCount'),
          const SizedBox(height: 3),
          _Row('Subtotal', billing.subtotalStr),
          if (billing.discountTotal > Decimal.zero) ...[
            const SizedBox(height: 3),
            _Row('Discount', '-${billing.discountStr}'),
          ],
          if (billing.taxAmount > Decimal.zero) ...[
            const SizedBox(height: 3),
            _Row(
              billing.effectiveTaxFraction > 0
                  ? 'Tax (${(billing.effectiveTaxFraction * 100).toStringAsFixed(1)}% avg)'
                  : 'Tax',
              billing.taxStr,
            ),
          ],
          const Divider(color: AppColors.cartBorder, height: 14),
          // Grand total
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Net Amount',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14)),
              Text(billing.grandTotalStr, style: AppText.cartTotal),
            ],
          ),
          // Payment buttons
          Row(
            children: [
              PaymentButton(
                label: 'Cash',
                icon: Icons.money_rounded,
                color: AppColors.cashGreen,
                loading: isLoading,
                onTap: () => ref.read(checkoutProvider.notifier).checkout(PaymentMode.cash),
              ),
              const SizedBox(width: 6),
              PaymentButton(
                label: 'Card',
                icon: Icons.credit_card_rounded,
                color: AppColors.cardBlue,
                loading: isLoading,
                onTap: () => ref.read(checkoutProvider.notifier).checkout(PaymentMode.card),
              ),
              const SizedBox(width: 6),
              PaymentButton(
                label: 'UPI',
                icon: Icons.qr_code_2_rounded,
                color: AppColors.upiPurple,
                loading: isLoading,
                onTap: () => ref.read(checkoutProvider.notifier).checkout(PaymentMode.upi),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final String label;
  final String value;
  const _Row(this.label, this.value);

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Text(label, style: AppText.summaryLabel),
      Text(value,  style: AppText.summaryValue),
    ],
  );
}

// ─────────────────────────────────────────────────────────────
//  CATEGORY SIDEBAR
// ─────────────────────────────────────────────────────────────

class _CategorySidebar extends ConsumerWidget {
  final double width;
  const _CategorySidebar({required this.width});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categoriesAsync  = ref.watch(categoriesProvider);
    final selectedId       = ref.watch(selectedCategoryProvider);

    return Container(
      width: width,
      color: Colors.white,
      child: Column(
        children: [
          // Header
          Container(
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: AppColors.border)),
            ),
            child: const Text('Categories',
                style: TextStyle(
                    fontSize: 10, fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary, letterSpacing: 0.5)),
          ),
          // "All Products" tile
          CategoryTile(
            category: const CategoryEntity(name: 'All', sortOrder: 0, iconKey: 'grid_view', colorHex: '#1A6B3A'),
            isSelected: selectedId == null,
            isAllProducts: true,
            color: AppColors.primary,
            icon: Icons.grid_view_rounded,
            onTap: () => ref.read(selectedCategoryProvider.notifier).state = null,
          ),
          // Dynamic categories from DB
          Expanded(
            child: categoriesAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Error\n$e',
                  style: const TextStyle(fontSize: 10), textAlign: TextAlign.center)),
              data: (categories) => ListView.builder(
                padding: const EdgeInsets.only(bottom: 8),
                itemCount: categories.length,
                itemBuilder: (_, i) {
                  final cat     = categories[i];
                  final color   = CategoryMapper.colorFor(cat.colorHex);
                  final icon    = CategoryMapper.iconFor(cat.iconKey);
                  return CategoryTile(
                    category:    cat,
                    isSelected:  cat.id == selectedId,
                    isAllProducts: false,
                    color:       color,
                    icon:        icon,
                    onTap: () => ref.read(selectedCategoryProvider.notifier).state = cat.id,
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  PRODUCT GRID
// ─────────────────────────────────────────────────────────────

class _ProductGrid extends ConsumerWidget {
  const _ProductGrid();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final productsAsync   = ref.watch(productsProvider);
    final selectedId      = ref.watch(selectedCategoryProvider);
    final categoriesAsync = ref.watch(categoriesProvider);

    // Get selected category for accent color
    Color accentColor = AppColors.primary;
    IconData sectionIcon = Icons.grid_view_rounded;
    String sectionTitle = 'All Products';

    categoriesAsync.whenData((cats) {
      if (selectedId != null) {
        final cat = cats.where((c) => c.id == selectedId).firstOrNull;
        if (cat != null) {
          accentColor  = CategoryMapper.colorFor(cat.colorHex);
          sectionIcon  = CategoryMapper.iconFor(cat.iconKey);
          sectionTitle = cat.name;
        }
      }
    });

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(left: BorderSide(color: AppColors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section header
          Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border(bottom: BorderSide(color: AppColors.border)),
            ),
            child: Row(
              children: [
                Container(
                  width: 8, height: 8,
                  decoration: BoxDecoration(color: accentColor, shape: BoxShape.circle),
                ),
                const SizedBox(width: 8),
                Text(sectionTitle, style: AppText.sectionHeader),
                const SizedBox(width: 8),
                productsAsync.when(
                  data: (p) => Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: accentColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text('${p.length}',
                        style: TextStyle(fontSize: 10, color: accentColor, fontWeight: FontWeight.w700)),
                  ),
                  loading: () => const SizedBox.shrink(),
                  error: (_, __) => const SizedBox.shrink(),
                ),
              ],
            ),
          ),

          // Grid
          Expanded(
            child: productsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, st) => Center(
                child: Text('Error loading products: $e',
                    style: const TextStyle(color: AppColors.danger)),
              ),
              data: (products) {
                if (products.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.search_off_rounded, size: 48, color: AppColors.textHint.withOpacity(0.5)),
                        const SizedBox(height: 12),
                        const Text('No products found', style: TextStyle(color: AppColors.textSecondary)),
                      ],
                    ),
                  );
                }
                return GridView.builder(
                  padding: const EdgeInsets.all(12),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: AppConstants.productCardMaxW,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: AppConstants.productCardRatio,
                  ),
                  itemCount: products.length,
                  // addAutomaticKeepAlives: false, // uncomment for 500+ products
                  itemBuilder: (_, i) {
                    final product = products[i];
                    // Get category color for card
                    Color cardColor = accentColor;
                    IconData cardIcon = sectionIcon;
                    if (selectedId == null) {
                      // All products: get each product's own category color
                      categoriesAsync.whenData((cats) {
                        final cat = cats.where((c) => c.id == product.categoryId).firstOrNull;
                        if (cat != null) {
                          cardColor = CategoryMapper.colorFor(cat.colorHex);
                          cardIcon  = CategoryMapper.iconFor(cat.iconKey);
                        }
                      });
                    }
                    return ProductCard(
                      product: product,
                      accentColor: cardColor,
                      categoryIcon: cardIcon,
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  ORDER HISTORY SHEET  (with reprint per order)
// ─────────────────────────────────────────────────────────────

class _OrderHistorySheet extends StatelessWidget {
  final dynamic cust;
  final List<OrderEntity> orders;
  final Future<void> Function(OrderEntity) onReprint;

  const _OrderHistorySheet({
    required this.cust,
    required this.orders,
    required this.onReprint,
  });

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('dd MMM yyyy, hh:mm a');
    final sheetH = MediaQuery.of(context).size.height * 0.65;

    return SizedBox(
      height: sheetH,
      child: Column(
        children: [
          // ── Sheet handle ────────────────────────────────
          const SizedBox(height: 10),
          Container(
            width: 36, height: 4,
            decoration: BoxDecoration(
              color: const Color(0xFF334155),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 14),

          // ── Header ──────────────────────────────────────
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Container(
                  width: 40, height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withOpacity(0.15),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.history_rounded,
                      color: AppColors.primary, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        cust.name.isNotEmpty ? cust.name : 'Customer',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      Text(
                        cust.mobile,
                        style: const TextStyle(
                          color: Color(0xFF64748B),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '${orders.length} order${orders.length == 1 ? '' : 's'}',
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),
          const Divider(color: Color(0xFF1E293B), height: 1),

          // ── Order list ──────────────────────────────────
          Expanded(
            child: orders.isEmpty
                ? const Center(
                    child: Text(
                      'No orders yet',
                      style: TextStyle(color: Color(0xFF64748B)),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                    itemCount: orders.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 6),
                    itemBuilder: (_, i) {
                      final o = orders[i];
                      return _OrderHistoryTile(
                        order: o,
                        dateStr: fmt.format(o.createdAt),
                        onReprint: () async {
                          Navigator.pop(context);
                          await onReprint(o);
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _OrderHistoryTile extends StatefulWidget {
  final OrderEntity order;
  final String dateStr;
  final VoidCallback onReprint;

  const _OrderHistoryTile({
    required this.order,
    required this.dateStr,
    required this.onReprint,
  });

  @override
  State<_OrderHistoryTile> createState() => _OrderHistoryTileState();
}

class _OrderHistoryTileState extends State<_OrderHistoryTile> {
  bool _printing = false;

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF334155)),
      ),
      child: Row(
        children: [
          // Order icon
          Container(
            width: 38, height: 38,
            decoration: BoxDecoration(
              color: const Color(0xFF334155),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.receipt_long_rounded,
                size: 18, color: Color(0xFF94A3B8)),
          ),
          const SizedBox(width: 12),

          // Order info
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'Order #${o.id}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: _modeColor(o.paymentMode).withOpacity(0.15),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        o.paymentMode,
                        style: TextStyle(
                          color: _modeColor(o.paymentMode),
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  widget.dateStr,
                  style: const TextStyle(
                    color: Color(0xFF64748B),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),

          // Amount
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '₹${o.grandTotal.toStringAsFixed(2)}',
                style: const TextStyle(
                  color: AppColors.cartTotalGreen,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              // Reprint button
              GestureDetector(
                onTap: _printing ? null : () async {
                  setState(() => _printing = true);
                  widget.onReprint();
                  await Future.delayed(const Duration(seconds: 1));
                  if (mounted) setState(() => _printing = false);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: _printing
                        ? AppColors.primary.withOpacity(0.3)
                        : AppColors.primary.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(
                      color: AppColors.primary.withOpacity(0.35),
                    ),
                  ),
                  child: _printing
                      ? const SizedBox(
                          width: 12, height: 12,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.5,
                            color: AppColors.primary,
                          ),
                        )
                      : const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.print_rounded,
                                size: 12, color: AppColors.primary),
                            SizedBox(width: 4),
                            Text(
                              'Reprint',
                              style: TextStyle(
                                color: AppColors.primary,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Color _modeColor(String mode) {
    switch (mode) {
      case 'CASH': return AppColors.cashGreen;
      case 'CARD': return AppColors.cardBlue;
      case 'UPI':  return AppColors.upiPurple;
      default:     return AppColors.textSecondary;
    }
  }
}