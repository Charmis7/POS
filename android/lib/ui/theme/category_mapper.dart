// lib/ui/theme/category_mapper.dart
// ─────────────────────────────────────────────────────────────
// Maps icon_key (DB string) → Flutter IconData
// Maps color_hex (DB string) → Flutter Color
// Pure UI concern, kept out of domain layer.
// ─────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';

class CategoryMapper {
  CategoryMapper._();

  static IconData iconFor(String key) {
    switch (key) {
      case 'water_drop':       return Icons.water_drop_outlined;
      case 'set_meal':         return Icons.set_meal_outlined;
      case 'bakery_dining':    return Icons.bakery_dining_outlined;
      case 'local_drink':      return Icons.local_drink_outlined;
      case 'cake':             return Icons.cake_outlined;
      case 'icecream':         return Icons.icecream_outlined;
      case 'breakfast_dining': return Icons.breakfast_dining_outlined;
      case 'spa':              return Icons.spa_outlined;
      case 'add_circle':       return Icons.add_circle_outline_rounded;
      case 'grid_view':
      default:                 return Icons.grid_view_rounded;
    }
  }

  static Color colorFor(String hex) {
    try {
      final cleaned = hex.replaceAll('#', '');
      final value   = int.parse(
        cleaned.length == 6 ? 'FF$cleaned' : cleaned,
        radix: 16,
      );
      return Color(value);
    } catch (_) {
      return const Color(0xFF1A6B3A);
    }
  }
}
