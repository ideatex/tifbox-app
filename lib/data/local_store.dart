import 'package:shared_preferences/shared_preferences.dart';

/// Small key-value storage on the phone. In memory for tests and previews.
class LocalStore {
  final Map<String, String> _m = {};
  Future<String?> read(String key) async => _m[key];
  Future<void> write(String key, String? value) async => value == null ? _m.remove(key) : _m[key] = value;
}

class PrefsStore extends LocalStore {
  @override
  Future<String?> read(String key) async => (await SharedPreferences.getInstance()).getString(key);
  @override
  Future<void> write(String key, String? value) async {
    final p = await SharedPreferences.getInstance();
    value == null ? await p.remove(key) : await p.setString(key, value);
  }
}
