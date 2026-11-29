import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:http/http.dart' as http;

import '../../../core/constants/storage_keys.dart';
import '../../../core/services/shared_preferences_service.dart';
import '../models/practitioner_model.dart';

class FirebaseAuthRepository {
  FirebaseAuthRepository._();
  static final instance = FirebaseAuthRepository._();
  static const demoPractitionerId = 'DEMO-PRACT-001';

  final _storage = SharedPreferencesService.instance;
  PractitionerModel? _practitioner;
  bool isSuperAdmin = false;

  PractitionerModel? getCurrentPractitioner() => _practitioner;

  FirebaseAuth get auth {
    if (Firebase.apps.isEmpty) {
      throw StateError('This Android build needs its Firebase configuration.');
    }
    return FirebaseAuth.instance;
  }

  Future<Map<String, dynamic>> call(String operation, Map<String, dynamic> data) async {
    final user = auth.currentUser;
    if (user == null) throw StateError('Sign in to continue.');
    final token = await user.getIdToken();
    if (token == null) throw StateError('Sign in again to continue.');
    final project = Firebase.app().options.projectId;
    final response = await http.post(
      Uri.https('asia-south1-$project.cloudfunctions.net', '/$operation'),
      headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
      body: jsonEncode({'data': data}),
    ).timeout(const Duration(seconds: 130));
    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw StateError('The registration service is unavailable. Contact the administrator.');
    }
    if (decoded is! Map<String, dynamic>) throw StateError('Invalid response from the registration service.');
    final error = decoded['error'];
    if (error is Map) throw StateError(error['message']?.toString() ?? 'The request failed.');
    final result = decoded['result'];
    if (result is! Map<String, dynamic>) throw StateError('Invalid response from the registration service.');
    return result;
  }

  Future<void> login(String email, String password, {required bool admin}) async {
    try {
      await auth.signInWithEmailAndPassword(email: email.trim(), password: password);
      await _authorize(admin: admin);
    } catch (_) {
      await logout();
      rethrow;
    }
  }

  Future<void> restore() async {
    if (Firebase.apps.isEmpty) return;
    final user = await auth.authStateChanges().first;
    if (user == null) return;
    try {
      await _authorize();
    } catch (_) {
      await logout();
    }
  }

  Future<void> _authorize({bool? admin}) async {
    final info = await call('registrationSession', {});
    if (info['role'] == 'superAdmin') {
      if (admin == false) throw StateError('Use the Super Admin login for this account.');
      isSuperAdmin = true;
      return;
    }
    if (admin == true) throw StateError('This account does not have Super Admin access.');
    switch (info['status']) {
      case 'PENDING':
        throw StateError('Your registration request is under review. Please wait for Super Admin approval.');
      case 'REJECTED':
        throw StateError('Your registration request has been rejected. Please contact the administrator.');
      case 'SUSPENDED':
        throw StateError('Your hospital account is suspended. Please contact the administrator.');
      case 'APPROVED':
        final user = auth.currentUser!;
        await _persist(PractitionerModel(
          id: user.uid, fullName: info['name'] as String,
          email: user.email!, mobile: '', practitionerId: user.uid,
          ayushSystem: 'Ayurveda', institution: info['organization'] as String,
          provider: 'hospital', createdAt: user.metadata.creationTime ?? DateTime.now(),
        ), project: Firebase.app().options.projectId);
        return;
      default:
        throw StateError('Submit your hospital or clinic registration first.');
    }
  }

  Future<void> register(String email, String password, Map<String, dynamic> data) async {
    try {
      try {
        await auth.createUserWithEmailAndPassword(email: email.trim(), password: password);
      } on FirebaseAuthException catch (error) {
        if (error.code != 'email-already-in-use') rethrow;
        // A previously interrupted submission can resume with the same credentials.
        await auth.signInWithEmailAndPassword(email: email.trim(), password: password);
      }
      await call('submitRegistration', data);
    } finally {
      await logout();
    }
  }

  // Retains the existing synthetic test fixture.
  Future<void> startDemoSession() => _persist(PractitionerModel(
    id: demoPractitionerId, fullName: 'Dr. AUCTE Demo', email: 'demo@aucte.example',
    mobile: '', practitionerId: demoPractitionerId, ayushSystem: 'Ayurveda',
    institution: 'AUCTE Demonstration', provider: 'local', createdAt: DateTime.now(),
  ));

  Future<void> _persist(PractitionerModel practitioner, {String? project}) async {
    if (project == null) {
      await _storage.remove(StorageKeys.authProject);
    } else {
      await _storage.setString(StorageKeys.authProject, project);
    }
    await _storage.setString(StorageKeys.currentPractitioner, practitioner.toJson());
    await _storage.setBool(StorageKeys.isLoggedIn, true);
    _practitioner = practitioner;
  }

  Future<void> logout() async {
    _practitioner = null;
    isSuperAdmin = false;
    await _storage.setBool(StorageKeys.isLoggedIn, false);
    await _storage.remove(StorageKeys.currentPractitioner);
    await _storage.remove(StorageKeys.authProject);
    if (Firebase.apps.isNotEmpty) await auth.signOut();
  }

  static String errorMessage(Object error) {
    if (error is StateError) return error.message;
    if (error is FirebaseAuthException) {
      if (['invalid-credential', 'wrong-password', 'user-not-found'].contains(error.code)) {
        return 'Incorrect email or password.';
      }
      return error.message ?? 'Authentication failed.';
    }
    return 'The request could not be completed. Check your connection and try again.';
  }
}
