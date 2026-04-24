// lib/core/constants.dart
// ─────────────────────────────────────────────────────────────
// Single source of truth for all app-wide constants.
// Never hardcode these values anywhere else.
// ─────────────────────────────────────────────────────────────

class AppConstants {
  AppConstants._();

  // ── Shop Info ──────────────────────────────────────────────
  static const String shopName       = 'Dairy POS';
  static const String shopAddress    = '';
  /// Keep only 10-digit number (used on receipt header).
  static const String shopPhone      = '';
  static const String shopGST        = '';

  // ── Tax ───────────────────────────────────────────────────
  // Set to 0.0 if your products are tax-exempt
  static const double defaultTaxRate = 0.05; // 5%

  // ── Database ──────────────────────────────────────────────
  static const String dbName         = 'dairy_pos.db';
  static const int    dbVersion      = 7;

  // ── SharedPreferences Keys ────────────────────────────────
  static const String prefPrinterAddress  = 'bt_printer_address';
  static const String prefPrinterName     = 'bt_printer_name';
  static const String prefTaxEnabled      = 'tax_enabled';

  // ── UI ────────────────────────────────────────────────────
  static const double cartPanelWidth      = 300.0;
  static const double categorySidebarW    = 132.0;
  static const double productCardMaxW     = 170.0;
  static const double productCardRatio    = 0.70;
  static const double touchTargetMin      = 44.0; // accessibility minimum
}

// ── Payment modes (use these constants, never raw strings) ───
class PaymentMode {
  PaymentMode._();
  static const String cash = 'CASH';
  static const String card = 'CARD';
  static const String upi  = 'UPI';

  static const List<String> all = [cash, card, upi];
}

// ── Unit types ───────────────────────────────────────────────
class ProductUnit {
  ProductUnit._();
  static const String piece  = 'piece';
  static const String kg     = 'kg';
  static const String gram   = 'gram';
  static const String liter  = 'liter';
  static const String ml     = 'ml';
  static const String packet = 'packet';
}
