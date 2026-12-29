import 'dart:async';

import 'package:flutter/services.dart';

import '../../core/launch.dart';
import '../../core/ui.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import 'home_screen.dart';
import 'journey_screen.dart';
import 'kitchen_detail_screen.dart';
import 'upi_payment_screen.dart';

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
  Widget build(BuildContext context) => AppSelect(
        select: (a) => (a.scenario, a.accountRev, AppState.stamp(a.orders)),
        builder: (context, app, _) => _page(context, app),
      );

  Widget _page(BuildContext context, AppState app) {
    return Scaffold(
      appBar: const TAppBar(title: 'My Orders', large: true, showBack: false),
      body: AsyncView<List<Order>>(
        key: ValueKey('orders-${app.scenario}-${app.accountRev}'),
        load: app.loadOrders,
        cached: () => app.knownOrders,
        onRefresh: app.forget,
        isEmpty: (l) => l.isEmpty,
        empty: EmptyState(
          icon: TIcons.receipt,
          title: 'No orders yet',
          message: 'Your live, upcoming and past tiffins will show here with live progress.',
          actionLabel: 'Order a tiffin',
          onAction: () => startOrder(context),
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
            const SizedBox(height: TSpace.md),
            // Straight into the list, so only the cards on screen are built.
            if (_tab == 0) ...[
              if (live.isEmpty && upcoming.isEmpty)
                EmptyState(compact: true, icon: TIcons.receipt, title: 'No active orders', message: 'Live and upcoming tiffins show here with live progress.', actionLabel: 'Order a tiffin', onAction: () => startOrder(context)),
              if (live.isNotEmpty) ...[
                const SectionHeader.flush('Live now', trailing: PulseDot(size: 8)),
                for (final o in live) Padding(key: ValueKey(o.id), padding: const EdgeInsets.only(bottom: TSpace.md), child: ActiveOrderCard(o)),
              ],
              if (upcoming.isNotEmpty) ...[
                const SectionHeader.flush('Upcoming'),
                for (final o in upcoming) Padding(key: ValueKey(o.id), padding: const EdgeInsets.only(bottom: TSpace.md), child: _UpcomingCard(o)),
              ],
            ] else ...[
              if (past.isEmpty)
                EmptyState(compact: true, icon: TIcons.history, title: 'No past orders', message: 'Delivered tiffins appear here so you can rate and reorder them.', actionLabel: 'Find a kitchen', onAction: () => goHome(context)),
              for (final o in past) Padding(key: ValueKey(o.id), padding: const EdgeInsets.only(bottom: TSpace.md), child: PastOrderCard(o)),
              if (past.isNotEmpty) Center(child: TButton.text('Filter by meal slot', icon: TIcons.filter, onPressed: () => context.push(const OrderHistoryScreen()))),
            ],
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
              FoodImage(o.lines.first.meal.image, width: 72, height: 72, radius: TRadius.md),
              const SizedBox(width: TSpace.md),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(o.kitchenNames, style: TText.titleMd, maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: TSpace.xxs),
                  Text('${o.dateLabel} · ${o.mealsLabel} (${o.slotsLabel})', style: TText.bodySm.muted, maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: TSpace.sm),
                  TBadge.status(_stateLabel(o), tone: _toneFor(o)),
                ]),
              ),
              const SizedBox(width: TSpace.sm),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(rupees(o.total), style: TText.titleMd.strong.brand),
                Text(o.payLabel, style: TText.bodySm.muted),
              ]),
            ]),
          ),
          const Divider(),
          IntrinsicHeight(
            child: Row(children: [
              Expanded(child: Center(child: TButton.text('Reorder', icon: TIcons.reorder, onPressed: () => reorder(context, o)))),
              const VerticalDivider(width: 1),
              Expanded(child: Center(child: TButton.text('Rate order', icon: TIcons.starOutline, onPressed: () => showRateSheet(context, o)))),
            ]),
          ),
        ]),
      );
}

/// Live order card: what is coming, how far each slot has got, and the way
/// to the live map. The full timeline opens in place.
class ActiveOrderCard extends StatelessWidget {
  const ActiveOrderCard(this.o, {super.key});
  final Order o;

  @override
  Widget build(BuildContext context) => ExpandableCard(
        toggleLabel: 'Order timeline',
        header: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            FoodImage(o.lines.first.meal.image, width: 72, height: 72, circle: true),
            const SizedBox(width: TSpace.lg),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                TBadge.status(_stateLabel(o), tone: _toneFor(o)),
                const SizedBox(height: TSpace.xs),
                Text(o.kitchenNames, style: TText.sectionTitle),
                Text('${o.mealsLabel} · ${o.payLabel} ${rupees(o.total)}', style: TText.bodySm.muted),
                Text('#${o.ref}', style: TText.mono),
              ]),
            ),
          ]),
          const SizedBox(height: TSpace.lg),
          for (final t in o.tracking)
            Padding(
              padding: const EdgeInsets.only(bottom: TSpace.md),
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
          Row(children: [
            if (o.waitsForUpi) Expanded(child: TButton('Pay by UPI', size: TButtonSize.md, icon: TIcons.mobile, onPressed: () => context.push(UpiPaymentScreen(orderId: o.id)))) else Expanded(child: TButton('Track live', size: TButtonSize.md, icon: TIcons.navigation, onPressed: () => context.push(TrackingScreen(orderId: o.id)))),
            const SizedBox(width: TSpace.sm),
            Expanded(child: TButton.tonal('Details', expand: true, onPressed: () => context.push(OrderDetailsScreen(orderId: o.id)))),
          ]),
          const SizedBox(height: TSpace.sm),
        ]),
        body: Column(children: [
          const Divider(),
          const SizedBox(height: TSpace.md),
          TrackingTimeline(steps: _steps(o.tracking.first)),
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
          FoodImage(o.lines.first.meal.image, width: 72, height: 72, circle: true),
          const SizedBox(width: TSpace.lg),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('#${o.ref}', style: TText.mono),
              Text(o.kitchenNames, style: TText.titleSm),
              Text('${o.mealsLabel} (${o.slotsLabel}) · ${o.dateLabel} ${o.lines.first.time}', style: TText.bodySm.muted),
            ]),
          ),
          TBadge.status(o.waitsForUpi ? 'Pay now' : _stateLabel(o), tone: _toneFor(o)),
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
      return Scaffold(appBar: const TAppBar(title: 'Order Details'), body: EmptyState(icon: TIcons.receipt, title: 'Order not found', message: 'This order may have been removed or belongs to another account.', actionLabel: 'Back to Orders', onAction: () => Navigator.pop(context)));
    }
    final o = found.first;
    return Scaffold(
      appBar: TAppBar(title: 'Order Details', subtitle: '#${o.ref} · ${o.placedAt}', actions: [
        TIconButton(TIcons.support, tooltip: 'Help with this order', onPressed: () => openWhatsApp(context, supportWhatsApp, text: 'Help with order #${o.ref}')),
      ]),
      body: ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
        PhotoCard(
          height: 164,
          image: o.kitchen.images.first,
          title: o.kitchenNames,
          text: 'Placed ${o.placedAt}',
          topLeft: TBadge.status(_stateLabel(o), tone: _toneFor(o)),
          // Two kitchens: each has its own number below, next to its meal.
          topRight: o.deliveries.isNotEmpty || o.kitchen.phone.isEmpty ? null : TIconButton(TIcons.phone, tooltip: 'Call kitchen', color: TColors.primary, onPressed: () => callNumber(context, o.kitchen.phone)),
        ),
        const SizedBox(height: TSpace.sm),
        const SectionHeader.flush('Your meals'),
        TCard(
          padding: const EdgeInsets.symmetric(horizontal: TSpace.lg, vertical: TSpace.sm),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (o.planTitle != null) ...[const SizedBox(height: TSpace.xs), TBadge(o.planTitle!, tone: Tone.peach, icon: TIcons.tiffin), const SizedBox(height: TSpace.xs)],
            for (final l in o.lines)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: TSpace.sm),
                child: Row(children: [
                  IconWell(l.slot.icon),
                  const SizedBox(width: TSpace.md),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${l.slot.label.toUpperCase()} · ${l.time}', style: TText.overline.brand),
                      Text(l.meal.name, style: TText.titleSm),
                      if (o.deliveryOf(l.slot) case final d?) Text(d.kitchen == null ? 'We are finding a kitchen for you' : 'Cooked by ${d.kitchenName}', style: TText.bodySm.muted),
                    ]),
                  ),
                  if (o.deliveryOf(l.slot)?.kitchen case final k? when k.phone.isNotEmpty) TIconButton(TIcons.phone, tooltip: 'Call ${k.name}', color: TColors.primary, edge: TButtonEdge.end, onPressed: () => callNumber(context, k.phone)),
                ]),
              ),
          ]),
        ),
        const SizedBox(height: TSpace.sm),
        SectionHeader.flush(o.twoAddresses ? 'Delivery addresses' : 'Delivery address'),
        TCard(
          child: Column(children: [
            for (final (i, d) in (o.twoAddresses ? o.deliveries : [SlotDelivery(slot: o.lines.first.slot, address: o.address)]).indexed) ...[
              if (i > 0) const SizedBox(height: TSpace.lg),
              Row(children: [
                IconWell(o.twoAddresses ? d.slot.icon : d.address.icon),
                const SizedBox(width: TSpace.md),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(o.twoAddresses ? '${d.slot.label} to ${d.address.label}' : d.address.label, style: TText.titleSm),
                    Text(d.address.full, style: TText.bodySm.muted),
                  ]),
                ),
              ]),
            ],
          ]),
        ),
        const SizedBox(height: TSpace.sm),
        SectionHeader.flush(o.upi ? 'UPI payment' : o.total == 0 ? 'Payment' : 'Cash on Delivery'),
        TCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            BillRow(o.planTitle ?? 'Meals', rupees(o.total + o.discount + o.walletUsed)),
            const BillRow('Delivery fee', 'FREE', valueColor: TColors.success),
            if (o.discount > 0) BillRow('Promo discount', rupees(-o.discount), valueColor: TColors.success),
            if (o.walletUsed > 0) BillRow('Wallet credit used', rupees(-o.walletUsed), valueColor: TColors.success),
            const DashedDivider(),
            BillRow(switch (o.pay) { PayState.paid => o.total == 0 ? 'Nothing left to pay' : o.upi ? 'Paid by UPI' : 'Paid in cash', PayState.partial => 'Total (part paid)', PayState.checking => 'UPI payment being checked', PayState.due => o.upi ? 'To pay by UPI' : 'To pay in cash' }, rupees(o.total), bold: true),
            if (o.upi && o.pay == PayState.checking) TButton.text('See the payment', icon: TIcons.mobile, onPressed: () => context.push(UpiPaymentScreen(orderId: o.id))),
          ]),
        ),
      ]),
      bottomNavigationBar: StickyBar(
        child: o.state == OrderState.cancelled
            ? TButton('Order again', icon: TIcons.reorder, onPressed: () => reorder(context, o))
            : o.state == OrderState.completed
            ? Row(children: [
                Expanded(child: TButton.secondary('Rate Meal', icon: TIcons.star, onPressed: () => showRateSheet(context, o))),
                const SizedBox(width: TSpace.md),
                Expanded(child: TButton('Reorder', icon: TIcons.reorder, onPressed: () => reorder(context, o))),
              ])
            : o.waitsForUpi
            ? TButton('Pay ${rupees(o.total)} by UPI', icon: TIcons.mobile, onPressed: () => context.push(UpiPaymentScreen(orderId: o.id)))
            : TButton('Track Live Progress (${o.slotsLabel})', icon: TIcons.navigation, onPressed: () => context.push(TrackingScreen(orderId: o.id))),
      ),
    );
  }
}

/// Orders again from the same kitchen, with today's meals and prices. Says so
/// when that kitchen no longer reaches the customer.
Future<void> reorder(BuildContext context, Order o) async {
  try {
    final k = await context.appRead.loadKitchen(o.kitchen.id);
    if (!context.mounted) return;
    if (k.available) {
      startOrder(context, kitchen: k);
    } else {
      showTSnack(context, '${k.name} is not taking orders right now.');
    }
  } catch (e) {
    if (context.mounted) showTSnack(context, e is ApiException && e.kind != ApiFailure.rejected ? e.message : 'This kitchen does not deliver to your current address.', tone: SnackTone.error);
  }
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

  /// Live orders: look for progress every half minute while this is open.
  Future<void> _refresh({bool first = false}) async {
    // Nobody is looking while the app is in the background.
    if (!const {null, AppLifecycleState.resumed}.contains(WidgetsBinding.instance.lifecycleState)) return;
    final app = context.appRead;
    try {
      await (first ? app.loadOrders() : app.api.orders());
      if (mounted) app.update(() {});
    } on ApiException {
      // Keep showing the last known progress; the next round tries again.
    }
  }

  Order? get _order {
    final f = context.appRead.orders.where((o) => o.id == widget.orderId);
    return f.isEmpty ? null : f.first;
  }

  @override
  void initState() {
    super.initState();
    // Demo: a freshly placed order advances through the stages so the
    // timeline animation can be seen. Live orders are read from Supabase.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.api.isLive) {
        _refresh(first: true);
        _timer = Timer.periodic(const Duration(seconds: 30), (_) => _refresh());
        return;
      }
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
    final tt = SlotTracking(slot: t.slot, stage: stage, times: times, window: t.window, partner: t.partner ?? (!context.api.isLive && stage.index >= OrderStage.handedOver.index ? 'Ramesh' : null), eta: t.eta);
    final onTheWay = stage == OrderStage.pickedUp || stage == OrderStage.handedOver;

    return Scaffold(
      appBar: TAppBar(title: 'Live Tracking', subtitle: '#${o.ref} · ${o.slotsLabel}', actions: [
        TIconButton(TIcons.support, tooltip: 'Help', onPressed: () => openWhatsApp(context, supportWhatsApp, text: 'Help with order #${o.ref}')),
      ]),
      body: ListView(padding: const EdgeInsets.only(bottom: TSpace.xl), children: [
        if (o.tracking.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.md),
            child: TSegmented(
              labels: [
                for (var i = 0; i < o.tracking.length; i++)
                  '${o.tracking[i].slot.label} · ${_stageCount(SlotTracking(slot: o.tracking[i].slot, stage: _sim[i] ?? o.tracking[i].stage, times: const {}, window: ''))}',
              ],
              index: _slot,
              onChanged: (i) => setState(() => _slot = i),
            ),
          ),
        // The status card rides on the lower edge of the map.
        Stack(children: [
          _TrackMap(kitchen: o.deliveryOf(t.slot) == null ? o.kitchen : o.deliveryOf(t.slot)!.kitchen, address: o.deliveryOf(t.slot)?.address ?? o.address, stage: stage),
          Padding(
            padding: const EdgeInsets.fromLTRB(TSpace.page, _TrackMap.height - 44, TSpace.page, 0),
            child: AnimatedSwitcher(
              duration: TMotion.of(context, TMotion.surfaceEnter),
              child: HeroCard(
                key: ValueKey('$_slot-$stage'),
                padding: const EdgeInsets.all(TSpace.page),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                      child: Icon(stage.icon, size: TIcon.lg, color: TColors.primary),
                    ),
                    const SizedBox(width: TSpace.lg),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${t.slot.label.toUpperCase()} · ${o.lines.firstWhere((l) => l.slot == t.slot, orElse: () => o.lines.first).meal.name.toUpperCase()}',
                            style: TText.overline.tint(TColors.inversePrimary)),
                        const SizedBox(height: TSpace.xxs),
                        Text(stage.label, style: TText.headlineLg.tint(Colors.white)),
                      ]),
                    ),
                  ]),
                  const SizedBox(height: TSpace.md),
                  Text(
                    onTheWay ? 'On the way · ${t.window}${tt.partner != null ? ' · Partner: ${tt.partner}' : ''}' : stage == OrderStage.delivered ? 'Enjoy your meal! Tiffin will be collected next delivery.' : '${t.eta ?? 'On schedule'} · ${t.window}',
                    style: TText.body.tint(Colors.white),
                  ),
                  const SizedBox(height: TSpace.md),
                  SegmentProgress(done: stage.index + 1, total: OrderStage.values.length, color: Colors.white, track: TColors.onDarkFaint),
                ]),
              ),
            ),
          ),
        ]),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: TSpace.page),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (tt.partner != null && stage.index < OrderStage.delivered.index) ...[const SizedBox(height: TSpace.md), _RiderCard(name: tt.partner!, orderId: o.id)],
            const SizedBox(height: TSpace.sm),
            const SectionHeader.flush('Progress'),
            TCard(child: TrackingTimeline(key: ValueKey('tl-$_slot-$stage'), steps: _steps(tt))),
            const SizedBox(height: TSpace.lg),
            const TNotice('Please keep the tiffin box from your previous delivery ready. The partner collects it when dropping this one.', icon: TIcons.recycle),
            const SizedBox(height: TSpace.lg),
            TCard(
              padding: EdgeInsets.zero,
              child: Column(children: [
                TListTile(icon: TIcons.receipt, title: 'Order details', subtitle: '${o.upi ? 'UPI' : 'Cash on Delivery'} · ${rupees(o.total)}', onTap: () => context.push(OrderDetailsScreen(orderId: o.id))),
                if (o.deliveries.isEmpty ? o.kitchen : o.deliveryOf(t.slot)?.kitchen case final k?) TListTile(icon: TIcons.store, title: k.name, subtitle: 'View kitchen', onTap: () => context.push(KitchenDetailScreen(kitchenId: k.id))),
              ]),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Kitchen and home on a map, joined by a dotted line. The partner's phone
/// does not share its position, so the map never shows a moving rider: how
/// far the order has got comes from its status.
class _TrackMap extends StatelessWidget {
  const _TrackMap({required this.kitchen, required this.address, required this.stage});
  final Kitchen? kitchen;
  final Address address;
  final OrderStage stage;

  static const height = 264.0;

  @override
  Widget build(BuildContext context) {
    // Past orders carry no kitchen position; the nearby list may have it.
    final k = kitchen?.lat != null ? kitchen : context.api.nearbyNow.where((x) => x.id == kitchen?.id && x.lat != null).firstOrNull;
    final a = address.hasPin ? address : context.app.addresses.where((x) => x.hasPin && x.line == address.line).firstOrNull;
    if (k == null || a == null) {
      return Container(
        height: height,
        padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, 44),
        color: TColors.surfaceDim,
        alignment: Alignment.center,
        child: _RouteStrip(stage),
      );
    }
    return SizedBox(
      height: height,
      child: Stack(children: [
        Positioned.fill(
          child: AbsorbPointer(
            child: TMap(
              label: 'Map with ${k.name} and your address',
              padding: const EdgeInsets.fromLTRB(56, 100, 56, 72),
              creditTop: true,
              pins: [TMapPin(k.lat!, k.lng!, TIcons.store, k.name), TMapPin(a.lat!, a.lng!, a.icon, a.label, color: TColors.success)],
            ),
          ),
        ),
        Positioned(
          top: TSpace.md,
          left: TSpace.page,
          child: PhotoPill(stage.index >= OrderStage.delivered.index ? 'Delivered to ${a.label}' : stage.index >= OrderStage.pickedUp.index ? 'On the way to ${a.label}' : 'Being prepared at the kitchen', icon: stage.icon),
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
          TIconButton(TIcons.phone, tooltip: 'Call $name', color: TColors.primary, onPressed: () => callNumber(context, _phone)),
          TIconButton(TIcons.chat, edge: TButtonEdge.end, tooltip: 'Message $name on WhatsApp', background: TColors.primary, color: Colors.white,
              onPressed: () => openWhatsApp(context, _phone, text: 'Hi $name, about my TIFBOX order #$orderId')),
        ]),
      );
}

/// Stands in for the map when a position is missing: kitchen → rider → home.
class _RouteStrip extends StatefulWidget {
  const _RouteStrip(this.stage);
  final OrderStage stage;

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
              const Positioned(left: 0, child: IconWell(TIcons.store)),
              const Positioned(right: 0, child: IconWell(TIcons.home, color: TColors.success, background: TColors.successContainer)),
              AnimatedBuilder(
                animation: _c,
                builder: (context, _) => Positioned(
                  left: widget.stage.index < OrderStage.handedOver.index ? 24 : widget.stage.index >= OrderStage.delivered.index ? w : 24 + w * (.45 + .25 * Curves.easeInOut.transform(_c.value)),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(color: TColors.primary, shape: BoxShape.circle),
                    child: const Icon(TIcons.bike, color: Colors.white, size: TIcon.md),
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
        key: ValueKey('hist-${app.scenario}-${app.accountRev}'),
        load: app.loadOrders,
        cached: () => app.knownOrders,
        onRefresh: app.forget,
        isEmpty: (l) => l.where((o) => o.state == OrderState.completed || o.state == OrderState.cancelled).isEmpty,
        empty: EmptyState(icon: TIcons.history, title: 'No past orders', message: 'Delivered tiffins appear here so you can rate and reorder them.', actionLabel: 'Find a kitchen', onAction: () => goHome(context)),
        builder: (context, all, _) {
          var past = all.where((o) => o.state == OrderState.completed || o.state == OrderState.cancelled).toList();
          if (_f != 'All') past = past.where((o) => o.lines.any((l) => l.slot.label == _f)).toList();
          return ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
            Wrap(spacing: TSpace.sm, runSpacing: TSpace.sm, children: [
              for (final f in ['All', ...MealSlot.offered.map((s) => s.label)]) TChip(f, selected: _f == f, onTap: () => setState(() => _f = f)),
            ]),
            const SizedBox(height: TSpace.lg),
            if (past.isEmpty) const EmptyState(compact: true, icon: TIcons.filterOff, title: 'Nothing in this slot', message: 'Try another filter.'),
            for (final o in past) Padding(padding: const EdgeInsets.only(bottom: TSpace.md), child: PastOrderCard(o)),
          ]);
        },
      ),
    );
  }
}

// ============================================================ Rate meal (sheet)

Future<void> showRateSheet(BuildContext context, Order o) =>
    showTSheet(context, title: 'Rate your meal', subtitle: '${o.mealsLabel} from ${o.kitchenNames}', builder: (_) => _RateBody(o));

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
  bool _busy = false;

  Future<void> _submit(String fallback) async {
    final app = context.appRead;
    final typed = _text.text.trim();
    final text = [if (_tags.isNotEmpty) _tags.join(', '), if (typed.isNotEmpty) typed].join('. ');
    setState(() => _busy = true);
    try {
      await app.rateOrder(widget.o, _stars, text, Review(
        name: app.userName,
        kitchen: widget.o.kitchen.name,
        rating: _stars.toDouble(),
        context: '${widget.o.mealsLabel} · ${widget.o.dateLabel}',
        ago: 'Just now',
        text: text.isEmpty ? fallback : text,
      ));
      if (!mounted) return;
      Navigator.pop(context);
      showTSnack(context, 'Thanks! Your review helps home cooks.', tone: SnackTone.success);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      Navigator.pop(context);
      showTSnack(context, '$e', tone: SnackTone.error);
    }
  }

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
                child: Icon(on ? TIcons.star : TIcons.starOutline, size: TIcon.xxl, color: on ? TColors.success : TColors.outlineVariant),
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
      TTextField(controller: _text, maxLines: 3, maxLength: 300, hint: 'Tell other customers about this meal (optional)'),
      const SizedBox(height: TSpace.lg),
      TButton('Submit Review', loading: _busy, onPressed: _stars == 0 ? null : () => _submit(labels[_stars])),
    ]);
  }
}
