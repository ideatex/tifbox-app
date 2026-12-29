// Meal holds: days on which the kitchen does not deliver. No meal is lost;
// the meals of those days move to the end of each plan.
import 'dart:async';

import 'package:flutter/services.dart';

import '../core/ui.dart';
import '../core/validate.dart';
import '../data/journey.dart';
import '../data/models.dart';
import '../staff/staff_meal.dart';
import '../staff/staff_ui.dart';
import 'kitchen_people.dart';
import 'kitchen_state.dart';

const _pad = EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl);

class KitchenHoldsScreen extends StatelessWidget {
  const KitchenHoldsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final k = context.kitchen;
    final open = k.data.holds.where((h) => !h.over).toList()..sort((a, b) => a.from.compareTo(b.from));
    final past = k.data.holds.where((h) => h.over).toList();
    return Scaffold(
      appBar: const TAppBar(title: 'Meal holds'),
      body: RefreshIndicator(
        onRefresh: k.refresh,
        child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: _pad, children: [
          StaleNotice(k),
          const TNotice('Closed for some days? Meals of those days move to the end of each plan and the plan gets longer. Customers lose no meal, and we tell them.', icon: TIcons.info),
          const SizedBox(height: TSpace.lg),
          const SectionHeader.flush('Now and coming'),
          if (open.isEmpty) TCard(child: Row(children: [const IconWell(TIcons.checkCircle, color: TColors.success, background: TColors.successContainer), const SizedBox(width: TSpace.md), Expanded(child: Text('Nothing on hold. You deliver every day.', style: TText.titleSm))])),
          for (final h in open) _HoldCard(h),
          if (past.isNotEmpty) ...[const SizedBox(height: TSpace.lg), const SectionHeader.flush('History'), for (final h in past) _HoldCard(h)],
        ]),
      ),
      bottomNavigationBar: StickyBar(child: TButton('Hold deliveries', icon: TIcons.pauseCircle, onPressed: () => context.push<bool>(const HoldFormScreen()))),
    );
  }
}

class _HoldCard extends StatelessWidget {
  const _HoldCard(this.h);
  final KitchenHold h;

  @override
  Widget build(BuildContext context) {
    final (label, tone) = h.takenBack
        ? ('Taken back', Tone.neutral)
        : h.over
            ? (h.resumedAt == null ? 'Finished' : 'Ended early', Tone.neutral)
            : h.now
                ? ('On hold now', Tone.warning)
                : ('Planned', Tone.peach);
    return Padding(
      padding: const EdgeInsets.only(bottom: TSpace.md),
      child: TCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Expanded(child: Text(h.days, style: TText.headlineSm)), TBadge.status(label, tone: tone)]),
          Text('${h.slotText} · ${h.everyone ? 'all customers' : 'chosen customers'}', style: TText.bodySm.muted),
          const SizedBox(height: TSpace.sm),
          BillRow('Reason', h.reason),
          BillRow('Meals moved', '${h.meals}'),
          BillRow('Customers', '${h.customers.length}', sub: h.customers.isEmpty ? null : '${h.customers.take(4).join(', ')}${h.customers.length > 4 ? ' and ${h.customers.length - 4} more' : ''}'),
          BillRow('Placed', '${monthDay(h.placed)}, ${clock(h.placed)}', sub: h.by),
          if (h.resumedAt case final at?) BillRow(h.takenBack ? 'Taken back' : 'Delivering again from', h.takenBack ? '${monthDay(at)}, ${clock(at)}' : monthDay(DateTime(h.until.year, h.until.month, h.until.day + 1)), sub: h.resumedBy),
          if (h.canResume != null) ...[const SizedBox(height: TSpace.md), TButton.secondary(h.now ? 'Start delivering again' : 'Change or take back', icon: TIcons.play, size: TButtonSize.md, onPressed: () => _resume(context, h))],
        ]),
      ),
    );
  }
}

Future<void> _resume(BuildContext context, KitchenHold h) async {
  final first = h.canResume!;
  final days = [for (var d = first; !d.isAfter(h.until); d = DateTime(d.year, d.month, d.day + 1)) d];
  final whole = first == h.from;
  final day = await showTSheet<DateTime>(
    context,
    title: 'Deliver again from',
    subtitle: 'Meals from that day on go back to their own day.',
    scrollable: true,
    builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final d in days)
        TListTile(icon: TIcons.calendarCheck, title: friendlyDate(d), subtitle: d == first ? (whole ? 'Takes back the whole hold' : 'The earliest day: customers hear it today') : null, inset: false, onTap: () => Navigator.pop(ctx, d)),
    ]),
  );
  if (day == null || !context.mounted) return;
  final k = context.kitchenRead;
  await tryAct(context, () => k.act(() => k.api.resumeHold(h.id, day)), done: 'You deliver again from ${friendlyDate(day)}. Customers were told.');
}

/// Places a hold. Opened from a customer it is for that customer [only].
class HoldFormScreen extends StatefulWidget {
  const HoldFormScreen({super.key, this.only});
  final KitchenCustomer? only;

  @override
  State<HoldFormScreen> createState() => _HoldFormScreenState();
}

class _HoldFormScreenState extends State<HoldFormScreen> {
  static const _reasons = ['Family function', 'Not well', 'Festival', 'Kitchen repair', 'Travelling'];

  /// Made once, so a second try after a bad connection is the same hold.
  final _id = newRequestId();
  final _form = GlobalKey<FormState>();
  final _reason = TextEditingController();
  late DateTime _from = _day(1), _until = _day(1);
  final _slots = {MealSlot.lunch, MealSlot.dinner};
  late bool _everyone = widget.only == null;
  late final Set<String> _plans = {for (final p in widget.only?.running ?? const <CustomerPlan>[]) p.id};
  bool _tried = false;
  String? _error;

  static DateTime _day(int n) => DateTime(KitchenState.today.year, KitchenState.today.month, KitchenState.today.day + n);
  int get _days => (_until.difference(_from).inHours / 24).round() + 1;

  String? get _problem => _days > 31
      ? 'A hold can last 31 days at most.'
      : _slots.isEmpty
          ? 'Choose lunch, dinner or both.'
          : !_everyone && _plans.isEmpty
              ? 'Choose at least one customer.'
              : null;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final r = await showDateRangePicker(context: context, firstDate: _day(0), lastDate: _day(90), initialDateRange: DateTimeRange(start: _from, end: _until), helpText: 'First and last day without deliveries', saveText: 'Done');
    if (r == null || !mounted) return;
    setState(() {
      _from = dateOnly(r.start);
      _until = dateOnly(r.end);
    });
  }

  Future<void> _save() async {
    setState(() {
      _tried = true;
      _error = null;
    });
    if (!_form.currentState!.validate() || _problem != null) return;
    final when = KitchenBreak(_from, _until, _slots).label;
    final ok = await showTConfirm(context,
        title: 'Hold deliveries $when?',
        message: 'Meals of ${_days == 1 ? 'that day' : 'those $_days days'} move to the end of each plan. ${_everyone ? 'Nobody can start an order on ${_days == 1 ? 'that day' : 'those days'}. ' : ''}Customers get a message with your reason.',
        confirm: 'Hold deliveries',
        icon: TIcons.pauseCircle);
    if (!ok || !mounted) return;
    final k = context.kitchenRead;
    try {
      final r = await k.act(() => k.api.placeHold(id: _id, from: _from, until: _until, slots: _slots, plans: _everyone ? null : _plans.toList(), reason: tidy(_reason.text)));
      if (!mounted) return;
      showTSnack(context, r.meals == 0 ? 'On hold $when. No planned meal was affected.' : '${r.meals} ${r.meals == 1 ? 'meal' : 'meals'} of ${r.customers} ${r.customers == 1 ? 'customer' : 'customers'} moved. Nobody loses a meal.', tone: SnackTone.success);
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      unawaited(HapticFeedback.heavyImpact());
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget error(String t) => Padding(padding: const EdgeInsets.only(top: TSpace.sm), child: Text(t, style: TText.bodySm.tint(TColors.error)));
    return Scaffold(
      appBar: TAppBar(title: 'Hold deliveries', subtitle: widget.only?.name),
      body: Form(
        key: _form,
        child: ListView(padding: _pad, children: [
          if (_error case final e?) ...[TNotice(e, icon: TIcons.alert, tone: Tone.error), const SizedBox(height: TSpace.lg)],
          const SectionHeader.flush('Days without deliveries'),
          TCard(
            onTap: _pick,
            child: Row(children: [
              const IconWell(TIcons.calendarOff),
              const SizedBox(width: TSpace.md),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_days == 1 ? friendlyDate(_from) : '${friendlyDate(_from)} to ${friendlyDate(_until)}', style: TText.titleMd),
                  Text(_days == 1 ? '1 day' : '$_days days', style: TText.bodySm.muted),
                ]),
              ),
              Text('Change', style: TText.label.brand),
            ]),
          ),
          if (_days > 31) error('A hold can last 31 days at most.'),
          if (_from == _day(0)) Padding(padding: const EdgeInsets.only(top: TSpace.sm), child: Text('Meals of today that you are already cooking are not moved.', style: TText.bodySm.muted)),
          const SizedBox(height: TSpace.lg),
          const SectionHeader.flush('Which meals'),
          Wrap(spacing: TSpace.sm, runSpacing: TSpace.sm, children: [for (final s in MealSlot.offered) TChip(s.label, icon: s.icon, selected: _slots.contains(s), onTap: () => setState(() => _slots.contains(s) ? _slots.remove(s) : _slots.add(s)))]),
          if (_tried && _slots.isEmpty) error('Choose lunch, dinner or both.'),
          if (widget.only == null) ...[
            const SizedBox(height: TSpace.lg),
            const SectionHeader.flush('For whom'),
            TSelectCard(
              selected: _everyone,
              icon: TIcons.store,
              onTap: () => setState(() => _everyone = true),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('All customers', style: TText.titleMd), Text('Also people who order later', style: TText.bodySm.muted)]),
            ),
            const SizedBox(height: TSpace.sm),
            TSelectCard(
              selected: !_everyone,
              icon: TIcons.user,
              onTap: () => setState(() => _everyone = false),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Only some customers', style: TText.titleMd), Text(_plans.isEmpty ? 'Choose them below' : '${_plans.length} chosen', style: TText.bodySm.muted)]),
            ),
            if (!_everyone) ...[const SizedBox(height: TSpace.md), _PlanPicker(chosen: _plans, onChanged: () => setState(() {}))],
            if (_tried && !_everyone && _plans.isEmpty) error('Choose at least one customer.'),
          ],
          const SizedBox(height: TSpace.lg),
          const SectionHeader.flush('Reason'),
          Wrap(spacing: TSpace.sm, runSpacing: TSpace.sm, children: [for (final r in _reasons) TChip(r, selected: _reason.text == r, onTap: () => setState(() => _reason.text = r))]),
          const SizedBox(height: TSpace.md),
          TTextField(
            hint: 'Customers can read this',
            controller: _reason,
            icon: TIcons.chat,
            textCapitalization: TextCapitalization.sentences,
            inputFormatters: [LengthLimitingTextInputFormatter(200)],
            onChanged: (_) => setState(() {}),
            validator: (v) => tidy(v).length < 3 ? 'Choose or type a reason' : null,
          ),
        ]),
      ),
      bottomNavigationBar: StickyBar(child: BusyButton('Hold deliveries', icon: TIcons.pauseCircle, onPressed: _save)),
    );
  }
}

/// Running plans of the kitchen, to tick.
class _PlanPicker extends StatelessWidget {
  const _PlanPicker({required this.chosen, required this.onChanged});
  final Set<String> chosen;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) => AsyncView<List<(KitchenCustomer, CustomerPlan)>>(
        refreshable: false,
        errorCompact: true,
        load: () async => [for (final c in await context.kitchenRead.api.customers()) for (final p in c.running) (c, p)],
        skeleton: const SizedBox(height: 120, child: Center(child: TSpinner())),
        isEmpty: (l) => l.isEmpty,
        empty: const TNotice('No customer has a running plan.', icon: TIcons.plan),
        builder: (context, list, _) => TCard(
          child: Column(children: [
            for (final (c, p) in list)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: TSpace.xs),
                child: TCheckTile(
                  value: chosen.contains(p.id),
                  title: c.name,
                  subtitle: '${p.title} · ${planLine(p)}',
                  onChanged: (on) {
                    on ? chosen.add(p.id) : chosen.remove(p.id);
                    onChanged();
                  },
                ),
              ),
          ]),
        ),
      );
}
