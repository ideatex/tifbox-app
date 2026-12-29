// Paying the kitchen by UPI, through the real queries of the customer and
// kitchen apps, against a LOCAL database with
// freshly loaded sample data. Never point this at the live project.
// Start it as described in people_live_test.dart.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tifbox/data/app_state.dart';
import 'package:tifbox/data/live_api.dart';
import 'package:tifbox/data/models.dart';
import 'package:tifbox/kitchen/kitchen_live.dart';
import 'package:tifbox/kitchen/kitchen_state.dart';

const _pw = 'Tifbox-dev-1', _api = 'http://127.0.0.1:54321';
const k1 = 'b0000000-0000-4000-8000-000000000001';

/// A real one-pixel picture.
final Uint8List png = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');
SupabaseClient client() => SupabaseClient(_api, 'anon', authOptions: const AuthClientOptions(autoRefreshToken: false, authFlowType: AuthFlowType.implicit));
Matcher refused(Object code) => throwsA(isA<ApiException>().having((e) => e.code, 'code', code));

String sql(String q) {
  final r = Process.runSync(Platform.environment['PSQL'] ?? 'C:/Program Files/PostgreSQL/17/bin/psql.exe', ['-h', '127.0.0.1', '-p', '55432', '-U', 'postgres', '-d', 'tdev', '-qAt', '-v', 'ON_ERROR_STOP=1', '-c', q]);
  if (r.exitCode != 0) throw StateError('${r.stderr}');
  return '${r.stdout}'.trim();
}

Future<AppState> customer(String phone) async {
  final s = AppState(api: (s) => LiveApi(s, client: client()));
  sql("delete from dev.codes where phone = '91$phone'");
  await s.sendCode(phone);
  final r = await (await HttpClient().getUrl(Uri.parse('$_api/dev/code?phone=91$phone'))).close();
  await s.verifyCode(phone, (jsonDecode(await utf8.decodeStream(r)) as Map)['code'] as String);
  await s.signedIn();
  return s;
}

Future<KitchenState> kitchen(int n) async {
  final k = KitchenState(LiveKitchenApi(client: client()));
  await k.api.signIn('kitchen$n@dev.local', _pw);
  await k.signedIn();
  return k;
}

void main() {
  late AppState me;
  late KitchenState south, other;
  late Address home;
  late String order;
  final today = KitchenState.today;
  DateTime day(int n) => DateTime(today.year, today.month, today.day + n);

  Future<String> placeByUpi() async {
    me
      ..pickLocation(home)
      ..pickRadius(10);
    final k = (await me.loadKitchens()).firstWhere((k) => k.id == k1);
    me.pickKitchen(k);
    me.pickCategory((await me.loadMeals(k)).firstWhere((c) => c.available));
    me.pickPlan((await me.loadPlans(k, me.journey.category!.type)).firstWhere((p) => p.kind == PlanKind.weekly && p.mealsPerDay == 1));
    me.pickSlot(MealSlot.lunch);
    me.pickStart(day(2));
    expect((await me.loadKitchenRules(k)).ways(twoKitchens: false), contains(PayBy.upi));
    me.payBy(PayBy.upi);
    final id = (await me.placeJourney()).id;
    await me.refreshAccount();
    return id;
  }

  Future<KitchenOrder> atKitchen() async {
    await south.refresh();
    return south.data.orders.firstWhere((o) => o.id == order);
  }

  setUpAll(() async {
    (south, other) = (await kitchen(1), await kitchen(2));
    me = await customer('9800000116');
    home = await me.saveAddress(const Address(id: '', label: 'Home', line: '1 South Street', city: 'Jaipur', pincode: '302017', lat: 26.857, lng: 75.809));
  });

  test('the order waits for the payment, to the ID of the kitchen', () async {
    order = await placeByUpi();
    expect(me.orders.firstWhere((o) => o.id == order).waitsForUpi, isTrue);
    final p = (await me.api.upiPayment(order))!;
    expect((p.state, p.upiId, p.payee), (UpiState.waiting, 'annapurna@okaxis', 'Annapurna Rasoi'));
    expect('${p.link}', allOf(startsWith('upi://pay?pa=annapurna@okaxis'), contains('am=${p.amount.toStringAsFixed(2)}')));
    final o = await atKitchen();
    expect(o.canAccept, isFalse);
    await expectLater(south.api.accept(o), refused('NOT_PAID_YET'), reason: 'the database refuses it too');
  });

  test('the kitchen sees the number and the screenshot, nobody else does', () async {
    await me.sendUpi(order, '512345678901', png, 'image/png');
    expect((await me.api.upiPayment(order))!.state, UpiState.checking);
    final p = (await atKitchen()).payment!;
    expect((p.reference, p.paid), ('512345678901', false));
    expect(await south.api.paymentProof(p.proof!), png);
    await other.refresh();
    expect(other.data.orders.map((o) => o.id), isNot(contains(order)));
    await expectLater(other.api.paymentProof(p.proof!), throwsA(anything));
    await expectLater(other.api.reviewPayment(p.id!, received: true), throwsA(anything));
    expect(sql("select payment_status from orders where id = '$order'"), isNot('PAID'));
  });

  test('a payment that is not found can be sent again, then the order goes on', () async {
    await south.api.reviewPayment((await atKitchen()).payment!.id!, received: false, reason: 'Nothing came in');
    final no = (await me.api.upiPayment(order))!;
    expect((no.state, no.reason, no.canSend), (UpiState.refused, 'Nothing came in', true));
    await me.sendUpi(order, '512345678902', png, 'image/png');
    await south.api.reviewPayment((await atKitchen()).payment!.id!, received: true);
    final o = await atKitchen();
    expect(o.canAccept, isTrue);
    await south.api.accept(o);
    await me.refreshAccount();
    expect((await me.api.upiPayment(order))!.state, UpiState.paid);
    expect(sql("select status || ' ' || payment_status from orders where id = '$order'"), 'ACCEPTED PAID');
  });

  test('the same UPI number cannot pay for two orders', () async {
    final second = await placeByUpi();
    await expectLater(me.api.sendUpi(second, '512345678902', png, 'image/png'), throwsA(isA<ApiException>().having((e) => e.kind, 'kind', ApiFailure.rejected)));
    await me.payCashInstead(second);
    expect(sql("select payment_method || ' ' || payment_status from orders where id = '$second'").toLowerCase(), startsWith('cod'));
    await south.refresh();
    expect(south.data.orders.firstWhere((o) => o.id == second).canAccept, isTrue, reason: 'cash is paid at the door');
  });

  test('the kitchen changes its UPI ID, and without one UPI is not offered', () async {
    await south.api.saveUpi('new.rasoi@ybl', 'Annapurna');
    expect((await south.api.upi()).id, 'new.rasoi@ybl');
    await south.api.saveUpi(null, null);
    expect((await me.loadKitchenRules((await me.loadKitchens()).firstWhere((k) => k.id == k1))).ways(twoKitchens: false), isNot(contains(PayBy.upi)));
    await south.api.saveUpi('annapurna@okaxis', 'Annapurna Rasoi');
  });
}
