// lib/state/providers.dart
// ─────────────────────────────────────────────────────────────
// All Riverpod providers in one file.
// UI imports this file only — never imports repos or DB directly.
// ─────────────────────────────────────────────────────────────

import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/repositories/repositories.dart';
import '../domain/entities/entities.dart';
import '../domain/logic/billing_logic.dart';

// ─────────────────────────────────────────────────────────────
//  REPOSITORY PROVIDERS (singleton instances)
// ─────────────────────────────────────────────────────────────

final categoryRepositoryProvider = Provider<ICategoryRepository>(
  (ref) => SqliteCategoryRepository(),
);

final productRepositoryProvider = Provider<IProductRepository>(
  (ref) => SqliteProductRepository(),
);

final orderRepositoryProvider = Provider<IOrderRepository>(
  (ref) => SqliteOrderRepository(),
);

final customerRepositoryProvider = Provider<ICustomerRepository>(
  (ref) => SqliteCustomerRepository(),
);

/// Customer for the current sale (optional). Used at checkout and for history lookup.
final customerNameProvider = StateProvider<String>((ref) => '');
final customerMobileProvider = StateProvider<String>((ref) => '');

// ─────────────────────────────────────────────────────────────
//  CATEGORY STATE
// ─────────────────────────────────────────────────────────────

final categoriesProvider = FutureProvider<List<CategoryEntity>>((ref) async {
  final repo = ref.read(categoryRepositoryProvider);
  return repo.getAll();
});

// Currently selected category id (null = All Products)
final selectedCategoryProvider = StateProvider<int?>((ref) => null);

// ─────────────────────────────────────────────────────────────
//  PRODUCT STATE
// ─────────────────────────────────────────────────────────────

final searchQueryProvider = StateProvider<String>((ref) => '');

// Products for the currently selected category + search query
final productsProvider = FutureProvider<List<ProductEntity>>((ref) async {
  final repo        = ref.read(productRepositoryProvider);
  final categoryId  = ref.watch(selectedCategoryProvider);
  final query       = ref.watch(searchQueryProvider);

  if (query.isNotEmpty) return repo.search(query);
  if (categoryId == null) return repo.getAll();
  return repo.getByCategory(categoryId);
});

// ─────────────────────────────────────────────────────────────
//  CART STATE
// ─────────────────────────────────────────────────────────────

class CartNotifier extends StateNotifier<List<CartItemEntity>> {
  CartNotifier() : super([]);

  // Add product. If already in cart, increment qty.
  void addProduct(ProductEntity product) {
    final idx = state.indexWhere((c) => c.product.id == product.id);
    if (idx >= 0) {
      // Clone the list, update the item — immutable update
      final updated = [...state];
      updated[idx] = updated[idx].copyWith(
        quantity: updated[idx].quantity + Decimal.one,
      );
      state = updated;
    } else {
      state = [...state, CartItemEntity(product: product, quantity: Decimal.one)];
    }
  }

  // Increment qty by 1
  void increment(int productId) {
    state = [
      for (final item in state)
        if (item.product.id == productId)
          item.copyWith(quantity: item.quantity + Decimal.one)
        else
          item,
    ];
  }

  // Decrement qty by 1. Remove if qty reaches 0.
  void decrement(int productId) {
    state = state
        .map((item) {
          if (item.product.id != productId) return item;
          final newQty = item.quantity - Decimal.one;
          return newQty > Decimal.zero ? item.copyWith(quantity: newQty) : null;
        })
        .whereType<CartItemEntity>()
        .toList();
  }

  // Set exact quantity (for weight-based items)
  void setQuantity(int productId, Decimal qty) {
    if (qty <= Decimal.zero) {
      remove(productId);
      return;
    }
    state = [
      for (final item in state)
        if (item.product.id == productId)
          item.copyWith(quantity: qty)
        else
          item,
    ];
  }

  void remove(int productId) {
    state = state.where((c) => c.product.id != productId).toList();
  }

  void clear() => state = [];

  int quantityOf(int productId) {
    final idx = state.indexWhere((c) => c.product.id == productId);
    if (idx < 0) return 0;
    return state[idx].quantity.round(scale: 0).toBigInt().toInt();
  }
}

final cartProvider = StateNotifierProvider<CartNotifier, List<CartItemEntity>>(
  (ref) => CartNotifier(),
);

// ─────────────────────────────────────────────────────────────
//  BILLING DERIVED STATE (auto-recomputes when cart changes)
// ─────────────────────────────────────────────────────────────

final taxEnabledProvider = StateProvider<bool>((ref) => true);

final billingProvider = Provider<BillingResult>((ref) {
  final cart       = ref.watch(cartProvider);
  final taxEnabled = ref.watch(taxEnabledProvider);
  return BillingLogic.calculate(cart, taxEnabled: taxEnabled);
});

final cartItemCountProvider = Provider<int>((ref) {
  final cart = ref.watch(cartProvider);
  return cart.fold(0, (sum, c) => sum + c.quantity.round(scale: 0).toBigInt().toInt());
});

// ─────────────────────────────────────────────────────────────
//  CHECKOUT STATE
// ─────────────────────────────────────────────────────────────

enum CheckoutStatus { idle, loading, success, error }

class CheckoutState {
  final CheckoutStatus status;
  final String? errorMessage;
  final OrderEntity? lastOrder;

  const CheckoutState({
    this.status = CheckoutStatus.idle,
    this.errorMessage,
    this.lastOrder,
  });

  CheckoutState copyWith({
    CheckoutStatus? status,
    String? errorMessage,
    OrderEntity? lastOrder,
  }) =>
      CheckoutState(
        status: status ?? this.status,
        errorMessage: errorMessage ?? this.errorMessage,
        lastOrder: lastOrder ?? this.lastOrder,
      );
}

class CheckoutNotifier extends StateNotifier<CheckoutState> {
  final Ref _ref;
  CheckoutNotifier(this._ref) : super(const CheckoutState());

  Future<void> checkout(String paymentMode) async {
    final cart    = _ref.read(cartProvider);
    final billing = _ref.read(billingProvider);

    // 1. Validate
    final error = BillingLogic.validateCheckout(cart);
    if (error != null) {
      state = state.copyWith(status: CheckoutStatus.error, errorMessage: error);
      return;
    }

    state = state.copyWith(status: CheckoutStatus.loading);

    try {
      final orderRepo  = _ref.read(orderRepositoryProvider);
      final custRepo   = _ref.read(customerRepositoryProvider);
      final now        = DateTime.now();

      int? customerId;
      final mobileRaw = _ref.read(customerMobileProvider);
      final nameRaw   = _ref.read(customerNameProvider);
      final mobile    = mobileRaw.replaceAll(RegExp(r'\s'), '');
      if (mobile.isNotEmpty) {
        final isValid = RegExp(r'^\d{10}$').hasMatch(mobile);
        if (!isValid) {
          state = state.copyWith(
            status: CheckoutStatus.error,
            errorMessage: 'Enter valid 10-digit mobile number',
          );
          return;
        }
        customerId = await custRepo.upsertByMobile(
          name: nameRaw.trim().isEmpty ? 'Customer' : nameRaw.trim(),
          mobile: mobile,
        );
      }

      // 2. Build order entity (no id yet)
      final orderToSave = OrderEntity(
        customerId: customerId,
        items: [],
        subtotal: billing.subtotal,
        taxAmount: billing.taxAmount,
        discountTotal: billing.discountTotal,
        grandTotal: billing.grandTotal,
        paymentMode: paymentMode,
        createdAt: now,
      );

      // 3. Build order items (snapshot)
      final itemsToSave = cart
          .map((c) => OrderItemEntity(
                orderId: 0, // assigned by repo
                productId: c.product.id!,
                productName: c.product.name,
                qty: c.quantity,
                unitPrice: c.product.price,
                lineTotal: c.lineTotal,
              ))
          .toList();

      // 4. Save atomically (repo uses SQLite transaction)
      final savedOrder = await orderRepo.saveOrder(
        order: orderToSave,
        items: itemsToSave,
      );

      // 5. Clear cart (UI clears customer fields after printing)
      _ref.read(cartProvider.notifier).clear();

      state = state.copyWith(status: CheckoutStatus.success, lastOrder: savedOrder);
    } catch (e) {
      state = state.copyWith(
        status: CheckoutStatus.error,
        errorMessage: 'Order save failed: ${e.toString()}',
      );
    }
  }

  void reset() => state = const CheckoutState();
}

final checkoutProvider =
    StateNotifierProvider<CheckoutNotifier, CheckoutState>(
  (ref) => CheckoutNotifier(ref),
);

// ─────────────────────────────────────────────────────────────
//  PRINTER STATE
// ─────────────────────────────────────────────────────────────

enum PrinterStatus { disconnected, connecting, connected, printing, error }

// Whether we connected via BT or USB
enum PrinterConnectionType { bluetooth, usb }

class PrinterState {
  final PrinterStatus status;
  final String? deviceName;
  final String? deviceAddress;          // BT address or USB device id
  final String? errorMessage;
  final PrinterConnectionType connectionType;

  const PrinterState({
    this.status = PrinterStatus.disconnected,
    this.deviceName,
    this.deviceAddress,
    this.errorMessage,
    this.connectionType = PrinterConnectionType.bluetooth,
  });

  bool get isConnected =>
      status == PrinterStatus.connected || status == PrinterStatus.printing;

  bool get isUsb => connectionType == PrinterConnectionType.usb;
  bool get isBluetooth => connectionType == PrinterConnectionType.bluetooth;

  PrinterState copyWith({
    PrinterStatus? status,
    String? deviceName,
    String? deviceAddress,
    String? errorMessage,
    PrinterConnectionType? connectionType,
  }) =>
      PrinterState(
        status: status ?? this.status,
        deviceName: deviceName ?? this.deviceName,
        deviceAddress: deviceAddress ?? this.deviceAddress,
        errorMessage: errorMessage ?? this.errorMessage,
        connectionType: connectionType ?? this.connectionType,
      );
}

class PrinterNotifier extends StateNotifier<PrinterState> {
  PrinterNotifier() : super(const PrinterState());

  void setConnecting() {
    state = state.copyWith(status: PrinterStatus.connecting, errorMessage: null);
  }

  // BT connection
  void setConnected(String name, String address) {
    state = state.copyWith(
      status: PrinterStatus.connected,
      deviceName: name,
      deviceAddress: address,
      errorMessage: null,
      connectionType: PrinterConnectionType.bluetooth,
    );
  }

  // USB connection
  void setConnectedUsb(String name) {
    state = state.copyWith(
      status: PrinterStatus.connected,
      deviceName: name,
      deviceAddress: 'USB',
      errorMessage: null,
      connectionType: PrinterConnectionType.usb,
    );
  }

  void setDisconnected() {
    state = const PrinterState(status: PrinterStatus.disconnected);
  }

  void setPrinting() {
    state = state.copyWith(status: PrinterStatus.printing);
  }

  void setError(String message) {
    state = state.copyWith(status: PrinterStatus.error, errorMessage: message);
  }

  void setIdle() {
    if (state.deviceAddress != null) {
      state = state.copyWith(status: PrinterStatus.connected);
    }
  }
}

final printerProvider =
    StateNotifierProvider<PrinterNotifier, PrinterState>(
  (ref) => PrinterNotifier(),
);

// ─────────────────────────────────────────────────────────────
//  ORDER HISTORY
// ─────────────────────────────────────────────────────────────

final recentOrdersProvider = FutureProvider<List<OrderEntity>>((ref) async {
  // Refresh when a new checkout completes
  ref.watch(checkoutProvider.select((s) => s.lastOrder?.id));
  final repo = ref.read(orderRepositoryProvider);
  return repo.getRecent(limit: 50);
});