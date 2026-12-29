import 'dart:async';
import 'dart:io' show SocketException;
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/validate.dart';
import 'app_state.dart';
import 'connect.dart';
import 'models.dart';

/// Where the app's Supabase project is. Passed at build time, e.g.
///   flutter build apk --dart-define=SUPABASE_URL=https://xyz.supabase.co
///                     --dart-define=SUPABASE_ANON_KEY=...
/// Only the public (anon / publishable) key belongs here. Row Level Security
/// decides what each customer can see.
abstract final class LiveConfig {
  static const url = String.fromEnvironment('SUPABASE_URL');
  static const anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static bool get isSet => url.isNotEmpty && anonKey.isNotEmpty;
}

/// Runs a request and turns every kind of failure into an [ApiException] with
/// plain words. [staff] adds what the rider and kitchen apps can be told: their
/// database functions answer with sentences that are written to be shown.
Future<T> runLive<T>(Future<T> Function() f, {Map<String, String>? staff, Duration limit = const Duration(seconds: 20)}) async {
  final refusals = staff == null ? LiveApi.refusals : {...LiveApi.refusals, ...staff};
  try {
    return await f().timeout(limit);
  } on ApiException {
    rethrow;
  } on TimeoutException {
    throw const ApiException('The network is slow right now.', kind: ApiFailure.timeout);
  } on SocketException {
    throw const ApiException('You seem to be offline.', kind: ApiFailure.offline);
  } on AuthRetryableFetchException {
    throw const ApiException('You seem to be offline.', kind: ApiFailure.offline);
  } on AuthException catch (e) {
    throw ApiException(_authMessage(e), kind: ApiFailure.rejected, code: e.code ?? 'AUTH');
  } on PostgrestException catch (e) {
    final known = refusals[e.message];
    if (known != null) throw ApiException(known, kind: ApiFailure.rejected, code: e.message);
    if (e.code == 'PGRST301' || e.code == 'PGRST303') throw ApiException(refusals['NOT_SIGNED_IN']!, kind: ApiFailure.rejected, code: 'NOT_SIGNED_IN');
    if (staff != null) {
      if (e.code == 'P0001' && e.message.contains(' ')) throw ApiException(e.message, kind: ApiFailure.rejected, code: 'REFUSED');
      if (e.code == '42501') throw ApiException(refusals['NOT_ALLOWED']!, kind: ApiFailure.rejected, code: 'NOT_ALLOWED');
      if (const {'PGRST202', 'PGRST204', '42883', '42703'}.contains(e.code)) throw const ApiException('TIFBOX is being updated. Please try again later, or call support.', kind: ApiFailure.rejected, code: 'NOT_UPDATED');
    }
    throw ApiException('Unexpected answer from the server (${e.code}).');
  } on Exception catch (e) {
    // package:http wraps socket errors in its own ClientException.
    final offline = '$e'.contains('ClientException') || '$e'.contains('SocketException');
    throw ApiException(offline ? 'You seem to be offline.' : 'Something went wrong.', kind: offline ? ApiFailure.offline : ApiFailure.server);
  }
}

String _authMessage(AuthException e) => switch (e.code) {
      'invalid_credentials' => 'That number, email or password is not right.',
      'otp_expired' => 'That code is wrong or has expired. Check it or ask for a new one.',
      'over_sms_send_rate_limit' || 'over_request_rate_limit' => 'Too many tries. Please wait a minute and try again.',
      'otp_disabled' || 'user_not_found' => 'We found no TIFBOX account with that number.',
      'phone_provider_disabled' || 'sms_send_failed' => "We couldn't send a code to that number. Please try again later, or contact TIFBOX support.",
      'unexpected_failure' => "We couldn't open an account for that number. Please contact TIFBOX support.",
      'validation_failed' => 'Enter a valid 10-digit mobile number.',
      'same_password' => 'Please choose a password you have not used before.',
      'weak_password' => 'Please choose a stronger password.',
      'user_banned' => 'This account is blocked. Please contact TIFBOX support.',
      'session_expired' || 'session_not_found' => LiveApi.refusals['NOT_SIGNED_IN']!,
      _ => "We couldn't sign you in. Please try again.",
    };

/// The customer app on Supabase: Auth, table reads under RLS, and three
/// functions from supabase/migrations for quotes and ordering.
class LiveApi extends Api {
  LiveApi(super.state, {this._client});

  SupabaseClient? _client;
  SupabaseClient get _db => _client!;

  @override
  bool get isLive => true;
  @override
  String? get userId => _client?.auth.currentUser?.id;

  // ---------------------------------------------------------------- Errors

  /// Plain words for every refusal the database can return.
  static const refusals = {
    'NOT_SIGNED_IN': 'Your session has ended. Please sign in again.',
    'BAD_REQUEST': "We couldn't read that order. Please try again.",
    'PROFILE_MISSING': 'Your account is not fully set up. Please sign out and sign in again.',
    'ACCOUNT_BLOCKED': 'This account cannot place orders. Please contact TIFBOX support.',
    'ORDERS_PAUSED': 'TIFBOX is not taking orders right now. Please try again later.',
    'COD_DISABLED': 'Cash on Delivery is switched off right now. Please try again later.',
    'UPI_OFF': 'This kitchen does not take UPI payments right now. Please choose another way to pay.',
    'UPI_ONE_KITCHEN': 'With two kitchens you pay in cash. Please choose Cash on Delivery.',
    'BAD_PAYMENT': 'Please choose how you want to pay.',
    'ORDER_NOT_FOUND': 'That order was not found.',
    'ALREADY_PAID': 'This order does not need a UPI payment any more.',
    'ORDER_ENDED': 'This order has ended. Please do not pay for it.',
    'PAYMENT_IN_CHECK': 'The kitchen is already checking your payment.',
    'PAYMENT_LATE': 'The time to pay for this order has passed. If you already paid, please contact TIFBOX support.',
    'BAD_REFERENCE': 'Enter the 12-digit UPI reference number from your payment app.',
    'REFERENCE_USED': 'That UPI number was already sent for an order. Check the number of this payment.',
    'PROOF_MISSING': 'The screenshot did not arrive. Please send it again.',
    'ADDRESS_NOT_FOUND': 'That address was not found. Please choose your address again.',
    'ADDRESS_NEEDS_PIN': 'Please set the location of this address first.',
    'KITCHEN_UNAVAILABLE': 'This kitchen is not taking orders right now. Please pick another.',
    'OUT_OF_RANGE': 'This kitchen does not deliver to your address. Please pick another.',
    'MEAL_UNAVAILABLE': 'This kitchen is not serving that meal right now. Please pick another.',
    'PLAN_UNAVAILABLE': 'That plan is no longer offered. Please pick another.',
    'PRICE_CHANGED': 'The price has just changed. Please check the new total.',
    'WRONG_SLOTS': 'Please choose your meal slot again.',
    'SLOT_UNAVAILABLE': 'This kitchen no longer serves that slot. Please pick another.',
    'PHONE_NEEDED': 'Please sign in with your mobile number and a code before you order.',
    'TOO_MANY_ORDERS': 'You have placed many orders today. Please contact TIFBOX support to order more.',
    'ADDRESS_IN_PLAN': 'Your running plan is delivered to this address, and its kitchen does not deliver to the new place. Please add the new place as another address.',
    'BAD_DATE': 'Please pick a new start date.',
    'COUPON_UNKNOWN': "We don't know that code. Check it and try again.",
    'COUPON_EXPIRED': 'That code has expired.',
    'COUPON_USED_UP': 'That code has been used up.',
    'COUPON_MIN_AMOUNT': 'That code needs a bigger plan.',
    'TOO_MANY': 'You have sent several messages already. Please wait an hour, or call us.',
    'NAME_NEEDED': 'Please add your name first. Open Profile and tap the pencil.',
    'KITCHEN_ON_HOLD': 'This kitchen is closed on that day. Please pick another start date.',
    'BAD_NAME': 'Enter your full name, using letters only.',
    'BAD_EMAIL': 'Enter a valid email address.',
    'BAD_PHONE': 'Enter a valid 10-digit mobile number.',
    'PHONE_IN_USE': 'Another TIFBOX account already uses that number.',
    'PHONE_LOCKED': 'Your sign-in number cannot be changed here. Please contact TIFBOX support.',
    'BAD_ADDRESS': 'Check the address. Enter the flat, building and street.',
    'BAD_PINCODE': 'Enter a 6-digit pincode.',
    'BAD_PLACE': 'Please set the location on the map again.',
    'SLOT_CLOSED': 'The order cut-off time for this meal has passed. Please choose another date.',
    'NOT_A_DELIVERY_DAY': 'The kitchen does not deliver on that day. Please choose another date.',
    'SECOND_KITCHEN': 'The kitchen for your second address cannot take this delivery any more. Please choose again where it goes.',
  };

  Future<T> _run<T>(Future<T> Function() f) => runLive(f);

  // ---------------------------------------------------------------- Session

  @override
  Future<bool> restoreSession() => _run(() async {
        _client ??= await connectSupabase();
        return _db.auth.currentSession != null;
      });

  static String e164(String phone) {
    final d = phone.replaceAll(RegExp(r'\D'), '');
    return '+${d.length == 10 ? '91$d' : d}';
  }

  /// First lets the database find the website account of this number, so its
  /// owner does not get a second one. The answer says nothing about that.
  @override
  Future<void> sendOtp(String phone) => _run(() async {
        await _db.rpc<void>('prepare_phone_sign_in', params: {'p_phone': phone});
        await _db.auth.signInWithOtp(phone: e164(phone), shouldCreateUser: true);
      });

  @override
  Future<void> verifyOtp(String phone, String code) => _run(() async {
        await _db.auth.verifyOTP(phone: e164(phone), token: code, type: OtpType.sms);
      });

  /// Ends the old password of a website account that was just opened by code.
  /// Does nothing for every other account, so it is simply asked each time.
  String? _oldSignInOf;
  Future<void> _endOldSignIn() async {
    try {
      await _db.rpc<void>('finish_phone_sign_in');
    } on Exception {
      // Asked again the next time the account loads.
    }
  }

  @override
  Future<void> saveProfile({String? name, String? email, String? phone}) => _run(() async {
        final v = {'full_name': ?name, if (email != null) 'email': email.isEmpty ? null : email, 'phone': ?phone};
        if (v.isNotEmpty) await _db.from('profiles').update(v).eq('id', userId!);
      });

  @override
  List<Kitchen> get nearbyNow => [
        // Kitchens near another address are not near this one.
        for (final k in _near?.key == _spot ? _near!.list : const <Kitchen>[]) if (k.distanceKm <= state.radiusKm) k,
      ];

  String get _spot => '${state.deliveryAddress?.lat},${state.deliveryAddress?.lng}';

  @override
  void forget() => _near = null;

  @override
  Future<void> signOut() async {
    _near = null;
    try {
      await _run(() => _db.auth.signOut(scope: SignOutScope.local));
    } on ApiException {
      // The session is already gone from this phone.
    }
  }

  @override
  Future<void> loadAccount() => _run(() async {
        final u = _db.auth.currentUser!;
        if (_oldSignInOf != u.id) {
          _oldSignInOf = u.id;
          unawaited(_endOldSignIn());
        }
        // Asked together: one wait instead of two. Row Level Security limits
        // each to this customer, and all of it is dropped if they are refused.
        final (p, _, _) = await together(
          _db.from('profiles').select('full_name,email,phone,role,status,is_active,wallet_balance').eq('id', u.id).maybeSingle(),
          _loadAddresses().then((_) => state.warm(_allNear)),
          Future.wait([_loadOrders(), _loadAlerts()]),
        );
        final role = p?['role'] as String? ?? 'customer';
        final blocked = p?['is_active'] == false || !const {null, 'active'}.contains(p?['status']);
        if (blocked || role == 'vendor' || role == 'delivery') {
          state.clearAccount();
          _near = null;
          await _db.auth.signOut(scope: SignOutScope.local);
          throw ApiException(
            blocked ? 'This account is blocked. Please contact TIFBOX support.' : 'This is a partner account. Please use a customer account here.',
            kind: ApiFailure.rejected,
            code: 'ACCOUNT_BLOCKED',
          );
        }
        final name = (p?['full_name'] as String?)?.trim() ?? '';
        state
          ..userName = name == 'New User' ? '' : name
          ..email = p?['email'] as String? ?? u.email ?? ''
          ..walletBalance = _num(p?['wallet_balance']) ?? 0
          ..phone = mobileText([p?['phone'] as String?, u.phone].firstWhere((x) => x != null && x.isNotEmpty, orElse: () => ''));
        // Addresses may have arrived before the number they are shown with.
        state.addresses.setAll(0, [for (final a in state.addresses) a.copyWith(phone: state.phone)]);
        state.deliveryAddress = state.deliveryAddress?.copyWith(phone: state.phone);
        // Riders call the number on the profile, so fill it in when missing.
        if (_text(p?['phone']) == null && _text(u.phone) != null) {
          await _db.from('profiles').update({'phone': mobileDigits(u.phone) ?? u.phone}).eq('id', u.id);
        }
      });

  // ---------------------------------------------------------------- Addresses

  Address _address(Map<String, dynamic> r) => Address(
        id: r['id'] as String,
        label: (r['type'] as String?)?.trim().isNotEmpty == true ? r['type'] as String : 'Home',
        line: r['details'] as String? ?? '',
        landmark: r['landmark'] as String?,
        locality: r['locality'] as String?,
        city: r['city'] as String?,
        pincode: r['pincode'] as String?,
        isDefault: r['is_default'] == true,
        lat: _num(r['latitude'])?.toDouble(),
        lng: _num(r['longitude'])?.toDouble(),
        phone: state.phone,
      );

  Future<void> _loadAddresses() async {
    final rows = await _db.from('addresses').select().eq('user_id', userId!).order('created_at');
    state.addresses
      ..clear()
      ..addAll(rows.map(_address));
    final cur = state.deliveryAddress?.id;
    final list = state.addresses;
    state.deliveryAddress = list.where((a) => a.id == cur).firstOrNull ?? list.where((a) => a.isDefault).firstOrNull ?? list.firstOrNull;
  }

  @override
  Future<List<Address>> addresses() => _run(() async {
        await _loadAddresses();
        return state.addresses;
      });

  @override
  Future<Address> saveAddress(Address a) => _run(() async {
        final v = {
          'user_id': userId, 'type': a.label, 'details': a.line, 'landmark': a.landmark, 'locality': a.locality, 'city': a.city, //
          'pincode': a.pincode, 'latitude': a.lat, 'longitude': a.lng, 'is_default': a.isDefault,
        };
        if (a.isDefault) await _db.from('addresses').update({'is_default': false}).eq('user_id', userId!);
        final q = a.id.isEmpty ? _db.from('addresses').insert(v) : _db.from('addresses').update(v).eq('id', a.id);
        return _address(await q.select().single());
      });

  @override
  Future<void> deleteAddress(String id) => _run(() async {
        try {
          await _db.from('addresses').delete().eq('id', id);
        } on PostgrestException catch (e) {
          // 23503: a past or running plan still points at it.
          if (e.code == '23503') throw const ApiException('This address is used by one of your orders, so it cannot be deleted.', kind: ApiFailure.rejected, code: 'ADDRESS_IN_USE');
          rethrow;
        }
      });

  // ---------------------------------------------------------------- Kitchens

  ({String key, DateTime at, List<Kitchen> list})? _near;

  static double distanceKm(double lat1, double lng1, double lat2, double lng2) {
    double rad(double d) => d * pi / 180;
    final a = pow(sin(rad(lat2 - lat1) / 2), 2) + cos(rad(lat1)) * cos(rad(lat2)) * pow(sin(rad(lng2 - lng1) / 2), 2);
    return 12742 * atan2(sqrt(a), sqrt(1 - a));
  }

  /// The slot a stored record is for. Old records may still say breakfast.
  static MealSlot? slotFrom(String? s) => switch ((s ?? '').trim().toLowerCase()) {
        'breakfast' => MealSlot.breakfast,
        'lunch' || 'morning' || 'afternoon' => MealSlot.lunch,
        'dinner' || 'evening' || 'night' => MealSlot.dinner,
        _ => null,
      };

  static num? _num(Object? v) => v is num ? v : num.tryParse('${v ?? ''}');
  static String? _text(Object? v) {
    final s = (v as String?)?.trim() ?? '';
    return s.isEmpty ? null : s;
  }

  // Never `*`: this table also holds columns that customers must not load.
  static const _vendorColumns = [
    'id', 'business_name', 'name', 'contact_name', 'phone', 'kitchen_name', 'banner_url', 'logo_url', 'description', 'is_veg', 'is_verified', 'cuisine', 'area', 'rating', 'rating_count', 'starting_price', 'active_slots', //
  ];
  final Set<String> _missing = {};

  /// Runs [query] with the vendor columns. The project's migrations and its
  /// live database disagree on a few of them, so one the server does not know
  /// is left out and the query repeated.
  Future<T> _withVendor<T>(Future<T> Function(String columns) query) async {
    while (true) {
      try {
        return await query(_vendorColumns.where((c) => !_missing.contains(c)).join(','));
      } on PostgrestException catch (e) {
        final column = e.code == '42703' ? RegExp(r'(\w+)"? does not exist').firstMatch(e.message)?.group(1) : null;
        if (column == null || column == 'id' || !_vendorColumns.contains(column) || !_missing.add(column)) rethrow;
      }
    }
  }

  /// Every active kitchen that delivers to the chosen address, nearest first.
  /// Kept for a minute so moving between steps does not load it again, and
  /// asked for once when several screens want it at the same time.
  Future<List<Kitchen>> _allNear() {
    final key = _spot;
    if (_nearAsked case (final k, final f) when k == key) return f;
    final f = _fetchNear().whenComplete(() {
      if (_nearAsked?.$1 == key) _nearAsked = null;
    });
    _nearAsked = (key, f);
    return f;
  }

  (String, Future<List<Kitchen>>)? _nearAsked;

  Future<List<Kitchen>> _fetchNear() async {
    final a = state.deliveryAddress;
    if (a?.hasPin != true) return <Kitchen>[];
    final key = '${a!.lat},${a.lng}';
    final hit = _near;
    if (hit != null && hit.key == key && DateTime.now().difference(hit.at) < const Duration(minutes: 1)) return hit.list;
    final list = await _fetchAround(a.lat!, a.lng!);
    _near = (key: key, at: DateTime.now(), list: list);
    return list;
  }

  Future<List<Kitchen>> _fetchAround(double lat, double lng) => _run(() async {

        // A 10 km box first, so distance is worked out for nearby rows only.
        const dLat = 10 / 110.5;
        final dLng = 10 / (111.3 * max(.2, cos(lat * pi / 180)));
        final rows = await _withVendor((columns) => _db
            .from('vendor_locations')
            .select('geo_lat,geo_lng,serviceable_radius,locality,vendor:vendors!vendor_id!inner($columns)')
            .eq('active', true)
            .eq('vendor.is_active', true)
            .isFilter('vendor.deleted_at', null)
            .gte('geo_lat', lat - dLat)
            .lte('geo_lat', lat + dLat)
            .gte('geo_lng', lng - dLng)
            .lte('geo_lng', lng + dLng));

        final best = <String, (double, Map<String, dynamic>)>{};
        for (final r in rows) {
          final km = distanceKm(lat, lng, _num(r['geo_lat'])!.toDouble(), _num(r['geo_lng'])!.toDouble());
          final reach = min((_num(r['serviceable_radius']) ?? 5000) / 1000, 10);
          final v = r['vendor'] as Map<String, dynamic>;
          final id = v['id'] as String;
          if (km <= reach && km < (best[id]?.$1 ?? double.infinity)) best[id] = (km, {...v, 'locality': r['locality'], 'geo_lat': r['geo_lat'], 'geo_lng': r['geo_lng']});
        }
        final ids = best.keys.toList();
        if (ids.isEmpty) return const <Kitchen>[];
        final more = await Future.wait([
          _db.from('vendor_meals').select('id,vendor_id,meal_type,title,description,price,offer_price,is_veg,calories,image_url').inFilter('vendor_id', ids).eq('active', true).order('created_at').order('id'),
          _db.from('vendor_slots').select('vendor_id,slot_name,start_time,end_time,active').inFilter('vendor_id', ids),
          _db.from('vendor_images').select('vendor_id,image_url').inFilter('vendor_id', ids).eq('approved', true).limit(500),
        ]);
        List<Map<String, dynamic>> of(int i, String id) => more[i].where((r) => r['vendor_id'] == id).toList();
        return [for (final id in ids) kitchenFrom(best[id]!.$2, best[id]!.$1, of(0, id), of(1, id), of(2, id))]..sort((x, y) => x.distanceKm.compareTo(y.distanceKm));
      });

  static String clockText(String t) {
    final p = t.split(':');
    final h = int.tryParse(p.first) ?? 0;
    return '${h % 12 == 0 ? 12 : h % 12}:${p.length > 1 ? p[1] : '00'} ${h < 12 ? 'AM' : 'PM'}';
  }

  static Kitchen kitchenFrom(Map<String, dynamic> v, double km, List<Map<String, dynamic>> meals, List<Map<String, dynamic>> slots, List<Map<String, dynamic>> photos) {
    final id = v['id'] as String;
    final name = _text(v['kitchen_name']) ?? _text(v['business_name']) ?? _text(v['name']) ?? 'Home kitchen';
    final owner = _text(v['contact_name']);
    final timings = <MealSlot, String>{};
    final open = <MealSlot>{};
    if (slots.isNotEmpty) {
      for (final s in slots.where((s) => s['active'] == true)) {
        final slot = slotFrom(s['slot_name'] as String?);
        if (slot == null || !MealSlot.offered.contains(slot)) continue;
        open.add(slot);
        final from = _text(s['start_time']), to = _text(s['end_time']);
        if (from != null && to != null) timings[slot] = '${clockText(from)} – ${clockText(to)}';
      }
    } else {
      final set = v['active_slots'] as List?;
      open.addAll(set == null ? MealSlot.offered : set.map((s) => slotFrom('$s')).nonNulls.where(MealSlot.offered.contains));
    }
    // One meal per type, the oldest: the one the database puts in an order.
    final seen = <ThaliType>{};
    final list = [
      for (final m in meals)
        if (ThaliType.fromCode(m['meal_type'] as String?) case final t? when seen.add(t))
          Meal(
            id: m['id'] as String,
            type: t,
            name: _text(m['title']) ?? t.label,
            description: _text(m['description']) ?? '',
            price: (_num(m['offer_price']) ?? _num(m['price']) ?? 0).round(),
            slots: open,
            veg: m['is_veg'] != false,
            kcal: _num(m['calories'])?.round(),
            image: _photo(m['image_url'], id.hashCode + t.index),
          ),
    ];
    // An offer is a meal price the kitchen itself has reduced.
    var cut = 0;
    for (final m in meals) {
      final was = _num(m['price']), now = _num(m['offer_price']);
      if (was != null && now != null && now > 0 && now < was) cut = max(cut, ((was - now) * 100 / was).round());
    }
    final urls = {_text(v['banner_url']), for (final p in photos) _text(p['image_url']), for (final m in meals) _text(m['image_url'])}.nonNulls.take(5);
    final nonVeg = meals.any((m) => m['is_veg'] == false);
    return Kitchen(
      id: id,
      name: name,
      vendorName: owner == null || owner.toLowerCase() == name.toLowerCase() ? null : owner,
      cuisine: _text(v['cuisine']) ?? 'Home-style',
      diet: v['is_veg'] != false && !nonVeg ? Diet.pureVeg : Diet.both,
      rating: (_num(v['rating']) ?? 0).toDouble(),
      reviewCount: _num(v['rating_count'])?.round() ?? 0,
      distanceKm: km,
      area: _text(v['locality']) ?? _text(v['area']) ?? '',
      about: _text(v['description']) ?? '',
      slots: open,
      images: urls.isEmpty ? const [ImageRef.none()] : [for (final u in urls) ImageRef.network(u)],
      meals: list,
      startingPrice: (_num(v['starting_price']) ?? 0).round(),
      offer: cut > 0 ? '$cut% OFF MEAL PRICES' : null,
      freeDelivery: true,
      verified: v['is_verified'] == true,
      fssai: false,
      phone: _text(v['phone']) ?? '',
      timings: timings,
      available: open.isNotEmpty,
      lat: _near100m(v['geo_lat']),
      lng: _near100m(v['geo_lng']),
    );
  }

  static double? _near100m(Object? v) => switch (_num(v)) { final n? => (n * 1000).round() / 1000, _ => null };

  static ImageRef _photo(Object? url, int seed) => _text(url) == null ? ImageRef.art(seed & 0xff) : ImageRef.network(_text(url));

  @override
  Future<List<Kitchen>> nearbyKitchens({KitchenFilter? filter}) async {
    final all = (await _allNear()).where((k) => k.distanceKm <= state.radiusKm).toList();
    return (filter ?? const KitchenFilter()).apply(all);
  }

  @override
  Future<Kitchen> kitchen(String id) async {
    final k = (await _allNear()).where((k) => k.id == id).firstOrNull;
    if (k == null) throw ApiException(refusals['OUT_OF_RANGE']!, kind: ApiFailure.rejected, code: 'OUT_OF_RANGE');
    return k;
  }

  @override
  Future<List<Object>> search(String q) async => Api.searchIn(await nearbyKitchens(), q);

  Map<String, Object?> get _place => {'p_lat': state.deliveryAddress?.lat, 'p_lng': state.deliveryAddress?.lng, 'p_address': state.deliveryAddress?.full};

  @override
  Future<List<MealCategory>> mealCategories(Kitchen k) => _run(() async {
        final rows = await _db.rpc<List<dynamic>>('customer_meal_categories', params: {'p_vendor_id': k.id, ..._place});
        return [
          for (final r in rows.cast<Map<String, dynamic>>())
            if (ThaliType.fromCode(r['meal_type'] as String?) case final t?)
              MealCategory(
                type: t,
                title: _text(r['title']),
                description: _text(r['description']),
                includes: _text(r['includes']),
                image: _photo(r['image_url'], k.id.hashCode + t.index),
                veg: r['is_veg'] != false,
                kcal: _num(r['calories'])?.round(),
                slots: k.slots,
                planCount: _num(r['plan_count'])?.round() ?? 0,
                fromPerMeal: _num(r['from_per_meal'])?.round(),
              ),
        ];
      });

  @override
  Future<List<PlanQuote>> planQuotes(Kitchen k, ThaliType type) => _run(() async {
        final rows = await _db.rpc<List<dynamic>>('customer_plan_quotes', params: {'p_vendor_id': k.id, 'p_meal_type': type.code, ..._place});
        return [
          for (final r in rows.cast<Map<String, dynamic>>())
            PlanQuote(
              id: r['plan_id'] as String,
              kind: PlanKind.values.byName(r['plan_type'] as String),
              mealsPerDay: _num(r['meals_per_day'])!.round(),
              meals: _num(r['meals_count'])!.round(),
              validityDays: _num(r['validity_days'])!.round(),
              price: _num(r['price'])!,
              description: _text(r['description']),
            ),
        ];
      });

  @override
  Future<BookingRules> bookingRules() => _run(() async {
        final rows = await _db.from('system_settings').select('key,value');
        final m = {for (final r in rows) r['key'] as String: '${r['value']}'};
        return BookingRules(
          morningCutoff: BookingRules.minutes(m['morningCutoff'], 9 * 60),
          eveningCutoff: BookingRules.minutes(m['eveningCutoff'], 17 * 60),
          maxHoldDays: int.tryParse(m['maxHoldDays'] ?? '') ?? 2,
          codEnabled: m['codEnabled'] != 'false',
          paused: m['maintenanceMode'] == 'true',
        );
      });

  @override
  Future<KitchenRules> kitchenRules(Kitchen k) => _run(() async {
        final r = await _db.rpc<Map<String, dynamic>>('customer_booking_rules', params: {'p_vendor_id': k.id});
        final slots = {for (final s in (r['slots'] as List).cast<Map<String, dynamic>>()) ?slotFrom(s['slot'] as String?): s};
        return KitchenRules(
          cutoffs: {for (final e in slots.entries) e.key: BookingRules.minutes(e.value['cutoff'] as String?, 0)},
          weekdays: {for (final e in slots.entries) e.key: {for (final d in e.value['days'] as List) (d as num).toInt()}},
          breaks: [
            for (final b in (r['closed'] as List).cast<Map<String, dynamic>>())
              KitchenBreak(_day(b['start_date']), _day(b['end_date']), {for (final x in b['slots'] as List) ?slotFrom('$x')}),
          ],
          upi: r['upi'] == true,
          clock: DateTime.parse('${r['now']}Z').difference(DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30))),
        );
      });

  /// The database decides which kitchens go there; the list of kitchens around
  /// that address adds their photos, ratings and hours.
  @override
  Future<List<DeliveryKitchen>> deliveryKitchens(Address a, MealSlot slot, MealCategory c, PlanQuote p, {DateTime? start}) => _run(() async {
        final (rows, near, _) = await together(
          _db.rpc<List<dynamic>>('customer_delivery_kitchens', params: {'p_address_id': a.id, 'p_slot': slot.name, 'p_meal_type': c.type.code, 'p_plan_id': p.id, 'p_start_date': start == null ? null : isoDate(start)}),
          _fetchAround(a.lat!, a.lng!),
          Future<void>.value(),
        );
        return [
          for (final r in rows.cast<Map<String, dynamic>>())
            if (near.where((k) => k.id == r['vendor_id']).firstOrNull case final k?)
              DeliveryKitchen(
                kitchen: k,
                meal: _text(r['meal_title']),
                types: [for (final t in r['meal_types'] as List) ?ThaliType.fromCode('$t')],
                next: r['next_day'] == null ? null : _day(r['next_day']),
                onStart: r['on_start'] == true,
              ),
        ];
      });

  /// First names and comments only; the function hides everything else.
  @override
  Future<List<Review>> reviewsFor(String id) => _run(() async {
        final rows = await _db.rpc<List<dynamic>>('kitchen_reviews', params: {'p_vendor_id': id});
        return [
          for (final r in rows.cast<Map<String, dynamic>>())
            Review(
              name: _text(r['reviewer']) ?? 'TIFBOX customer',
              rating: _num(r['rating'])!.toDouble(),
              context: 'Delivered tiffin',
              ago: monthDay(_ist(r['created_at'])),
              text: _text(r['feedback']) ?? 'No comment',
            ),
        ];
      });

  // ---------------------------------------------------------------- Ordering

  @override
  Future<PlacedOrder> placeOrder(String requestId) => _run(() async {
        final j = state.journey;
        final r = await _db.rpc<Map<String, dynamic>>('customer_place_order', params: {
          'p_request_id': requestId,
          'p_vendor_id': j.kitchen!.id,
          'p_plan_id': j.plan!.id,
          'p_meal_type': j.category!.type.code,
          'p_slots': [for (final s in j.slots) s.name],
          'p_start_date': isoDate(j.start!),
          'p_address_id': state.deliveryAddress!.id,
          'p_plan_price': j.plan!.price,
          'p_expected_total': state.cashDue,
          'p_coupon': j.coupon?.code,
          'p_use_wallet': j.useWallet,
          'p_pay_by': j.payBy == PayBy.upi ? 'upi' : 'cod',
          if (j.other case final o?) 'p_second': {'slot': o.slot.name, 'address_id': o.address.id, 'vendor_id': o.kitchen.id},
        });
        return PlacedOrder(id: r['order_id'] as String, total: _num(r['total'])!, earlier: r['already_placed'] == true);
      });

  @override
  Future<({String code, num off})> checkCoupon(String code, num amount) => _run(() async {
        final rows = await _db.rpc<List<dynamic>>('customer_check_coupon', params: {'p_code': code, 'p_amount': amount});
        if (rows.isEmpty) throw ApiException(refusals['COUPON_UNKNOWN']!, kind: ApiFailure.rejected, code: 'COUPON_UNKNOWN');
        final r = rows.first as Map<String, dynamic>;
        return (code: r['code'] as String, off: _num(r['discount'])!);
      });

  @override
  Future<PlacedOrder?> findOrder(String requestId) => _run(() async {
        final r = await _db.from('orders').select('id,amount').eq('id', requestId).maybeSingle();
        return r == null ? null : PlacedOrder(id: r['id'] as String, total: _num(r['amount'])!, earlier: true);
      });

  @override
  Future<UpiPayment?> upiPayment(String orderId) => _run(() async {
        final r = await _db.rpc<Map<String, dynamic>?>('customer_payment', params: {'p_order_id': orderId});
        return r == null
            ? null
            : UpiPayment(
                state: UpiState.values.byName(r['state'] as String),
                amount: _num(r['amount'])!,
                upiId: _text(r['upi_id']),
                payee: _text(r['payee']) ?? 'TIFBOX kitchen',
                note: r['note'] as String,
                until: r['until'] == null ? null : _ist(r['until']),
                reference: _text(r['reference']),
                reason: _text(r['reason']),
                cash: r['cash'] == true,
              );
      });

  @override
  Future<void> sendUpi(String orderId, String reference, Uint8List proof, String type) => runLive(limit: const Duration(seconds: 60), () async {
        // Only this customer, the kitchen of the order and TIFBOX can open it.
        final path = '$userId/$orderId/${newRequestId()}.${type == 'image/png' ? 'png' : 'jpg'}';
        try {
          await _db.storage.from('payment-proofs').uploadBinary(path, proof, fileOptions: FileOptions(contentType: type));
        } on StorageException {
          throw ApiException(refusals['PROOF_MISSING']!, kind: ApiFailure.rejected, code: 'PROOF_MISSING');
        }
        await _db.rpc<dynamic>('customer_submit_payment', params: {'p_order_id': orderId, 'p_reference': reference, 'p_proof_path': path});
      });

  @override
  Future<void> payCashInstead(String orderId) => _run(() => _db.rpc<dynamic>('customer_pay_cash_instead', params: {'p_order_id': orderId}));

  // ---------------------------------------------------------------- Orders and plans

  /// Meals behind each subscription, needed again to hold or resume them.
  final Map<String, List<Map<String, dynamic>>> _mealsOf = {};
  Future<void>? _loadingOrders;

  /// Orders and plans come from the same rows, so both lists load together.
  Future<void> _loadOrders() => _loadingOrders ??= _fetchOrders().whenComplete(() => _loadingOrders = null);

  Future<void> _fetchOrders() async {
    final uid = userId!;
    final today = dateOnly(indiaNow());
    final res = await Future.wait([
      _withVendor((columns) => _db
          .from('orders')
          .select('id,amount,discount,wallet_used,status,payment_status,payment_method,payments(status),created_at,slot,start_date,meal_type,customer_address,plan:plans!plan_id(name,type,meals_count),vendor:vendors!vendor_id($columns),deliveries:order_deliveries(slot,address_id,address_text,accepted_at,vendor:vendors!vendor_id($columns))')
          .eq('user_id', uid)
          .order('created_at', ascending: false)
          .limit(50)),
      _db.from('subscriptions').select('id,order_id,status,start_date,expiry_date,total_meals,hold_start_date,hold_end_date,hold_reason,held_by_vendor_id').eq('user_id', uid).order('created_at', ascending: false).limit(50),
      _db
          .from('meals_ledger')
          .select('id,order_id,subscription_id,delivery_date,slot,status,delivered_at')
          .eq('user_id', uid)
          .gte('delivery_date', isoDate(today.subtract(const Duration(days: 60))))
          .order('delivery_date')
          .order('slot')
          .limit(1000),
    ]);
    _mealsOf.clear();
    for (final m in res[2]) {
      final id = m['subscription_id'] as String?;
      if (id != null) (_mealsOf[id] ??= []).add(m);
    }
    final orders = [for (final o in res[0]) orderFrom(o, res[2].where((m) => m['order_id'] == o['id']).toList(), today, saved: state.addresses)];
    state.orders
      ..clear()
      ..addAll(orders);
    state.subscriptions
      ..clear()
      ..addAll([
        for (final s in res[1])
          if (orders.where((o) => o.id == s['order_id']).firstOrNull case final o?) subscriptionFrom(s, o, _mealsOf[s['id']] ?? const [], today),
      ]);
  }

  static OrderStage stageOf(String? status) => switch ((status ?? '').toUpperCase()) {
        'ACCEPTED' => OrderStage.accepted,
        'PREPARING' => OrderStage.preparing,
        'PREPARED' || 'READY_TO_DELIVER' || 'READY_FOR_DISPATCH' => OrderStage.ready,
        'PICKED_UP' || 'OUT_FOR_DELIVERY' => OrderStage.pickedUp,
        'DELIVERED' || 'COMPLETED' || 'BOX_COLLECTED' => OrderStage.delivered,
        'RETURNED' || 'BOX_RETURNED' => OrderStage.returned,
        _ => OrderStage.placed,
      };

  static bool _done(Map<String, dynamic> m) => stageOf(m['status'] as String?).index >= OrderStage.delivered.index;
  static bool _off(Map<String, dynamic> m) => const {'CANCELLED', 'REJECTED', 'REFUNDED'}.contains('${m['status']}'.toUpperCase());
  static bool _held(Map<String, dynamic> m) => '${m['status']}'.toUpperCase() == 'HELD';
  /// A stored moment as the clock in India shows it.
  static DateTime _ist(Object? v) {
    final u = DateTime.parse('$v').toUtc().add(const Duration(hours: 5, minutes: 30));
    return DateTime(u.year, u.month, u.day, u.hour, u.minute);
  }

  static DateTime _day(Object? v) => dateOnly(DateTime.parse('$v'));

  static Order orderFrom(Map<String, dynamic> o, List<Map<String, dynamic>> meals, DateTime today, {List<Address> saved = const []}) {
    final id = o['id'] as String;
    final v = o['vendor'] as Map<String, dynamic>? ?? {'id': '', 'name': 'TIFBOX kitchen'};
    final k = kitchenFrom(v, 0, const [], const [], const []);
    final type = ThaliType.fromCode(o['meal_type'] as String?) ?? ThaliType.office;
    final amount = (_num(o['amount']) ?? 0).round();
    final parts = {for (final d in (o['deliveries'] as List? ?? const []).cast<Map<String, dynamic>>()) ?slotFrom(d['slot'] as String?): d};
    final plan = o['plan'] as Map<String, dynamic>?;
    final raw = '${o['slot']}'.toLowerCase();
    final slots = raw == 'both' ? [MealSlot.lunch, MealSlot.dinner] : [slotFrom(raw) ?? MealSlot.lunch];
    final status = '${o['status']}'.toUpperCase();
    final upi = o['payment_method'] == 'upi', sent = (o['payments'] as List? ?? const []).any((p) => (p as Map)['status'] == 'submitted');
    final left = meals.where((m) => !_done(m) && !_off(m)).toList();
    // The day to show: the next one with something left, else the last one.
    final next = left.where((m) => !_day(m['delivery_date']).isBefore(today)).firstOrNull;
    final day = next != null ? _day(next['delivery_date']) : (meals.isEmpty ? _day(o['start_date'] ?? o['created_at']) : _day(meals.last['delivery_date']));
    final ofDay = meals.where((m) => _day(m['delivery_date']) == day);
    final placed = _ist(o['created_at']);
    final placedAt = '${friendlyDate(placed, now: today)}, ${clockText('${placed.hour}:${placed.minute.toString().padLeft(2, '0')}')}';
    final meal = Meal(id: type.name, type: type, name: type.label, description: '', price: amount, slots: slots.toSet(), image: ImageRef.art(id.hashCode & 0xff));
    return Order(
      id: id,
      reference: orderRef(id),
      kitchen: k,
      lines: [for (final s in slots) OrderLine(slot: s, meal: meal, qty: 1, time: s.window)],
      placedAt: placedAt,
      state: const {'CANCELLED', 'REJECTED', 'REFUNDED'}.contains(status)
          ? OrderState.cancelled
          : next == null && (meals.isNotEmpty || status == 'COMPLETED')
              ? OrderState.completed
              : day == today
                  ? OrderState.live
                  : OrderState.scheduled,
      total: amount,
      discount: (_num(o['discount']) ?? 0).round(),
      walletUsed: (_num(o['wallet_used']) ?? 0).round(),
      pay: switch ('${o['payment_status']}'.toUpperCase()) { 'PAID' => PayState.paid, 'PARTIAL' => PayState.partial, _ => sent ? PayState.checking : PayState.due },
      upi: upi,
      planTitle: plan == null ? null : planTitle(plan),
      dateLabel: friendlyDate(day, now: today),
      address: Address(id: '', label: 'Delivery address', line: o['customer_address'] as String? ?? parts.values.firstOrNull?['address_text'] as String? ?? ''),
      deliveries: [
        for (final s in slots)
          if (parts[s] case final d?)
            SlotDelivery(
              slot: s,
              kitchen: d['vendor'] == null ? null : kitchenFrom(d['vendor'] as Map<String, dynamic>, 0, const [], const [], const []),
              address: saved.where((a) => a.id == d['address_id']).firstOrNull ?? Address(id: '', label: '${s.label} address', line: d['address_text'] as String? ?? ''),
            ),
      ],
      rateMealId: meals.where(_done).lastOrNull?['id'] as String?,
      tracking: [
        for (final s in slots)
          () {
            final m = ofDay.where((m) => slotFrom(m['slot'] as String?) == s).firstOrNull;
            // Each kitchen answers for its own meal.
            final part = parts[s];
            final accepted = part == null ? const {'ACCEPTED', 'PREPARING'}.contains(status) : part['accepted_at'] != null;
            var stage = stageOf(m?['status'] as String?);
            if (stage == OrderStage.placed && accepted) stage = OrderStage.accepted;
            return SlotTracking(
              slot: s,
              stage: stage,
              window: s.window,
              eta: m != null && _held(m) ? 'On hold' : part != null && part['vendor'] == null && m?['status'] != null && !_off(m!) ? 'We are finding a kitchen for you' : stage == OrderStage.placed ? (!upi || o['payment_status'] == 'PAID' ? 'Waiting for kitchen to accept' : sent ? 'The kitchen is checking your payment' : 'Waiting for your payment') : friendlyDate(day, now: today),
              times: {OrderStage.placed: placedAt, if (stage != OrderStage.placed) stage: 'Now'},
            );
          }(),
      ],
    );
  }

  static String planTitle(Map<String, dynamic> p) {
    final type = p['type'] as String?, n = (p['name'] as String? ?? '').toLowerCase();
    final meals = _num(p['meals_count']) ?? 0;
    final two = n.contains(RegExp(r'\b(two|twice)')) || (!n.contains(RegExp(r'\b(one|once)')) && (type == 'weekly' && meals >= 14 || type == 'monthly' && meals >= 45));
    return switch (type) { 'trial' => 'Trial Plan', 'weekly' => 'Weekly ${two ? 'Two' : 'One'} Time', 'monthly' => 'Monthly ${two ? 'Two' : 'One'} Time', _ => p['name'] as String? ?? 'Tiffin plan' };
  }

  static Subscription subscriptionFrom(Map<String, dynamic> s, Order o, List<Map<String, dynamic>> meals, DateTime today) {
    final total = _num(s['total_meals'])!.round();
    final expiry = _ist(s['expiry_date']);
    final ahead = meals.where((m) => !_day(m['delivery_date']).isBefore(today) && !_done(m) && !_off(m)).toList();
    final days = <DateTime, bool>{};
    for (final m in ahead) {
      final d = _day(m['delivery_date']);
      days[d] = (days[d] ?? false) || _held(m);
    }
    final upcoming = [for (final e in days.entries) PlanDay(e.key, held: e.value)];
    final heldNow = upcoming.isNotEmpty && upcoming.first.held;
    final used = meals.where(_done).length;
    final over = s['status'] == 'expired' || o.state == OrderState.cancelled || used >= total || expiry.isBefore(today);
    return Subscription(
      id: s['id'] as String,
      reference: o.ref,
      title: o.planTitle ?? 'Tiffin plan',
      kitchen: o.kitchen,
      meal: o.lines.first.meal.name,
      used: min(used, total),
      total: total,
      validUntil: monthDay(expiry),
      status: over ? SubStatus.expired : heldNow || s['status'] == 'paused' ? SubStatus.onHold : SubStatus.active,
      slots: {for (final l in o.lines) l.slot: l.slot.window},
      resumesOn: heldNow ? upcoming.where((d) => !d.held).map((d) => monthDay(d.date)).firstOrNull : null,
      address: o.address.line,
      deliveries: o.deliveries,
      upcoming: upcoming,
      kitchenBreak: over ? null : _break(s, today, o),
    );
  }

  /// What the kitchen's own pause means for this plan, while it matters.
  static ({String days, String? reason, bool now, String kitchen})? _break(Map<String, dynamic> s, DateTime today, Order o) {
    if (s['hold_start_date'] == null || s['hold_end_date'] == null) return null;
    final a = _day(s['hold_start_date']), b = _day(s['hold_end_date']);
    if (b.isBefore(today)) return null;
    return (days: KitchenBreak(a, b, const {}).label, reason: _text(s['hold_reason']), now: !a.isAfter(today), kitchen: o.deliveries.map((d) => d.kitchen).nonNulls.where((k) => k.id == s['held_by_vendor_id']).firstOrNull?.name ?? o.kitchen.name);
  }

  @override
  Future<List<Order>> orders() => _run(() async {
        await _loadOrders();
        return state.orders;
      });

  @override
  Future<List<Subscription>> subscriptions() => _run(() async {
        await _loadOrders();
        return state.subscriptions;
      });

  /// Uses the same function as the website, for meals that exist and are
  /// still in the wanted state.
  Future<void> _toggle(Subscription s, bool hold, bool Function(DateTime, MealSlot?) wanted) => _run(() async {
        final byDay = <String, List<String>>{};
        for (final m in _mealsOf[s.id] ?? const <Map<String, dynamic>>[]) {
          final d = _day(m['delivery_date']);
          final state = '${m['status']}'.toLowerCase();
          // The first meal says "accepted" as soon as the kitchen takes the order.
          if ((hold ? state == 'scheduled' || state == 'accepted' : state == 'held') && wanted(d, slotFrom(m['slot'] as String?))) (byDay[isoDate(d)] ??= []).add(m['slot'] as String);
        }
        if (byDay.isEmpty) throw ApiException(hold ? 'There are no meals to hold on those days.' : 'There are no held meals to resume.', kind: ApiFailure.rejected, code: 'NO_MEALS');
        for (final e in byDay.entries) {
          final r = await _db.rpc<Map<String, dynamic>>('bulk_toggle_meal_hold_idempotent', params: {
            'p_user_id': userId,
            'p_delivery_date': e.key,
            'p_slots': e.value,
            'p_action_type': hold ? 'HOLD' : 'RESUME',
            'p_action_id': newRequestId(),
            'p_actor_id': userId,
            'p_extras': {'subscription_id': s.id},
          });
          if (r['success'] != true) {
            await _fetchOrders();
            throw r['error'] == 'CUTOFF_PASSED'
                ? const ApiException("It is too late to change today's meal. Please pick a later day.", kind: ApiFailure.rejected, code: 'CUTOFF_PASSED')
                : const ApiException("We couldn't change every day. Please check your plan and try again.");
          }
        }
        await _fetchOrders();
      });

  @override
  Future<void> holdPlan(Subscription s, DateTime from, DateTime until, Set<MealSlot> slots) {
    final a = dateOnly(from), b = dateOnly(until);
    return _toggle(s, true, (d, slot) => !d.isBefore(a) && d.isBefore(b) && slots.contains(slot));
  }

  @override
  Future<void> resumePlan(Subscription s) {
    final today = dateOnly(indiaNow());
    return _toggle(s, false, (d, _) => d.isAfter(today));
  }

  @override
  Future<void> rateOrder(Order o, int stars, String text) => _run(() async {
        if (o.rateMealId == null) throw const ApiException('You can rate this order after the first delivery.', kind: ApiFailure.rejected, code: 'NOT_DELIVERED');
        await _db.from('meal_ratings').insert({'meal_id': o.rateMealId, 'user_id': userId, 'rating': stars, 'feedback': text});
      });

  @override
  Future<List<Review>> myReviews() => _run(() async {
        final rows = await _db.from('meal_ratings').select('rating,feedback,created_at,meal:meals_ledger!meal_id(order_id)').eq('user_id', userId!).order('created_at', ascending: false).limit(50);
        state.myReviews
          ..clear()
          ..addAll([
            for (final r in rows)
              () {
                final o = state.orders.where((o) => o.id == (r['meal'] as Map<String, dynamic>?)?['order_id']).firstOrNull;
                return Review(name: state.userName, kitchen: o?.kitchenNames ?? 'TIFBOX kitchen', rating: _num(r['rating'])!.toDouble(), context: o?.mealsLabel ?? 'Tiffin', ago: monthDay(DateTime.parse(r['created_at'] as String)), text: _text(r['feedback']) ?? 'No comment');
              }(),
          ]);
        return state.myReviews;
      });

  // ---------------------------------------------------------------- Alerts and support

  static AppNotification notificationFrom(Map<String, dynamic> r) => AppNotification(
        id: r['id'] as String,
        kind: switch (r['kind']) { 'order' || 'delivery' => NotifKind.order, 'plan' => NotifKind.plan, 'offer' => NotifKind.offer, 'payment' => NotifKind.payment, _ => NotifKind.general },
        title: r['title'] as String? ?? '',
        body: r['body'] as String? ?? '',
        ago: agoLabel(DateTime.now().toUtc().difference(DateTime.parse('${r['created_at']}').toUtc()), _ist(r['created_at'])),
        read: r['read_at'] != null,
        orderId: r['order_id'] as String?,
      );

  static String agoLabel(Duration d, DateTime at) => d.inMinutes < 1
      ? 'Now'
      : d.inMinutes < 60
          ? '${d.inMinutes}m ago'
          : d.inHours < 24
              ? '${d.inHours}h ago'
              : monthDay(at);

  Future<void> _loadAlerts() async {
    // Admins may read every row, so the customer is always named.
    final rows = await _db.from('notifications').select('id,kind,title,body,order_id,read_at,created_at').eq('user_id', userId!).order('created_at', ascending: false).limit(50);
    state.notifications
      ..clear()
      ..addAll(rows.map(notificationFrom));
  }

  @override
  Future<List<AppNotification>> notifications() => _run(() async {
        await _loadAlerts();
        return state.notifications;
      });

  @override
  Future<void> markRead(List<String> ids) => _run(() async {
        await _db.from('notifications').update({'read_at': DateTime.now().toUtc().toIso8601String()}).inFilter('id', ids);
      });

  /// Every change the customer should know about writes a notification, so
  /// that one table is enough to listen to.
  @override
  VoidCallback watchAccount(VoidCallback onChange) {
    final uid = userId;
    if (uid == null) return () {};
    final channel = _db.channel('account-$uid').onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'user_id', value: uid),
          callback: (_) => onChange(),
        )..subscribe();
    return () => unawaited(_db.removeChannel(channel));
  }

  @override
  Future<String> contactSupport({required String topic, required String message}) => _run(() async => '${await _db.rpc<dynamic>('submit_support_ticket', params: {
            'p_name': state.userName,
            'p_contact': state.phone.isNotEmpty ? state.phone : state.email,
            'p_topic': topic,
            'p_message': message,
            'p_source': 'app',
          })}');
}
