import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

import 'app/app.dart';
import 'core/config/app_settings.dart';
import 'core/di/injection.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _useDesktopSqlite();
  await configureDependencies(settings: const AppSettings());
  runApp(const AnaqaApp());
}

/// sqflite يدعم أندرويد وiOS فقط. على ويندوز/لينكس/ماك نستخدم نفس الواجهة عبر FFI،
/// وفي المتصفح عبر SQLite WebAssembly (البيانات في IndexedDB الخاص بالموقع).
void _useDesktopSqlite() {
  if (kIsWeb) {
    databaseFactory = databaseFactoryFfiWeb;
    return;
  }
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }
}
