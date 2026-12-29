import '../../core/ui.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import 'journey_screen.dart';

// ============================================================ 29 My subscriptions (tab)

class SubscriptionsScreen extends StatelessWidget {
  const SubscriptionsScreen({super.key, this.controller});
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) => AppSelect(
        select: (a) => (a.scenario, a.accountRev, AppState.stamp(a.subscriptions)),
        builder: (context, app, _) => _page(context, app),
      );

  Widget _page(BuildContext context, AppState app) {
    return Scaffold(
      appBar: TAppBar(
        title: 'My Subscriptions',
        large: true,
        showBack: false,
        actions: [TButton.text('New plan', icon: TIcons.plus, onPressed: () => startOrder(context))],
      ),
      body: AsyncView<List<Subscription>>(
        key: ValueKey('subs-${app.scenario}-${app.accountRev}'),
        load: app.loadSubscriptions,
        cached: () => app.knownSubscriptions,
        onRefresh: app.forget,
        isEmpty: (l) => l.isEmpty,
        empty: EmptyState(
          icon: TIcons.tiffin,
          title: 'No tiffin plans yet',
          message: 'Try one meal first, or subscribe by the week or month.',
          actionLabel: 'Explore plans',
          onAction: () => startOrder(context),
        ),
        builder: (context, subs, _) => ListView(controller: controller, physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
          for (final s in subs) Padding(padding: const EdgeInsets.only(bottom: TSpace.lg), child: SubscriptionCard(s)),
          const TNotice('Going out of town? Hold your plan. Held meals are not delivered, so please use them before your plan ends.', icon: TIcons.lightbulb),
        ]),
      ),
    );
  }
}

(String, Tone) _status(Subscription s) => switch (s.status) {
      SubStatus.active when s.kitchenBreak?.now ?? false => ('Kitchen closed', Tone.warning),
      SubStatus.active => ('Active', Tone.success),
      SubStatus.onHold => ('On Hold', Tone.warning),
      SubStatus.expired => ('Ended', Tone.neutral),
    };

class SubscriptionCard extends StatelessWidget {
  const SubscriptionCard(this.s, {super.key});
  final Subscription s;

  @override
  Widget build(BuildContext context) {
    final active = s.status != SubStatus.onHold;
    final ended = s.status == SubStatus.expired;
    final (label, tone) = _status(s);
    final pct = s.used / s.total;
    return TCard(
      onTap: () => context.push(SubscriptionDetailsScreen(id: s.id)),
      padding: EdgeInsets.zero,
      clip: true,
      child: Column(children: [
        PhotoCard(
          radius: 0,
          height: 136,
          image: s.kitchen.images.firstOrNull ?? const ImageRef.none(),
          title: s.title,
          text: '${s.kitchenNames} · ${s.meal}',
          topLeft: TBadge.status(label, tone: tone),
          topRight: PhotoPill('#${s.ref}'),
        ),
        Padding(padding: const EdgeInsets.all(TSpace.lg), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          _Ring(value: pct, label: '${s.used}/${s.total}', color: active ? TColors.primary : TColors.warning),
          const SizedBox(width: TSpace.lg),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(ended ? 'Plan finished' : '${s.left} meals left', style: TText.headlineSm),
              const SizedBox(height: TSpace.sm),
              Wrap(spacing: TSpace.xs, runSpacing: TSpace.xs, children: [for (final sl in s.slots.keys) SlotTag(sl)]),
            ]),
          ),
        ]),
        const SizedBox(height: TSpace.md),
        Row(children: [
          Icon(active ? TIcons.calendarCheck : TIcons.pauseCircle, size: TIcon.sm, color: active ? TColors.onSurfaceVariant : TColors.warning),
          const SizedBox(width: TSpace.sm),
          Expanded(child: Text(ended ? 'Ended ${s.validUntil}' : active ? 'Ends ${s.validUntil}' : 'Resumes ${s.resumesOn ?? 'when you choose'}', style: TText.bodySm.tint(active ? TColors.onSurfaceVariant : TColors.warning))),
        ]),
        if (s.kitchenBreak case final b?) ...[
          const SizedBox(height: TSpace.sm),
          Row(children: [
            const Icon(TIcons.store, size: TIcon.sm, color: TColors.warning),
            const SizedBox(width: TSpace.sm),
            Expanded(child: Text('Kitchen closed ${b.days}. No meal is lost.', style: TText.bodySm.tint(TColors.warning))),
          ]),
        ],
        const SizedBox(height: TSpace.md),
        Row(children: [
          Expanded(
            child: ended
                ? TButton.secondary('Order again', size: TButtonSize.md, onPressed: s.kitchen.id.isEmpty ? () => startOrder(context) : () => _again(context, s))
                : active
                ? TButton.secondary('Hold', icon: TIcons.pause, size: TButtonSize.md, onPressed: () => context.push(HoldResumeScreen(id: s.id)))
                : TButton('Resume Now', icon: TIcons.play, size: TButtonSize.md, onPressed: () => _resume(context, s)),
          ),
          const SizedBox(width: TSpace.sm),
          Expanded(child: TButton.tonal('Details', expand: true, onPressed: () => context.push(SubscriptionDetailsScreen(id: s.id)))),
        ]),
        ])),
      ]),
    );
  }
}

Future<void> _resume(BuildContext context, Subscription s) async {
  final ok = await showTConfirm(context, title: 'Resume ${s.title}?', message: 'Deliveries restart from tomorrow\'s first slot.', confirm: 'Resume plan', icon: TIcons.playCircle);
  if (!ok || !context.mounted) return;
  try {
    await context.appRead.resumePlan(s);
    if (context.mounted) showTSnack(context, 'Plan resumed. See you tomorrow!', tone: SnackTone.success);
  } catch (e) {
    if (context.mounted) showTSnack(context, '$e', tone: SnackTone.error);
  }
}

Future<void> _again(BuildContext context, Subscription s) async {
  try {
    final k = await context.appRead.loadKitchen(s.kitchen.id);
    if (context.mounted) startOrder(context, kitchen: k.available ? k : null);
  } catch (_) {
    if (context.mounted) startOrder(context);
  }
}

class _Ring extends StatelessWidget {
  const _Ring({required this.value, required this.label, required this.color});
  final double value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Semantics(
        label: '$label meals used',
        child: TProgressRing(
          value,
          color: color,
          child: Column(mainAxisSize: MainAxisSize.min, children: [Text(label, style: TText.titleSm), Text('used', style: TText.caption.muted)]),
        ),
      );
}

// ============================================================ 30 Subscription details

class SubscriptionDetailsScreen extends StatelessWidget {
  const SubscriptionDetailsScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final s = app.subscriptions.where((x) => x.id == id).firstOrNull;
    if (s == null) return const Scaffold(appBar: TAppBar(title: 'Subscription Details'), body: EmptyState(icon: TIcons.tiffin, title: 'Plan not found', message: 'This plan is no longer on your account.'));
    final active = s.status != SubStatus.onHold;
    final (label, tone) = _status(s);
    final today = dateOnly(indiaNow());
    // Without day detail (demo data) show the coming week.
    final days = s.upcoming ?? [for (var i = 1; i <= 7; i++) PlanDay(DateTime(today.year, today.month, today.day + i), held: !active && i < 3)];
    return Scaffold(
      appBar: const TAppBar(title: 'Subscription Details'),
      body: ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
        HeroCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text('SUB #${s.ref}', style: TText.mono.copyWith(color: TColors.inversePrimary)),
              const Spacer(),
              TBadge.status(label, tone: tone),
            ]),
            const SizedBox(height: TSpace.sm),
            Text(s.title, style: TText.headlineLg.tint(Colors.white)),
            Text('${s.kitchenNames} · ${s.meal}', style: TText.bodySm.tint(TColors.inversePrimary)),
            const SizedBox(height: TSpace.lg),
            Row(children: [
              Expanded(child: _Stat('Meals Remaining', '${s.left} / ${s.total}')),
              Expanded(child: _Stat(active ? 'Valid Until' : 'Resumes On', active ? s.validUntil : (s.resumesOn ?? '—'))),
            ]),
            const SizedBox(height: TSpace.md),
            TProgressLine(s.used / s.total, color: Colors.white, track: TColors.onDarkFaint),
          ]),
        ),
        if (s.kitchenBreak case final b?) ...[
          const SizedBox(height: TSpace.lg),
          TNotice(
            '${b.reason == null ? '' : 'Reason: ${b.reason}. '}Those meals moved to the end of your plan. You still have ${s.left} meals, and your plan runs until ${s.validUntil}.',
            title: '${b.kitchen} is closed ${b.days}',
            icon: TIcons.calendarOff,
            tone: Tone.warning,
          ),
        ],
        const SizedBox(height: TSpace.sm),
        const SectionHeader.flush('Daily Meal Slots'),
        TCard(
          padding: const EdgeInsets.symmetric(horizontal: TSpace.lg, vertical: TSpace.sm),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final e in s.slots.entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: TSpace.sm),
                child: Row(children: [
                  IconWell(e.key.icon),
                  const SizedBox(width: TSpace.md),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${e.key.label} Slot', style: TText.titleSm),
                      if (s.deliveryOf(e.key) case final d?) Text(d.kitchen == null ? 'We are finding a kitchen for you' : 'Cooked by ${d.kitchenName}', style: TText.bodySm.muted),
                    ]),
                  ),
                  Text(e.value, style: TText.mono.copyWith(color: TColors.onSurface)),
                ]),
              ),
          ]),
        ),
        const SizedBox(height: TSpace.sm),
        const SectionHeader.flush('Upcoming Deliveries'),
        TCard(
          padding: const EdgeInsets.all(TSpace.md),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (days.isEmpty)
              Text('No more deliveries on this plan.', style: TText.body.muted)
            else
              // Seven equal days from edge to edge.
              Row(children: [
                for (var i = 0; i < 7; i++) ...[
                  if (i > 0) const SizedBox(width: TSpace.xs),
                  Expanded(child: i < days.length ? _DayTile(days[i], first: i == 0) : const SizedBox()),
                ],
              ]),
          ]),
        ),
        const SizedBox(height: TSpace.sm),
        SectionHeader.flush(s.twoAddresses ? 'Delivery Addresses' : 'Delivery Address'),
        TCard(
          child: s.twoAddresses
              ? Column(children: [
                  for (final (i, d) in s.deliveries.indexed) ...[
                    if (i > 0) const SizedBox(height: TSpace.lg),
                    Row(children: [
                      IconWell(d.slot.icon),
                      const SizedBox(width: TSpace.md),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${d.slot.label} to ${d.address.label}', style: TText.titleSm),
                          Text(d.address.full, style: TText.bodySm.muted),
                        ]),
                      ),
                    ]),
                  ],
                ])
              : Row(children: [
                  const IconWell(TIcons.home),
                  const SizedBox(width: TSpace.md),
                  Expanded(child: Text(s.address ?? 'See your order for the address', style: TText.body)),
                ]),
        ),
      ]),
      bottomNavigationBar: s.status == SubStatus.expired ? null : StickyBar(
        child: active
            ? TButton('Hold or Resume Plan', icon: TIcons.pauseCircle, onPressed: () => context.push(HoldResumeScreen(id: s.id)))
            : TButton('Resume Plan Now', icon: TIcons.play, onPressed: () => _resume(context, s)),
      ),
    );
  }
}

class _DayTile extends StatelessWidget {
  const _DayTile(this.d, {required this.first});
  final PlanDay d;
  final bool first;

  /// The next delivery stands out.
  bool get on => first && !d.held;

  @override
  Widget build(BuildContext context) => Semantics(
        label: '${friendlyDate(d.date)}, ${d.held ? 'on hold' : 'delivery'}',
        excludeSemantics: true,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: TSpace.sm),
          decoration: BoxDecoration(
            color: d.held ? TColors.warningContainer : first ? TColors.primary : TColors.surfaceLow,
            borderRadius: BorderRadius.circular(TRadius.sm),
          ),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(weekday(d.date), style: TText.caption.tint(on ? TColors.onPrimary : TColors.onSurfaceVariant)),
            Text('${d.date.day}', style: TText.headlineSm.tint(on ? TColors.onPrimary : TColors.onSurface)),
            Icon(d.held ? TIcons.pause : TIcons.check, size: TIcon.xs, color: d.held ? TColors.warning : on ? TColors.onPrimary : TColors.success),
          ]),
        ),
      );
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TText.bodySm.tint(TColors.inversePrimary)),
        Text(value, style: TText.headline.tint(Colors.white)),
      ]);
}

// ============================================================ 31 Hold / resume

class HoldResumeScreen extends StatefulWidget {
  const HoldResumeScreen({super.key, required this.id});
  final String id;

  @override
  State<HoldResumeScreen> createState() => _HoldResumeScreenState();
}

class _HoldResumeScreenState extends State<HoldResumeScreen> {
  static DateTime _in(int days) {
    final n = indiaNow();
    return DateTime(n.year, n.month, n.day + days);
  }

  late DateTime _from = _in(1);
  late DateTime _to = _in(1 + _maxDays);
  late int _maxDays = (context.appRead.knownRules ?? const BookingRules()).maxHoldDays;
  late final Set<MealSlot> _slots = context.appRead.subscriptions.firstWhere((s) => s.id == widget.id).slots.keys.toSet();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    context.appRead.loadRules().then((r) {
      if (mounted) setState(() => _maxDays = r.maxHoldDays);
    }, onError: (Object _) {
      // Keep the usual limit.
    });
  }

  Future<void> _hold(Subscription s) async {
    setState(() => _busy = true);
    try {
      await context.appRead.holdPlan(s, _from, _to, _slots);
      if (!mounted) return;
      showTSnack(context, 'Plan on hold until ${monthDay(_to)}', tone: SnackTone.success);
      Navigator.pop(context);
    } catch (e) {
      if (mounted) showTSnack(context, '$e', tone: SnackTone.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickRange() async {
    final r = await showDateRangePicker(
      context: context,
      firstDate: _in(1),
      lastDate: _in(60),
      initialDateRange: DateTimeRange(start: _from, end: _to),
      helpText: 'Hold from → Resume on',
    );
    if (r != null) {
      setState(() {
        _from = r.start;
        _to = r.end;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.app.subscriptions.firstWhere((x) => x.id == widget.id);
    final days = (_to.difference(_from).inHours / 24).round();
    // Count real deliveries when the plan lists them.
    final skipped = s.upcoming == null
        ? days * _slots.length
        : s.upcoming!.where((d) => !d.held && !d.date.isBefore(_from) && d.date.isBefore(_to)).length * _slots.length;
    final tooLong = days > _maxDays;
    return Scaffold(
      appBar: TAppBar(title: 'Hold / Resume Plan', subtitle: '${s.title} · ${s.kitchenNames}'),
      body: ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
        TNotice(tooLong ? 'You can hold a plan for up to $_maxDays days at a time.' : 'Held meals are not delivered. Your plan still ends on ${s.validUntil}.', icon: TIcons.info, tone: tooLong ? Tone.error : Tone.neutral),
        const SizedBox(height: TSpace.lg),
        Row(children: [
          Expanded(child: _DateBox(label: 'Hold From', value: monthDay(_from), onTap: _pickRange)),
          const Padding(padding: EdgeInsets.symmetric(horizontal: TSpace.sm), child: Icon(TIcons.arrowRight, color: TColors.outline)),
          Expanded(child: _DateBox(label: 'Resume On', value: monthDay(_to), onTap: _pickRange)),
        ]),
        const SizedBox(height: TSpace.sm),
        const SectionHeader.flush('Slots to Pause'),
        Wrap(spacing: TSpace.sm, children: [
          for (final sl in s.slots.keys)
            TChip(sl.label, icon: sl.icon, selected: _slots.contains(sl), onTap: () => setState(() {
                  if (_slots.contains(sl)) {
                    if (_slots.length > 1) _slots.remove(sl);
                  } else {
                    _slots.add(sl);
                  }
                })),
        ]),
        const SizedBox(height: TSpace.sm),
        const SectionHeader.flush('Summary'),
        TCard(
          child: Column(children: [
            BillRow('Pause duration', '$days ${days == 1 ? 'day' : 'days'}'),
            BillRow('Meals skipped', '$skipped'),
            BillRow('Plan ends', s.validUntil),
          ]),
        ),
      ]),
      bottomNavigationBar: StickyBar(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TButton('Confirm Hold Dates', loading: _busy, onPressed: days < 1 || tooLong ? null : () => _hold(s)),
          if (s.hasHold) ...[
            const SizedBox(height: TSpace.sm),
            TButton.text('Resume held meals', onPressed: _busy ? null : () async {
              await _resume(context, s);
              if (context.mounted) Navigator.pop(context);
            }),
          ],
        ]),
      ),
    );
  }
}

class _DateBox extends StatelessWidget {
  const _DateBox({required this.label, required this.value, required this.onTap});
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TCard(
        onTap: onTap,
        padding: const EdgeInsets.all(TSpace.lg),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TText.label.muted),
          const SizedBox(height: TSpace.xs),
          Row(children: [const Icon(TIcons.calendar, size: TIcon.sm, color: TColors.primary), const SizedBox(width: TSpace.sm), Text(value, style: TText.titleMd)]),
        ]),
      );
}
