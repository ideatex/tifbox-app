import '../core/errors.dart';
import '../core/tokens.dart' show rupees;
import '../data/journey.dart';
import '../staff/staff_meal.dart';
import '../staff/staff_state.dart';
import 'partner_state.dart';

/// The rider app on Supabase. Uses the same tables and functions as the rider
/// pages of the website, so everything shows in the admin panel.
class LivePartnerApi extends LiveStaffApi<PartnerData> implements PartnerApi {
  LivePartnerApi({super.client}) : super(role: 'delivery', wrongRole: 'This app is for delivery partners. Please sign in with your TIFBOX rider account.');

  static const _days = 14;

  @override
  Future<PartnerData> load() => run(() async {
        final me = this.me('full_name,phone,is_on_duty,delivery_details,assigned_areas');
        final today = PartnerState.today;
        final from = DateTime(today.year, today.month, today.day - _days);
        final res = await Future.wait([
          me.then((p) => [p]),
          LiveStaffApi.all((a, b) => db
              .from('meals_ledger')
              .select(StaffMeal.columns)
              .eq('delivery_partner_id', uid)
              .gte('delivery_date', isoDate(from))
              .lte('delivery_date', isoDate(DateTime(today.year, today.month, today.day + 1)))
              .order('delivery_date')
              .order('id')
              .range(a, b)),
          LiveStaffApi.all((a, b) => db.from('cash_collections').select('amount,collected_at,meal_id').eq('delivery_partner_id', uid).gte('collected_at', indiaMidnight(from)).order('collected_at').order('id').range(a, b)),
          db.from('duty_sessions').select('id,status,start_time,start_odometer_km,manual_cash_submitted').eq('delivery_partner_id', uid).order('start_time', ascending: false).limit(40),
          db.from('tiffin_handovers').select('id,vendor_id,delivery_partner_id,date,slot,received_count,returned_count,status').eq('delivery_partner_id', uid).gte('date', isoDate(from)).order('date', ascending: false),
        ]);
        final p = res[0].single;
        final details = p['delivery_details'];
        // Same day: lunch before dinner.
        final meals = res[1].map(StaffMeal.fromRow).toList()..sort((a, b) => a.date != b.date ? a.date.compareTo(b.date) : a.slot.index.compareTo(b.slot.index));
        return PartnerData(
          name: text(p['full_name']) ?? 'Delivery partner',
          phone: text(p['phone']),
          vehicle: details is Map ? text(details['vehicle_type']) : null,
          areas: [for (final a in p['assigned_areas'] is List ? p['assigned_areas'] as List : const <Object>[]) ?text(a)],
          onDuty: p['is_on_duty'] == true,
          sessions: [
            for (final s in res[3])
              if (india(s['start_time']) case final t?) DutySession(id: s['id'] as String, start: t, startKm: number(s['start_odometer_km']), handedIn: number(s['manual_cash_submitted']) ?? 0, open: s['status'] == 'ON_DUTY'),
          ],
          meals: meals,
          cash: [for (final c in res[2]) Cash(number(c['amount']) ?? 0, india(c['collected_at'])!, c['meal_id'] as String? ?? '')],
          handovers: res[4].map(Handover.fromRow).toList(),
        );
      });

  Future<List<Map<String, dynamic>>> _openSessions() => db.from('duty_sessions').select('id,start_odometer_km').eq('delivery_partner_id', uid).eq('status', 'ON_DUTY').order('start_time', ascending: false);

  /// The panel reads the switch from the profile, the duty record from here.
  @override
  Future<void> startDuty({num? km}) => run(() async {
        // One may be open already, from the website or an answer that got lost.
        if ((await _openSessions()).isEmpty) {
          await db.from('duty_sessions').insert({'delivery_partner_id': uid, 'status': 'ON_DUTY', 'start_time': DateTime.now().toUtc().toIso8601String(), 'start_odometer_km': km, 'date': isoDate(PartnerState.today)});
        }
        await db.from('profiles').update({'is_on_duty': true}).eq('id', uid);
      });

  @override
  Future<void> endDuty({num? km, required num expected, required num handedIn, String? reason}) => run(() async {
        final now = DateTime.now().toUtc().toIso8601String();
        for (final (i, s) in (await _openSessions()).indexed) {
          final from = number(s['start_odometer_km']);
          await db.from('duty_sessions').update({
            'status': 'OFF_DUTY', 'end_time': now, 'updated_at': now, //
            // An older one that was never closed gets no cash or distance.
            if (i == 0) ...{'end_odometer_km': km, 'session_km': km != null && from != null ? km - from : null, 'system_cash_collected': expected, 'manual_cash_submitted': handedIn, 'cash_discrepancy_reason': reason},
          }).eq('id', s['id'] as String);
        }
        await db.from('profiles').update({'is_on_duty': false}).eq('id', uid);
      });

  @override
  Future<void> pickUp(StaffMeal m) => run(() => setMealStatus(m.id, 'OUT_FOR_DELIVERY'));

  @override
  Future<void> deliver(StaffMeal m, num cash) => run(() async {
        final row = await db.from('meals_ledger').select(StaffMeal.columns).eq('id', m.id).maybeSingle();
        if (row == null) throw ApiException(LiveStaffApi.refusals['NOT_ALLOWED']!, kind: ApiFailure.rejected, code: 'NOT_ALLOWED');
        final now = StaffMeal.fromRow(row);
        if (now.stage.isDone) return;
        if (now.due != m.due) {
          throw ApiException('The amount due is now ${rupees(now.due)}, not ${rupees(m.due)}. Nothing was recorded just now. Please check it and try again.', kind: ApiFailure.rejected, code: 'DUE_CHANGED');
        }
        if (cash > 0) await db.rpc<dynamic>('submit_cash_collection', params: {'p_meal_id': m.id, 'p_collected_amount': cash, 'p_payment_method': 'cash', 'p_reference_id': null});
        await setMealStatus(m.id, 'DELIVERED');
      });

  @override
  Future<void> fail(StaffMeal m, String reason) => run(() => setMealStatus(m.id, 'CANCELLED', reason: reason));

  @override
  Future<void> boxBack(StaffMeal m) => run(() => setMealStatus(m.id, 'RETURNED'));

  Future<void> _handover(String fn, Map<String, Object?> params) => run(() async {
        final r = await db.rpc<dynamic>(fn, params: params);
        if (r is Map && r['success'] == false) throw ApiException('${r['error'] ?? 'That could not be saved.'}', kind: ApiFailure.rejected, code: 'REFUSED');
      });

  @override
  Future<void> confirmReceived(Handover h) => _handover('confirm_handover_receipt', {'p_handover_id': h.id});
  @override
  Future<void> confirmReturned(Handover h, int count) => _handover('confirm_handover_return', {'p_handover_id': h.id, 'p_return_count': count});
}
