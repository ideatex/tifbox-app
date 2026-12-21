import 'dart:async';

import 'package:flutter/services.dart';

import '../../core/launch.dart';
import '../../core/ui.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import 'checkout_screens.dart';
import 'home_screen.dart';
import 'kitchen_detail_screen.dart';
import 'menu_screen.dart';

String _stageCount(SlotTracking t) => '${t.stage.index + 1}/${OrderStage.values.length}';

Tone _toneFor(Order o) => switch (o.state) {
      OrderState.live => Tone.brand,
      OrderState.scheduled => Tone.warning,
      OrderState.completed => Tone.success,
      OrderState.cancelled => Tone.error,
    };

String _stateLabel(Order o) => switch (o.state) {
      OrderState.live => 'In Progress',
      OrderState.scheduled => 'Scheduled',
      OrderState.completed => o.tracking.every((t) => t.stage == OrderStage.returned) ? 'Tiffin Returned' : 'Delivered',
      OrderState.cancelled => 'Cancelled',
    };

// ============================================================ 25 My orders (tab)

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key, this.controller});
  final ScrollController? controller;

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  int _tab = 0; // 0 active, 1 past

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    return Scaffold(
      appBar: const TAppBar(title: 'My Orders', large: true, showBack: false),
      body: AsyncView<List<Order>>(
        key: ValueKey('orders-${app.scenario}-${app.orders.length}'),
        load: () => context.api.orders(),
        isEmpty: (l) => l.isEmpty,
        empty: EmptyState(
          icon: Icons.receipt_long_rounded,
          title: 'No orders yet',
          message: 'Your live, upcoming and past tiffins will show here with real-time tracking.',
          actionLabel: 'Order a tiffin',
          onAction: () => goHome(context),
        ),
        builder: (context, all, _) {
          final live = all.where((o) => o.state == OrderState.live).toList();
          final upcoming = all.where((o) => o.state == OrderState.scheduled).toList();
          final past = all.where((o) => o.state == OrderState.completed || o.state == OrderState.cancelled).toList();
          return ListView(controller: widget.controller, physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
            TSegmented(
              labels: const ['Active', 'Past'],
              badges: [live.length + upcoming.length, 0],
              index: _tab,
              onChanged: (i) => setState(() => _tab = i),
            ),
            const SizedBox(height: TSpace.lg),
            AnimatedSwitcher(
              duration: TMotion.surfaceEnter,
              switchInCurve: TMotion.enterCurve,
              transitionBuilder: (c, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0, .02), end: Offset.zero).animate(a), child: c)),
              child: _tab == 0
                  ? Column(key: const ValueKey('active'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      if (live.isEmpty && upcoming.isEmpty)
                        EmptyState(compact: true, icon: Icons.receipt_long_rounded, title: 'No active orders', message: 'Live and upcoming tiffins show here with real-time tracking.', actionLabel: 'Order a tiffin', onAction: () => goHome(context)),
                      if (live.isNotEmpty) ...[
                        Text('LIVE NOW', style: TText.overline.brand),
                        const SizedBox(height: TSpace.sm),
                        for (final o in live) Padding(padding: const EdgeInsets.only(bottom: TSpace.md), child: ActiveOrderCard(o)),
                      ],
                      if (upcoming.isNotEmpty) ...[
                        const SizedBox(height: TSpace.sm),
                        Text('UPCOMING', style: TText.overline.muted),
                        const SizedBox(height: TSpace.sm),
                        for (final o in upcoming) Padding(padding: const EdgeInsets.only(bottom: TSpace.md), child: _UpcomingCard(o)),
                      ],
                    ])
                  : Column(key: const ValueKey('past'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      if (past.isEmpty)
                        EmptyState(compact: true, icon: Icons.history_rounded, title: 'No past orders', message: 'Delivered tiffins appear here so you can rate and reorder them.', actionLabel: 'Find a kitchen', onAction: () => goHome(context)),
                      for (final o in past) Padding(padding: const EdgeInsets.only(bottom: TSpace.md), child: PastOrderCard(o)),
                      if (past.isNotEmpty)
                        Center(child: TButton.text('Filter by meal slot', icon: Icons.filter_list_rounded, onPressed: () => context.push(const OrderHistoryScreen()))),
                    ]),
            ),
          ]);
        },
      ),
    );
  }
}

/// Compact past-order card: photo, kitchen, date, total and status, with
/// Reorder and Rate one tap away.
class PastOrderCard extends StatelessWidget {
  const PastOrderCard(this.o, {super.key});
  final Order o;

  @override
  Widget build(BuildContext context) => TCard(
        onTap: () => context.push(OrderDetailsScreen(orderId: o.id)),
        padding: EdgeInsets.zero,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.all(TSpace.md),
            child: Row(children: [
              FoodImage(o.lines.first.meal.image, width: 56, height: 56, radius: TRadius.md),
              const SizedBox(width: TSpace.md),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(o.kitchen.name, style: TText.titleMd, maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: TSpace.xxs),
                  Text('${o.dateLabel} · ${o.mealsLabel} (${o.slotsLabel})', style: TText.bodySm.muted, maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: TSpace.sm),
                  TBadge.status(_stateLabel(o), tone: _toneFor(o)),
                ]),
              ),
              const SizedBox(width: TSpace.sm),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(rupees(o.total), style: TText.titleMd),
                Text('COD', style: TText.bodySm.muted),
              ]),
            ]),
          ),
          const Divider(),
          IntrinsicHeight(
            child: Row(children: [
              Expanded(child: Center(child: TButton.text('Reorder', icon: Icons.replay_rounded, onPressed: () => reorder(context, o)))),
              const VerticalDivider(width: 1),
              Expanded(child: Center(child: TButton.text('Rate order', icon: Icons.star_outline_rounded, onPressed: () => showRateSheet(context, o)))),
            ]),
          ),
        ]),
      );
}

/// Live order card. Per-slot status rows with segmented progress; expands
/// to show the slot's full timeline (card-expansion micro-interaction).
class ActiveOrderCard extends StatelessWidget {
  const ActiveOrderCard(this.o, {super.key});
  final Order o;

  @override
  Widget build(BuildContext context) => ExpandableCard(
        toggleLabel: 'Order timeline',
        header: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const PulseDot(size: 8),
            const SizedBox(width: TSpace.sm),
            Expanded(child: Text('#${o.id} · LIVE', style: TText.mono.copyWith(color: TColors.primary), maxLines: 1, overflow: TextOverflow.ellipsis)),
            TBadge.status(_stateLabel(o), tone: _toneFor(o)),
          ]),
          const SizedBox(height: TSpace.sm),
          Text(o.kitchen.name, style: TText.sectionTitle),
          Text('${o.mealsLabel} (${o.slotsLabel}) · COD ${rupees(o.total)}', style: TText.bodySm.muted),
          const SizedBox(height: TSpace.md),
          for (final t in o.tracking)
            Padding(
              padding: const EdgeInsets.only(bottom: TSpace.sm),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(t.slot.icon, size: TIcon.sm, color: TColors.primary),
                  const SizedBox(width: TSpace.sm),
                  Expanded(child: Text('${t.slot.label}: ${t.stage.label}', style: TText.titleSm)),
                  Text(t.times[t.stage] ?? '', style: TText.mono),
                ]),
                const SizedBox(height: TSpace.sm),
                SegmentProgress(done: t.stage.index + 1, total: OrderStage.values.length, color: t.stage.index >= OrderStage.pickedUp.index ? TColors.primary : TColors.success),
              ]),
            ),
        ]),
        body: Column(children: [
          const Divider(),
          const SizedBox(height: TSpace.md),
          TrackingTimeline(steps: _steps(o.tracking.first)),
          const SizedBox(height: TSpace.md),
          Row(children: [
            Expanded(child: TButton.secondary('Order Details', size: TButtonSize.md, onPressed: () => context.push(OrderDetailsScreen(orderId: o.id)))),
            const SizedBox(width: TSpace.sm),
            Expanded(child: TButton('Track Live', size: TButtonSize.md, icon: Icons.near_me_rounded, onPressed: () => context.push(TrackingScreen(orderId: o.id)))),
          ]),
        ]),
      );
}

class _UpcomingCard extends StatelessWidget {
  const _UpcomingCard(this.o);
  final Order o;

  @override
  Widget build(BuildContext context) => TCard(
        onTap: () => context.push(OrderDetailsScreen(orderId: o.id)),
        child: Row(children: [
          FoodImage(o.lines.first.meal.image, width: 56, height: 56, radius: TRadius.md),
          const SizedBox(width: TSpace.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('#${o.id}', style: TText.mono),
              Text(o.kitchen.name, style: TText.titleSm),
              Text('${o.mealsLabel} (${o.slotsLabel}) · ${o.dateLabel} ${o.lines.first.time}', style: TText.bodySm.muted),
            ]),
          ),
          TBadge.status(_stateLabel(o), tone: _toneFor(o)),
        ]),
      );
}

List<TimelineStep> _steps(SlotTracking t, {OrderStage? override}) {
  final cur = override ?? t.stage;
  return [
    for (final s in OrderStage.values)
      TimelineStep(
        title: '${s.index + 1}. ${s.label}',
        icon: s.icon,
        state: s.index < cur.index || (cur == OrderStage.returned && s == cur) ? TStepState.done : s == cur ? TStepState.current : TStepState.pending,
        time: t.times[s] ?? 'Pending',
        subtitle: s == cur && s == OrderStage.pickedUp && t.partner != null ? 'Partner: ${t.partner}' : s == OrderStage.returned && s != cur ? 'Collected on your next delivery' : null,
      ),
  ];
}

// ============================================================ 26 Order details

class OrderDetailsScreen extends StatelessWidget {
  const OrderDetailsScreen({super.key, required this.orderId});
  final String orderId;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final found = app.orders.where((o) => o.id == orderId);
    if (found.isEmpty) {
      return Scaffold(appBar: const TAppBar(title: 'Order Details'), body: EmptyState(icon: Icons.receipt_long_rounded, title: 'Order not found', message: 'This order may have been removed or belongs to another account.', actionLabel: 'Back to Orders', onAction: () => Navigator.pop(context)));
    }
    final o = found.first;
    final items = o.lines.fold<int>(0, (a, l) => a + l.total);
    return Scaffold(
      appBar: TAppBar(title: 'Order Details', subtitle: '#${o.id} · ${o.placedAt}', actions: [
        TIconButton(Icons.support_agent_rounded, tooltip: 'Help with this order', onPressed: () => openWhatsApp(context, '+919876500000', text: 'Help with order #${o.id}')),
      ]),
      body: ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
        TCard(
          child: Row(children: [
            FoodImage(o.kitchen.images.first, width: 52, height: 52, radius: TRadius.md),
            const SizedBox(width: TSpace.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(o.kitchen.name, style: TText.cardTitle),
                Text('Placed ${o.placedAt}', style: TText.bodySm.muted),
                const SizedBox(height: TSpace.xs),
                TBadge.status(_stateLabel(o), tone: _toneFor(o)),
              ]),
            ),
            TIconButton(Icons.call_rounded, edge: TButtonEdge.end, tooltip: 'Call kitchen', color: TColors.primary, onPressed: () => callNumber(context, o.kitchen.phone)),
          ]),
        ),
        const SizedBox(height: TSpace.lg),
        TCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Items Ordered', style: TText.sectionTitle),
            if (o.planTitle != null) ...[const SizedBox(height: TSpace.xs), TBadge(o.planTitle!, tone: Tone.peach, icon: Icons.bento_rounded)],
            const SizedBox(height: TSpace.sm),
            for (final l in o.lines)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: TSpace.sm),
                child: Row(children: [
                  IconWell(l.slot.icon),
                  const SizedBox(width: TSpace.md),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${l.slot.label.toUpperCase()} · ${l.time}', style: TText.overline.brand),
                      Text('${l.meal.name} × ${l.qty}', style: TText.titleSm),
                    ]),
                  ),
                  Text(rupees(l.total), style: TText.titleSm),
                ]),
              ),
          ]),
        ),
        const SizedBox(height: TSpace.lg),
        TCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.location_on_rounded, size: TIcon.md, color: TColors.primary),
              const SizedBox(width: TSpace.sm),
              Text('Delivery Address', style: TText.sectionTitle),
            ]),
            const SizedBox(height: TSpace.xs),
            Text('${o.address.label} · ${o.address.line}', style: TText.body.muted),
            const Divider(height: TSpace.xl),
            Text('Payment (Cash on Delivery)', style: TText.sectionTitle),
            const SizedBox(height: TSpace.sm),
            BillRow('Item total', rupees(items)),
            const BillRow('Delivery fee', 'FREE', valueColor: TColors.success),
            if (o.discount > 0) BillRow('Promo discount', rupees(-o.discount), valueColor: TColors.success),
            const DashedDivider(),
            BillRow(o.state == OrderState.completed ? 'Paid in cash' : 'Cash payable', rupees(o.total), bold: true),
          ]),
        ),
      ]),
      bottomNavigationBar: StickyBar(
        child: o.state == OrderState.completed
            ? Row(children: [
                Expanded(child: TButton.secondary('Rate Meal', icon: Icons.star_rounded, onPressed: () => showRateSheet(context, o))),
                const SizedBox(width: TSpace.md),
                Expanded(child: TButton('Reorder', icon: Icons.replay_rounded, onPressed: () => reorder(context, o))),
              ])
            : TButton('Track Live Progress (${o.slotsLabel})', icon: Icons.near_me_rounded, onPressed: () => context.push(TrackingScreen(orderId: o.id))),
      ),
    );
  }
}

Future<void> reorder(BuildContext context, Order o) async {
  if (!await confirmStartCart(context, o.kitchen) || !context.mounted) return;
  final app = context.appRead;
  for (final l in o.lines) {
    if (!app.cart.slots.contains(l.slot)) app.toggleSlot(l.slot);
    app.setLineQty(l.slot, l.meal, l.qty);
  }
  context.push(const CartScreen());
}

// ============================================================ 27 Live order tracking

class TrackingScreen extends StatefulWidget {
  const TrackingScreen({super.key, required this.orderId});
  final String orderId;

  @override
  State<TrackingScreen> createState() => _TrackingScreenState();
}

class _TrackingScreenState extends State<TrackingScreen> {
  int _slot = 0;
  final Map<int, OrderStage> _sim = {};
  Timer? _timer;

  Order? get _order {
    final f = context.appRead.orders.where((o) => o.id == widget.orderId);
    return f.isEmpty ? null : f.first;
  }

  @override
  void initState() {
    super.initState();
    // Demo: a freshly placed order advances through the stages so the
    // timeline animation can be seen. Real app: listen to order socket/FCM.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final o = _order;
      if (o == null || o.placedAt != 'Just now') return;
      _timer = Timer.periodic(const Duration(seconds: 4), (_) {
        final cur = _sim[0] ?? o.tracking.first.stage;
        if (cur.index >= OrderStage.delivered.index) {
          _timer?.cancel();
          return;
        }
        HapticFeedback.selectionClick();
        setState(() => _sim[0] = OrderStage.values[cur.index + 1]);
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    context.app;
    final o = _order;
    if (o == null) {
      return Scaffold(appBar: const TAppBar(title: 'Live Tracking'), body: ErrorState(title: 'Order not found', message: 'We could not load tracking for this order.', onRetry: () => setState(() {})));
    }
    final t = o.tracking[_slot.clamp(0, o.tracking.length - 1)];
    final stage = _sim[_slot] ?? t.stage;
    final times = {...t.times};
    if (_sim[_slot] != null) {
      for (var i = 1; i <= stage.index; i++) {
        times[OrderStage.values[i]] = 'Just now';
      }
    }
    final tt = SlotTracking(slot: t.slot, stage: stage, times: times, window: t.window, partner: t.partner ?? (stage.index >= OrderStage.handedOver.index ? 'Ramesh' : null), eta: t.eta);
    final onTheWay = stage == OrderStage.pickedUp || stage == OrderStage.handedOver;

    return Scaffold(
      appBar: TAppBar(title: 'Live Tracking', subtitle: '#${o.id} · ${o.slotsLabel}', actions: [
        TIconButton(Icons.support_agent_rounded, tooltip: 'Help', onPressed: () => openWhatsApp(context, '+919876500000', text: 'Help with order #${o.id}')),
      ]),
      body: ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
        if (o.tracking.length > 1) ...[
          TSegmented(
            labels: [
              for (var i = 0; i < o.tracking.length; i++)
                '${o.tracking[i].slot.label} · ${_stageCount(SlotTracking(slot: o.tracking[i].slot, stage: _sim[i] ?? o.tracking[i].stage, times: const {}, window: ''))}',
            ],
            index: _slot,
            onChanged: (i) => setState(() => _slot = i),
          ),
          const SizedBox(height: TSpace.lg),
        ],
        AnimatedSwitcher(
          duration: TMotion.surfaceEnter,
          child: EspressoCard(
            key: ValueKey('$_slot-$stage'),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${t.slot.label.toUpperCase()} · ${o.lines.firstWhere((l) => l.slot == t.slot, orElse: () => o.lines.first).meal.name.toUpperCase()}',
                        style: TText.overline.tint(TColors.inversePrimary)),
                    const SizedBox(height: TSpace.xxs),
                    Text(stage.label, style: TText.headline.tint(Colors.white)),
                    const SizedBox(height: TSpace.xxs),
                    Text(
                      onTheWay ? 'Arriving in 12 mins${tt.partner != null ? ' · Partner: ${tt.partner}' : ''}' : stage == OrderStage.delivered ? 'Enjoy your meal! Tiffin will be collected next delivery.' : '${t.eta ?? 'On schedule'} · ${t.window}',
                      style: TText.bodySm.tint(TColors.inversePrimary),
                    ),
                  ]),
                ),
              ]),
              const SizedBox(height: TSpace.md),
              SegmentProgress(done: stage.index + 1, total: OrderStage.values.length, color: TColors.primaryContainer),
            ]),
          ),
        ),
        if (onTheWay) ...[const SizedBox(height: TSpace.md), const _RouteStrip()],
        if (tt.partner != null && stage.index < OrderStage.delivered.index) ...[const SizedBox(height: TSpace.md), _RiderCard(name: tt.partner!, orderId: o.id)],
        const SizedBox(height: TSpace.lg),
        TCard(child: TrackingTimeline(key: ValueKey('tl-$_slot-$stage'), steps: _steps(tt))),
        const SizedBox(height: TSpace.lg),
        const TNotice('Please keep the steel tiffin from your previous delivery ready. The partner collects it when dropping this one.', icon: Icons.recycling_rounded),
        const SizedBox(height: TSpace.md),
        TCard(
          padding: EdgeInsets.zero,
          child: Column(children: [
            TListTile(icon: Icons.receipt_long_rounded, title: 'Order details', subtitle: 'COD ${rupees(o.total)} · ${o.address.label}', onTap: () => context.push(OrderDetailsScreen(orderId: o.id))),
            TListTile(icon: Icons.storefront_rounded, title: o.kitchen.name, subtitle: 'View kitchen', onTap: () => context.push(KitchenDetailScreen(kitchenId: o.kitchen.id))),
          ]),
        ),
      ]),
    );
  }
}

/// Delivery partner card: who is bringing the tiffin, with call and chat.
class _RiderCard extends StatelessWidget {
  const _RiderCard({required this.name, required this.orderId});
  final String name;
  final String orderId;
  static const _phone = '+919800011122';

  @override
  Widget build(BuildContext context) => TCard(
        padding: const EdgeInsets.all(TSpace.lg),
        child: Row(children: [
          Initials('$name Kumar', size: 46),
          const SizedBox(width: TSpace.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('$name Kumar', style: TText.titleMd),
              const SizedBox(height: TSpace.xxs),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(children: [const RatingPill(4.8, inline: true), Text('  ·  Delivery partner', style: TText.bodySm.muted)]),
              ),
            ]),
          ),
          TIconButton(Icons.call_rounded, tooltip: 'Call $name', color: TColors.primary, onPressed: () => callNumber(context, _phone)),
          TIconButton(Icons.chat_bubble_rounded, edge: TButtonEdge.end, tooltip: 'Message $name on WhatsApp', background: TColors.primary, color: Colors.white,
              onPressed: () => openWhatsApp(context, _phone, text: 'Hi $name, about my TIFBOX order #$orderId')),
        ]),
      );
}

/// Route preview: kitchen → rider → home, rider bobbing along the line.
class _RouteStrip extends StatefulWidget {
  const _RouteStrip();

  @override
  State<_RouteStrip> createState() => _RouteStripState();
}

class _RouteStripState extends State<_RouteStrip> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 3), value: .5);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Reduced motion: rider icon parks mid-route instead of gliding.
    if (TMotion.reduced(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TCard(
        padding: const EdgeInsets.symmetric(horizontal: TSpace.lg, vertical: TSpace.md),
        child: LayoutBuilder(builder: (context, c) {
          final w = c.maxWidth - 80;
          return SizedBox(
            height: 44,
            child: Stack(alignment: Alignment.centerLeft, children: [
              Positioned(left: 20, right: 20, child: Container(height: 3, decoration: BoxDecoration(color: TColors.secondaryContainer, borderRadius: TRadius.pill))),
              const Positioned(left: 0, child: IconWell(Icons.storefront_rounded)),
              const Positioned(right: 0, child: IconWell(Icons.home_rounded, color: TColors.success, background: TColors.successContainer)),
              AnimatedBuilder(
                animation: _c,
                builder: (context, _) => Positioned(
                  left: 24 + w * (.45 + .25 * Curves.easeInOut.transform(_c.value)),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(color: TColors.primary, shape: BoxShape.circle),
                    child: const Icon(Icons.two_wheeler_rounded, color: Colors.white, size: TIcon.md),
                  ),
                ),
              ),
            ]),
          );
        }),
      );
}

// ============================================================ 28 Order history

class OrderHistoryScreen extends StatefulWidget {
  const OrderHistoryScreen({super.key});

  @override
  State<OrderHistoryScreen> createState() => _OrderHistoryScreenState();
}

class _OrderHistoryScreenState extends State<OrderHistoryScreen> {
  String _f = 'All';

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    return Scaffold(
      appBar: const TAppBar(title: 'Order History'),
      body: AsyncView<List<Order>>(
        key: ValueKey('hist-${app.scenario}'),
        load: () => context.api.orders(),
        isEmpty: (l) => l.where((o) => o.state == OrderState.completed || o.state == OrderState.cancelled).isEmpty,
        empty: EmptyState(icon: Icons.history_rounded, title: 'No past orders', message: 'Delivered tiffins appear here so you can rate and reorder them.', actionLabel: 'Find a kitchen', onAction: () => goHome(context)),
        builder: (context, all, _) {
          var past = all.where((o) => o.state == OrderState.completed || o.state == OrderState.cancelled).toList();
          if (_f != 'All') past = past.where((o) => o.lines.any((l) => l.slot.label == _f)).toList();
          return ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
            Wrap(spacing: TSpace.sm, runSpacing: TSpace.sm, children: [
              for (final f in ['All', ...MealSlot.values.map((s) => s.label)]) TChip(f, selected: _f == f, onTap: () => setState(() => _f = f)),
            ]),
            const SizedBox(height: TSpace.lg),
            if (past.isEmpty) const EmptyState(compact: true, icon: Icons.filter_alt_off_rounded, title: 'Nothing in this slot', message: 'Try another filter.'),
            for (final o in past) Padding(padding: const EdgeInsets.only(bottom: TSpace.md), child: PastOrderCard(o)),
          ]);
        },
      ),
    );
  }
}

// ============================================================ Rate meal (sheet)

Future<void> showRateSheet(BuildContext context, Order o) =>
    showTSheet(context, title: 'Rate your meal', subtitle: '${o.mealsLabel} from ${o.kitchen.name}', builder: (_) => _RateBody(o));

class _RateBody extends StatefulWidget {
  const _RateBody(this.o);
  final Order o;

  @override
  State<_RateBody> createState() => _RateBodyState();
}

class _RateBodyState extends State<_RateBody> {
  int _stars = 0;
  final _tags = <String>{};
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const labels = ['', 'Poor', 'Okay', 'Good', 'Very good', 'Loved it!'];
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(5, (i) {
          final on = i < _stars;
          return Semantics(
            button: true,
            label: '${i + 1} star${i == 0 ? '' : 's'}',
            child: Pressable(
              onTap: () => setState(() => _stars = i + 1),
              child: Padding(
                padding: const EdgeInsets.all(TSpace.xs),
                child: AnimatedScale(
                  scale: on ? 1.12 : 1,
                  duration: TMotion.stateChange,
                  curve: Curves.easeOutBack,
                  child: Icon(on ? Icons.star_rounded : Icons.star_outline_rounded, size: TIcon.xxl, color: on ? TColors.success : TColors.outlineVariant),
                ),
              ),
            ),
          );
        }),
      ),
      AnimatedSwitcher(duration: TMotion.stateChange, child: Text(labels[_stars], key: ValueKey(_stars), textAlign: TextAlign.center, style: TText.titleMd.brand)),
      const SizedBox(height: TSpace.lg),
      Wrap(spacing: TSpace.sm, runSpacing: TSpace.sm, children: [
        for (final t in const ['Tasty', 'Hot & fresh', 'Good portion', 'On time', 'Clean packaging', 'Less oil'])
          TChip(t, selected: _tags.contains(t), onTap: () => setState(() => _tags.contains(t) ? _tags.remove(t) : _tags.add(t))),
      ]),
      const SizedBox(height: TSpace.lg),
      TTextField(controller: _text, maxLines: 3, hint: 'Tell other customers about this meal (optional)'),
      const SizedBox(height: TSpace.lg),
      TButton('Submit Review', onPressed: _stars == 0
          ? null
          : () {
              context.appRead.addReview(Review(
                name: context.appRead.userName,
                kitchen: widget.o.kitchen.name,
                rating: _stars.toDouble(),
                context: '${widget.o.mealsLabel} · ${widget.o.dateLabel}',
                ago: 'Just now',
                text: _text.text.trim().isEmpty ? _tags.isEmpty ? labels[_stars] : _tags.join(', ') : _text.text.trim(),
              ));
              Navigator.pop(context);
              showTSnack(context, 'Thanks! Your review helps home cooks.', tone: SnackTone.success);
            }),
    ]);
  }
}
