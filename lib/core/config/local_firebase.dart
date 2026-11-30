import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

abstract final class LocalFirebase {
  static const enabled = kDebugMode && bool.fromEnvironment('AUCTE_FIREBASE_EMULATOR');
  static const _appName = 'aucte-local';
  static const _projectId = 'demo-aucte';
  static const _host = '127.0.0.1';

  static FirebaseApp get app => enabled ? Firebase.app(_appName) : Firebase.app();

  static bool get configured => Firebase.apps.any(
    (app) => app.name == (enabled ? _appName : '[DEFAULT]'),
  );

  static Future<void> initialize() async {
    if (!enabled) {
      await Firebase.initializeApp();
      return;
    }
    final app = await Firebase.initializeApp(
      name: _appName,
      options: const FirebaseOptions(
        apiKey: 'aucte-emulator-api-key',
        appId: '1:1234567890:android:abcdef1234567890',
        messagingSenderId: '1234567890',
        projectId: _projectId,
      ),
    );
    await FirebaseAuth.instanceFor(app: app).useAuthEmulator(_host, 9099);
  }

  static Uri functionUri(String operation) {
    if (enabled) {
      return Uri.http('$_host:5001', '/$_projectId/asia-south1/$operation');
    }
    final project = app.options.projectId;
    return Uri.https('asia-south1-$project.cloudfunctions.net', '/$operation');
  }
}
