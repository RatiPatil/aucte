import 'package:flutter/material.dart';

import 'app.dart';
import 'core/config/local_firebase.dart';
import 'core/services/shared_preferences_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await SharedPreferencesService.instance.initialize();

  try {
    await LocalFirebase.initialize();
  } catch (e) {
    debugPrint('Firebase initialization warning: $e');
  }

  runApp(const AucteApp());
}
