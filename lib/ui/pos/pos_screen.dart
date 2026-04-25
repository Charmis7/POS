// lib/ui/pos/pos_screen.dart
// ─────────────────────────────────────────────────────────────
// Full redesign matching reference image layout:
// [Col1: Cart] [Col2: Categories] [Col3: Products+Footer]
// TopBar: Shop name | Customer dropdown | Reprint | DateTime
// ─────────────────────────────────────────────────────────────

import 'dart:async';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/constants.dart';
import '../../device/printer/printer_service.dart';
import '../../domain/entities/entities.dart';
import '../../domain/logic/billing_logic.dart';
import '../../state/providers.dart';
import '../printer/printer_connect_screen.dart';
import '../theme/app_theme.dart';
import '../theme/category_mapper.dart';
import 'package:dairy_pos/ui/widgets/pos_widgets.dart';

// ─────────────────────────────────────────────────────────────
//  ROOT SCREEN
// ─────────────────────────────────────────────────────────────

class POSScreen extends ConsumerStatefulWidget {
  const POSScreen({super.key});
  @override
  ConsumerState<POSScreen> createState() => _POSScreenState();
}

class _POSScreenState extends ConsumerState<POSScreen> {
  @override
  Widget build(BuildContext context) {
    ref.listen<CheckoutState>(checkoutProvider, (_, next) => _handleCheckout(next));
    return Scaffold(
      backgroundColor: AppColors.surface,
      body: Column(children: [
        const _TopBar(),
        Expanded(
          child: LayoutBuilder(builder: (ctx, constraints) {
            final maxW = constraints.maxWidth;
            double cartW = 420;
            double catW  = 140;
            if (maxW < 1100) { cartW = 360; catW = 120; }
            if (maxW < 900) { cartW = 300; catW = 110; }
            return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _CartPanel(width: cartW),
              _CategorySidebar(width: catW),
              const Expanded(child: _ProductsAndFooter()),
            ]);
          }),
        ),
      ]),
    );
  }

  void _handleCheckout(CheckoutState state) {
    if (state.status == CheckoutStatus.success) {
      final order      = state.lastOrder!;
      final custName   = ref.read(customerNameProvider).trim();
      final custMobile = ref.read(customerMobileProvider).trim();
      ref.read(checkoutProvider.notifier).reset();
      ref.read(customerNameProvider.notifier).state   = '';
      ref.read(customerMobileProvider.notifier).state = '';
      _showSuccess(order, custName, custMobile);
    } else if (state.status == CheckoutStatus.error && state.errorMessage != null) {
      _showError(state.errorMessage!);
      ref.read(checkoutProvider.notifier).reset();
    }
  }

  void _showSuccess(OrderEntity order, String name, String mobile) {
    final m = ScaffoldMessenger.of(context);
    m.clearSnackBars();
    m.showSnackBar(SnackBar(
      content: Row(children: [
        const Icon(Icons.check_circle_rounded, color: Colors.white, size: 16),
        const SizedBox(width: 8),
        Expanded(child: Text('Order #${order.id} • ₹${order.grandTotal.toStringAsFixed(2)} via ${order.paymentMode}')),
        TextButton(
          onPressed: () { m.hideCurrentSnackBar(); _printOrder(order, name: name, mobile: mobile); },
          child: const Text('PRINT', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
        ),
      ]),
      backgroundColor: AppColors.success,
      duration: const Duration(seconds: 5),
    ));
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (ref.read(printerProvider).isConnected) {
        await _printOrder(order, name: name, mobile: mobile);
      }
    });
  }

  void _showError(String msg) => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(msg), backgroundColor: AppColors.danger,
        duration: const Duration(seconds: 4)));

  Future<void> _printOrder(OrderEntity order, {String? name, String? mobile}) async {
    final p = ref.read(printerProvider);
    if (!p.isConnected) { _showError('Printer not connected.'); return; }
    ref.read(printerProvider.notifier).setPrinting();
    final PrintResult result;
    if (p.isUsb) {
      result = await UsbPrinterService.instance.printOrder(order,
          customerName: name, customerMobile: mobile);
    } else {
      result = await BluetoothPrinterService.instance.printOrder(
          order, p.deviceAddress!, customerName: name, customerMobile: mobile);
    }
    ref.read(printerProvider.notifier).setIdle();
    if (!result.success) _showError('Print failed: ${result.error}');
  }
}

// ─────────────────────────────────────────────────────────────
//  TOP BAR
// ─────────────────────────────────────────────────────────────

class _TopBar extends ConsumerWidget {
  const _TopBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      height: 52,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(children: [
        // Shop name
        Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 32, height: 32,
            decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(8)),
            child: const Icon(Icons.storefront_rounded, color: Colors.white, size: 17),
          ),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(AppConstants.shopName,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: AppColors.textPrimary)),
            const Text('Point of Sale',
                style: TextStyle(fontSize: 10, color: AppColors.textSecondary)),
          ]),
        ]),

        const SizedBox(width: 16),
        Container(width: 1, height: 28, color: AppColors.border),
        const SizedBox(width: 16),

        // Customer dropdown
        const _CustomerDropdown(),

        const Spacer(),

        // Printer status chip
        PrinterStatusChip(),
        const SizedBox(width: 8),

        // Printer settings
        InkWell(
          onTap: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => const PrinterConnectScreen())),
          borderRadius: BorderRadius.circular(8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: const Icon(Icons.print_rounded, size: 18, color: AppColors.textSecondary),
          ),
        ),
        const SizedBox(width: 8),
        Container(width: 1, height: 28, color: AppColors.border),
        const SizedBox(width: 12),

        // Date time
        _LiveClock(),
      ]),
    );
  }
}

// Live clock that updates every minute
class _LiveClock extends StatefulWidget {
  @override
  State<_LiveClock> createState() => _LiveClockState();
}
class _LiveClockState extends State<_LiveClock> {
  late Timer _timer;
  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => setState(() {}));
  }
  @override
  void dispose() { _timer.cancel(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final date = DateFormat('dd MMM yyyy').format(now);
    final time = DateFormat('hh:mm a').format(now);
    return Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisAlignment: MainAxisAlignment.center, children: [
      Text(time, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: AppColors.textPrimary)),
      Text(date, style: const TextStyle(fontSize: 10, color: AppColors.textSecondary)),
    ]);
  }
}

// ─────────────────────────────────────────────────────────────
//  CUSTOMER DROPDOWN
// ─────────────────────────────────────────────────────────────

class _CustomerDropdown extends ConsumerStatefulWidget {
  const _CustomerDropdown();
  @override
  ConsumerState<_CustomerDropdown> createState() => _CustomerDropdownState();
}

class _CustomerDropdownState extends ConsumerState<_CustomerDropdown> {
  final _layerLink = LayerLink();
  OverlayEntry? _overlay;
  bool _open = false;

  final _nameCtrl   = TextEditingController();
  final _mobileCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _nameCtrl.text   = ref.read(customerNameProvider);
      _mobileCtrl.text = ref.read(customerMobileProvider);
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose(); _mobileCtrl.dispose();
    _closeOverlay();
    super.dispose();
  }

  void _toggleOverlay() => _open ? _closeOverlay() : _openOverlay();

  void _openOverlay() {
    setState(() => _open = true);
    _overlay = OverlayEntry(builder: (_) => _CustomerPanel(
      layerLink: _layerLink,
      nameCtrl: _nameCtrl,
      mobileCtrl: _mobileCtrl,
      onClose: _closeOverlay,
    ));
    Overlay.of(context).insert(_overlay!);
  }

  void _closeOverlay() {
    _overlay?.remove();
    _overlay = null;
    if (mounted) setState(() => _open = false);
  }

  @override
  Widget build(BuildContext context) {
    final name   = ref.watch(customerNameProvider);
    final mobile = ref.watch(customerMobileProvider);
    final hasCustomer = name.isNotEmpty || mobile.isNotEmpty;

    return CompositedTransformTarget(
      link: _layerLink,
      child: GestureDetector(
        onTap: _toggleOverlay,
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: hasCustomer ? AppColors.primaryLight : AppColors.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: hasCustomer ? AppColors.primary.withOpacity(0.4) : AppColors.border),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.person_rounded, size: 15,
                color: hasCustomer ? AppColors.primary : AppColors.textSecondary),
            const SizedBox(width: 6),
            Text(
              hasCustomer ? (name.isNotEmpty ? name : mobile) : 'Customer',
              style: TextStyle(
                fontSize: 12, fontWeight: FontWeight.w600,
                color: hasCustomer ? AppColors.primary : AppColors.textSecondary,
              ),
            ),
            if (mobile.isNotEmpty) ...[
              const SizedBox(width: 4),
              Text(' • $mobile',
                  style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
            ],
            const SizedBox(width: 6),
            Icon(_open ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                size: 16, color: AppColors.textSecondary),
          ]),
        ),
      ),
    );
  }
}

class _CustomerPanel extends ConsumerStatefulWidget {
  final LayerLink layerLink;
  final TextEditingController nameCtrl;
  final TextEditingController mobileCtrl;
  final VoidCallback onClose;

  const _CustomerPanel({
    required this.layerLink, required this.nameCtrl,
    required this.mobileCtrl, required this.onClose,
  });

  @override
  ConsumerState<_CustomerPanel> createState() => _CustomerPanelState();
}

class _CustomerPanelState extends ConsumerState<_CustomerPanel> {
  List<OrderEntity> _orders = [];
  bool _loadingOrders = false;

  Future<void> _lookupHistory() async {
    final mobile = widget.mobileCtrl.text.trim();
    if (mobile.length < 10) return;
    setState(() => _loadingOrders = true);
    try {
      final cust = await ref.read(customerRepositoryProvider).findByMobile(mobile);
      if (cust == null) { setState(() { _orders = []; _loadingOrders = false; }); return; }
      final orders = await ref.read(orderRepositoryProvider).getByCustomer(cust.id);
      setState(() { _orders = orders; _loadingOrders = false; });
    } catch (_) { setState(() => _loadingOrders = false); }
  }

  Future<void> _reprint(OrderEntity order) async {
    final p = ref.read(printerProvider);
    if (!p.isConnected) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Printer not connected'), backgroundColor: AppColors.danger));
      return;
    }
    final name   = widget.nameCtrl.text.trim();
    final mobile = widget.mobileCtrl.text.trim();
    ref.read(printerProvider.notifier).setPrinting();
    final PrintResult result;
    if (p.isUsb) {
      result = await UsbPrinterService.instance.printOrder(order,
          customerName: name, customerMobile: mobile);
    } else {
      result = await BluetoothPrinterService.instance.printOrder(
          order, p.deviceAddress!, customerName: name, customerMobile: mobile);
    }
    ref.read(printerProvider.notifier).setIdle();
    if (!result.success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Print failed: ${result.error}'), backgroundColor: AppColors.danger));
    }
  }

  InputDecoration _deco(String hint) => InputDecoration(
    isDense: true, hintText: hint,
    hintStyle: const TextStyle(fontSize: 12, color: AppColors.textHint),
    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
    filled: true, fillColor: AppColors.surface,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppColors.border)),
    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppColors.border)),
    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.5)),
  );

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('dd MMM, hh:mm a');
    return Stack(children: [
      // Tap outside to close
      Positioned.fill(child: GestureDetector(onTap: widget.onClose, behavior: HitTestBehavior.translucent)),
      // Panel
      CompositedTransformFollower(
        link: widget.layerLink,
        targetAnchor: Alignment.bottomLeft,
        followerAnchor: Alignment.topLeft,
        offset: const Offset(0, 4),
        child: Material(
          elevation: 8,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            width: 320,
            constraints: const BoxConstraints(maxHeight: 480),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              // Header
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: AppColors.border))),
                child: Row(children: [
                  const Icon(Icons.person_rounded, size: 16, color: AppColors.primary),
                  const SizedBox(width: 8),
                  const Text('Customer', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  const Spacer(),
                  GestureDetector(
                    onTap: () {
                      widget.nameCtrl.clear(); widget.mobileCtrl.clear();
                      ref.read(customerNameProvider.notifier).state   = '';
                      ref.read(customerMobileProvider.notifier).state = '';
                      setState(() => _orders = []);
                    },
                    child: const Text('Clear',
                        style: TextStyle(fontSize: 11, color: AppColors.danger, fontWeight: FontWeight.w600)),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(onTap: widget.onClose,
                    child: const Icon(Icons.close_rounded, size: 16, color: AppColors.textSecondary)),
                ]),
              ),

              // Fields
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(children: [
                  TextField(
                    controller: widget.nameCtrl,
                    decoration: _deco('Customer name'),
                    style: const TextStyle(fontSize: 12),
                    onChanged: (v) => ref.read(customerNameProvider.notifier).state = v,
                  ),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(
                      child: TextField(
                        controller: widget.mobileCtrl,
                        decoration: _deco('Mobile (10 digits)'),
                        style: const TextStyle(fontSize: 12),
                        keyboardType: TextInputType.phone,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
                        onChanged: (v) {
                          ref.read(customerMobileProvider.notifier).state = v;
                          if (v.length == 10) _lookupHistory();
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: _lookupHistory,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(Icons.history_rounded, color: Colors.white, size: 16),
                      ),
                    ),
                  ]),
                ]),
              ),

              // Order history
              if (_loadingOrders)
                const Padding(padding: EdgeInsets.all(12),
                    child: Center(child: CircularProgressIndicator(strokeWidth: 2)))
              else if (_orders.isNotEmpty) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: AppColors.border))),
                  child: Row(children: [
                    const Text('Order History',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 11, color: AppColors.textSecondary)),
                    const Spacer(),
                    Text('${_orders.length} orders',
                        style: const TextStyle(fontSize: 10, color: AppColors.textSecondary)),
                  ]),
                ),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    itemCount: _orders.length,
                    itemBuilder: (_, i) {
                      final o = _orders[i];
                      return Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(children: [
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('Order #${o.id} • ${o.paymentMode}',
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                            Text(fmt.format(o.createdAt),
                                style: const TextStyle(fontSize: 10, color: AppColors.textSecondary)),
                          ])),
                          Text('₹${o.grandTotal.toStringAsFixed(2)}',
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: AppColors.primary)),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: () => _reprint(o),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                              decoration: BoxDecoration(
                                color: AppColors.primaryLight,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: AppColors.primary.withOpacity(0.3)),
                              ),
                              child: const Row(mainAxisSize: MainAxisSize.min, children: [
                                Icon(Icons.print_rounded, size: 11, color: AppColors.primary),
                                SizedBox(width: 4),
                                Text('Reprint',
                                    style: TextStyle(fontSize: 10, color: AppColors.primary, fontWeight: FontWeight.w700)),
                              ]),
                            ),
                          ),
                        ]),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ]),
          ),
        ),
      ),
    ]);
  }
}

// ─────────────────────────────────────────────────────────────
//  CART PANEL  (Column 1)
//  Search bar → Cart items → Summary → Payment buttons
// ─────────────────────────────────────────────────────────────

class _CartPanel extends ConsumerStatefulWidget {
  final double width;
  const _CartPanel({required this.width});
  @override
  ConsumerState<_CartPanel> createState() => _CartPanelState();
}

class _CartPanelState extends ConsumerState<_CartPanel> {
  final _searchCtrl = TextEditingController();

  @override
  void dispose() { _searchCtrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final cart      = ref.watch(cartProvider);
    final billing   = ref.watch(billingProvider);
    final checkout  = ref.watch(checkoutProvider);
    final isLoading = checkout.status == CheckoutStatus.loading;

    // Filter cart items by search
    final query = _searchCtrl.text.trim().toLowerCase();
    final filtered = query.isEmpty
        ? cart
        : cart.where((c) => c.product.name.toLowerCase().contains(query)).toList();

    return Container(
      width: widget.width,
      decoration: const BoxDecoration(
        color: AppColors.cartBg,
        border: Border(right: BorderSide(color: AppColors.cartBorder)),
      ),
      child: Column(children: [
        // ── Header ───────────────────────────────────────────
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: const BoxDecoration(
            color: AppColors.cartSurface,
            border: Border(bottom: BorderSide(color: AppColors.cartBorder)),
          ),
          child: Column(children: [
            // Title row
            Row(children: [
              const Icon(Icons.receipt_long_rounded, color: Colors.white, size: 15),
              const SizedBox(width: 7),
              const Text('Current Order',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
              if (cart.isNotEmpty) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withOpacity(0.3),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text('${cart.length}',
                      style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800)),
                ),
              ],
              const Spacer(),
              if (cart.isNotEmpty)
                GestureDetector(
                  onTap: () => _confirmClear(context, ref),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.red.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: const Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.delete_sweep_rounded, size: 12, color: Colors.redAccent),
                      SizedBox(width: 3),
                      Text('Clear All', style: TextStyle(color: Colors.redAccent, fontSize: 10, fontWeight: FontWeight.w700)),
                    ]),
                  ),
                ),
            ]),
            const SizedBox(height: 8),
            // Search within cart
            SizedBox(
              height: 32,
              child: TextField(
                controller: _searchCtrl,
                onChanged: (_) {
                  if (mounted) setState(() {});
                },
                style: const TextStyle(fontSize: 12, color: Colors.white),
                decoration: InputDecoration(
                  hintText: 'Search added items…',
                  hintStyle: const TextStyle(color: Color(0xFF64748B), fontSize: 11),
                  prefixIcon: const Icon(Icons.search_rounded, size: 15, color: Color(0xFF64748B)),
                  suffixIcon: _searchCtrl.text.isNotEmpty
                      ? GestureDetector(
                          onTap: () {
                            if (mounted) {
                              setState(() => _searchCtrl.clear());
                            }
                          },
                          child: const Icon(Icons.close_rounded, size: 14, color: Color(0xFF64748B)))
                      : null,
                  contentPadding: EdgeInsets.zero,
                  filled: true, fillColor: const Color(0xFF0F172A),
                  border: InputBorder.none,
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(7),
                    borderSide: const BorderSide(color: Color(0xFF334155))),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(7),
                    borderSide: BorderSide(color: AppColors.primary.withOpacity(0.6))),
                ),
              ),
            ),
          ]),
        ),

        // ── Cart items ────────────────────────────────────────
        Expanded(
          child: cart.isEmpty
              ? _EmptyCart()
              : filtered.isEmpty
                  ? const Center(child: Text('No matching items',
                      style: TextStyle(color: Color(0xFF64748B), fontSize: 12)))
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      itemCount: filtered.length,
                      itemBuilder: (_, i) => _CartItemRow(item: filtered[i]),
                    ),
        ),

        // ── Summary + payment ────────────────────────────────
        _CartFooter(billing: billing, isLoading: isLoading),
      ]),
    );
  }

  void _confirmClear(BuildContext context, WidgetRef ref) {
    showDialog(context: context, builder: (_) => AlertDialog(
      title: const Text('Clear cart?'),
      content: const Text('Remove all items from current order?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
          onPressed: () { ref.read(cartProvider.notifier).clear(); Navigator.pop(context); },
          child: const Text('Clear', style: TextStyle(color: Colors.white)),
        ),
      ],
    ));
  }
}

// Cart item row: Name | + | Qty | - | Price | Delete
class _CartItemRow extends ConsumerWidget {
  final CartItemEntity item;
  const _CartItemRow({required this.item});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(cartProvider.notifier);
    final qty = item.quantity.round(scale: 0).toBigInt().toInt();

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF2F3D52)),
      ),
      child: Row(children: [
        // Product name
        Expanded(
          child: Text(item.product.name,
              style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
              maxLines: 2, overflow: TextOverflow.ellipsis),
        ),
        const SizedBox(width: 6),
        // + Qty -
        _QtyBtn(icon: Icons.add_rounded, onTap: () => notifier.increment(item.product.id!)),
        Container(
          width: 28, alignment: Alignment.center,
          child: Text('$qty', style: const TextStyle(
              color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800)),
        ),
        _QtyBtn(icon: Icons.remove_rounded, onTap: () => notifier.decrement(item.product.id!)),
        const SizedBox(width: 6),
        // Price
        Text('₹${item.lineTotal.toStringAsFixed(0)}',
            style: const TextStyle(color: AppColors.cartTotalGreen,
                fontSize: 12, fontWeight: FontWeight.w700)),
        const SizedBox(width: 6),
        // Delete
        GestureDetector(
          onTap: () => notifier.remove(item.product.id!),
          child: Container(
            width: 24, height: 24,
            decoration: BoxDecoration(
              color: Colors.red.withOpacity(0.15),
              borderRadius: BorderRadius.circular(5),
            ),
            child: const Icon(Icons.close_rounded, size: 13, color: Colors.redAccent),
          ),
        ),
      ]),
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
      width: 22, height: 22,
      decoration: BoxDecoration(
        color: const Color(0xFF334155),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Icon(icon, size: 13, color: const Color(0xFF94A3B8)),
    ),
  );
}

class _EmptyCart extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Center(
    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Container(width: 56, height: 56,
        decoration: BoxDecoration(color: Colors.white.withOpacity(0.05), shape: BoxShape.circle),
        child: Icon(Icons.shopping_cart_outlined, size: 26, color: Colors.white.withOpacity(0.2))),
      const SizedBox(height: 10),
      Text('Cart is empty', style: TextStyle(color: Colors.white.withOpacity(0.3),
          fontSize: 13, fontWeight: FontWeight.w600)),
      const SizedBox(height: 4),
      Text('Tap a product to add', style: TextStyle(color: Colors.white.withOpacity(0.15), fontSize: 11)),
    ]),
  );
}

// Cart footer: summary rows + payment buttons
class _CartFooter extends ConsumerWidget {
  final BillingResult billing;
  final bool isLoading;
  const _CartFooter({required this.billing, required this.isLoading});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(cartItemCountProvider);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: const BoxDecoration(
        color: AppColors.cartSurface,
        border: Border(top: BorderSide(color: AppColors.cartBorder)),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        _SR('Items', '$count'),
        const SizedBox(height: 3),
        _SR('Subtotal', billing.subtotalStr),
        if (billing.discountTotal > Decimal.zero) ...[
          const SizedBox(height: 3), _SR('Discount', '-${billing.discountStr}'),
        ],
        if (billing.taxAmount > Decimal.zero) ...[
          const SizedBox(height: 3),
          _SR(billing.effectiveTaxFraction > 0
              ? 'Tax (${(billing.effectiveTaxFraction*100).toStringAsFixed(1)}%)'
              : 'Tax', billing.taxStr),
        ],
        Divider(color: AppColors.cartBorder.withOpacity(0.6), height: 14),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          const Text('Net Amount',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
          Text(billing.grandTotalStr, style: AppText.cartTotal),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          _PayBtn('Cash', Icons.money_rounded, AppColors.cashGreen, isLoading,
              () => ref.read(checkoutProvider.notifier).checkout(PaymentMode.cash)),
          const SizedBox(width: 5),
          _PayBtn('Card', Icons.credit_card_rounded, AppColors.cardBlue, isLoading,
              () => ref.read(checkoutProvider.notifier).checkout(PaymentMode.card)),
          const SizedBox(width: 5),
          _PayBtn('UPI', Icons.qr_code_2_rounded, AppColors.upiPurple, isLoading,
              () => ref.read(checkoutProvider.notifier).checkout(PaymentMode.upi)),
        ]),
      ]),
    );
  }
}

class _SR extends StatelessWidget {
  final String label, value;
  const _SR(this.label, this.value);
  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Text(label, style: AppText.summaryLabel),
      Text(value,  style: AppText.summaryValue),
    ],
  );
}

class _PayBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final bool loading;
  final VoidCallback onTap;
  const _PayBtn(this.label, this.icon, this.color, this.loading, this.onTap);

  @override
  Widget build(BuildContext context) => Expanded(
    child: GestureDetector(
      onTap: loading ? null : onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [color, color.withOpacity(0.8)]),
          borderRadius: BorderRadius.circular(9),
          boxShadow: [BoxShadow(color: color.withOpacity(0.3), blurRadius: 6, offset: const Offset(0, 3))],
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          loading
              ? const SizedBox(width: 14, height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : Icon(icon, color: Colors.white, size: 16),
          const SizedBox(height: 3),
          Text(label, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800)),
        ]),
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────
//  CATEGORY SIDEBAR  (Column 2) — text only, no icons
// ─────────────────────────────────────────────────────────────

class _CategorySidebar extends ConsumerWidget {
  final double width;
  const _CategorySidebar({required this.width});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catsAsync  = ref.watch(categoriesProvider);
    final selectedId = ref.watch(selectedCategoryProvider);

    return Container(
      width: width,
      color: Colors.white,
      child: Column(children: [
        // Header
        Container(height: 40, alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: Color(0xFFF8F9FA),
            border: Border(bottom: BorderSide(color: AppColors.border))),
          child: const Text('CATEGORIES',
              style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800,
                  color: AppColors.textSecondary, letterSpacing: 1.0)),
        ),
        // All
        _CatTile(
          name: 'All Products',
          isSelected: selectedId == null,
          color: AppColors.primary,
          onTap: () => ref.read(selectedCategoryProvider.notifier).state = null,
        ),
        // List
        Expanded(child: catsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator(strokeWidth: 2)),
          error: (e, _) => Center(child: Text('$e', style: const TextStyle(fontSize: 10))),
          data: (cats) => ListView.builder(
            padding: EdgeInsets.zero,
            itemCount: cats.length,
            itemBuilder: (_, i) {
              final cat = cats[i];
              return _CatTile(
                name: cat.name,
                isSelected: cat.id == selectedId,
                color: CategoryMapper.colorFor(cat.colorHex),
                onTap: () => ref.read(selectedCategoryProvider.notifier).state = cat.id,
              );
            },
          ),
        )),
      ]),
    );
  }
}

class _CatTile extends StatelessWidget {
  final String name;
  final bool isSelected;
  final Color color;
  final VoidCallback onTap;
  const _CatTile({required this.name, required this.isSelected, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isSelected ? color.withOpacity(0.08) : Colors.transparent,
        border: Border(
          left: BorderSide(color: isSelected ? color : Colors.transparent, width: 3),
          bottom: const BorderSide(color: AppColors.divider),
        ),
      ),
      child: Text(name,
        style: TextStyle(
          fontSize: 12,
          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
          color: isSelected ? color : AppColors.textSecondary,
        ),
        maxLines: 2, overflow: TextOverflow.ellipsis,
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────
//  PRODUCTS + FOOTER  (Column 3)
//  Search | Product grid (3-col) | Due/Tendered/Change footer
// ─────────────────────────────────────────────────────────────

class _ProductsAndFooter extends ConsumerStatefulWidget {
  const _ProductsAndFooter();
  @override
  ConsumerState<_ProductsAndFooter> createState() => _ProductsAndFooterState();
}

class _ProductsAndFooterState extends ConsumerState<_ProductsAndFooter> {
  final _search = TextEditingController();
  final _tenderedCtrl = TextEditingController();

  @override
  void dispose() { _search.dispose(); _tenderedCtrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final productsAsync   = ref.watch(productsProvider);
    final selectedId      = ref.watch(selectedCategoryProvider);
    final catsAsync       = ref.watch(categoriesProvider);
    final billing         = ref.watch(billingProvider);

    Color accentColor = AppColors.primary;
    String sectionTitle = 'All Products';
    catsAsync.whenData((cats) {
      if (selectedId != null) {
        final cat = cats.where((c) => c.id == selectedId).firstOrNull;
        if (cat != null) { accentColor = CategoryMapper.colorFor(cat.colorHex); sectionTitle = cat.name; }
      }
    });

    // Tendered / change
    final tendered = Decimal.tryParse(_tenderedCtrl.text.trim()) ?? Decimal.zero;
    final change = tendered > billing.grandTotal ? tendered - billing.grandTotal : Decimal.zero;
    final due = billing.grandTotal > Decimal.zero ? billing.grandTotal : Decimal.zero;

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(left: BorderSide(color: AppColors.border)),
      ),
      child: Column(children: [
        // ── Search bar ─────────────────────────────────────────
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(bottom: BorderSide(color: AppColors.border)),
          ),
          child: Row(children: [
            Expanded(
              child: SizedBox(
                height: 36,
                child: TextField(
                  controller: _search,
                  onChanged: (v) {
                    ref.read(searchQueryProvider.notifier).state = v;
                  },
                  style: const TextStyle(fontSize: 12),
                  decoration: InputDecoration(
                    hintText: 'Search products…',
                    hintStyle: const TextStyle(fontSize: 12, color: AppColors.textHint),
                    prefixIcon: const Icon(Icons.search_rounded, size: 16, color: AppColors.textHint),
                    suffixIcon: _search.text.isNotEmpty
                        ? GestureDetector(
                            onTap: () {
                              _search.clear();
                              ref.read(searchQueryProvider.notifier).state = '';
                              if (mounted) setState(() {});
                            },
                            child: const Icon(Icons.close_rounded, size: 15, color: AppColors.textHint))
                        : null,
                    filled: true, fillColor: AppColors.surface,
                    contentPadding: EdgeInsets.zero,
                    border: InputBorder.none,
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: AppColors.border)),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: AppColors.primary, width: 1.5)),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            // Product count badge
            productsAsync.when(
              data: (p) => Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: accentColor.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: accentColor.withOpacity(0.2)),
                ),
                child: Text('$sectionTitle  ${p.length}',
                    style: TextStyle(fontSize: 11, color: accentColor, fontWeight: FontWeight.w700)),
              ),
              loading: () => const SizedBox.shrink(),
              error: (_, __) => const SizedBox.shrink(),
            ),
          ]),
        ),

        // ── Product grid (3 columns) ──────────────────────────
        Expanded(child: productsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('Error: $e', style: const TextStyle(color: AppColors.danger))),
          data: (products) {
            if (products.isEmpty) return Center(child: Column(
              mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.search_off_rounded, size: 44, color: AppColors.textHint.withOpacity(0.4)),
                const SizedBox(height: 10),
                const Text('No products', style: TextStyle(color: AppColors.textSecondary)),
              ]));
            return GridView.builder(
              padding: const EdgeInsets.all(10),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 10, crossAxisSpacing: 10,
                childAspectRatio: 0.75,
              ),
              itemCount: products.length,
              itemBuilder: (_, i) {
                final product = products[i];
                Color cardColor = accentColor;
                IconData cardIcon = Icons.grid_view_rounded;
                if (selectedId == null) {
                  catsAsync.whenData((cats) {
                    final cat = cats.where((c) => c.id == product.categoryId).firstOrNull;
                    if (cat != null) {
                      cardColor = CategoryMapper.colorFor(cat.colorHex);
                      cardIcon  = CategoryMapper.iconFor(cat.iconKey);
                    }
                  });
                } else {
                  catsAsync.whenData((cats) {
                    final cat = cats.where((c) => c.id == selectedId).firstOrNull;
                    if (cat != null) cardIcon = CategoryMapper.iconFor(cat.iconKey);
                  });
                }
                return ProductCard(product: product, accentColor: cardColor, categoryIcon: cardIcon);
              },
            );
          },
        )),

        // ── Due / Tendered / Change footer ────────────────────
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          child: Row(children: [
            // Due amount
            Expanded(child: _FooterAmountBox(
              label: 'Due Amount',
              value: '₹${due.toStringAsFixed(2)}',
              labelColor: AppColors.danger,
              valueColor: AppColors.danger,
              bgColor: const Color(0xFFFFF1F2),
              borderColor: const Color(0xFFFECACA),
            )),
            const SizedBox(width: 8),
            // Tendered
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Tendered', style: TextStyle(fontSize: 10, color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              SizedBox(
                height: 38,
                child: TextField(
                  controller: _tenderedCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: AppColors.textPrimary),
                  textAlign: TextAlign.right,
                  decoration: InputDecoration(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    filled: true, fillColor: AppColors.surface,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: AppColors.border)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: AppColors.border)),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: AppColors.primary, width: 1.5)),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ])),
            const SizedBox(width: 8),
            // Change
            Expanded(child: _FooterAmountBox(
              label: 'Change',
              value: '₹${change.toStringAsFixed(2)}',
              labelColor: AppColors.success,
              valueColor: AppColors.success,
              bgColor: const Color(0xFFF0FDF4),
              borderColor: const Color(0xFFBBF7D0),
            )),
          ]),
        ),
      ]),
    );
  }
}

class _FooterAmountBox extends StatelessWidget {
  final String label, value;
  final Color labelColor, valueColor, bgColor, borderColor;
  const _FooterAmountBox({
    required this.label, required this.value,
    required this.labelColor, required this.valueColor,
    required this.bgColor, required this.borderColor,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: bgColor, borderRadius: BorderRadius.circular(8),
      border: Border.all(color: borderColor),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: TextStyle(fontSize: 10, color: labelColor, fontWeight: FontWeight.w600)),
      const SizedBox(height: 4),
      Text(value, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: valueColor)),
    ]),
  );
}