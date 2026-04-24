// lib/data/product_tax_rates.dart
// GST % by product (India-style slab per item). Basis points: 500 = 5%.
// Adjust this map when you add products in seed / admin.

/// Returns GST rate in basis points (100 = 1%, 500 = 5%, 1200 = 12%).
int taxRateBpsForProductName(String productName) {
  final v = _kSeedProductTaxBps[productName];
  if (v != null) return v;
  return 500; // default 5%
}

/// Product name → tax_rate_bps (must match seed names exactly).
const Map<String, int> _kSeedProductTaxBps = {
  // 0% — milk, curd, buttermilk
  'Full Cream Milk 500ml': 0,
  'UHT Milk 1L': 0,
  'Skimmed Milk Powder': 0,
  'Buttermilk 200ml': 0,
  'Fresh Curd 400g': 0,

  // 5% — paneer, sweets, lassi-class drinks
  'Paneer 200g': 500,
  'Mango Lassi 300ml': 500,
  'Whey Drink 200ml': 500,
  'LIVO Health Drink': 500,
  'Peda 250g': 500,
  'Kalakand 250g': 500,
  'Gulab Jamun 250g': 500,

  // 12% — ghee, butter, cheese, cream
  'Fresh Cream 200ml': 1200,
  'Salted Butter 100g': 1200,
  'Processed Cheese 200g': 1200,
  'Pure Ghee 500ml': 1200,

  // 18% — ice cream, milkshake, cold coffee
  'Choco Milkshake 300ml': 1800,
  'Cold Coffee 250ml': 1800,
  'Vanilla Ice Cream': 1800,
  'Choco Ice Cream': 1800,
  'Kulfi 60ml': 1800,
  'Frozen Dessert 100ml': 1800,

  // Other retail (5% default slab)
  'White Bread 400g': 500,
  'Brown Bread 400g': 500,
  'Milk Bun': 500,
  'Almonds 250g': 500,
  'Cashews 250g': 500,
  'Pistachios 250g': 500,
  'Probiotic Drink 200ml': 500,
};
