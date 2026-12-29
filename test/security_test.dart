import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tifbox/data/connect.dart';

/// Regression tests for the security audit of December 2026. The rules of the database are tested in
/// supabase/tests/audit_attacks_test.sql.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const key = 'sb-test-auth-token';

  test('a sign-in from an earlier version moves out of the readable settings file', () async {
    SharedPreferences.setMockInitialValues({key: 'old-session', 'cart': 'x'});
    FlutterSecureStorage.setMockInitialValues({});
    const s = SecureSessionStorage(key);
    await s.initialize();
    expect(await s.accessToken(), 'old-session');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(key), isNull);
    expect(prefs.getString('cart'), 'x');
  });

  test('new sign-ins are never written to the settings file, and signing out removes them', () async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    const s = SecureSessionStorage(key);
    await s.initialize();
    expect(await s.hasAccessToken(), isFalse);
    await s.persistSession('session');
    expect(await s.accessToken(), 'session');
    expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
    await s.removePersistedSession();
    expect(await s.hasAccessToken(), isFalse);
  });

  test('a phone that lost its key asks for a new sign-in', () async {
    // Answers every question with an error, as the plugin does when the key is gone.
    FlutterSecureStoragePlatform.instance = _Broken();
    expect(await const SecureSessionStorage(key).accessToken(), isNull);
    expect(await const SecureSessionStorage(key).hasAccessToken(), isFalse);
  });

  test('only encrypted servers', () {
    expect(isSafeHome(Uri.parse('https://abc.supabase.co')), isTrue);
    expect(isSafeHome(Uri.parse('http://abc.supabase.co')), isFalse);
    expect(isSafeHome(Uri.parse('http://localhost.evil.example')), isFalse);
  });

  test('no backup, no unencrypted traffic in release builds, no sign-in by link', () {
    for (final kind in ['main', 'staff']) {
      final m = File('android/app/src/$kind/AndroidManifest.xml').readAsStringSync();
      expect(m, contains('android:allowBackup="false"'));
      expect(m, contains(r'android:usesCleartextTraffic="${cleartext}"'));
    }
    expect(File('android/app/build.gradle.kts').readAsStringSync(), contains('if (name == "release") "false" else "true"'));
    expect(File('lib/data/connect.dart').readAsStringSync(), contains('detectSessionInUri: false'));
  });

  test('no privileged key or name of one in the app', () {
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      expect(f.readAsStringSync(), isNot(matches(RegExp('service_role|sb_secret_|SERVICE_KEY'))), reason: f.path);
    }
  });
}

class _Broken extends FlutterSecureStoragePlatform {
  @override
  dynamic noSuchMethod(Invocation i) => throw PlatformException(code: 'BadPaddingException');
  @override
  Future<String?> read({required String key, required Map<String, String> options}) => throw PlatformException(code: 'BadPaddingException');
}
