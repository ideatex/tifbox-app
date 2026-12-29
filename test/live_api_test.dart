// LiveApi against a fake Supabase server: which requests are sent, how rows
// become screens, and how every kind of failure is reported.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tifbox/data/app_state.dart';
import 'package:tifbox/data/live_api.dart';
import 'package:tifbox/data/models.dart';

const uid = '11111111-1111-4111-8111-111111111111';
const vid = '22222222-2222-4222-8222-222222222222';
const farVid = '33333333-3333-4333-8333-333333333333';
const sid = '44444444-4444-4444-8444-444444444444';
final today = dateOnly(indiaNow());
String day(int n) => isoDate(DateTime(today.year, today.month, today.day + n));

String jwt() {
  String b(Object o) => base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  return '${b({'alg': 'HS256', 'typ': 'JWT'})}.${b({'sub': uid, 'exp': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600})}.sig';
}

Map<String, dynamic> vendor(String id, String name) => {
      'id': id, 'kitchen_name': name, 'name': 'Asha Rao', 'contact_name': 'Asha Rao', 'phone': '9000000001', 'banner_url': 'https://x.test/b.jpg', //
      'description': 'Home food', 'is_veg': true, 'is_verified': true, 'cuisine': 'South Indian', 'area': 'Indiranagar', 'rating': 4.6, 'starting_price': 80, 'active_slots': ['LUNCH', 'DINNER'],
    };

class Server {
  final log = <http.Request>[];

  /// Answers for a path ending, tried before the defaults.
  final Map<String, FutureOr<http.Response> Function(http.Request)> on = {};

  http.Response json(Object? body, [int status = 200]) => http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json; charset=utf-8'});
  http.Response error(String message, {String code = 'P0001', int status = 400}) => json({'message': message, 'code': code, 'details': null, 'hint': null}, status);

  Iterable<http.Request> to(String path) => log.where((r) => r.url.path.endsWith(path));

  Future<http.Response> handle(http.Request r) async {
    log.add(r);
    for (final e in on.entries) {
      if (r.url.path.endsWith(e.key)) return _answer(await e.value(r), r);
    }
    final one = r.headers['Accept']?.contains('vnd.pgrst.object') ?? false;
    final Object body = switch (r.url.path.split('/').last) {
      'token' || 'verify' => {'access_token': jwt(), 'token_type': 'bearer', 'expires_in': 3600, 'refresh_token': 'r', 'user': {'id': uid, 'aud': 'authenticated', 'phone': '919876543210', 'created_at': '2026-01-01T00:00:00Z', 'app_metadata': <String, dynamic>{}, 'user_metadata': <String, dynamic>{}}},
      'profiles' => [{'full_name': 'Priya Menon', 'email': 'priya@example.com', 'phone': '+919876543210', 'role': 'customer', 'status': 'active', 'is_active': true, 'wallet_balance': 200}],
      'addresses' => [
          {'id': 'a1', 'type': 'Home', 'details': 'Flat 2', 'locality': 'Indiranagar', 'city': 'Bengaluru', 'pincode': '560038', 'latitude': 12.97, 'longitude': 77.64, 'is_default': true},
        ],
      'vendor_locations' => [
          {'geo_lat': 12.975, 'geo_lng': 77.642, 'serviceable_radius': 5000, 'locality': 'Indiranagar', 'vendor': vendor(vid, "Asha's Kitchen")},
          {'geo_lat': 13.03, 'geo_lng': 77.64, 'serviceable_radius': 5000, 'locality': 'Hebbal', 'vendor': vendor(farVid, 'Too Far')},
        ],
      'vendor_meals' => [
          {'id': 'm1', 'vendor_id': vid, 'meal_type': 'OFFICE', 'title': 'Office Special', 'price': 100, 'offer_price': 80, 'is_veg': true, 'calories': 640},
          {'id': 'm2', 'vendor_id': vid, 'meal_type': 'office thali', 'title': 'Second office meal', 'price': 100, 'is_veg': true},
        ],
      'vendor_slots' => [
          {'vendor_id': vid, 'slot_name': 'Lunch', 'start_time': '12:00:00', 'end_time': '14:30:00', 'active': true},
          {'vendor_id': vid, 'slot_name': 'Dinner', 'start_time': '19:30:00', 'end_time': '21:00:00', 'active': true},
          {'vendor_id': vid, 'slot_name': 'Breakfast', 'active': false},
        ],
      'system_settings' => [{'key': 'morningCutoff', 'value': '10:30'}, {'key': 'maxHoldDays', 'value': 3}, {'key': 'codEnabled', 'value': false}],
      'customer_meal_categories' => [{'meal_type': 'OFFICE', 'title': 'Office Special', 'is_veg': true, 'plan_count': 5, 'from_per_meal': 73.3}],
      'customer_plan_quotes' => [
          {'plan_id': 'p1', 'plan_type': 'trial', 'meals_per_day': 1, 'meals_count': 1, 'validity_days': 1, 'price': 90},
          {'plan_id': 'p2', 'plan_type': 'weekly', 'meals_per_day': 2, 'meals_count': 14, 'validity_days': 7, 'price': 1109},
        ],
      'customer_place_order' => {'order_id': jsonDecode(r.body)['p_request_id'], 'subscription_id': sid, 'total': 1109, 'status': 'PENDING', 'payment_status': 'PENDING', 'already_placed': false},
      'customer_booking_rules' => {
          'now': DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30)).toIso8601String().substring(0, 19),
          'slots': [
            {'slot': 'lunch', 'cutoff': '10:30:00', 'days': [1, 2, 3, 4, 5, 6, 7], 'next': day(1)},
            {'slot': 'dinner', 'cutoff': '17:00:00', 'days': [1, 2, 3, 4, 5, 6, 7], 'next': day(1)},
          ],
          'closed': <Object>[],
        },
      'bulk_toggle_meal_hold_idempotent' => {'success': true},
      _ => <Object>[],
    };
    return _answer(json(one && body is List ? body.first : body), r);
  }

  /// The client reads the request back from every answer.
  http.Response _answer(http.Response x, http.Request r) => http.Response.bytes(x.bodyBytes, x.statusCode, headers: x.headers, request: r);
}

late Server server;

Future<AppState> signIn() async {
  server = Server();
  final client = SupabaseClient('https://x.test', 'anon', httpClient: MockClient(server.handle), authOptions: const AuthClientOptions(autoRefreshToken: false, authFlowType: AuthFlowType.implicit));
  final s = AppState(api: (s) => LiveApi(s, client: client));
  await s.api.verifyOtp('9876543210', '482913');
  await s.signedIn();
  return s;
}

Matcher fails(ApiFailure kind, [String? code]) => throwsA(isA<ApiException>().having((e) => e.kind, 'kind', kind).having((e) => e.code, 'code', code ?? anything));

Future<void> choose(AppState s) async {
  final k = (await s.api.nearbyKitchens()).single;
  s.pickKitchen(k);
  s.pickCategory((await s.api.mealCategories(k)).single);
  s.pickPlan((await s.api.planQuotes(k, ThaliType.office)).last);
  s.pickStart(DateTime(today.year, today.month, today.day + 1));
}

void main() {
  test('starts without any demo data', () {
    final s = AppState(api: LiveApi.new);
    expect([s.userName, s.phone, s.email], everyElement(isEmpty));
    expect([...s.orders, ...s.subscriptions, ...s.addresses, ...s.notifications, ...s.favorites], isEmpty);
    expect(s.deliveryAddress, isNull);
  });

  group('Sign in', () {
    test('a code is asked for and checked with the full number', () async {
      final s = await signIn();
      server.on['/otp'] = (_) => server.json({});
      await s.api.sendOtp('+91 98765 43210');
      expect(jsonDecode(server.to('/rpc/prepare_phone_sign_in').last.body)['p_phone'], '+91 98765 43210');
      expect(jsonDecode(server.to('/otp').last.body), containsPair('phone', '+919876543210'));
      expect(jsonDecode(server.to('/otp').last.body)['create_user'], isTrue);
      expect(jsonDecode(server.to('/verify').last.body), allOf(containsPair('phone', '+919876543210'), containsPair('token', '482913')));
      expect(server.to('/token'), isEmpty, reason: 'no password sign-in');
      await Future<void>.delayed(Duration.zero);
      expect(server.to('/rpc/finish_phone_sign_in'), hasLength(1), reason: 'an old website password ends');
    });

    test('an account without a name is asked for one, and it is saved', () async {
      final s = await signIn();
      expect(s.needsName, isFalse);
      server.on['/profiles'] = (_) => server.json({'full_name': 'New User', 'role': 'customer', 'is_active': true, 'phone': '9876543210'});
      await s.api.loadAccount();
      expect(s.needsName, isTrue);
      server.on.remove('/profiles');
      await s.saveProfile(name: 'Asha Rao');
      expect(jsonDecode(server.to('/profiles').where((r) => r.method == 'PATCH').last.body), {'full_name': 'Asha Rao'});
      expect(s.needsName, isFalse);
    });

    test('refusals of the database are explained', () async {
      final s = await signIn();
      for (final (code, words) in [('BAD_NAME', 'letters only'), ('BAD_EMAIL', 'valid email'), ('PHONE_LOCKED', 'cannot be changed')]) {
        server.on['/profiles'] = (_) => server.json({'code': 'P0001', 'message': code}, 400);
        await expectLater(s.saveProfile(name: 'X'), throwsA(isA<ApiException>().having((e) => e.message, 'message', contains(words)).having((e) => e.code, 'code', code)));
      }
    });

    test('loads the customer, addresses and default address', () async {
      final s = await signIn();
      expect(s.userName, 'Priya Menon');
      expect(s.hasPhone, isTrue);
      expect(s.deliveryAddress!.full, 'Flat 2, Indiranagar, Bengaluru, 560038');
    });

    test('the demo code gets no special treatment in live mode', () async {
      final s = await signIn();
      server.on['/verify'] = (_) => server.json({'code': 403, 'error_code': 'otp_expired', 'msg': 'Token has expired or is invalid'}, 403);
      await expectLater(s.api.verifyOtp('9876543210', demoOtp), fails(ApiFailure.rejected));
      expect(jsonDecode(server.to('/verify').last.body)['token'], demoOtp);
    });

    test('blocked and partner accounts are refused', () async {
      final s = await signIn();
      for (final p in [{'full_name': 'X', 'role': 'customer', 'is_active': false}, {'full_name': 'X', 'role': 'vendor', 'is_active': true}]) {
        await s.api.verifyOtp('9876543210', '482913');
        server.on['/profiles'] = (_) => server.json(p);
        await expectLater(s.api.loadAccount(), fails(ApiFailure.rejected, 'ACCOUNT_BLOCKED'));
      }
    });
  });

  group('Kitchens', () {
    test('only those that reach the address, with their real details', () async {
      final s = await signIn();
      final k = (await s.api.nearbyKitchens()).single;
      expect(k.name, "Asha's Kitchen");
      expect(k.vendorName, 'Asha Rao');
      expect(k.distanceKm, closeTo(.6, .1));
      expect(k.slots, {MealSlot.lunch, MealSlot.dinner});
      expect(k.timings[MealSlot.lunch], '12:00 PM – 2:30 PM');
      expect(k.meals.single.name, 'Office Special', reason: 'only the meal that an order would use');
      expect(k.offer, '20% OFF MEAL PRICES');
      expect(k.images.first.url, 'https://x.test/b.jpg');
      expect(k.available, isTrue);
    });

    test('breakfast is never offered, whatever the kitchen has saved', () {
      Kitchen of(Object? active, List<Map<String, dynamic>> hours) => LiveApi.kitchenFrom({...vendor(vid, 'K'), 'active_slots': active}, 1, const [], hours, const []);
      Map<String, dynamic> hour(String slot) => {'slot_name': slot, 'start_time': '08:00:00', 'end_time': '09:00:00', 'active': true};
      expect(of(null, const []).slots, {MealSlot.lunch, MealSlot.dinner});
      expect(of(['breakfast', 'morning'], const []).slots, {MealSlot.lunch});
      final both = of(null, [hour('Breakfast'), hour('Dinner')]);
      expect(both.slots, {MealSlot.dinner});
      expect(both.timings.keys, [MealSlot.dinner]);
      final only = of(null, [hour('Breakfast')]);
      expect(only.slots, isEmpty);
      expect(only.available, isFalse, reason: 'a breakfast-only kitchen takes no orders');
      // Old records keep their name.
      final old = LiveApi.orderFrom({'id': 'o', 'amount': 90, 'status': 'COMPLETED', 'created_at': '2026-01-01T00:00:00Z', 'slot': 'breakfast'}, const [], today);
      expect(old.slotsLabel, 'Breakfast');
    });

    test('never asks for private vendor columns, and only for active kitchens', () async {
      final s = await signIn();
      await s.api.nearbyKitchens();
      final q = server.to('/vendor_locations').single.url;
      final select = q.queryParameters['select']!;
      expect(select, isNot(matches(r'\*|password|payout')));
      expect(q.queryParameters['vendor.is_active'], 'eq.true');
      expect(q.queryParameters['active'], 'eq.true');
    });

    test('a second look within a minute does not load again; a new address does', () async {
      final s = await signIn();
      await s.api.nearbyKitchens();
      await s.api.nearbyKitchens(filter: const KitchenFilter(sort: 'Highest Rated'));
      expect(server.to('/vendor_locations'), hasLength(1));
      s.pickLocation(s.deliveryAddress!.copyWith(id: 'a2', lat: 12.96));
      await s.api.nearbyKitchens();
      expect(server.to('/vendor_locations'), hasLength(2));
    });

    test('a column this database does not have is left out', () async {
      final s = await signIn();
      server.on['/vendor_locations'] = (r) => r.url.queryParameters['select']!.contains('business_name') ? server.error('column vendors_1.business_name does not exist', code: '42703') : server.json(<Object>[]);
      expect(await s.api.nearbyKitchens(), isEmpty);
      expect(server.to('/vendor_locations'), hasLength(2));
    });

    test('meals, plans and admin rules come from the database', () async {
      final s = await signIn();
      await choose(s);
      expect(s.journey.category!.available, isTrue);
      expect(s.journey.plan!.title, 'Weekly Two Time');
      expect(s.journey.plan!.price, 1109);
      final r = await s.api.bookingRules();
      expect((r.morningCutoff, r.maxHoldDays, r.codEnabled, r.paused), (630, 3, false, false));
    });
  });

  group('Ordering', () {
    test('sends exactly what was chosen, once, under the saved id', () async {
      final s = await signIn();
      await choose(s);
      final placed = await s.placeJourney();
      final body = jsonDecode(server.to('/customer_place_order').single.body) as Map<String, dynamic>;
      expect(body, {
        'p_request_id': placed.id, 'p_vendor_id': vid, 'p_plan_id': 'p2', 'p_meal_type': 'OFFICE', 'p_slots': ['lunch', 'dinner'], //
        'p_start_date': day(1), 'p_address_id': 'a1', 'p_plan_price': 1109,
        'p_expected_total': 1109, 'p_coupon': null, 'p_use_wallet': false, 'p_pay_by': 'cod',
      });
      expect(placed.total, 1109);
      expect(server.log.where((r) => r.method == 'POST' && r.url.path.endsWith('/orders')), isEmpty, reason: 'orders are only made by the function');
    });

    test('the cut-off, delivery days and holidays of the kitchen are its own', () async {
      final s = await signIn();
      server.on['/customer_booking_rules'] = (_) => server.json({
            'now': '${day(0)}T09:00:00',
            'slots': [{'slot': 'lunch', 'cutoff': '09:00', 'days': [1, 2, 3, 4, 5, 6, 7], 'next': day(1)}, {'slot': 'dinner', 'cutoff': '09:01', 'days': [today.weekday], 'next': day(0)}],
            'closed': [{'start_date': day(2), 'end_date': day(2), 'slots': ['lunch']}],
          });
      final r = await s.loadKitchenRules((await s.api.nearbyKitchens()).single);
      DateTime at(int n) => DateTime(today.year, today.month, today.day + n);
      expect(r.check(MealSlot.lunch, at(0), r.now), DayState.cutoff, reason: 'exactly at the cut-off is too late');
      expect(r.check(MealSlot.lunch, at(1), r.now), DayState.open);
      expect(r.check(MealSlot.lunch, at(2), r.now), DayState.closed);
      expect(r.check(MealSlot.dinner, at(1), r.now), DayState.weekday);
      expect(r.check(MealSlot.dinner, at(7), r.now), DayState.open);
    });

    test('every refusal has plain words and clears the id', () async {
      for (final code in LiveApi.refusals.keys) {
        final s = await signIn();
        await choose(s);
        server.on['/customer_place_order'] = (_) => server.error(code);
        await expectLater(s.placeJourney(), fails(ApiFailure.rejected, code));
        expect(s.journey.requestId, isNull);
      }
    });

    test('lost connection and server faults keep the id for a safe retry', () async {
      final s = await signIn();
      await choose(s);
      server.on['/customer_place_order'] = (r) => throw http.ClientException('Connection reset', r.url);
      await expectLater(s.placeJourney(), fails(ApiFailure.offline));
      final id = s.journey.requestId;
      expect(id, isNotNull);
      server.on['/customer_place_order'] = (_) => server.error('boom', code: 'XX000', status: 500);
      await expectLater(s.placeJourney(), fails(ApiFailure.server));
      server.on.clear();
      expect((await s.placeJourney()).id, id);
    });
  });

  group('UPI', () {
    test('is offered only when the server says so, and never for two kitchens', () async {
      final s = await signIn();
      final k = (await s.api.nearbyKitchens()).single;
      expect((await s.loadKitchenRules(k)).ways(twoKitchens: false), isEmpty, reason: 'cash is off and this kitchen takes no UPI');
      const both = BookingRules(kitchen: KitchenRules(upi: true));
      expect(both.ways(twoKitchens: false), [PayBy.cash, PayBy.upi]);
      expect(both.ways(twoKitchens: true), [PayBy.cash]);
    });

    test('the order says how it is paid, and the choice does not stay for the next one', () async {
      final s = await signIn();
      await choose(s);
      s.payBy(PayBy.upi);
      await s.placeJourney();
      expect((jsonDecode(server.to('/customer_place_order').single.body) as Map)['p_pay_by'], 'upi');
      expect(s.journey.payBy, PayBy.cash);
    });

    test('the payment is what the server says; the link carries the exact amount', () async {
      final s = await signIn();
      server.on['/customer_payment'] = (_) => server.json({'state': 'refused', 'amount': 1109, 'upi_id': 'asha@okaxis', 'payee': "Asha's Kitchen", 'note': 'TIFBOX ABCDEF12', 'until': '2026-12-29T03:30:00+00:00', 'reference': '123456789012', 'reason': 'Not in our account', 'cash': true});
      final p = (await s.api.upiPayment('o1'))!;
      expect((p.state, p.amount, p.until, p.reason, p.canSend, p.cash), (UpiState.refused, 1109, DateTime(2026, 12, 29, 9), 'Not in our account', true, true));
      expect('${p.link}', "upi://pay?pa=asha@okaxis&pn=Asha's%20Kitchen&am=1109.00&cu=INR&tn=TIFBOX%20ABCDEF12");
      server.on['/customer_payment'] = (_) => server.json(null);
      expect(await s.api.upiPayment('o1'), isNull, reason: 'a cash order');
    });

    test('the screenshot goes into the private folder of this customer and order, then the number', () async {
      final s = await signIn();
      server.on['.jpg'] = (_) => server.json({'Key': 'x', 'Id': 'x'});
      await s.sendUpi('o1', '123456789012', Uint8List.fromList([0xFF, 0xD8, 1, 2, 3]), 'image/jpeg');
      final file = server.log.singleWhere((r) => r.url.path.contains('/storage/')).url.path;
      expect(file, contains('/payment-proofs/$uid/o1/'));
      final body = jsonDecode(server.to('/customer_submit_payment').single.body) as Map<String, dynamic>;
      expect((body['p_order_id'], body['p_reference']), ('o1', '123456789012'));
      expect(file, endsWith(body['p_proof_path'] as String));
    });

    test('without the screenshot nothing is sent', () async {
      final s = await signIn();
      server.on['.png'] = (_) => server.json({'statusCode': '403', 'error': 'Unauthorized', 'message': 'no'}, 403);
      await expectLater(s.sendUpi('o1', '123456789012', Uint8List.fromList([0x89, 0x50, 1, 2, 3]), 'image/png'), fails(ApiFailure.rejected, 'PROOF_MISSING'));
      expect(server.to('/customer_submit_payment'), isEmpty);
    });
  });

  group('Savings', () {
    test('a code and wallet credit lower the cash total the server is asked to confirm', () async {
      final s = await signIn();
      await choose(s);
      server.on['/customer_check_coupon'] = (_) => server.json([{'code': 'SAVE100', 'discount': 100}]);
      await s.applyCoupon(' save100 ');
      s.useWallet(true);
      expect((s.journey.payable, s.walletUsed, s.cashDue), (1009, 200, 809));
      server.on['/customer_place_order'] = (r) => server.json({'order_id': jsonDecode(r.body)['p_request_id'], 'total': 809, 'already_placed': false});
      final placed = await s.placeJourney();
      final body = jsonDecode(server.to('/customer_place_order').single.body) as Map<String, dynamic>;
      expect([body['p_plan_price'], body['p_expected_total'], body['p_coupon'], body['p_use_wallet']], [1109, 809, 'SAVE100', true]);
      expect(placed.total, 809);
      expect(s.journey.useWallet, isFalse);
    });

    test('a refused code changes nothing, and another plan drops the code', () async {
      final s = await signIn();
      await choose(s);
      server.on['/customer_check_coupon'] = (_) => server.error('COUPON_EXPIRED');
      await expectLater(s.applyCoupon('OLD'), fails(ApiFailure.rejected, 'COUPON_EXPIRED'));
      expect(s.cashDue, 1109);
      server.on['/customer_check_coupon'] = (_) => server.json([{'code': 'SAVE100', 'discount': 100}]);
      await s.applyCoupon('SAVE100');
      s.pickPlan((await s.api.planQuotes(s.journey.kitchen!, ThaliType.office)).first);
      expect((s.journey.coupon, s.cashDue), (null, 90));
    });
  });

  group('Alerts and support', () {
    Map<String, Object?> row(String id, String kind, {String? read, String? order}) => {'id': id, 'kind': kind, 'title': 'T', 'body': 'B', 'order_id': order, 'read_at': read, 'created_at': DateTime.now().toUtc().toIso8601String()};

    test('come from the database, only for this customer, and are marked read there', () async {
      final s = await signIn();
      server.on['/notifications'] = (r) => server.json(r.method == 'GET' ? [row('n1', 'delivery', order: 'o1'), row('n2', 'offer'), row('n3', 'payment', read: '2026-01-01T00:00:00Z')] : <Object>[]);
      await s.api.notifications();
      expect(server.to('/notifications').last.url.queryParameters['user_id'], 'eq.$uid');
      expect(s.alerts.map((n) => n.kind), [NotifKind.order, NotifKind.offer, NotifKind.payment]);
      expect(s.unreadCount, 2);
      s.setOfferAlerts(false);
      expect(s.unreadCount, 1);
      s.markAllRead();
      await Future<void>.delayed(Duration.zero);
      await pumpEventQueue();
      expect(s.unreadCount, 0);
      final sent = server.to('/notifications').where((r) => r.method == 'PATCH').single;
      expect(sent.url.queryParameters['id'], contains('n1'));
      expect((jsonDecode(sent.body) as Map).keys, ['read_at']);
    });

    test('a support message carries the topic and says it is from the app', () async {
      final s = await signIn();
      server.on['/submit_support_ticket'] = (_) => server.json('AB12CD34');
      expect(await s.api.contactSupport(topic: 'refund', message: 'Please check my refund'), 'AB12CD34');
      final body = jsonDecode(server.to('/submit_support_ticket').single.body) as Map<String, dynamic>;
      expect((body['p_topic'], body['p_source'], body['p_name']), ('refund', 'app', 'Priya Menon'));
    });

    test('written reviews come from kitchen_reviews', () async {
      final s = await signIn();
      server.on['/kitchen_reviews'] = (_) => server.json([{'reviewer': 'Asha', 'rating': 4, 'feedback': 'Fresh rotis', 'created_at': '2026-12-01T00:00:00Z'}]);
      final r = (await s.api.reviewsFor(vid)).single;
      expect((r.name, r.rating, r.text, r.ago), ('Asha', 4.0, 'Fresh rotis', 'Dec 1'));
    });

  });

  group('Orders and plans', () {
    Future<AppState> withOrder({String pay = 'PENDING', List<String> status = const ['delivered', 'scheduled', 'HELD', 'scheduled']}) async {
      final s = await signIn();
      server.on['/orders'] = (_) => server.json([
            {'id': 'abcdef12-0000-4000-8000-000000000000', 'amount': 1109, 'status': 'PENDING', 'payment_status': pay, 'created_at': '${day(-1)}T08:00:00Z', 'slot': 'both', 'start_date': day(-1), 'meal_type': 'OFFICE', 'customer_address': 'Flat 2, Indiranagar', 'plan': {'name': 'Weekly Two Time', 'type': 'weekly', 'meals_count': 14}, 'vendor': vendor(vid, "Asha's Kitchen")},
          ]);
      server.on['/subscriptions'] = (_) => server.json([
            {'id': sid, 'order_id': 'abcdef12-0000-4000-8000-000000000000', 'status': 'active', 'start_date': day(-1), 'expiry_date': '${day(5)}T18:29:00Z', 'total_meals': 14},
          ]);
      server.on['/meals_ledger'] = (_) => server.json([
            for (final (i, st) in status.indexed) {'id': 'm$i', 'order_id': 'abcdef12-0000-4000-8000-000000000000', 'subscription_id': sid, 'delivery_date': day(i - 1), 'slot': 'morning', 'status': st},
          ]);
      await s.api.orders();
      return s;
    }

    test('an order shows its reference, plan, address and that cash is due', () async {
      final o = (await withOrder()).orders.single;
      expect(o.ref, 'ABCDEF12');
      expect(o.planTitle, 'Weekly Two Time');
      expect(o.slotsLabel, 'Lunch & Dinner');
      expect(o.pay, PayState.due);
      expect(o.state, OrderState.live);
      expect(o.address.full, 'Flat 2, Indiranagar');
    });

    test('lunch and dinner kept apart: each with its own kitchen and address', () async {
      final s = await signIn();
      Map<String, dynamic> order(Object? second) => {
            'id': 'o1', 'amount': 1109, 'status': 'PENDING', 'payment_status': 'PENDING', 'created_at': '${day(-1)}T08:00:00Z', 'slot': 'both', 'start_date': day(1), 'meal_type': 'OFFICE', 'customer_address': null, //
            'plan': {'name': 'Weekly Two Time', 'type': 'weekly', 'meals_count': 14}, 'vendor': vendor(vid, "Asha's Kitchen"),
            'deliveries': [
              {'slot': 'dinner', 'address_id': 'gone', 'address_text': '9 Lake Road', 'accepted_at': null, 'vendor': second},
              {'slot': 'lunch', 'address_id': 'a1', 'address_text': 'Flat 2', 'accepted_at': '${day(-1)}T09:00:00Z', 'vendor': vendor(vid, "Asha's Kitchen")},
            ],
          };
      server.on['/meals_ledger'] = (_) => server.json([
            for (final slot in ['lunch', 'dinner']) {'id': 'm$slot', 'order_id': 'o1', 'delivery_date': day(1), 'slot': slot, 'status': 'scheduled'},
          ]);
      server.on['/orders'] = (_) => server.json([order(vendor(farVid, 'Lake Kitchen'))]);
      await s.api.orders();
      var o = s.orders.single;
      expect({for (final d in o.deliveries) d.slot: (d.kitchenName, d.address.line)}, {MealSlot.lunch: ("Asha's Kitchen", 'Flat 2'), MealSlot.dinner: ('Lake Kitchen', '9 Lake Road')});
      expect((o.twoAddresses, o.kitchenNames), (true, "Asha's Kitchen & Lake Kitchen"));

      server.on['/orders'] = (_) => server.json([order(null)]);
      await s.api.orders();
      o = s.orders.single;
      expect(o.deliveryOf(MealSlot.dinner)!.kitchen, isNull);
      expect(o.tracking.map((t) => t.eta), contains('We are finding a kitchen for you'));
    });

    test('paid and part-paid follow the recorded cash', () async {
      expect((await withOrder(pay: 'PAID')).orders.single.pay, PayState.paid);
      expect((await withOrder(pay: 'PARTIAL')).orders.single.pay, PayState.partial);
    });

    test('a UPI order waits for the payment, then for the kitchen, then is paid', () async {
      Order of(String pay, List<String> sent) => LiveApi.orderFrom({'id': 'o1', 'amount': 90, 'status': 'PENDING', 'payment_status': pay, 'payment_method': 'upi', 'payments': [for (final x in sent) {'status': x}], 'created_at': '${day(0)}T08:00:00Z', 'slot': 'morning', 'start_date': day(1), 'meal_type': 'OFFICE', 'vendor': vendor(vid, 'A')}, [{'id': 'm', 'delivery_date': day(1), 'slot': 'morning', 'status': 'scheduled'}], today);
      final (a, b, c, d) = (of('PENDING', []), of('PENDING', ['submitted']), of('PENDING', ['failed']), of('PAID', ['failed', 'captured']));
      expect([a.pay, b.pay, c.pay, d.pay], [PayState.due, PayState.checking, PayState.due, PayState.paid]);
      expect([a.waitsForUpi, b.waitsForUpi, c.waitsForUpi, d.waitsForUpi], [true, false, true, false]);
      expect([a.tracking.single.eta, b.tracking.single.eta, d.tracking.single.eta], ['Waiting for your payment', 'The kitchen is checking your payment', 'Waiting for kitchen to accept']);
    });

    test('a plan counts delivered meals and lists what is coming', () async {
      final p = (await withOrder()).subscriptions.single;
      expect((p.used, p.total, p.status), (1, 14, SubStatus.active));
      expect(p.upcoming!.map((d) => d.held), [false, true, false]);
      expect(p.hasHold, isTrue);
    });

    test('every kitchen and rider status maps to a stage', () {
      expect({for (final x in ['scheduled', 'PREPARING', 'READY_TO_DELIVER', 'PICKED_UP', 'DELIVERED', 'completed', 'BOX_RETURNED']) x: LiveApi.stageOf(x)}, {
        'scheduled': OrderStage.placed, 'PREPARING': OrderStage.preparing, 'READY_TO_DELIVER': OrderStage.ready, 'PICKED_UP': OrderStage.pickedUp, //
        'DELIVERED': OrderStage.delivered, 'completed': OrderStage.delivered, 'BOX_RETURNED': OrderStage.returned,
      });
    });

    test('a hold refused after the cutoff says so', () async {
      final s = await withOrder();
      server.on['/bulk_toggle_meal_hold_idempotent'] = (_) => server.json({'success': false, 'error': 'CUTOFF_PASSED'});
      await expectLater(s.api.holdPlan(s.subscriptions.single, DateTime(today.year, today.month, today.day + 1), DateTime(today.year, today.month, today.day + 6), {MealSlot.lunch}), fails(ApiFailure.rejected, 'CUTOFF_PASSED'));
    });

    test('hold touches only meals that exist and can be held', () async {
      final s = await withOrder();
      await s.api.holdPlan(s.subscriptions.single, DateTime(today.year, today.month, today.day + 1), DateTime(today.year, today.month, today.day + 6), {MealSlot.lunch});
      final sent = server.to('/bulk_toggle_meal_hold_idempotent').map((r) => jsonDecode(r.body) as Map<String, dynamic>).toList();
      expect(sent.map((b) => b['p_delivery_date']), [day(2)], reason: 'day 1 is held already, later days have no meal');
      expect(sent.single['p_slots'], ['morning']);
      expect(sent.single['p_action_type'], 'HOLD');
    });
  });

  group('Failures', () {
    test('timeout, offline and expired session each have their own kind', () async {
      final s = await signIn();
      server.on['/system_settings'] = (r) => throw http.ClientException('no route', r.url);
      await expectLater(s.api.bookingRules(), fails(ApiFailure.offline));
      server.on['/system_settings'] = (_) => server.error('JWT expired', code: 'PGRST301', status: 401);
      await expectLater(s.api.bookingRules(), fails(ApiFailure.rejected, 'NOT_SIGNED_IN'));
      server.on['/system_settings'] = (_) => throw TimeoutException('slow');
      await expectLater(s.api.bookingRules(), fails(ApiFailure.timeout));
    });

    test('an address used by an order cannot be deleted, and says why', () async {
      final s = await signIn();
      server.on['/addresses'] = (r) => server.error('violates foreign key', code: '23503', status: 409);
      await expectLater(s.deleteAddress('a1'), fails(ApiFailure.rejected, 'ADDRESS_IN_USE'));
      expect(s.addresses, isNotEmpty);
    });
  });
}
