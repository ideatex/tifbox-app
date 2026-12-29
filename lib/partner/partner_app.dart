// Screens of the rider (delivery partner) app.
import 'package:flutter/services.dart';

import '../core/launch.dart';
import '../core/ui.dart';
import '../data/journey.dart';
import '../data/models.dart' show MealSlot;
import '../staff/staff_meal.dart';
import '../staff/staff_ui.dart';
import 'partner_state.dart';

/// Entry widget of the rider app: session check → sign-in → the five tabs.
class PartnerRoot extends StatelessWidget {
  const PartnerRoot({super.key});

  @override
  Widget build(BuildContext context) => StaffGate(
        state: context.partner,
        home: const PartnerShell(),
        login: StaffLogin(
          state: context.partner,
          badge: 'RIDER',
          icon: TIcons.bike,
          title: 'Your deliveries,\nready to go.',
          message: "Sign in with the account TIFBOX gave you to see today's deliveries.",
          joinText: 'Hi TIFBOX, I need help with my rider account.',
        ),
      );
}

final _amount = [FilteringTextInputFormatter.allow(RegExp(r'^\d{0,6}(\.\d{0,2})?'))];

// ============================================================ Tabs

class PartnerShell extends StatefulWidget {
  const PartnerShell({super.key, this.initialTab = 0});
  final int initialTab;

  static void switchTab(BuildContext context, int i) => context.findAncestorStateOfType<_PartnerShellState>()?.select(i);

  @override
  State<PartnerShell> createState() => _PartnerShellState();
}

class _PartnerShellState extends State<PartnerShell> {
  late int _i = widget.initialTab;

  void select(int i) => setState(() => _i = i);

  @override
  Widget build(BuildContext context) {
    final p = context.partner;
    if (p.newlyAssigned > 0) {
      final n = p.newlyAssigned;
      p.newlyAssigned = 0;
      HapticFeedback.heavyImpact();
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? showTSnack(context, n == 1 ? 'You have a new delivery' : 'You have $n new deliveries', tone: SnackTone.success, action: 'View', onAction: () => select(1)) : null);
    }
    return Scaffold(
      body: IndexedStack(index: _i, children: const [PartnerDashboard(), DeliveriesScreen(), PartnerBoxesScreen(), PartnerHistoryScreen(), PartnerProfileScreen()]),
      bottomNavigationBar: TBottomNav(index: _i, onTap: select, items: [
        const TNavItem(TIcons.dashboard, TIcons.dashboard, 'Home'),
        TNavItem(TIcons.route, TIcons.route, 'Deliveries', badge: p.active.length),
        TNavItem(TIcons.recycle, TIcons.recycle, 'Boxes', badge: p.data.handovers.where((h) => h.waitsForRider).length),
        const TNavItem(TIcons.history, TIcons.history, 'History'),
        const TNavItem(TIcons.user, TIcons.user, 'Profile'),
      ]),
    );
  }
}

void _open(BuildContext context, StaffMeal m, {bool replace = false}) {
  final page = m.stage.index < MealStage.onTheWay.index ? PickupDetailsScreen(id: m.id) : DeliveryDetailsScreen(id: m.id);
  replace ? context.replace<void>(page) : context.push<void>(page);
}

// ============================================================ P2 Home

class PartnerDashboard extends StatelessWidget {
  const PartnerDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.partner;
    final n = p.next;
    final onWay = n?.stage == MealStage.onTheWay;
    final all = p.todays.where((m) => m.stage != MealStage.cancelled).toList();
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: p.refresh,
        child: ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, TSpace.md, TSpace.page, TSpace.xl), children: [
          Row(children: [
            Initials(p.data.name, size: 44),
            const SizedBox(width: TSpace.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Hi, ${p.data.name.split(' ').first}', style: TText.headline),
                Text('${weekday(PartnerState.today)}, ${monthDay(PartnerState.today)}', style: TText.bodySm.muted),
              ]),
            ),
          ]),
          const SizedBox(height: TSpace.lg),
          StaleNotice(p),
          const _DutyCard(),
          const SizedBox(height: TSpace.lg),
          if (n != null)
            HeroCard(
              onTap: () => _open(context, n),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text('NEXT · ${n.slot.label.toUpperCase()}', style: TText.overline.tint(TColors.inversePrimary))),
                  Text(n.ref, style: TText.mono.copyWith(color: TColors.inversePrimary)),
                ]),
                const SizedBox(height: TSpace.sm),
                Text(onWay ? 'Deliver to ${n.customer}' : 'Pick up from ${n.kitchen}', style: TText.headline.tint(Colors.white)),
                const SizedBox(height: TSpace.xxs),
                Text(onWay ? n.address : n.kitchenAddress, style: TText.bodySm.tint(TColors.inversePrimary)),
                const SizedBox(height: TSpace.md),
                Wrap(spacing: TSpace.sm, runSpacing: TSpace.sm, children: [
                  TBadge(n.window ?? n.slot.window, tone: Tone.espresso, icon: TIcons.clock),
                  if (onWay) TBadge(dueText(n), tone: Tone.espresso, icon: TIcons.cash) else TBadge(n.stage.label, tone: Tone.espresso, icon: TIcons.packed),
                ]),
              ]),
            )
          else
            TCard(
              child: Row(children: [
                const IconWell(TIcons.checkCircle, color: TColors.success, background: TColors.successContainer),
                const SizedBox(width: TSpace.md),
                Expanded(child: Text(all.isEmpty ? 'No deliveries for today yet. New ones appear here.' : 'All done for now. New deliveries appear here.', style: TText.titleSm)),
              ]),
            ),
          const SizedBox(height: TSpace.lg),
          StatGrid([
            StatTile(TIcons.package, 'Delivered today', '${p.done.length} of ${all.length}', TColors.primary, onTap: () => PartnerShell.switchTab(context, 1)),
            StatTile(TIcons.bike, 'On the way', '${p.onTheWay.length}', TColors.tertiary, onTap: () => PartnerShell.switchTab(context, 1)),
            StatTile(TIcons.cash, 'Cash in hand', rupees(p.cashInHand), TColors.success),
            StatTile(TIcons.recycle, 'Boxes to take back', '${p.boxesOut.where((m) => m.date.isBefore(PartnerState.today)).length}', TColors.warning, onTap: () => PartnerShell.switchTab(context, 2)),
          ]),
          const SizedBox(height: TSpace.section),
          const SectionHeader.flush('Today by meal'),
          for (final s in MealSlot.values)
            if (all.where((m) => m.slot == s).toList() case final list when list.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: TSpace.sm),
                child: TCard(
                  child: Row(children: [
                    IconWell(s.icon),
                    const SizedBox(width: TSpace.md),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [Expanded(child: Text(s.label, style: TText.titleSm)), Text('${list.where((m) => m.stage.isDone).length} of ${list.length} done', style: TText.label.muted)]),
                        const SizedBox(height: TSpace.sm),
                        SegmentProgress(done: list.where((m) => m.stage.isDone).length, total: list.length),
                      ]),
                    ),
                  ]),
                ),
              ),
          if (p.tomorrow.isNotEmpty) TNotice('${p.tomorrow.length} ${p.tomorrow.length == 1 ? 'delivery' : 'deliveries'} planned for tomorrow.', icon: TIcons.calendar),
        ]),
      ),
    );
  }
}

class _DutyCard extends StatelessWidget {
  const _DutyCard();

  @override
  Widget build(BuildContext context) {
    final p = context.partner;
    final on = p.onDuty;
    void tap() => showTSheet<void>(context,
        title: on ? 'End your duty' : 'Start your duty', subtitle: on ? 'Hand in your cash first' : 'TIFBOX and the kitchens see that you are working', scrollable: true, builder: (_) => on ? const _EndDuty() : const _StartDuty());
    return Semantics(
      toggled: on,
      label: on ? 'You are on duty' : 'You are off duty',
      child: TCard(
        onTap: tap,
        child: Row(children: [
          IconWell(TIcons.power, color: on ? TColors.success : TColors.outline, background: on ? TColors.successContainer : TColors.surfaceContainer),
          const SizedBox(width: TSpace.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(on ? 'On duty' : 'Off duty', style: TText.titleMd.tint(on ? TColors.success : TColors.onSurface)),
              Text(on ? (p.duty == null ? 'Set by TIFBOX' : 'Since ${clock(p.duty!.start)}') : 'Start duty when you are ready to deliver', style: TText.bodySm.muted),
            ]),
          ),
          Switch(value: on, onChanged: (_) => tap()),
        ]),
      ),
    );
  }
}

class _StartDuty extends StatefulWidget {
  const _StartDuty();

  @override
  State<_StartDuty> createState() => _StartDutyState();
}

class _StartDutyState extends State<_StartDuty> {
  final _km = TextEditingController();

  @override
  void dispose() {
    _km.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        TTextField(label: 'Odometer reading in km (optional)', hint: 'For example 12040', icon: TIcons.route, controller: _km, keyboardType: const TextInputType.numberWithOptions(decimal: true), inputFormatters: _amount),
        const SizedBox(height: TSpace.xl),
        BusyButton('Start duty', onPressed: () async {
          final p = context.partnerRead;
          if (await tryAct(context, () => p.act(() => p.api.startDuty(km: num.tryParse(_km.text)))) && context.mounted) Navigator.pop(context);
        }),
      ]);
}

class _EndDuty extends StatefulWidget {
  const _EndDuty();

  @override
  State<_EndDuty> createState() => _EndDutyState();
}

class _EndDutyState extends State<_EndDuty> {
  final _km = TextEditingController();
  final _cash = TextEditingController();
  final _why = TextEditingController();
  String? _err;

  @override
  void dispose() {
    for (final c in [_km, _cash, _why]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.partner;
    final expected = p.cashInHand;
    final cash = num.tryParse(_cash.text);
    final off = cash != null && cash != expected;
    final from = p.duty?.startKm;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (p.onTheWay.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: TSpace.lg), child: TNotice('You still have ${p.onTheWay.length} on the way.', icon: TIcons.alert, tone: Tone.warning)),
      TCard(color: TColors.surfaceLow, shadow: false, child: BillRow('Cash you collected', rupees(expected), bold: true)),
      if (p.duty != null) ...[
        const SizedBox(height: TSpace.lg),
        TTextField(label: 'Cash handed in', hint: 'Enter amount', icon: TIcons.rupee, controller: _cash, keyboardType: const TextInputType.numberWithOptions(decimal: true), inputFormatters: _amount, onChanged: (_) => setState(() => _err = null)),
        if (off) ...[
          const SizedBox(height: TSpace.lg),
          TTextField(label: 'Why is the amount different?', hint: 'For example: change is short by ₹10', icon: TIcons.note, controller: _why, onChanged: (_) => setState(() => _err = null)),
        ],
        const SizedBox(height: TSpace.lg),
        TTextField(
          label: 'Odometer reading in km (optional)',
          helper: from == null ? null : 'You started at $from km',
          icon: TIcons.route,
          controller: _km,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: _amount,
          onChanged: (_) => setState(() => _err = null),
        ),
      ],
      if (_err != null) Padding(padding: const EdgeInsets.only(top: TSpace.md), child: Text(_err!, style: TText.bodySm.tint(TColors.error))),
      const SizedBox(height: TSpace.xl),
      BusyButton('End duty', onPressed: () async {
        final km = num.tryParse(_km.text);
        final err = p.duty == null
            ? null
            : cash == null
                ? 'Enter the cash you handed in. Enter 0 if there was none.'
                : off && _why.text.trim().isEmpty
                    ? 'Please say why the amount is different.'
                    : km != null && from != null && km < from
                        ? 'The odometer cannot be lower than at the start.'
                        : null;
        if (err != null) return setState(() => _err = err);
        if (await tryAct(context, () => p.act(() => p.api.endDuty(km: km, expected: expected, handedIn: cash ?? 0, reason: off ? _why.text.trim() : null))) && context.mounted) Navigator.pop(context);
      }),
    ]);
  }
}

// ============================================================ Delivery card

class DeliveryCard extends StatelessWidget {
  const DeliveryCard(this.m, {super.key});
  final StaffMeal m;

  @override
  Widget build(BuildContext context) {
    final boxes = m.stage.isOpen ? context.partner.boxesToCollect(m).length : 0;
    return TCard(
      onTap: () => _open(context, m),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(m.slot.icon, size: TIcon.sm, color: TColors.primary),
          const SizedBox(width: TSpace.xs),
          Expanded(child: Text(m.when, style: TText.label, overflow: TextOverflow.ellipsis)),
          const SizedBox(width: TSpace.sm),
          TBadge.status(m.stage.label, tone: m.stage.tone),
        ]),
        const SizedBox(height: TSpace.md),
        _Leg(icon: TIcons.store, title: m.kitchen, sub: m.kitchenAddress, done: m.stage.index >= MealStage.onTheWay.index && m.stage != MealStage.cancelled),
        Padding(padding: const EdgeInsets.only(left: 17), child: Container(width: 2, height: 14, color: TColors.outlineVariant)),
        _Leg(icon: TIcons.home, title: m.customer, sub: m.address, done: m.stage.isDone),
        const SizedBox(height: TSpace.md),
        Row(children: [
          Expanded(
            child: Wrap(spacing: TSpace.sm, runSpacing: TSpace.xs, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(m.ref, style: TText.mono),
              if (m.km case final km?) Text('${km.toStringAsFixed(1)} km from kitchen', style: TText.bodySm.muted),
              if (boxes > 0) TBadge(boxes == 1 ? 'Take back 1 box' : 'Take back $boxes boxes', tone: Tone.warning, icon: TIcons.recycle, dense: true),
            ]),
          ),
          if (m.stage.isOpen) ...[const SizedBox(width: TSpace.sm), Text(dueText(m), style: TText.titleSm.tint(m.due > 0 ? TColors.onSurface : TColors.success))],
        ]),
      ]),
    );
  }
}

class _Leg extends StatelessWidget {
  const _Leg({required this.icon, required this.title, required this.sub, required this.done});
  final IconData icon;
  final String title;
  final String sub;
  final bool done;

  @override
  Widget build(BuildContext context) => Row(children: [
        IconWell(done ? TIcons.check : icon, size: 36, color: done ? Colors.white : TColors.primary, background: done ? TColors.success : TColors.secondaryContainer),
        const SizedBox(width: TSpace.md),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TText.titleSm),
            if (sub.isNotEmpty) Text(sub, style: TText.bodySm.muted, maxLines: 2, overflow: TextOverflow.ellipsis),
          ]),
        ),
      ]);
}

// ============================================================ P3 Deliveries

class DeliveriesScreen extends StatefulWidget {
  const DeliveriesScreen({super.key});

  @override
  State<DeliveriesScreen> createState() => _DeliveriesScreenState();
}

class _DeliveriesScreenState extends State<DeliveriesScreen> {
  int _f = 0;

  @override
  Widget build(BuildContext context) {
    final p = context.partner;
    final groups = [('All open', p.active), ('To pick up', p.toPickUp), ('On the way', p.onTheWay), ('Delivered', p.done), ('Not delivered', p.failed), ('Tomorrow', p.tomorrow)];
    final list = groups[_f].$2;
    return Scaffold(
      appBar: TAppBar(title: 'Deliveries', subtitle: '${p.active.length} open · ${p.done.length} delivered today', large: true, showBack: false),
      body: Column(children: [
        ChipRail(labels: [for (final (l, x) in groups) x.isEmpty ? l : '$l (${x.length})'], index: _f, onChanged: (i) => setState(() => _f = i)),
        Expanded(
          child: RefreshIndicator(
            onRefresh: p.refresh,
            child: ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
              StaleNotice(p),
              if (list.isEmpty) const EmptyState(compact: true, icon: TIcons.route, title: 'Nothing here right now', message: 'Kitchens and TIFBOX assign deliveries to you. They appear here by themselves.'),
              for (final m in list) Padding(padding: const EdgeInsets.only(bottom: TSpace.md), child: DeliveryCard(m)),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Shown when a meal was given to another rider while its page was open.
class _Gone extends StatelessWidget {
  const _Gone();

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const TAppBar(title: 'Delivery'),
        body: EmptyState(icon: TIcons.route, title: 'No longer yours', message: 'This delivery was given to someone else.', actionLabel: 'Back', onAction: () => Navigator.pop(context)),
      );
}

const _steps = ['Pick up', 'Deliver', 'Done'];

// ============================================================ P5 Pick up

class PickupDetailsScreen extends StatefulWidget {
  const PickupDetailsScreen({super.key, required this.id});
  final String id;

  @override
  State<PickupDetailsScreen> createState() => _PickupDetailsScreenState();
}

class _PickupDetailsScreenState extends State<PickupDetailsScreen> {
  bool _food = false;
  bool _label = false;
  bool _busy = false;

  Future<void> _pick(StaffMeal m) async {
    setState(() => _busy = true);
    final p = context.partnerRead;
    final ok = await tryAct(context, () => p.act(() => p.api.pickUp(m)));
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok || p.byId(m.id)?.stage == MealStage.onTheWay) await context.replace<void>(DeliveryDetailsScreen(id: m.id));
  }

  @override
  Widget build(BuildContext context) {
    final m = context.partner.byId(widget.id);
    if (m == null) return const _Gone();
    final today = m.date == PartnerState.today;
    final open = m.stage.index < MealStage.onTheWay.index;
    return Scaffold(
      appBar: TAppBar(title: 'Pick up', subtitle: '${m.ref} · ${m.slot.label}'),
      body: ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
        const StepProgress(step: 1, total: 3, labels: _steps),
        const SizedBox(height: TSpace.lg),
        TCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const IconWell(TIcons.store),
              const SizedBox(width: TSpace.md),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(m.kitchen, style: TText.headlineSm),
                  if (m.kitchenAddress.isNotEmpty) Text(m.kitchenAddress, style: TText.bodySm.muted),
                ]),
              ),
            ]),
            const SizedBox(height: TSpace.lg),
            Row(children: [
              Expanded(child: TButton.secondary('Call kitchen', icon: TIcons.phone, size: TButtonSize.md, onPressed: m.kitchenPhone == null ? null : () => callNumber(context, m.kitchenPhone!))),
              const SizedBox(width: TSpace.sm),
              Expanded(child: TButton('Navigate', icon: TIcons.navigation, size: TButtonSize.md, onPressed: () => openMaps(context, m.kitchenMapQuery))),
            ]),
          ]),
        ),
        if (open && today && m.stage != MealStage.packed) ...[
          const SizedBox(height: TSpace.lg),
          TNotice(m.orderAccepted ? 'The kitchen has not marked this as packed yet.' : 'The kitchen has not accepted this order yet.', icon: TIcons.hourglass, tone: Tone.warning),
        ],
        const SizedBox(height: TSpace.lg),
        TCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Check before you go', style: TText.sectionTitle),
            const SizedBox(height: TSpace.sm),
            TCheckTile(value: _food, onChanged: open && today ? (v) => setState(() => _food = v) : null, title: m.title, subtitle: m.plan.isEmpty ? null : m.plan),
            TCheckTile(value: _label, onChanged: open && today ? (v) => setState(() => _label = v) : null, title: 'Box is closed and for ${m.customer}', subtitle: m.ref),
          ]),
        ),
        const SizedBox(height: TSpace.lg),
        TCard(
          child: Row(children: [
            const IconWell(TIcons.home),
            const SizedBox(width: TSpace.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Deliver to ${m.customer}', style: TText.titleSm),
                Text([m.address, if (m.km case final km?) '${km.toStringAsFixed(1)}\u00A0km'].join(' · '), style: TText.bodySm.muted),
              ]),
            ),
          ]),
        ),
      ]),
      bottomNavigationBar: StickyBar(
        top: open && today && !(_food && _label) ? Text('Tick both to confirm the pickup', style: TText.bodySm.muted) : null,
        child: !today
            ? TButton.secondary('Pick up on ${friendlyDate(m.date)}', icon: TIcons.calendar)
            : !open
                ? TButton(m.stage == MealStage.onTheWay ? 'Go to delivery' : m.stage.label, onPressed: m.stage == MealStage.onTheWay ? () => _open(context, m, replace: true) : null)
                : _busy
                    ? const TButton('Saving', loading: true)
                    : SlideToConfirm(label: 'Slide to confirm pickup', enabled: _food && _label, onConfirmed: () => _pick(m)),
      ),
    );
  }
}

// ============================================================ P6 Deliver

class DeliveryDetailsScreen extends StatefulWidget {
  const DeliveryDetailsScreen({super.key, required this.id});
  final String id;

  @override
  State<DeliveryDetailsScreen> createState() => _DeliveryDetailsScreenState();
}

class _DeliveryDetailsScreenState extends State<DeliveryDetailsScreen> {
  bool _arrived = false;

  Future<void> _fail(StaffMeal m) async {
    final reason = await askReason(context, title: 'Could not deliver?', subtitle: 'The meal is cancelled and TIFBOX sees the reason. Call the customer first.', reasons: const ['Customer did not answer', 'Address not found', 'Customer refused the meal', 'Meal was damaged', 'Vehicle problem']);
    if (reason == null || !mounted) return;
    if (!await showTConfirm(context, title: 'Cancel this meal?', message: '$reason. This cannot be undone here.', confirm: 'Yes, not delivered', cancel: 'Go back', destructive: true, icon: TIcons.block) || !mounted) return;
    final p = context.partnerRead;
    if (await tryAct(context, () => p.act(() => p.api.fail(m, reason)), done: 'Marked as not delivered') && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.partner;
    final m = p.byId(widget.id);
    if (m == null) return const _Gone();
    final boxes = p.boxesToCollect(m).length;
    final open = m.stage == MealStage.onTheWay;
    return Scaffold(
      appBar: TAppBar(title: 'Delivery', subtitle: '${m.ref} · ${m.when}'),
      body: ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
        StepProgress(step: m.stage.isDone ? 3 : 2, total: 3, labels: _steps),
        const SizedBox(height: TSpace.lg),
        HeroCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('DELIVER TO', style: TText.overline.tint(TColors.inversePrimary)),
            const SizedBox(height: TSpace.xs),
            Text(m.customer, style: TText.headlineLg.tint(Colors.white)),
            const SizedBox(height: TSpace.xs),
            Text(m.address.isEmpty ? 'No address on this order. Call the customer.' : m.address, style: TText.body.tint(Colors.white)),
            const SizedBox(height: TSpace.lg),
            Row(children: [
              Expanded(child: TButton('Call', icon: TIcons.phone, size: TButtonSize.md, variant: TButtonVariant.secondary, onPressed: m.customerPhone == null ? null : () => callNumber(context, m.customerPhone!))),
              const SizedBox(width: TSpace.sm),
              Expanded(child: TButton('Navigate', icon: TIcons.navigation, size: TButtonSize.md, variant: TButtonVariant.espresso, onPressed: m.mapQuery.isEmpty ? null : () => openMaps(context, m.mapQuery))),
            ]),
          ]),
        ),
        const SizedBox(height: TSpace.lg),
        TCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(m.title, style: TText.sectionTitle),
            Text([m.kitchen, if (m.plan.isNotEmpty) m.plan].join(' · '), style: TText.bodySm.muted),
            const Divider(height: TSpace.xl),
            Row(children: [
              Icon(TIcons.cash, color: m.due > 0 ? TColors.primary : TColors.success),
              const SizedBox(width: TSpace.sm),
              Expanded(child: Text(m.due > 0 ? 'Collect cash' : 'Nothing to collect', style: TText.titleSm)),
              if (m.due > 0) Text(rupees(m.due), style: TText.headlineSm),
            ]),
            if (boxes > 0 && open) ...[
              const SizedBox(height: TSpace.md),
              Row(children: [
                const Icon(TIcons.recycle, color: TColors.warning),
                const SizedBox(width: TSpace.sm),
                Expanded(child: Text(boxes == 1 ? 'Take back 1 empty box' : 'Take back $boxes empty boxes', style: TText.titleSm.tint(TColors.warning))),
              ]),
            ],
          ]),
        ),
        if (open) ...[const SizedBox(height: TSpace.lg), Center(child: TButton.text('Could not deliver', icon: TIcons.block, onPressed: () => _fail(m)))],
      ]),
      bottomNavigationBar: StickyBar(
        child: !open
            ? TButton.secondary([m.stage.label, if (m.deliveredAt != null && m.stage.isDone) 'at ${clock(m.deliveredAt!)}'].join(' '), icon: m.stage.isDone ? TIcons.checkCircle : TIcons.info, onPressed: () => Navigator.pop(context))
            : !_arrived
                ? TButton("I've arrived", icon: TIcons.mapPin, onPressed: () => setState(() => _arrived = true))
                : TButton(m.due > 0 ? 'Collect ${rupees(m.due)} cash' : 'Finish delivery', icon: m.due > 0 ? TIcons.cash : TIcons.check, onPressed: () => context.push<void>(CodCollectionScreen(id: m.id))),
      ),
    );
  }
}

// ============================================================ P7 Cash and boxes

class CodCollectionScreen extends StatefulWidget {
  const CodCollectionScreen({super.key, required this.id});
  final String id;

  @override
  State<CodCollectionScreen> createState() => _CodCollectionScreenState();
}

class _CodCollectionScreenState extends State<CodCollectionScreen> {
  final _received = TextEditingController();
  bool _later = false;
  bool _busy = false;
  late int _boxes = context.partnerRead.boxesToCollect(context.partnerRead.byId(widget.id)!).length;

  @override
  void initState() {
    super.initState();
    _received.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _received.dispose();
    super.dispose();
  }

  Future<void> _finish(StaffMeal m, num cash) async {
    setState(() => _busy = true);
    final p = context.partnerRead;
    final boxes = p.boxesToCollect(m).take(_boxes).toList();
    final ok = await tryAct(context, () => p.act(() => p.api.deliver(m, cash)));
    if (!mounted) return;
    final now = p.byId(m.id);
    if (!ok && now?.stage.isDone != true) {
      setState(() {
        _busy = false;
        // The answer got lost, but the cash is recorded: do not ask for it again.
        if (now != null && now.due < m.due) _received.text = '';
      });
      if (now != null && now.due < m.due) showTSnack(context, '${rupees(m.due - now.due)} is already recorded. ${rupees(now.due)} is still due.');
      return;
    }
    // The meal is delivered. A box that fails to save stays on the Boxes tab.
    var saved = 0;
    if (boxes.isNotEmpty) {
      await tryAct(context, () => p.act(() async {
        for (final b in boxes) {
          await p.api.boxBack(b);
          saved++;
        }
      }));
    }
    if (!mounted) return;
    Navigator.of(context)
      ..pop()
      ..pushReplacement(MaterialPageRoute<void>(builder: (_) => _PartnerSuccess(cash: cash, boxes: saved)));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.partner;
    final m = p.byId(widget.id);
    if (m == null) return const _Gone();
    final out = p.boxesToCollect(m).length;
    final got = num.tryParse(_received.text) ?? 0;
    final change = got - m.due;
    final ok = m.due == 0 || got >= m.due || _later;
    final quick = {m.due, for (final n in [100, 500]) (m.due / n).ceil() * n}.toList()..sort();
    return Scaffold(
      appBar: TAppBar(title: m.due > 0 ? 'Collect cash' : 'Finish delivery', subtitle: '${m.ref} · ${m.customer}'),
      body: ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
        if (m.due > 0) ...[
          HeroCard(
            padding: const EdgeInsets.all(TSpace.xl),
            child: Center(
              child: Column(children: [
                Text('AMOUNT TO COLLECT', style: TText.overline.tint(TColors.inversePrimary)),
                const SizedBox(height: TSpace.xs),
                Text(rupees(m.due), style: TText.displayLg.tint(Colors.white)),
                Text('Cash only', style: TText.bodySm.tint(TColors.inversePrimary)),
              ]),
            ),
          ),
          const SizedBox(height: TSpace.xl),
          TTextField(label: 'Cash received', hint: 'Enter amount', controller: _received, keyboardType: const TextInputType.numberWithOptions(decimal: true), inputFormatters: _amount, icon: TIcons.rupee, enabled: !_busy),
          const SizedBox(height: TSpace.md),
          Wrap(spacing: TSpace.sm, runSpacing: TSpace.sm, children: [
            for (final q in quick) TChip(q == m.due ? 'Exact ${rupees(q)}' : rupees(q), selected: got == q, onTap: _busy ? null : () => _received.text = '$q'),
          ]),
          const SizedBox(height: TSpace.lg),
          if (got >= m.due)
            TNotice(change == 0 ? 'Exact amount received' : 'Return change: ${rupees(change)}', icon: TIcons.checkCircle, tone: Tone.success)
          else ...[
            if (got > 0) ...[TNotice('Short by ${rupees(-change)}', icon: TIcons.alert, tone: Tone.error), const SizedBox(height: TSpace.sm)],
            TCheckTile(value: _later, onChanged: _busy ? null : (v) => setState(() => _later = v), title: 'Customer pays the rest later', subtitle: 'It stays due and is asked for at the next delivery.'),
          ],
          const SizedBox(height: TSpace.lg),
        ],
        if (out > 0)
          TCard(child: CountField(label: 'Empty boxes taken back', subtitle: '$out still with ${m.customer}', value: _boxes, max: out, onChanged: (v) => _busy ? null : setState(() => _boxes = v)))
        else if (m.due == 0)
          const TNotice('Nothing to collect. Hand over the meal and finish.', icon: TIcons.checkCircle, tone: Tone.success),
      ]),
      bottomNavigationBar: StickyBar(
        child: _busy
            ? const TButton('Saving', loading: true)
            : SlideToConfirm(
                label: m.due == 0 ? 'Slide to mark delivered' : (got >= m.due ? 'Slide: cash taken & delivered' : 'Slide: delivered, rest later'),
                color: TColors.success,
                enabled: ok,
                onConfirmed: () => _finish(m, got > m.due ? m.due : got),
              ),
      ),
    );
  }
}

class _PartnerSuccess extends StatelessWidget {
  const _PartnerSuccess({required this.cash, required this.boxes});
  final num cash;
  final int boxes;

  @override
  Widget build(BuildContext context) {
    final p = context.partner;
    final n = p.next;
    return Scaffold(
      backgroundColor: TColors.surface,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(TSpace.page),
          child: Column(children: [
            const Spacer(),
            const SuccessCheck(),
            Text('Delivered!', style: TText.display),
            const SizedBox(height: TSpace.xl),
            TCard(color: TColors.surfaceLow, shadow: false, child: Column(children: [
              BillRow('Cash collected', rupees(cash)),
              if (boxes > 0) BillRow('Boxes taken back', '$boxes'),
              BillRow('Delivered today', '${p.done.length}'),
              BillRow('Cash in hand', rupees(p.cashInHand)),
            ])),
            const Spacer(),
            TButton(n != null ? 'Next delivery' : 'Back to home', icon: n != null ? TIcons.arrowRight : null, onPressed: () => n != null ? _open(context, n, replace: true) : Navigator.pop(context)),
            const SizedBox(height: TSpace.md),
          ]),
        ),
      ),
    );
  }
}

// ============================================================ Boxes

class PartnerBoxesScreen extends StatelessWidget {
  const PartnerBoxesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.partner;
    final counts = p.data.handovers.where((h) => !h.closed && h.given > 0).toList();
    final out = p.boxesOut;
    return Scaffold(
      appBar: const TAppBar(title: 'Tiffin boxes', large: true, showBack: false),
      body: RefreshIndicator(
        onRefresh: p.refresh,
        child: ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
          const SectionHeader.flush('With the kitchens', subtitle: 'Boxes a kitchen gave you, and boxes you bring back'),
          if (counts.isEmpty) const TNotice('No open box counts.', icon: TIcons.checkCircle),
          for (final h in counts)
            Padding(
              padding: const EdgeInsets.only(bottom: TSpace.sm),
              child: TCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.kitchenOf(h), style: TText.titleMd),
                  Text('${friendlyDate(h.date)}, ${h.half}', style: TText.bodySm.muted),
                  const SizedBox(height: TSpace.sm),
                  BillRow('Given to you', '${h.given}'),
                  BillRow('Brought back', '${h.back}'),
                  const SizedBox(height: TSpace.md),
                  if (h.waitsForRider) ...[
                    BusyButton('Yes, I got ${h.given} ${h.given == 1 ? 'box' : 'boxes'}', size: TButtonSize.md, onPressed: () => tryAct(context, () => p.act(() => p.api.confirmReceived(h)), done: 'Confirmed')),
                    const SizedBox(height: TSpace.xs),
                    Text('Wrong number? Ask the kitchen to correct it first.', style: TText.bodySm.muted),
                  ] else
                    TButton.secondary('Bring back boxes', size: TButtonSize.md, onPressed: () => showTSheet<void>(context, title: 'Boxes brought back', subtitle: p.kitchenOf(h), builder: (_) => _ReturnBoxes(h))),
                ]),
              ),
            ),
          const SizedBox(height: TSpace.xl),
          const SectionHeader.flush('With customers', subtitle: 'From your deliveries in the last two weeks'),
          if (out.isEmpty) const TNotice('No boxes are out.', icon: TIcons.checkCircle),
          for (final m in out)
            Padding(
              padding: const EdgeInsets.only(bottom: TSpace.sm),
              child: TCard(
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(m.customer, style: TText.titleSm),
                      Text('${friendlyDate(m.date)}, ${m.slot.label} · ${m.kitchen}', style: TText.bodySm.muted),
                    ]),
                  ),
                  const SizedBox(width: TSpace.sm),
                  BusyButton('Got it back', variant: TButtonVariant.tonal, size: TButtonSize.sm, expand: false, onPressed: () => tryAct(context, () => p.act(() => p.api.boxBack(m)), done: 'Box marked as returned')),
                ]),
              ),
            ),
        ]),
      ),
    );
  }
}

class _ReturnBoxes extends StatefulWidget {
  const _ReturnBoxes(this.h);
  final Handover h;

  @override
  State<_ReturnBoxes> createState() => _ReturnBoxesState();
}

class _ReturnBoxesState extends State<_ReturnBoxes> {
  late int _n = widget.h.given;

  @override
  Widget build(BuildContext context) => Column(children: [
        CountField(label: 'Brought back in total', subtitle: 'Of ${widget.h.given} given to you', value: _n, max: widget.h.given, onChanged: (v) => setState(() => _n = v)),
        const SizedBox(height: TSpace.xl),
        BusyButton('Save', onPressed: () async {
          final p = context.partnerRead;
          if (await tryAct(context, () => p.act(() => p.api.confirmReturned(widget.h, _n))) && context.mounted) Navigator.pop(context);
        }),
      ]);
}

// ============================================================ P8 History

class PartnerHistoryScreen extends StatefulWidget {
  const PartnerHistoryScreen({super.key});

  @override
  State<PartnerHistoryScreen> createState() => _PartnerHistoryScreenState();
}

class _PartnerHistoryScreenState extends State<PartnerHistoryScreen> {
  int _range = 0;

  @override
  Widget build(BuildContext context) {
    final p = context.partner;
    final today = PartnerState.today;
    final from = DateTime(today.year, today.month, today.day - const [0, 6, 14][_range]);
    final list = p.data.meals.where((m) => !m.date.isBefore(from) && !m.date.isAfter(today) && (m.stage.isDone || m.stage == MealStage.cancelled)).toList().reversed.toList();
    final done = list.where((m) => m.stage.isDone).length;
    final cash = p.data.cash.where((c) => !c.at.isBefore(from));
    final days = {for (final m in list) m.date};
    return Scaffold(
      appBar: const TAppBar(title: 'History', large: true, showBack: false),
      body: Column(children: [
        ChipRail(labels: const ['Today', 'Last 7 days', 'Last 2 weeks'], index: _range, onChanged: (i) => setState(() => _range = i)),
        Expanded(
          child: RefreshIndicator(
            onRefresh: p.refresh,
            child: ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
              HeroCard(
                child: Row(children: [
                  for (final (l, v) in [('Delivered', '$done'), ('Not delivered', '${list.length - done}'), ('Cash', rupees(cash.fold<num>(0, (a, c) => a + c.amount)))])
                    Expanded(child: Column(children: [Text(v, style: TText.headline.tint(Colors.white)), Text(l, style: TText.bodySm.tint(TColors.inversePrimary), textAlign: TextAlign.center)])),
                ]),
              ),
              const SizedBox(height: TSpace.xl),
              if (list.isEmpty) const EmptyState(compact: true, icon: TIcons.history, title: 'No finished deliveries', message: 'Deliveries you finish appear here.'),
              for (final d in days) ...[
                SectionHeader.flush(friendlyDate(d), trailing: Text('${rupees(p.cashOn(d))} cash', style: TText.label.muted)),
                for (final m in list.where((m) => m.date == d))
                  Padding(
                    padding: const EdgeInsets.only(bottom: TSpace.sm),
                    child: TCard(
                      child: Row(children: [
                        IconWell(m.slot.icon, color: m.stage.isDone ? TColors.success : TColors.error, background: m.stage.isDone ? TColors.successContainer : TColors.errorContainer),
                        const SizedBox(width: TSpace.md),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(m.customer, style: TText.titleSm),
                            Text([m.ref, m.slot.label, if (m.deliveredAt != null && m.stage.isDone) clock(m.deliveredAt!)].join(' · '), style: TText.bodySm.muted),
                          ]),
                        ),
                        const SizedBox(width: TSpace.sm),
                        TBadge.status(m.stage.isDone ? m.stage.label : 'Not delivered', tone: m.stage.tone),
                      ]),
                    ),
                  ),
                const SizedBox(height: TSpace.md),
              ],
            ]),
          ),
        ),
      ]),
    );
  }
}

// ============================================================ P9 Profile

class PartnerProfileScreen extends StatelessWidget {
  const PartnerProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.partner;
    final d = p.data;
    return Scaffold(
      appBar: const TAppBar(title: 'Profile', large: true, showBack: false),
      body: ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
        TCard(
          child: Row(children: [
            Initials(d.name, size: 64),
            const SizedBox(width: TSpace.lg),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(d.name, style: TText.headlineSm),
                if (d.phone != null) Text(d.phone!, style: TText.bodySm.muted),
              ]),
            ),
          ]),
        ),
        if (p.cashInHand > 0) ...[const SizedBox(height: TSpace.lg), TNotice('Hand it in when you end your duty.', title: 'Cash in hand: ${rupees(p.cashInHand)}', icon: TIcons.bank, tone: Tone.warning)],
        const SizedBox(height: TSpace.lg),
        TCard(
          padding: const EdgeInsets.symmetric(vertical: TSpace.xs),
          child: Column(children: [
            TListTile(icon: TIcons.bike, title: 'Vehicle', subtitle: d.vehicle ?? 'Not set'),
            TListTile(icon: TIcons.mapPin, title: 'Your areas', subtitle: d.areas.isEmpty ? 'Not set' : d.areas.join(', ')),
          ]),
        ),
        const SizedBox(height: TSpace.sm),
        Text('TIFBOX keeps these details. Message support to change them.', style: TText.bodySm.muted),
        const SizedBox(height: TSpace.lg),
        TCard(
          padding: const EdgeInsets.symmetric(vertical: TSpace.xs),
          child: Column(children: [
            TListTile(icon: TIcons.support, title: 'TIFBOX support', subtitle: 'WhatsApp', onTap: () => openWhatsApp(context, supportWhatsApp, text: 'Hi TIFBOX, this is ${d.name}, delivery partner. I need help with ')),
            TListTile(icon: TIcons.sos, title: 'Emergency: call 112', danger: true, onTap: () => callNumber(context, '112')),
          ]),
        ),
        const SizedBox(height: TSpace.xl),
        TButton('Sign out', variant: TButtonVariant.danger, icon: TIcons.logOut, onPressed: () async {
          final ok = await showTConfirm(context, title: 'Sign out?', message: p.onDuty ? 'You are still on duty. End your duty first so your cash is recorded.' : 'You need to sign in again to see your deliveries.', confirm: 'Sign out', destructive: true, icon: TIcons.logOut);
          if (ok) await p.signOut();
        }),
      ]),
    );
  }
}
