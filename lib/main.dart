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

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (kIsWeb) {
    sql.databaseFactoryOrNull = databaseFactoryFfiWeb;
  }

  // Allow both landscape and portrait orientations
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  await DatabaseHelper.instance.database;

  runApp(const ProviderScope(child: DairyPOSApp()));
}

class DairyPOSApp extends StatelessWidget {
  const DairyPOSApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Dairy POS',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: POSScreen(),
    );
  }
}