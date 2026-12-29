// The connection and session shared by the rider and kitchen apps. Both sign
// in with accounts made in the admin panel or, for riders, by a kitchen: nobody signs up.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/errors.dart';
import '../data/connect.dart';
import '../data/live_api.dart';

abstract class StaffApi<D> {
  bool get isLive;

  /// True when someone is still signed in on this phone.
  Future<bool> restore();
  Future<void> signIn(String id, String password);
  Future<void> sendOtp(String phone);
  Future<void> verifyOtp(String phone, String code);
  Future<void> signOut();

  /// Everything the main screens show. Refuses an account of another kind.
  Future<D> load();
}

/// Sign-in against Supabase, with the public key and under Row Level Security.
abstract class LiveStaffApi<D> implements StaffApi<D> {
  LiveStaffApi({required this.role, required this.wrongRole, this._client});

  /// The `profiles.role` this app is for.
  final String role;
  final String wrongRole;
  SupabaseClient? _client;
  SupabaseClient get db => _client!;
  String get uid => db.auth.currentUser?.id ?? (throw ApiException(LiveApi.refusals['NOT_SIGNED_IN']!, kind: ApiFailure.rejected, code: 'NOT_SIGNED_IN'));

  static const refusals = {
    'NOT_PAID_YET': 'This order is not paid yet. Check the UPI payment first.',
    'PAYMENT_ANSWERED': 'This payment was already answered.',
    'REASON_NEEDED': 'Please give a reason. The customer reads it.',
    'BAD_UPI': 'Enter a valid UPI ID, such as name@bank.',
    'BAD_UPI_NAME': 'Enter the name on the account.',
    'NOT_ALLOWED': 'You can no longer change this one. It may have been given to someone else.',
    'BAD_STATUS': 'That step is not possible. Please refresh.',
  };

  Future<T> run<T>(Future<T> Function() f, {Duration limit = const Duration(seconds: 20)}) => runLive(f, staff: refusals, limit: limit);

  @override
  bool get isLive => true;

  @override
  Future<bool> restore() => run(() async {
        _client ??= await connectSupabase();
        return db.auth.currentSession != null;
      });

  /// A mobile number, an email, or the username TIFBOX gave, as on the website.
  @override
  Future<void> signIn(String id, String password) => run(() async {
        final s = id.trim(), digits = s.replaceAll(RegExp(r'[\s+-]'), '');
        if (RegExp(r'^(91)?[6-9]\d{9}$').hasMatch(digits)) {
          await db.auth.signInWithPassword(phone: LiveApi.e164(digits), password: password);
        } else {
          await db.auth.signInWithPassword(email: s.contains('@') ? s : '$s@tifbox.com', password: password);
        }
      });

  @override
  Future<void> sendOtp(String phone) => run(() => db.auth.signInWithOtp(phone: LiveApi.e164(phone), shouldCreateUser: false));

  @override
  Future<void> verifyOtp(String phone, String code) => run(() async {
        await db.auth.verifyOTP(phone: LiveApi.e164(phone), token: code, type: OtpType.sms);
      });

  @override
  Future<void> signOut() async {
    try {
      await run(() => db.auth.signOut(scope: SignOutScope.local));
    } on ApiException {
      // The session is already gone from this phone.
    }
  }

  /// The signed-in person's row. Anyone this app is not for is signed out.
  Future<Map<String, dynamic>> me(String columns) async {
    final p = await db.from('profiles').select('role,status,is_active,$columns').eq('id', uid).maybeSingle();
    final blocked = p?['is_active'] == false || !const {null, 'active'}.contains(p?['status']);
    if (p == null || blocked || p['role'] != role) {
      throw ApiException(blocked ? 'This account is blocked. Please contact TIFBOX support.' : wrongRole, kind: ApiFailure.rejected, code: 'ACCOUNT_BLOCKED');
    }
    return p;
  }

  /// Every step of a meal goes through this one function, which checks who is
  /// asking, keeps the steps in order and tells the customer.
  Future<void> setMealStatus(String mealId, String status, {String? reason}) => db.rpc<dynamic>('panel_set_meal_status', params: {'p_meal_id': mealId, 'p_status': status, 'p_reason': reason});

  /// All rows of [query], in pages: the server returns at most 1,000 at a time.
  static Future<List<Map<String, dynamic>>> all(PostgrestTransformBuilder<PostgrestList> Function(int from, int to) query) async {
    final out = <Map<String, dynamic>>[];
    while (true) {
      final page = await query(out.length, out.length + 999);
      out.addAll(page);
      if (page.length < 1000) return out;
    }
  }
}

/// Session and data of one staff app.
abstract class StaffState<D, A extends StaffApi<D>> extends ChangeNotifier {
  StaffState(this.api, {D? initial}) : _data = initial;

  final A api;
  D? _data;
  D get data => _data!;
  bool get hasData => _data != null;

  /// False until the phone has been checked for a session.
  bool started = false;
  bool loggedIn = false;

  /// Why the last refresh failed. Older data stays on screen.
  Object? problem;

  /// Why the app signed itself out, for the sign-in page.
  String? notice;
  Future<void>? _loading;
  int _session = 0;

  void changed() => notifyListeners();

  Future<void> start() async {
    problem = null;
    notifyListeners();
    try {
      if (await api.restore()) {
        loggedIn = true;
        await refresh();
      }
      started = true;
    } catch (e) {
      problem = e;
    }
    notifyListeners();
  }

  /// Runs after a password or code was accepted.
  Future<void> signedIn() async {
    notice = null;
    try {
      _data = await api.load();
    } catch (_) {
      await api.signOut();
      rethrow;
    }
    _session++;
    loggedIn = started = true;
    problem = null;
    notifyListeners();
  }

  Future<void> signOut({String? because}) async {
    _session++;
    loggedIn = false;
    notice = because;
    if (api.isLive) _data = null;
    notifyListeners();
    await api.signOut();
  }

  /// Loads everything again. Never throws: see [problem]. Calls while one is
  /// running share it.
  Future<void> refresh() => _loading ??= _refresh().whenComplete(() => _loading = null);

  Future<void> _refresh() async {
    final session = _session;
    try {
      final next = await api.load();
      if (session != _session) return;
      if (_data case final D old) arrived(old, next);
      _data = next;
      problem = null;
    } on ApiException catch (e) {
      if (session != _session) return;
      if (e.code == 'NOT_SIGNED_IN' || e.code == 'ACCOUNT_BLOCKED') return signOut(because: e.message);
      problem = e;
    }
    notifyListeners();
  }

  /// Called with the old and new data after each refresh.
  void arrived(D old, D next) {}

  /// Sends one change, then loads again, also after an error: the server may
  /// have done it without us hearing back.
  Future<T> act<T>(Future<T> Function() change) async {
    try {
      return await change();
    } finally {
      // A refresh that started before the change would bring old data.
      await _loading;
      await refresh();
    }
  }
}
