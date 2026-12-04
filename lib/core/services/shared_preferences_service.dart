import 'package:shared_preferences/shared_preferences.dart';

import '../constants/storage_keys.dart';
import 'local_storage_service.dart';

class SharedPreferencesService implements LocalStorageService {
  SharedPreferencesService._();

  static final SharedPreferencesService instance = SharedPreferencesService._();

  SharedPreferences? _preferences;
  String? _clinicalAccount;

  void useClinicalAccount(String? project, String? uid) {
    _clinicalAccount = project == null || uid == null ? null : '$project:$uid';
  }

  String _key(String key) {
    final account = _clinicalAccount;
    if (account == null) return key;
    const clinicalKeys = {
      StorageKeys.patients,
      StorageKeys.encounters,
      StorageKeys.consentRecords,
      StorageKeys.fhirRecords,
    };
    return clinicalKeys.contains(key) ? '$account:$key' : key;
  }

  Future<void> initialize() async {
    _preferences ??= await SharedPreferences.getInstance();
  }

  SharedPreferences get _prefs {
    final preferences = _preferences;

    if (preferences == null) {
      throw StateError(
        'SharedPreferencesService has not been initialized. '
        'Call initialize() before using it.',
      );
    }

    return preferences;
  }

  @override
  Future<bool> setString(String key, String value) {
    return _prefs.setString(_key(key), value);
  }

  @override
  String? getString(String key) {
    return _prefs.getString(_key(key));
  }

  @override
  Future<bool> setBool(String key, bool value) {
    return _prefs.setBool(_key(key), value);
  }

  @override
  bool? getBool(String key) {
    return _prefs.getBool(_key(key));
  }

  @override
  Future<bool> setInt(String key, int value) {
    return _prefs.setInt(_key(key), value);
  }

  @override
  int? getInt(String key) {
    return _prefs.getInt(_key(key));
  }

  @override
  Future<bool> setStringList(String key, List<String> value) {
    return _prefs.setStringList(_key(key), value);
  }

  @override
  List<String>? getStringList(String key) {
    return _prefs.getStringList(_key(key));
  }

  @override
  bool containsKey(String key) {
    return _prefs.containsKey(_key(key));
  }

  @override
  Future<bool> remove(String key) {
    return _prefs.remove(_key(key));
  }

  @override
  Future<bool> clear() {
    return _prefs.clear();
  }
}
