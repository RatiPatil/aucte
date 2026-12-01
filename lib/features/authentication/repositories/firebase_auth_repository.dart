import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;

import '../../../core/config/local_firebase.dart';
import '../../../core/constants/storage_keys.dart';
import '../../../core/services/shared_preferences_service.dart';
import '../models/practitioner_model.dart';

class FirebaseAuthRepository {
  FirebaseAuthRepository._();
  static final instance = FirebaseAuthRepository._();
  static const demoPractitionerId = 'DEMO-PRACT-001';

  final _storage = SharedPreferencesService.instance;
  PractitionerModel? _practitioner;
  final _google = GoogleSignIn();
  bool isSuperAdmin = false;

  PractitionerModel? getCurrentPractitioner() => _practitioner;

  FirebaseAuth get auth {
    if (!LocalFirebase.configured) {
      throw StateError(
        LocalFirebase.enabled
            ? 'The local Firebase connection could not initialize. Restart the app after checking the emulator.'
            : 'This Android build needs its Firebase configuration.',
      );
    }
    return FirebaseAuth.instanceFor(app: LocalFirebase.app);
  }

  Future<Map<String, dynamic>> call(
    String operation,
    Map<String, dynamic> data,
  ) async {
    final user = auth.currentUser;
    if (user == null) throw StateError('Sign in to continue.');
    final token = await user.getIdToken().timeout(const Duration(seconds: 15));
    if (token == null) throw StateError('Sign in again to continue.');
    final response = await http
        .post(
          LocalFirebase.functionUri(operation),
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({'data': data}),
        )
        .timeout(Duration(seconds: LocalFirebase.enabled ? 20 : 130));
    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw StateError(
        'The registration service is unavailable. Contact the administrator.',
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw StateError('Invalid response from the registration service.');
    }
    final error = decoded['error'];
    if (error is Map) {
      throw StateError(error['message']?.toString() ?? 'The request failed.');
    }
    final result = decoded['result'];
    if (result is! Map<String, dynamic>) {
      throw StateError('Invalid response from the registration service.');
    }
    return result;
  }

  Future<void> resetPassword(String email) async {
    try {
      await auth
          .sendPasswordResetEmail(email: email.trim())
          .timeout(const Duration(seconds: 20));
    } on FirebaseAuthException catch (error) {
      if (error.code != 'user-not-found') rethrow;
    }
  }

  Future<void> login(
    String email,
    String password, {
    required bool admin,
  }) async {
    try {
      await auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      ).timeout(const Duration(seconds: 20));
      await _authorize(admin: admin);
    } catch (_) {
      await logout();
      rethrow;
    }
  }

  Future<bool> loginWithGoogle() async {
    if (!LocalFirebase.authOnly) {
      throw StateError('Google sign-in is unavailable in this build.');
    }
    try {
      final account = await _google.signIn();
      if (account == null) return false;
      final tokens = await account.authentication;
      if (tokens.idToken == null) {
        throw StateError('Google sign-in configuration is incomplete.');
      }
      await auth.signInWithCredential(
        GoogleAuthProvider.credential(idToken: tokens.idToken),
      ).timeout(const Duration(seconds: 20));
      await _authorize(admin: false);
      return true;
    } catch (_) {
      await logout();
      rethrow;
    }
  }

  Future<void> restore() async {
    if (!LocalFirebase.configured) return;
    final user = await auth.authStateChanges().first;
    if (user == null) return;
    try {
      await _authorize();
    } catch (_) {
      await logout();
    }
  }

  Future<void> _authorize({bool? admin}) async {
    final user = auth.currentUser;
    if (user == null) throw StateError('Sign in to continue.');
    final Map<String, dynamic> info;
    if (!LocalFirebase.authOnly) {
      info = await call('registrationSession', {});
    } else {
      final token = await user.getIdTokenResult(true).timeout(
        const Duration(seconds: 20),
      );
      if (token.claims?['email_verified'] != true &&
          token.claims?['hospital'] != true) {
        if (admin == false) {
          await user.sendEmailVerification().timeout(const Duration(seconds: 15));
        }
        throw StateError('Check your inbox and spam for the verification link, then sign in again.');
      }
      info = {
        'role': 'hospital',
        'status': 'APPROVED',
        'name': user.displayName ?? user.email!,
        'organization': '',
      };
    }
    if (info['role'] == 'superAdmin') {
      if (admin == false) {
        throw StateError('Use the Super Admin login for this account.');
      }
      isSuperAdmin = true;
      return;
    }
    if (admin == true) {
      throw StateError('This account does not have Super Admin access.');
    }
    switch (info['status']) {
      case 'PENDING':
        throw StateError(
          'Your registration request is under review. Please wait for Super Admin approval.',
        );
      case 'REJECTED':
        final reason = info['reason'] as String? ?? '';
        throw StateError(
          reason.isEmpty
              ? 'Your registration request has been rejected. Please contact the administrator.'
              : 'Your registration request has been rejected. Reason: $reason',
        );
      case 'SUSPENDED':
        throw StateError(
          'Your hospital account is suspended. Please contact the administrator.',
        );
      case 'APPROVED':
        final user = auth.currentUser!;
        await _persist(
          PractitionerModel(
            id: user.uid,
            fullName: info['name'] as String,
            email: user.email!,
            mobile: '',
            practitionerId: user.uid,
            ayushSystem: 'Ayurveda',
            institution: info['organization'] as String,
            provider: 'hospital',
            createdAt: user.metadata.creationTime ?? DateTime.now(),
          ),
          project: LocalFirebase.app.options.projectId,
        );
        return;
      default:
        throw StateError('Submit your hospital or clinic registration first.');
    }
  }

  Future<bool> createClinicAccount(
    String displayName,
    String email,
    String password,
  ) async {
    try {
      final credential = await auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      ).timeout(const Duration(seconds: 20));
      final user = credential.user!;
      await user.updateDisplayName(displayName.trim()).timeout(
        const Duration(seconds: 15),
      );
      try {
        await user.sendEmailVerification().timeout(const Duration(seconds: 15));
        return true;
      } on FirebaseAuthException {
        return false;
      } on TimeoutException {
        return false;
      }
    } finally {
      if (LocalFirebase.configured) await logout();
    }
  }

  Future<void> register(
    String email,
    String password,
    Map<String, dynamic> data,
  ) async {
    try {
      try {
        await auth.createUserWithEmailAndPassword(
          email: email.trim(),
          password: password,
        );
      } on FirebaseAuthException catch (error) {
        if (error.code != 'email-already-in-use') rethrow;
        // A previously interrupted submission can resume with the same credentials.
        await auth.signInWithEmailAndPassword(
          email: email.trim(),
          password: password,
        );
      }
      await call('submitRegistration', data);
    } finally {
      await logout();
    }
  }

  // Retains the existing synthetic test fixture.
  Future<void> startDemoSession() => _persist(
    PractitionerModel(
      id: demoPractitionerId,
      fullName: 'Dr. AUCTE Demo',
      email: 'demo@aucte.example',
      mobile: '',
      practitionerId: demoPractitionerId,
      ayushSystem: 'Ayurveda',
      institution: 'AUCTE Demonstration',
      provider: 'local',
      createdAt: DateTime.now(),
    ),
  );

  Future<void> _persist(
    PractitionerModel practitioner, {
    String? project,
  }) async {
    if (project == null) {
      await _storage.remove(StorageKeys.authProject);
    } else {
      await _storage.setString(StorageKeys.authProject, project);
    }
    await _storage.setString(
      StorageKeys.currentPractitioner,
      practitioner.toJson(),
    );
    await _storage.setBool(StorageKeys.isLoggedIn, true);
    if (LocalFirebase.authOnly) {
      _storage.useClinicalAccount(project, practitioner.id);
    }
    _practitioner = practitioner;
  }

  Future<void> logout() async {
    _practitioner = null;
    _storage.useClinicalAccount(null, null);
    isSuperAdmin = false;
    await _storage.setBool(StorageKeys.isLoggedIn, false);
    await _storage.remove(StorageKeys.currentPractitioner);
    await _storage.remove(StorageKeys.authProject);
    if (LocalFirebase.configured) await auth.signOut();
    if (LocalFirebase.authOnly && _google.currentUser != null) {
      await _google.signOut();
    }
  }

  static String errorMessage(Object error) {
    if (error is StateError) return error.message;
    if (error is TimeoutException ||
        error is http.ClientException ||
        (error is FirebaseAuthException &&
            error.code == 'network-request-failed')) {
      return LocalFirebase.enabled
          ? 'Cannot reach local Firebase. Keep the emulators running and check ADB reverse for ports 9099 and 5001.'
          : 'Cannot reach Firebase. Check your internet connection and retry.';
    }
    if (error is FirebaseAuthException) {
      if ([
        'invalid-credential',
        'wrong-password',
        'user-not-found',
      ].contains(error.code)) {
        return 'Incorrect email or password.';
      }
      return error.message ?? 'Authentication failed.';
    }
    return 'The request could not be completed. Check your connection and try again.';
  }
}
