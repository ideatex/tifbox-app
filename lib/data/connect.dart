import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'live_api.dart';

/// The one place where the three apps connect to Supabase.
Future<SupabaseClient> connectSupabase() async {
  final home = Uri.parse(LiveConfig.url);
  if (!isSafeHome(home)) throw StateError('SUPABASE_URL must start with https://');
  await Supabase.initialize(
    url: LiveConfig.url,
    publishableKey: LiveConfig.anonKey,
    authOptions: FlutterAuthClientOptions(
      localStorage: kIsWeb ? null : SecureSessionStorage('sb-${home.host.split('.').first}-auth-token'),
      // People sign in with a code or a password, never with a link. Any app or website could open a link that signs
      // the phone in to an account of somebody else.
      detectSessionInUri: false,
    ),
  );
  return Supabase.instance.client;
}

/// Everything travels encrypted. Only a test server on this same computer, or the emulator's name for it, may do without.
bool isSafeHome(Uri u) => u.isScheme('https') || !kReleaseMode && const {'127.0.0.1', 'localhost', '10.0.2.2'}.contains(u.host);

/// Keeps the sign-in in the Android Keystore or iOS Keychain instead of a plain settings file.
class SecureSessionStorage extends LocalStorage {
  const SecureSessionStorage(this.key, {this.safe = const FlutterSecureStorage(iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device))});
  final String key;
  final FlutterSecureStorage safe;

  /// Earlier versions used the settings file. Moves the sign-in once, so nobody has to sign in again.
  @override
  Future<void> initialize() async {
    final old = await SharedPreferences.getInstance();
    final session = old.getString(key);
    if (session == null) return;
    try {
      if (await safe.read(key: key) == null) await safe.write(key: key, value: session);
    } catch (_) {
      // The person signs in again. The readable copy goes either way.
    }
    await old.remove(key);
  }

  /// A phone that lost its key, after a restore for example, asks for a new sign-in instead of failing to start.
  @override
  Future<String?> accessToken() async {
    try {
      return await safe.read(key: key);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<bool> hasAccessToken() async => await accessToken() != null;
  @override
  Future<void> persistSession(String persistSessionString) => safe.write(key: key, value: persistSessionString);
  @override
  Future<void> removePersistedSession() => safe.delete(key: key);
}
