// lib/main.dart
// ─────────────────────────────────────────────────────────────
// App entry point. Boots DB, wraps in ProviderScope, launches UI.
// ─────────────────────────────────────────────────────────────

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart' as sql;
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import 'data/database/database_helper.dart';
import 'ui/theme/app_theme.dart';
import 'ui/pos/pos_screen.dart';

Future<void> logDbPath() async {
  if (kIsWeb) {
    // Web uses IndexedDB (via sqflite_common_ffi_web), not a file path.
    debugPrint('DB: running on web (stored in IndexedDB)');
    return;
  }
  final dbDir = await sql.getDatabasesPath();
  final fullPath = p.join(dbDir, 'dairy_pos.db');
  debugPrint('DB DIR: $dbDir');
  debugPrint('DB PATH: $fullPath');
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (kIsWeb) {
    sql.databaseFactoryOrNull = databaseFactoryFfiWeb;
  }

  // Lock to landscape for tablet POS use
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);

  await logDbPath();

  // Initialize DB before app starts
  // This ensures tables + seed data exist before any provider runs
  await DatabaseHelper.instance.database;

  runApp(
    const ProviderScope(
      child: DairyPOSApp(),
    ),
  );
}

class DairyPOSApp extends StatelessWidget {
  const DairyPOSApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Dairy POS',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: const POSScreen(),
    );
  }
}
