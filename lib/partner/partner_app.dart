import 'dart:async';

import '../core/launch.dart';
import '../core/ui.dart';
import '../data/models.dart';
import 'partner_state.dart';

/// Entry widget of the Delivery Partner app: login gate → partner shell.
class PartnerRoot extends StatelessWidget {
  const PartnerRoot({super.key});

  @override
  Widget build(BuildContext context) => context.partner.loggedIn ? const PartnerShell() : const PartnerLoginScreen();
}

String _now() {
  final t = TimeOfDay.now();
  final h = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
  return '$h:${t.minute.toString().padLeft(2, '0')} ${t.period == DayPeriod.am ? 'AM' : 'PM'}';
}

Tone _tone(DeliveryStatus s) => switch (s) {
      DeliveryStatus.assigned => Tone.info,
      DeliveryStatus.accepted => Tone.warning,
      DeliveryStatus.pickedUp => Tone.brand,
      DeliveryStatus.delivered => Tone.success,
    };

// ============================================================ P1 Login

class PartnerLoginScreen extends StatefulWidget {
  const PartnerLoginScreen({super.key});

  @override
  State<PartnerLoginScreen> createState() => _PartnerLoginScreenState();
}

class _PartnerLoginScreenState extends State<PartnerLoginScreen> {
  final _phone = TextEditingController(text: '9800011122');
  bool _otpSent = false;
  bool _busy = false;
  String? _err;

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (!RegExp(r'^[6-9]\d{9}$').hasMatch(_phone.text)) {
      setState(() => _err = 'Enter your registered 10-digit number');
      return;
    }
    setState(() {
      _busy = true;
      _err = null;
    });
    await Future<void>.delayed(const Duration(milliseconds: 700));
    if (mounted) {
      setState(() {
        _busy = false;
        _otpSent = true;
      });
    }
  }

  void _verify(String code) {
    if (code == '000000') {
      setState(() => _err = 'Incorrect code');
      return;
    }
    context.partnerRead.update(() => context.partnerRead.loggedIn = true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: TColors.surface,
        body: Column(children: [
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(gradient: TColors.espressoGradient, borderRadius: BorderRadius.vertical(bottom: Radius.circular(TRadius.xl))),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(TSpace.page, TSpace.lg, TSpace.page, TSpace.xl),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const TifboxLogo(size: 36, light: true),
                    const SizedBox(width: TSpace.sm),
                    const TBadge('PARTNER', tone: Tone.brand),
                    const Spacer(),
                    if (Navigator.of(context).canPop()) TIconButton(Icons.close_rounded, edge: TButtonEdge.end, tooltip: 'Close', onPressed: () => Navigator.pop(context)),
                  ]),
                  const SizedBox(height: TSpace.xl),
                  const Icon(Icons.two_wheeler_rounded, size: TIcon.xxl, color: TColors.inversePrimary),
                  const SizedBox(height: TSpace.md),
                  Text('Deliver happiness,\none tiffin at a time.', style: TText.display.tint(Colors.white)),
                  const SizedBox(height: TSpace.sm),
                  Text('Sign in with your registered mobile number to see today\'s deliveries.', style: TText.body.tint(TColors.darkOnSurfaceVariant)),
                ]),
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(TSpace.page),
              child: AnimatedSwitcher(
                duration: TMotion.surfaceEnter,
                child: !_otpSent
                    ? Column(key: const ValueKey('p'), crossAxisAlignment: CrossAxisAlignment.start, children: [
                        TTextField(label: 'Registered Mobile Number', prefixText: '+91', icon: Icons.phone_android_rounded, controller: _phone, keyboardType: TextInputType.phone),
                        if (_err != null) Padding(padding: const EdgeInsets.only(top: TSpace.sm), child: Text(_err!, style: TText.bodySm.tint(TColors.error))),
                        const SizedBox(height: TSpace.xl),
                        TButton('Send OTP', loading: _busy, onPressed: _send),
                        const SizedBox(height: TSpace.md),
                        Center(child: TButton.text('New partner? Apply to deliver', onPressed: () => showTSnack(context, 'Our team will call you within 24 hours'))),
                      ])
                    : Column(key: const ValueKey('o'), crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Enter OTP sent to +91 ${_phone.text}', style: TText.titleMd),
                        TButton.text('Change number', onPressed: () => setState(() => _otpSent = false)),
                        const SizedBox(height: TSpace.md),
                        OtpInput(error: _err, onCompleted: _verify, onChanged: (_) => setState(() => _err = null)),
                        const SizedBox(height: TSpace.lg),
                        Text('Demo: any 6 digits; 000000 shows the error.', style: TText.bodySm.muted),
                      ]),
              ),
            ),
          ),
        ]),
      );
}

// ============================================================ Shell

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
    return Scaffold(
      body: IndexedStack(index: _i, children: const [PartnerDashboard(), TodayDeliveriesScreen(), AssignedOrdersScreen(), PartnerHistoryScreen(), PartnerProfileScreen()]),
      bottomNavigationBar: TBottomNav(index: _i, onTap: (i) => setState(() => _i = i), items: [
        const TNavItem(Icons.space_dashboard_outlined, Icons.space_dashboard_rounded, 'Dashboard'),
        TNavItem(Icons.route_outlined, Icons.route_rounded, 'Today', badge: p.active.length),
        TNavItem(Icons.assignment_outlined, Icons.assignment_rounded, 'Assigned', badge: p.assigned.length),
        const TNavItem(Icons.history_rounded, Icons.history_rounded, 'History'),
        const TNavItem(Icons.person_outline_rounded, Icons.person_rounded, 'Profile'),
      ]),
    );
  }
}

// ============================================================ P2 Dashboard

class PartnerDashboard extends StatelessWidget {
  const PartnerDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.partner;
    final total = p.deliveries.length;
    final n = p.next;
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: () => Future<void>.delayed(const Duration(milliseconds: 800)),
        child: ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, TSpace.md, TSpace.page, TSpace.xl), children: [
          Row(children: [
            Initials(p.name, size: 44),
            const SizedBox(width: TSpace.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Hi, ${p.name.split(' ').first}', style: TText.headline),
                Row(children: [
                  Text('${p.partnerId} · ', style: TText.bodySm.muted),
                  RatingPill(p.rating, inline: true),
                ]),
              ]),
            ),
            TIconButton(Icons.notifications_rounded, edge: TButtonEdge.end, tooltip: 'Alerts', dot: p.assigned.isNotEmpty, onPressed: () => PartnerShell.switchTab(context, 2)),
          ]),
          const SizedBox(height: TSpace.lg),
          // Online toggle
          Semantics(
            toggled: p.online,
            label: p.online ? 'You are online' : 'You are offline',
            child: TCard(
              color: p.online ? TColors.successContainer : TColors.surfaceHigh,
              shadow: false,
              onTap: () => p.update(() => p.online = !p.online),
              child: Row(children: [
                p.online ? const SizedBox(width: TIcon.lg, child: Center(child: PulseDot(color: TColors.success))) : const Icon(Icons.power_settings_new_rounded, color: TColors.outline),
                const SizedBox(width: TSpace.md),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p.online ? 'You are Online' : 'You are Offline', style: TText.titleMd.tint(p.online ? TColors.success : TColors.onSurface)),
                    Text(p.online ? 'Receiving new tiffin assignments' : 'Go online to receive assignments', style: TText.bodySm.muted),
                  ]),
                ),
                Switch(value: p.online, onChanged: (v) => p.update(() => p.online = v)),
              ]),
            ),
          ),
          const SizedBox(height: TSpace.lg),
          // Next task
          if (n != null)
            EspressoCard(
              onTap: () => context.push(n.status == DeliveryStatus.accepted ? PickupDetailsScreen(id: n.id) : DeliveryDetailsScreen(id: n.id)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Text('NEXT TASK · ${n.slot.label.toUpperCase()}', style: TText.overline.tint(TColors.inversePrimary)),
                  const Spacer(),
                  Text('#${n.orderId}', style: TText.mono.copyWith(color: TColors.inversePrimary)),
                ]),
                const SizedBox(height: TSpace.sm),
                Text(n.status == DeliveryStatus.accepted ? 'Pick up from ${n.kitchen}' : 'Deliver to ${n.customer}', style: TText.headline.tint(Colors.white)),
                const SizedBox(height: TSpace.xxs),
                Text(n.status == DeliveryStatus.accepted ? n.kitchenAddress : n.address, style: TText.bodySm.tint(TColors.inversePrimary)),
                const SizedBox(height: TSpace.md),
                Row(children: [
                  Expanded(
                    child: Wrap(spacing: TSpace.sm, runSpacing: TSpace.sm, children: [
                      TBadge('${n.distanceKm} km', tone: Tone.brand, icon: Icons.near_me_rounded),
                      TBadge(n.window, tone: Tone.espresso, icon: Icons.schedule_rounded),
                    ]),
                  ),
                  if (n.cod > 0) ...[const SizedBox(width: TSpace.sm), Text('COD ${rupees(n.cod)}', style: TText.titleSm.tint(Colors.white))],
                ]),
              ]),
            )
          else
            TCard(
              child: Row(children: [
                const IconWell(Icons.check_circle_rounded, color: TColors.success, background: TColors.successContainer),
                const SizedBox(width: TSpace.md),
                Expanded(child: Text(p.assigned.isEmpty ? 'All caught up! New assignments appear here.' : '${p.assigned.length} new assignment(s) waiting', style: TText.titleSm)),
              ]),
            ),
          const SizedBox(height: TSpace.lg),
          // Stats grid
          GridView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            // Fixed height that follows the text size, not the phone width.
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: TSpace.md,
              crossAxisSpacing: TSpace.md,
              mainAxisExtent: 64 + MediaQuery.textScalerOf(context).scale(44),
            ),
            children: [
              _StatTile(Icons.inventory_2_rounded, 'Deliveries', '${p.done.length}/$total', TColors.primary),
              _StatTile(Icons.payments_rounded, 'COD collected', rupees(p.codCollected), TColors.success),
              _StatTile(Icons.account_balance_wallet_rounded, "Today's earnings", rupees(p.earnings), TColors.tertiary),
              _StatTile(Icons.recycling_rounded, 'Tiffins collected', '${p.tiffinsCollected}', TColors.warning),
            ],
          ),
          const SizedBox(height: TSpace.lg),
          const SectionHeader('Today by slot', padding: EdgeInsets.zero),
          for (final s in MealSlot.values)
            Builder(builder: (context) {
              final list = p.deliveries.where((d) => d.slot == s).toList();
              final d = list.where((x) => x.status == DeliveryStatus.delivered).length;
              return Padding(
                padding: const EdgeInsets.only(bottom: TSpace.sm),
                child: TCard(
                  padding: const EdgeInsets.all(TSpace.lg),
                  child: Row(children: [
                    IconWell(s.icon),
                    const SizedBox(width: TSpace.md),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [Text(s.label, style: TText.titleSm), const Spacer(), Text('$d/${list.length} done', style: TText.label.muted)]),
                        const SizedBox(height: TSpace.sm),
                        if (list.isEmpty) Text('No deliveries', style: TText.bodySm.muted) else SegmentProgress(done: d, total: list.length),
                      ]),
                    ),
                  ]),
                ),
              );
            }),
          if (p.codPending > 0) ...[
            const SizedBox(height: TSpace.md),
            TNotice('${rupees(p.codPending)} COD still to collect on active deliveries.', tone: Tone.warning),
          ],
        ]),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile(this.icon, this.label, this.value, this.color);
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) => TCard(
        padding: const EdgeInsets.all(TSpace.lg),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Icon(icon, color: color),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(value, style: TText.headline),
            Text(label, style: TText.bodySm.muted),
          ]),
        ]),
      );
}

// ============================================================ Delivery card

class DeliveryCard extends StatelessWidget {
  const DeliveryCard(this.d, {super.key, this.actions});
  final Delivery d;
  final Widget? actions;

  @override
  Widget build(BuildContext context) => TCard(
        onTap: () => context.push(switch (d.status) {
          DeliveryStatus.accepted || DeliveryStatus.assigned => PickupDetailsScreen(id: d.id),
          _ => DeliveryDetailsScreen(id: d.id),
        }),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(d.slot.icon, size: TIcon.sm, color: TColors.primary),
            const SizedBox(width: TSpace.xs),
            Expanded(child: Text('${d.slot.label} · ${d.window}', style: TText.label, overflow: TextOverflow.ellipsis)),
            const SizedBox(width: TSpace.sm),
            TBadge.status(d.status.label, tone: _tone(d.status)),
          ]),
          const SizedBox(height: TSpace.md),
          _Leg(icon: Icons.storefront_rounded, title: d.kitchen, sub: d.kitchenAddress, done: d.status.index >= DeliveryStatus.pickedUp.index),
          Padding(padding: const EdgeInsets.only(left: 17), child: Container(width: 2, height: 14, color: TColors.outlineVariant)),
          _Leg(icon: Icons.home_rounded, title: d.customer, sub: d.address, done: d.status == DeliveryStatus.delivered),
          const SizedBox(height: TSpace.md),
          Row(children: [
            Expanded(
              child: Wrap(spacing: TSpace.sm, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text('#${d.orderId}', style: TText.mono),
                Text('· ${d.distanceKm} km', style: TText.bodySm.muted),
                if (d.collectTiffin) const TBadge('Collect tiffin', tone: Tone.warning, icon: Icons.recycling_rounded, dense: true),
              ]),
            ),
            const SizedBox(width: TSpace.sm),
            Text(d.cod > 0 ? 'COD ${rupees(d.cod)}' : 'Prepaid', style: TText.titleSm.tint(d.cod > 0 ? TColors.onSurface : TColors.success)),
          ]),
          if (actions != null) ...[const SizedBox(height: TSpace.md), actions!],
        ]),
      );
}

class _Leg extends StatelessWidget {
  const _Leg({required this.icon, required this.title, required this.sub, required this.done});
  final IconData icon;
  final String title;
  final String sub;
  final bool done;

  @override
  Widget build(BuildContext context) => Row(children: [
        IconWell(done ? Icons.check_rounded : icon, size: 36, color: done ? Colors.white : TColors.primary, background: done ? TColors.success : TColors.surfaceContainer),
        const SizedBox(width: TSpace.md),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TText.titleSm),
            Text(sub, style: TText.bodySm.muted, maxLines: 2, overflow: TextOverflow.ellipsis),
          ]),
        ),
      ]);
}

// ============================================================ P3 Today's deliveries

class TodayDeliveriesScreen extends StatefulWidget {
  const TodayDeliveriesScreen({super.key});

  @override
  State<TodayDeliveriesScreen> createState() => _TodayDeliveriesScreenState();
}

class _TodayDeliveriesScreenState extends State<TodayDeliveriesScreen> {
  String _f = 'Active';

  @override
  Widget build(BuildContext context) {
    final p = context.partner;
    final list = switch (_f) {
      'Active' => p.active,
      'To Pickup' => p.deliveries.where((d) => d.status == DeliveryStatus.accepted).toList(),
      'On the way' => p.deliveries.where((d) => d.status == DeliveryStatus.pickedUp).toList(),
      _ => p.done,
    };
    return Scaffold(
      appBar: TAppBar(title: "Today's Deliveries", subtitle: '${p.active.length} active · ${p.done.length} done', large: true, showBack: false),
      body: Column(children: [
        SizedBox(
          height: 52,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(TSpace.page, TSpace.xs, TSpace.page, TSpace.md), children: [
            for (final f in const ['Active', 'To Pickup', 'On the way', 'Delivered']) ...[TChip(f, selected: _f == f, onTap: () => setState(() => _f = f)), const SizedBox(width: TSpace.sm)],
          ]),
        ),
        Expanded(
          child: list.isEmpty
              ? EmptyState(
                  icon: _f == 'Delivered' ? Icons.inventory_2_rounded : Icons.route_rounded,
                  title: _f == 'Delivered' ? 'No deliveries completed yet' : 'Nothing here right now',
                  message: _f == 'Delivered' ? 'Completed drops show up here with COD totals.' : 'Accept new orders from the Assigned tab.',
                  actionLabel: _f == 'Delivered' ? null : 'View assigned',
                  onAction: () => PartnerShell.switchTab(context, 2),
                )
              : RefreshIndicator(
                  onRefresh: () => Future<void>.delayed(const Duration(milliseconds: 800)),
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl),
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const SizedBox(height: TSpace.md),
                    itemBuilder: (_, i) => DeliveryCard(list[i]),
                  ),
                ),
        ),
      ]),
    );
  }
}

// ============================================================ P4 Assigned orders

class AssignedOrdersScreen extends StatelessWidget {
  const AssignedOrdersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.partner;
    final list = p.assigned;
    return Scaffold(
      appBar: TAppBar(title: 'Assigned Orders', subtitle: 'Accept within 60 seconds', large: true, showBack: false),
      body: !p.online
          ? EmptyState(icon: Icons.power_settings_new_rounded, title: "You're offline", message: 'Go online to start receiving tiffin assignments near you.', actionLabel: 'Go online', onAction: () => p.update(() => p.online = true))
          : list.isEmpty
              ? const EmptyState(icon: Icons.assignment_turned_in_rounded, title: 'No new assignments', message: "We'll buzz you when a kitchen near you has a tiffin ready.")
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl),
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(height: TSpace.md),
                  itemBuilder: (_, i) => _AssignmentCard(list[i]),
                ),
    );
  }
}

class _AssignmentCard extends StatefulWidget {
  const _AssignmentCard(this.d);
  final Delivery d;

  @override
  State<_AssignmentCard> createState() => _AssignmentCardState();
}

class _AssignmentCardState extends State<_AssignmentCard> {
  int _left = 60;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_left <= 1) _t?.cancel();
      setState(() => _left = (_left - 1).clamp(0, 60));
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.d;
    final p = context.partnerRead;
    return DeliveryCard(
      d,
      actions: Column(children: [
        Row(children: [
          TProgressRing(_left / 60, size: 28, stroke: 3, color: _left < 15 ? TColors.error : TColors.primary),
          const SizedBox(width: TSpace.sm),
          Text(_left > 0 ? '${_left}s to accept · earn ${rupees(d.earning)}' : 'Expired: reassigning', style: TText.label.tint(_left < 15 ? TColors.error : TColors.onSurfaceVariant)),
        ]),
        const SizedBox(height: TSpace.md),
        Row(children: [
          Expanded(
            child: TButton('Reject', variant: TButtonVariant.danger, size: TButtonSize.md, onPressed: () async {
              final ok = await showTConfirm(context, title: 'Reject this order?', message: 'Frequent rejections lower your priority for new orders.', confirm: 'Reject', destructive: true, icon: Icons.block_rounded);
              if (ok) p.reject(d.id);
            }),
          ),
          const SizedBox(width: TSpace.sm),
          Expanded(
            flex: 2,
            child: TButton('Accept Order', size: TButtonSize.md, icon: Icons.check_rounded, onPressed: _left == 0
                ? null
                : () {
                    p.setStatus(d.id, DeliveryStatus.accepted);
                    showTSnack(context, 'Accepted. Head to ${d.kitchen}', tone: SnackTone.success, action: 'Navigate', onAction: () => openMaps(context, d.kitchenAddress));
                  }),
          ),
        ]),
      ]),
    );
  }
}

// ============================================================ P5 Pickup details

class PickupDetailsScreen extends StatefulWidget {
  const PickupDetailsScreen({super.key, required this.id});
  final String id;

  @override
  State<PickupDetailsScreen> createState() => _PickupDetailsScreenState();
}

class _PickupDetailsScreenState extends State<PickupDetailsScreen> {
  final _checked = <int>{};
  bool _sealed = false;

  @override
  Widget build(BuildContext context) {
    final p = context.partner;
    final d = p.byId(widget.id);
    final allChecked = _checked.length == d.items.length && _sealed;
    return Scaffold(
      appBar: TAppBar(title: 'Pickup Details', subtitle: '#${d.orderId} · ${d.slot.label}'),
      body: ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
        const StepProgress(step: 1, total: 3, labels: ['Pickup', 'Deliver', 'Collect']),
        const SizedBox(height: TSpace.lg),
        TCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const IconWell(Icons.storefront_rounded),
              const SizedBox(width: TSpace.md),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(d.kitchen, style: TText.headlineSm),
                  Text(d.kitchenAddress, style: TText.bodySm.muted),
                ]),
              ),
            ]),
            const SizedBox(height: TSpace.lg),
            Row(children: [
              Expanded(child: TButton.secondary('Call Kitchen', icon: Icons.call_rounded, size: TButtonSize.md, onPressed: () => callNumber(context, '+919876543210'))),
              const SizedBox(width: TSpace.sm),
              Expanded(child: TButton('Navigate', icon: Icons.navigation_rounded, size: TButtonSize.md, onPressed: () => openMaps(context, '${d.kitchen} ${d.kitchenAddress} Bengaluru'))),
            ]),
          ]),
        ),
        const SizedBox(height: TSpace.lg),
        TCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text('Pickup Checklist', style: TText.sectionTitle),
              const Spacer(),
              Text('Ready by ${d.window.split('–').first.trim()}', style: TText.label.brand),
            ]),
            const SizedBox(height: TSpace.sm),
            for (var i = 0; i < d.items.length; i++)
              TCheckTile(
                value: _checked.contains(i),
                onChanged: (v) => setState(() => v ? _checked.add(i) : _checked.remove(i)),
                title: d.items[i],
                subtitle: 'Steel tiffin · labelled #${d.orderId}',
              ),
            TCheckTile(value: _sealed, onChanged: (v) => setState(() => _sealed = v), title: 'Tiffin bag sealed & hot'),
          ]),
        ),
        const SizedBox(height: TSpace.lg),
        TCard(
          padding: const EdgeInsets.all(TSpace.lg),
          child: Row(children: [
            const IconWell(Icons.home_rounded),
            const SizedBox(width: TSpace.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Drop: ${d.customer}', style: TText.titleSm),
                Text('${d.address} · ${d.distanceKm}\u00A0km', style: TText.bodySm.muted),
              ]),
            ),
          ]),
        ),
      ]),
      bottomNavigationBar: StickyBar(
        top: !allChecked ? Text('Tick every item to confirm pickup', style: TText.bodySm.muted) : null,
        child: d.status == DeliveryStatus.assigned
            ? TButton('Accept Order First', onPressed: () => p.setStatus(d.id, DeliveryStatus.accepted))
            : SlideToConfirm(
                label: 'Slide to confirm pickup',
                enabled: allChecked,
                onConfirmed: () {
                  p.setStatus(d.id, DeliveryStatus.pickedUp);
                  context.replace(DeliveryDetailsScreen(id: d.id));
                },
              ),
      ),
    );
  }
}

// ============================================================ P6 Delivery details

class DeliveryDetailsScreen extends StatefulWidget {
  const DeliveryDetailsScreen({super.key, required this.id});
  final String id;

  @override
  State<DeliveryDetailsScreen> createState() => _DeliveryDetailsScreenState();
}

class _DeliveryDetailsScreenState extends State<DeliveryDetailsScreen> {
  bool _arrived = false;

  @override
  Widget build(BuildContext context) {
    final p = context.partner;
    final d = p.byId(widget.id);
    final delivered = d.status == DeliveryStatus.delivered;
    return Scaffold(
      appBar: TAppBar(title: 'Delivery Details', subtitle: '#${d.orderId} · ${d.slot.label} · ${d.window}'),
      body: ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
        StepProgress(step: delivered ? 3 : 2, total: 3, labels: const ['Pickup', 'Deliver', 'Collect']),
        const SizedBox(height: TSpace.lg),
        EspressoCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('DELIVER TO', style: TText.overline.tint(TColors.inversePrimary)),
            const SizedBox(height: TSpace.xs),
            Text(d.customer, style: TText.headlineLg.tint(Colors.white)),
            const SizedBox(height: TSpace.xs),
            Text(d.address, style: TText.body.tint(Colors.white)),
            Text('Landmark: ${d.landmark}', style: TText.bodySm.tint(TColors.inversePrimary)),
            const SizedBox(height: TSpace.lg),
            Row(children: [
              Expanded(child: TButton('Call', icon: Icons.call_rounded, size: TButtonSize.md, variant: TButtonVariant.secondary, onPressed: () => callNumber(context, d.customerPhone))),
              const SizedBox(width: TSpace.sm),
              Expanded(child: TButton('Navigate', icon: Icons.navigation_rounded, size: TButtonSize.md, onPressed: () => openMaps(context, '${d.address} Bengaluru'))),
            ]),
          ]),
        ),
        if (d.notes != null) ...[
          const SizedBox(height: TSpace.lg),
          TNotice('Customer note: ${d.notes}', icon: Icons.sticky_note_2_rounded),
        ],
        const SizedBox(height: TSpace.lg),
        TCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Order Items', style: TText.sectionTitle),
            const SizedBox(height: TSpace.sm),
            for (final it in d.items) Padding(padding: const EdgeInsets.symmetric(vertical: TSpace.xs), child: Row(children: [const VegMark(veg: true), const SizedBox(width: TSpace.sm), Text(it, style: TText.titleSm)])),
            const Divider(height: TSpace.xl),
            Row(children: [
              const Icon(Icons.payments_rounded, color: TColors.primary),
              const SizedBox(width: TSpace.sm),
              Expanded(child: Text(d.cod > 0 ? 'Collect cash on delivery' : 'Prepaid via subscription', style: TText.titleSm)),
              Text(d.cod > 0 ? rupees(d.cod) : '₹0', style: TText.headlineSm),
            ]),
            if (d.collectTiffin) ...[
              const SizedBox(height: TSpace.md),
              Row(children: [
                const Icon(Icons.recycling_rounded, color: TColors.warning),
                const SizedBox(width: TSpace.sm),
                Expanded(child: Text('Collect previous empty tiffin', style: TText.titleSm.tint(TColors.warning))),
              ]),
            ],
          ]),
        ),
      ]),
      bottomNavigationBar: StickyBar(
        child: delivered
            ? TButton.secondary('Delivered at ${d.completedAt ?? ''}', icon: Icons.check_circle_rounded, onPressed: () => Navigator.pop(context))
            : !_arrived
                ? TButton("I've Arrived", icon: Icons.location_on_rounded, onPressed: () => setState(() => _arrived = true))
                : d.cod > 0
                    ? TButton('Collect ${rupees(d.cod)} Cash', icon: Icons.payments_rounded, onPressed: () => context.push(CodCollectionScreen(id: d.id)))
                    : SlideToConfirm(
                        label: 'Slide to mark delivered',
                        color: TColors.success,
                        onConfirmed: () {
                          p.setStatus(d.id, DeliveryStatus.delivered, at: _now());
                          if (d.collectTiffin) p.update(() => p.tiffinsCollected++);
                          context.replace(const _PartnerSuccess(amount: 0));
                        },
                      ),
      ),
    );
  }
}

// ============================================================ P7 COD collection

class CodCollectionScreen extends StatefulWidget {
  const CodCollectionScreen({super.key, required this.id});
  final String id;

  @override
  State<CodCollectionScreen> createState() => _CodCollectionScreenState();
}

class _CodCollectionScreenState extends State<CodCollectionScreen> {
  late final _received = TextEditingController();
  bool _tiffin = true;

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

  @override
  Widget build(BuildContext context) {
    final p = context.partner;
    final d = p.byId(widget.id);
    final got = int.tryParse(_received.text) ?? 0;
    final change = got - d.cod;
    final ok = got >= d.cod;
    final quick = {d.cod, ((d.cod / 100).ceil() * 100), 500}.where((v) => v >= d.cod).toList()..sort();
    return Scaffold(
      appBar: TAppBar(title: 'COD Collection', subtitle: '#${d.orderId} · ${d.customer}'),
      body: ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
        const StepProgress(step: 3, total: 3, labels: ['Pickup', 'Deliver', 'Collect']),
        const SizedBox(height: TSpace.lg),
        EspressoCard(
          padding: const EdgeInsets.all(TSpace.xl),
          child: Column(children: [
            Text('AMOUNT TO COLLECT', style: TText.overline.tint(TColors.inversePrimary)),
            const SizedBox(height: TSpace.xs),
            Text(rupees(d.cod), style: TText.displayLg.tint(Colors.white)),
            Text('${d.items.join(', ')} · Cash only', style: TText.bodySm.tint(TColors.inversePrimary)),
          ]),
        ),
        const SizedBox(height: TSpace.xl),
        TTextField(label: 'Cash received', hint: 'Enter amount', controller: _received, keyboardType: TextInputType.number, icon: Icons.currency_rupee_rounded),
        const SizedBox(height: TSpace.md),
        Wrap(spacing: TSpace.sm, children: [
          for (final q in quick) TChip(q == d.cod ? 'Exact ${rupees(q)}' : rupees(q), selected: got == q, onTap: () => _received.text = '$q'),
        ]),
        const SizedBox(height: TSpace.lg),
        AnimatedSwitcher(
          duration: TMotion.stateChange,
          child: got == 0
              ? const SizedBox.shrink()
              : TNotice(
                  ok ? (change == 0 ? 'Exact amount received' : 'Return change: ${rupees(change)}') : 'Short by ${rupees(-change)}',
                  key: ValueKey(ok),
                  icon: ok ? Icons.check_circle_rounded : Icons.error_rounded,
                  tone: ok ? Tone.success : Tone.error,
                ),
        ),
        if (d.collectTiffin) ...[
          const SizedBox(height: TSpace.lg),
          TCard(
            padding: EdgeInsets.zero,
            child: TSwitchTile(
              value: _tiffin,
              onChanged: (v) => setState(() => _tiffin = v),
              title: 'Empty tiffin collected',
              subtitle: 'Previous steel box returned by customer',
              leading: const IconWell(Icons.recycling_rounded, color: TColors.warning, background: TColors.warningContainer),
            ),
          ),
        ],
      ]),
      bottomNavigationBar: StickyBar(
        child: SlideToConfirm(
          label: 'Slide: cash collected & delivered',
          color: TColors.success,
          enabled: ok,
          onConfirmed: () {
            p.setStatus(d.id, DeliveryStatus.delivered, at: _now());
            if (d.collectTiffin && _tiffin) p.update(() => p.tiffinsCollected++);
            Navigator.of(context)
              ..pop()
              ..pushReplacement(MaterialPageRoute(builder: (_) => _PartnerSuccess(amount: d.cod)));
          },
        ),
      ),
    );
  }
}

class _PartnerSuccess extends StatelessWidget {
  const _PartnerSuccess({required this.amount});
  final int amount;

  @override
  Widget build(BuildContext context) {
    final p = context.partner;
    return Scaffold(
      backgroundColor: TColors.surface,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(TSpace.page),
          child: Column(children: [
            const Spacer(),
            const SuccessCheck(),
            Text('Delivered!', style: TText.display),
            const SizedBox(height: TSpace.sm),
            Text(amount > 0 ? '${rupees(amount)} cash collected. Great job!' : 'Tiffin delivered. Great job!', style: TText.bodyLg.muted),
            const SizedBox(height: TSpace.xl),
            TCard(color: TColors.surfaceLow, shadow: false, child: Column(children: [
              BillRow('Deliveries today', '${p.done.length}/${p.deliveries.length}'),
              BillRow('COD in hand', rupees(p.codCollected)),
              BillRow('Earnings today', rupees(p.earnings), valueColor: TColors.success),
            ])),
            const Spacer(),
            TButton(p.next != null ? 'Next Delivery' : 'Back to Dashboard', icon: p.next != null ? Icons.arrow_forward_rounded : null, onPressed: () {
              final n = p.next;
              if (n != null) {
                context.replace(n.status == DeliveryStatus.accepted ? PickupDetailsScreen(id: n.id) : DeliveryDetailsScreen(id: n.id));
              } else {
                Navigator.pop(context);
              }
            }),
            const SizedBox(height: TSpace.md),
          ]),
        ),
      ),
    );
  }
}

// ============================================================ P8 History

class PartnerHistoryScreen extends StatefulWidget {
  const PartnerHistoryScreen({super.key});

  @override
  State<PartnerHistoryScreen> createState() => _PartnerHistoryScreenState();
}

class _PartnerHistoryScreenState extends State<PartnerHistoryScreen> {
  String _range = 'Today';

  static const _past = [
    ('Yesterday', 14, 2380, 490),
    ('Dec 18', 12, 1960, 420),
    ('Dec 17', 15, 2610, 525),
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.partner;
    final todayRows = p.done;
    return Scaffold(
      appBar: const TAppBar(title: 'History', large: true, showBack: false),
      body: ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
        Row(children: [for (final r in const ['Today', 'This week']) ...[TChip(r, selected: _range == r, onTap: () => setState(() => _range = r)), const SizedBox(width: TSpace.sm)]]),
        const SizedBox(height: TSpace.lg),
        EspressoCard(
          child: Row(children: [
            for (final (l, v) in [
              ('Deliveries', _range == 'Today' ? '${p.done.length}' : '${p.done.length + 41}'),
              ('COD', _range == 'Today' ? rupees(p.codCollected) : rupees(p.codCollected + 6950)),
              ('Earned', _range == 'Today' ? rupees(p.earnings) : rupees(p.earnings + 1435)),
            ])
              Expanded(child: Column(children: [Text(v, style: TText.headline.tint(Colors.white)), Text(l, style: TText.bodySm.tint(TColors.inversePrimary))])),
          ]),
        ),
        const SizedBox(height: TSpace.xl),
        if (_range == 'Today') ...[
          if (todayRows.isEmpty) const EmptyState(compact: true, icon: Icons.history_rounded, title: 'No completed deliveries yet', message: 'Finished drops appear here.'),
          for (final d in todayRows)
            Padding(
              padding: const EdgeInsets.only(bottom: TSpace.sm),
              child: TCard(
                padding: const EdgeInsets.all(TSpace.lg),
                child: Row(children: [
                  IconWell(d.slot.icon, color: TColors.success, background: TColors.successContainer),
                  const SizedBox(width: TSpace.md),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(d.customer, style: TText.titleSm),
                      Text('#${d.orderId} · ${d.slot.label} · ${d.completedAt ?? ''}', style: TText.bodySm.muted),
                    ]),
                  ),
                  Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(d.cod > 0 ? rupees(d.cod) : 'Prepaid', style: TText.titleSm),
                    Text('+${rupees(d.earning)}', style: TText.bodySm.tint(TColors.success)),
                  ]),
                ]),
              ),
            ),
        ] else
          for (final (day, n, cod, earn) in _past)
            Padding(
              padding: const EdgeInsets.only(bottom: TSpace.sm),
              child: TCard(
                padding: const EdgeInsets.all(TSpace.lg),
                child: Row(children: [
                  const IconWell(Icons.calendar_today_rounded),
                  const SizedBox(width: TSpace.md),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(day, style: TText.titleSm), Text('$n deliveries · COD ${rupees(cod)}', style: TText.bodySm.muted)])),
                  Text('+${rupees(earn)}', style: TText.titleSm.tint(TColors.success)),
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
    return Scaffold(
      appBar: const TAppBar(title: 'Profile', large: true, showBack: false),
      body: ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
        TCard(
          child: Row(children: [
            Initials(p.name, size: 64),
            const SizedBox(width: TSpace.lg),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.name, style: TText.headlineSm),
                Text('${p.partnerId} · ${p.phone}', style: TText.bodySm.muted),
                const SizedBox(height: TSpace.sm),
                Row(children: [RatingPill(p.rating), const SizedBox(width: TSpace.sm), const TBadge('Verified Partner', tone: Tone.success, icon: Icons.verified_rounded, dense: true)]),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: TSpace.lg),
        TNotice('Deposit at the hub by 10:30 PM tonight', title: 'COD to deposit: ${rupees(p.codCollected)}', icon: Icons.account_balance_rounded, tone: Tone.warning),
        const SizedBox(height: TSpace.lg),
        TCard(
          padding: const EdgeInsets.symmetric(vertical: TSpace.xs),
          child: Column(children: [
            TListTile(icon: Icons.two_wheeler_rounded, title: 'Vehicle', subtitle: p.vehicle),
            const TListTile(icon: Icons.badge_rounded, title: 'Documents', subtitle: 'DL, RC & Aadhaar verified', trailing: Icon(Icons.check_circle_rounded, color: TColors.success)),
            const TListTile(icon: Icons.account_balance_wallet_rounded, title: 'Payout account', subtitle: 'HDFC •••• 4821 · weekly on Monday'),
            const TListTile(icon: Icons.schedule_rounded, title: 'Shift preference', subtitle: 'Lunch & Dinner slots'),
          ]),
        ),
        const SizedBox(height: TSpace.md),
        TCard(
          padding: const EdgeInsets.symmetric(vertical: TSpace.xs),
          child: Column(children: [
            TListTile(icon: Icons.support_agent_rounded, title: 'Partner Support', subtitle: 'WhatsApp · 6 AM – 11 PM', onTap: () => openWhatsApp(context, '+919876500001', text: 'Partner ${p.partnerId} needs help')),
            TListTile(icon: Icons.sos_rounded, title: 'Emergency SOS', danger: true, onTap: () => callNumber(context, '112')),
          ]),
        ),
        const SizedBox(height: TSpace.xl),
        TButton('Log Out', variant: TButtonVariant.danger, icon: Icons.logout_rounded, onPressed: () async {
          final ok = await showTConfirm(context, title: 'Log out?', message: 'You will stop receiving assignments.', confirm: 'Log Out', destructive: true, icon: Icons.logout_rounded);
          if (ok) p.update(() => p.loggedIn = false);
        }),
      ]),
    );
  }
}
