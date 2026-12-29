import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/errors.dart';
import '../data/journey.dart';
import '../data/live_api.dart';
import '../data/models.dart';
import '../staff/staff_meal.dart';
import '../staff/staff_state.dart';
import 'kitchen_state.dart';

/// The kitchen app on Supabase. Uses the same tables and functions as the
/// kitchen pages of the website, so everything shows in the admin panel.
class LiveKitchenApi extends LiveStaffApi<KitchenData> implements KitchenApi {
  LiveKitchenApi({super.client}) : super(role: 'vendor', wrongRole: 'This app is for TIFBOX kitchens. Please sign in with your kitchen account.');

  KitchenProfile? _kitchen;
  String get _id => _kitchen!.id;
  static const _bucket = 'meal-images';
  static const _newStatuses = {'pending', 'placed', 'new order'};

  /// Never `*`: kitchens may not read every column of this table.
  Future<KitchenProfile> _loadKitchen() async {
    await me('id');
    final v = await db.from('vendors').select('id,profile_id,name,kitchen_name,contact_name,phone,description,cuisine,area,is_active,is_approved').eq('profile_id', uid).isFilter('deleted_at', null).order('created_at').limit(1).maybeSingle();
    if (v == null) throw const ApiException('Your account is not linked to a kitchen yet. Please message TIFBOX.', kind: ApiFailure.rejected, code: 'ACCOUNT_BLOCKED');
    return _kitchen = KitchenProfile(
      id: v['id'] as String, profileId: uid, name: text(v['kitchen_name']) ?? text(v['name']) ?? 'My kitchen', contact: text(v['contact_name']), phone: text(v['phone']), about: text(v['description']), //
      cuisine: text(v['cuisine']), area: text(v['area']), active: v['is_active'] != false, approved: v['is_approved'] != false,
    );
  }

  @override
  Future<KitchenData> load() => run(() async {
        final k = await _loadKitchen();
        final t = KitchenState.today;
        DateTime day(int n) => DateTime(t.year, t.month, t.day + n);
        final res = await Future.wait([
          LiveStaffApi.all((a, b) => db.from('meals_ledger').select(StaffMeal.columns).eq('vendor_id', k.id).gte('delivery_date', isoDate(day(-1))).lte('delivery_date', isoDate(day(6))).order('delivery_date').order('id').range(a, b)),
          LiveStaffApi.all((a, b) => db
              .from('order_shares')
              .select('id,created_at,status,quantity,meal_type,vendor_price,customer_address,amount,payment_method,payment_status,payments(id,amount,status,reference,proof_path,created_at),customer:people!user_id(full_name,phone),plan:plans!plan_id(name),meals:meals_ledger!order_id(id,delivery_date,slot,status),deliveries:order_deliveries(slot)')
              .eq('vendor_id', k.id)
              .isFilter('accepted_at', null)
              // Longer ago than that and nothing of it can still be cooked.
              .gte('created_at', indiaMidnight(day(-60)))
              .order('created_at')
              .order('id')
              .range(a, b)),
          db.from('people').select('id,full_name,phone,is_on_duty,is_active,status,vendor_mapping,delivery_details,created_by_id').eq('role', 'delivery').order('full_name'),
          db.from('tiffin_handovers').select('id,vendor_id,delivery_partner_id,date,slot,received_count,returned_count,status,rider:people!delivery_partner_id(full_name)').inFilter('vendor_id', [uid, k.id]).gte('date', isoDate(day(-14))).order('date', ascending: false),
          db.rpc<List<dynamic>>('kitchen_hold_list').then((l) => l.cast<Map<String, dynamic>>()),
          // Orders with two addresses: this kitchen's part of them, and nothing else.
          LiveStaffApi.all((a, b) => db
              .from('delivery_shares')
              .select('order_id,slot,address_text,vendor_price,order:orders!order_id(id,created_at,status,quantity,meal_type,customer:people!user_id(full_name,phone),plan:plans!plan_id(name),meals:meals_ledger!order_id(id,delivery_date,slot,status,vendor_id))')
              .eq('vendor_id', k.id)
              .isFilter('accepted_at', null)
              .gte('created_at', indiaMidnight(day(-60)))
              .order('order_id')
              .order('slot', ascending: false)
              .range(a, b)),
        ]);
        bool on(Map<String, dynamic> r) => r['is_active'] != false && const {null, 'active'}.contains(r['status']);
        final all = [for (final r in res[2]) (on(r), _rider(r, k.id))];
        return KitchenData(
          kitchen: k,
          meals: res[0].map(StaffMeal.fromRow).toList()..sort((a, b) => a.date != b.date ? a.date.compareTo(b.date) : a.slot != b.slot ? a.slot.index.compareTo(b.slot.index) : a.customer.compareTo(b.customer)),
          orders: [...res[1].where((o) => (o['deliveries'] as List).isEmpty).map(_order).nonNulls, ..._parts(res[5], k.id)]..sort((a, b) => a.placed.compareTo(b.placed)),
          offRiders: [for (final (on, r) in all) if (!on && r.ours) r],
          holds: res[4].map(_hold).toList(),
          riders: [for (final (on, r) in all) if (on && (r.ours || r.shared)) r]..sort((a, b) => a.ours != b.ours ? (a.ours ? -1 : 1) : a.onDuty != b.onDuty ? (a.onDuty ? -1 : 1) : a.name.compareTo(b.name)),
          handovers: res[3].map(Handover.fromRow).toList(),
        );
      });

  Rider _rider(Map<String, dynamic> r, String kitchen) {
    final to = r['vendor_mapping'] is List ? r['vendor_mapping'] as List : const <Object>[], more = r['delivery_details'] is Map ? r['delivery_details'] as Map : const <String, Object>{};
    return Rider(
      id: r['id'] as String, name: text(r['full_name']) ?? 'Rider', phone: text(r['phone']), onDuty: r['is_on_duty'] == true, active: const {null, 'active'}.contains(r['status']), //
      ours: to.contains(kitchen), shared: to.isEmpty, mine: r['created_by_id'] == uid && to.length == 1 && to.first == kitchen, vehicle: text(more['vehicle_type']), licence: text(more['license_number']),
    );
  }

  static DateTime? _date(Object? v) => v == null ? null : DateTime.parse('$v');
  static Set<MealSlot> _slots(Object? v) => {for (final s in v as List? ?? const []) ?LiveApi.slotFrom('$s')};
  static HoldResult _result(Map<String, dynamic> r) => (meals: number(r['meals'])!.round(), customers: number(r['customers'])!.round());

  static KitchenHold _hold(Map<String, dynamic> h) => KitchenHold(
        id: h['id'] as String, from: _date(h['start_date'])!, until: _date(h['end_date'])!, planned: _date(h['planned_end'])!, slots: _slots(h['slots']), everyone: h['for_everyone'] == true, reason: text(h['reason']) ?? '', //
        placed: india(h['created_at'])!, by: text(h['created_by']), resumedAt: india(h['resumed_at']), resumedBy: text(h['resumed_by']), meals: number(h['meals'])!.round(), customers: (h['customers'] as List).cast<String>(),
      );

  @override
  Future<List<KitchenCustomer>> customers() => run(() async {
        final rows = await db.rpc<List<dynamic>>('kitchen_customers');
        return [
          for (final c in rows.cast<Map<String, dynamic>>())
            KitchenCustomer(
              id: c['id'] as String, name: text(c['name']) ?? 'Customer', phone: text(c['phone']), area: text(c['area']), added: c['added'] == true, signedIn: c['signed_in'] == true, //
              plans: [
                for (final p in (c['plans'] as List).cast<Map<String, dynamic>>())
                  CustomerPlan(
                    id: p['id'] as String, title: text(p['plan']) ?? 'Plan', meal: ThaliType.fromCode(p['meal'] as String?)?.label ?? 'Tiffin', total: number(p['total'])?.round() ?? 0, left: number(p['left'])?.round() ?? 0, //
                    ends: _date(p['ends']) ?? KitchenState.today, next: _date(p['next']), running: p['running'] == true, skipped: number(p['paused'])?.round() ?? 0, addedDays: number(p['added_days'])?.round() ?? 0, holdFrom: _date(p['hold_start']), holdUntil: _date(p['hold_end']),
                  ),
              ],
            ),
        ];
      });

  @override
  Future<void> addCustomer({required String name, required String phone, String? address, String? pincode}) =>
      run(() => db.rpc<dynamic>('kitchen_add_customer', params: {'p_name': name, 'p_phone': phone, 'p_address': address == null ? null : {'details': address, 'pincode': pincode}}));
  @override
  Future<void> updateCustomer(String id, {required String name, required String phone}) => run(() => db.rpc<dynamic>('kitchen_update_customer', params: {'p_id': id, 'p_name': name, 'p_phone': phone}));
  @override
  Future<void> saveRider({String? id, required String name, required String phone, required String vehicle, String? licence}) =>
      run(() => db.rpc<dynamic>('kitchen_save_rider', params: {'p_id': id, 'p_name': name, 'p_phone': phone, 'p_vehicle': vehicle, 'p_licence': licence}));
  @override
  Future<int> setRiderActive(String id, bool active) => run(() async => number(await db.rpc<dynamic>('kitchen_set_rider_active', params: {'p_id': id, 'p_active': active}))!.round());

  @override
  Future<HoldResult> placeHold({required String id, required DateTime from, required DateTime until, required Set<MealSlot> slots, List<String>? plans, required String reason}) =>
      run(limit: const Duration(seconds: 60), () async => _result(await db.rpc<Map<String, dynamic>>('kitchen_place_hold', params: {'p_id': id, 'p_start': isoDate(from), 'p_end': isoDate(until), 'p_slots': [for (final s in slots) s.name], 'p_subscriptions': plans, 'p_reason': reason})));
  @override
  Future<HoldResult> resumeHold(String id, DateTime from) => run(limit: const Duration(seconds: 60), () async => _result(await db.rpc<Map<String, dynamic>>('kitchen_resume_hold', params: {'p_id': id, 'p_from': isoDate(from)})));

  static const _endedStatuses = {'cancelled', 'rejected', 'refunded', 'completed'};

  /// This kitchen's new deliveries of orders that are kept apart: one card for each order.
  static Iterable<KitchenOrder> _parts(List<Map<String, dynamic>> rows, String kitchen) sync* {
    for (final id in {for (final r in rows) r['order_id'] as String}) {
      final mine = rows.where((r) => r['order_id'] == id).toList(), o = mine.first['order'] as Map<String, dynamic>?;
      if (o == null || _endedStatuses.contains((o['status'] as String? ?? '').toLowerCase())) continue;
      final to = {for (final r in mine) '${r['slot']}': text(r['address_text']) ?? ''};
      final part = _order({
        ...o,
        'status': 'pending',
        'vendor_price': mine.fold<num>(0, (a, r) => a + (number(r['vendor_price']) ?? 0)),
        'customer_address': to.values.toSet().length < 2 ? to.values.first : [for (final e in to.entries) '${LiveApi.slotFrom(e.key)?.label}: ${e.value}'].join('\n'),
        'meals': [for (final m in o['meals'] as List) if ((m as Map)['vendor_id'] == kitchen) m],
      });
      if (part != null) yield part;
    }
  }

  static KitchenOrder? _order(Map<String, dynamic> o) {
    if (!_newStatuses.contains((o['status'] as String? ?? '').toLowerCase())) return null;
    final t = KitchenState.today;
    final meals = [
      for (final m in (o['meals'] as List).cast<Map<String, dynamic>>())
        if (MealStage.from(m['status'] as String?) == MealStage.scheduled) (id: m['id'] as String, date: DateTime.parse(m['delivery_date'] as String), slot: LiveApi.slotFrom(m['slot'] as String?) ?? MealSlot.lunch),
    ].where((m) => !m.date.isBefore(t)).toList()
      ..sort((a, b) => a.date != b.date ? a.date.compareTo(b.date) : a.slot.index.compareTo(b.slot.index));
    if (meals.isEmpty) return null;
    final c = o['customer'] as Map<String, dynamic>?, p = o['plan'] as Map<String, dynamic>?;
    return KitchenOrder(
      id: o['id'] as String,
      customer: text(c?['full_name']) ?? 'Customer',
      phone: text(c?['phone']),
      address: text(o['customer_address']) ?? '',
      dish: ThaliType.fromCode(o['meal_type'] as String?)?.label ?? 'Tiffin',
      plan: text(p?['name']) ?? '',
      qty: number(o['quantity'])?.round() ?? 1,
      placed: india(o['created_at'])!,
      share: number(o['vendor_price']),
      meals: meals,
      payment: _payment(o),
    );
  }

  static KitchenPayment? _payment(Map<String, dynamic> o) {
    if (o['payment_method'] != 'upi') return null;
    final list = (o['payments'] as List? ?? const []).cast<Map<String, dynamic>>();
    final p = list.where((p) => p['status'] == 'captured').firstOrNull ?? list.where((p) => p['status'] == 'submitted').firstOrNull;
    return KitchenPayment(id: p?['id'] as String?, amount: number(p?['amount'] ?? o['amount']) ?? 0, reference: text(p?['reference']), proof: text(p?['proof_path']), sent: india(p?['created_at']), paid: o['payment_status'] == 'PAID');
  }

  @override
  Future<void> reviewPayment(String paymentId, {required bool received, String? reason}) => run(() => db.rpc<dynamic>('kitchen_review_payment', params: {'p_payment_id': paymentId, 'p_received': received, 'p_reason': reason}));

  @override
  Future<Uint8List> paymentProof(String path) => run(limit: const Duration(seconds: 60), () async {
        try {
          return await db.storage.from('payment-proofs').download(path);
        } on StorageException {
          throw const ApiException('The screenshot could not be opened. Please try again.', kind: ApiFailure.rejected, code: 'PROOF');
        }
      });

  @override
  Future<({String? id, String? name})> upi() => run(() async {
        final r = await db.rpc<Map<String, dynamic>>('kitchen_upi');
        return (id: text(r['upi_id']), name: text(r['upi_name']));
      });
  @override
  Future<void> saveUpi(String? id, String? name) => run(() => db.rpc<dynamic>('kitchen_save_upi', params: {'p_upi_id': id, 'p_upi_name': name}));

  // The database accepts or rejects a whole new order through its first meal.
  @override
  Future<void> accept(KitchenOrder o) => run(() => setMealStatus(o.meals.first.id, 'ACCEPTED'));
  @override
  Future<void> reject(KitchenOrder o, String reason) => run(() => setMealStatus(o.meals.first.id, 'REJECTED', reason: reason));
  @override
  Future<void> move(StaffMeal m, MealStage to) => run(() => setMealStatus(m.id, to.code));
  @override
  Future<void> cancelMeal(StaffMeal m, String reason) => run(() => setMealStatus(m.id, 'REJECTED', reason: reason));
  @override
  Future<void> assign(String orderId, String? riderId) => run(() => db.rpc<dynamic>('vendor_assign_delivery_partner', params: {'p_order_id': orderId, 'p_delivery_partner_id': riderId, 'p_note': null}));

  @override
  Future<void> saveBoxes({required DateTime date, required bool evening, required String riderId, required int given, required int back}) => run(() async {
        final row = await db
            .from('tiffin_handovers')
            .select('id,vendor_id,delivery_partner_id,date,slot,received_count,returned_count,status')
            .inFilter('vendor_id', [uid, _id])
            .eq('delivery_partner_id', riderId)
            .eq('date', isoDate(date))
            .eq('slot', evening ? 'evening' : 'morning')
            .limit(1)
            .maybeSingle();
        final v = {'received_count': given, 'returned_count': back, 'status': boxStatus(row == null ? null : Handover.fromRow(row), given, back), 'updated_by': uid, 'updated_at': DateTime.now().toUtc().toIso8601String()};
        if (row != null) {
          await db.from('tiffin_handovers').update(v).eq('id', row['id'] as String);
        } else {
          await db.from('tiffin_handovers').insert({...v, 'vendor_id': _id, 'delivery_partner_id': riderId, 'date': isoDate(date), 'slot': evening ? 'evening' : 'morning', 'created_by': uid});
        }
      });

  // ---------------------------------------------------------------- Set-up

  static String get _now => DateTime.now().toUtc().toIso8601String();

  @override
  Future<void> saveKitchen({required String name, required String contact, required String phone, required String about, required String cuisine}) =>
      run(() => db.from('vendors').update({'kitchen_name': name, 'contact_name': contact, 'phone': phone, 'description': about, 'cuisine': cuisine, 'updated_at': _now}).eq('id', _id));

  @override
  Future<List<KitchenMeal>> meals() => run(() async {
        final rows = await db.from('vendor_meals').select('id,meal_type,title,description,price,is_veg,calories,active').eq('vendor_id', _id).order('price');
        return [
          for (final r in rows)
            KitchenMeal(
              id: r['id'] as String, type: ThaliType.fromCode(r['meal_type'] as String?), title: text(r['title']) ?? '', description: text(r['description']), //
              veg: r['is_veg'] != false, kcal: number(r['calories'])?.round(), price: number(r['price']), active: r['active'] == true,
            ),
        ];
      });

  @override
  Future<void> saveMeal(KitchenMeal d) =>
      run(() => db.from('vendor_meals').update({'title': d.title, 'description': d.description, 'is_veg': d.veg, 'calories': d.kcal, 'active': d.active, 'updated_at': _now}).eq('id', d.id).eq('vendor_id', _id));

  @override
  Future<List<KitchenPhoto>> photos() => run(() async {
        final rows = await db.from('vendor_images').select('id,image_url,approved').eq('vendor_id', _id).order('created_at');
        return [for (final r in rows) KitchenPhoto(r['id'] as String, ImageRef.network(r['image_url'] as String), r['approved'] == true)];
      });

  @override
  Future<void> addPhoto(Uint8List bytes, String type) => run(limit: const Duration(seconds: 60), () async {
        final path = 'vendors/$_id/${newRequestId()}.${type == 'image/png' ? 'png' : 'jpg'}';
        try {
          await db.storage.from(_bucket).uploadBinary(path, bytes, fileOptions: FileOptions(contentType: type));
        } on StorageException {
          throw const ApiException('The photo could not be uploaded. Please try again, or message TIFBOX.', kind: ApiFailure.rejected, code: 'UPLOAD');
        }
        // An admin approves it before customers see it.
        await db.from('vendor_images').insert({'vendor_id': _id, 'type': 'gallery', 'image_url': db.storage.from(_bucket).getPublicUrl(path)});
      });

  @override
  Future<void> removePhoto(KitchenPhoto p) => run(() => db.from('vendor_images').delete().eq('id', p.id).eq('vendor_id', _id));

  Future<List<Map<String, dynamic>>> _slotRows() => db.from('vendor_slots').select('id,slot_name,start_time,end_time,active').eq('vendor_id', _id);
  static int? _minutes(Object? t) => t is! String ? null : int.parse(t.substring(0, 2)) * 60 + int.parse(t.substring(3, 5));

  @override
  Future<List<SlotHours>> hours() => run(() async {
        final (rows, rules, _) = await together(_slotRows(), db.rpc<Map<String, dynamic>>('customer_booking_rules', params: {'p_vendor_id': _id}), Future<void>.value());
        final set = {for (final s in (rules['slots'] as List).cast<Map<String, dynamic>>()) LiveApi.slotFrom(s['slot'] as String?): s};
        return [
          for (final s in MealSlot.offered)
            () {
              final r = rows.where((r) => LiveApi.slotFrom(r['slot_name'] as String?) == s).firstOrNull;
              return SlotHours(s, active: r?['active'] == true, start: _minutes(r?['start_time']) ?? SlotHours.usual[s]!.$1, end: _minutes(r?['end_time']) ?? SlotHours.usual[s]!.$2, //
                  cutoff: _minutes(set[s]?['cutoff']), days: {for (final d in set[s]?['days'] as List? ?? const []) (d as num).toInt()});
            }(),
        ];
      });

  @override
  Future<void> saveHours(List<SlotHours> hours) => run(() async {
        String at(int m) => '${'${m ~/ 60}'.padLeft(2, '0')}:${'${m % 60}'.padLeft(2, '0')}:00';
        final rows = await _slotRows();
        for (final h in hours) {
          final v = {'start_time': at(h.start), 'end_time': at(h.end), 'active': h.active, 'updated_at': _now};
          final mine = [for (final r in rows) if (LiveApi.slotFrom(r['slot_name'] as String?) == h.slot) r['id'] as String];
          if (mine.isNotEmpty) {
            await db.from('vendor_slots').update(v).inFilter('id', mine);
          } else {
            await db.from('vendor_slots').insert({...v, 'vendor_id': _id, 'slot_name': h.slot.label});
          }
        }
        // The website and panel list the open meals from here.
        await db.from('vendors').update({'active_slots': [for (final h in hours) if (h.active) h.slot.label]}).eq('id', _id);
      });

  @override
  Future<Earnings> earnings(DateTime from, DateTime to) => run(() async {
        final end = indiaMidnight(DateTime(to.year, to.month, to.day + 1));
        final res = await Future.wait([
          // `order_shares` counts what this kitchen earns as the first one, `delivery_shares` as the second one.
          LiveStaffApi.all((a, b) => db.from('order_shares').select('status,vendor_price').eq('vendor_id', _id).gte('created_at', indiaMidnight(from)).lt('created_at', end).order('id').range(a, b)),
          LiveStaffApi.all((a, b) => db.from('meals_ledger').select('status').eq('vendor_id', _id).gte('delivery_date', isoDate(from)).lte('delivery_date', isoDate(to)).order('id').range(a, b)),
          LiveStaffApi.all((a, b) => db.from('vendor_payouts').select('amount,payment_date,reference_id,notes').eq('vendor_id', _id).gte('payment_date', isoDate(from)).lte('payment_date', isoDate(to)).order('payment_date', ascending: false).order('id').range(a, b)),
          LiveStaffApi.all((a, b) => db.from('delivery_shares').select('vendor_price,order:orders!order_id!inner(status,vendor_id,created_at)').eq('vendor_id', _id).neq('order.vendor_id', _id).gte('order.created_at', indiaMidnight(from)).lt('order.created_at', end).order('order_id').order('slot').range(a, b)),
          LiveStaffApi.all((a, b) => db.from('payments').select('amount,status,order:orders!order_id!inner(status,created_at)').eq('vendor_id', _id).eq('status', 'captured').gte('order.created_at', indiaMidnight(from)).lt('order.created_at', end).order('id').range(a, b)),
        ]);
        final good = [...res[0], for (final d in res[3]) {'status': (d['order'] as Map)['status'], 'vendor_price': d['vendor_price']}].where((o) => !const {'cancelled', 'refunded', 'rejected'}.contains((o['status'] as String? ?? '').toLowerCase())).toList();
        return Earnings(
          orders: good.length,
          share: good.fold(0, (a, o) => a + (number(o['vendor_price']) ?? 0)),
          received: res[4].fold(0, (a, p) => a + (number(p['amount']) ?? 0)),
          unpriced: good.where((o) => o['vendor_price'] == null).length,
          delivered: res[1].where((m) => MealStage.from(m['status'] as String?).isDone).length,
          payouts: [for (final p in res[2]) Payout(number(p['amount']) ?? 0, DateTime.parse(p['payment_date'] as String), reference: text(p['reference_id']), note: text(p['notes']))],
        );
      });
}
