// Main screens of the kitchen app: home, new orders, cooking and boxes.
// Meals, photos, hours, earnings and details are in kitchen_setup.dart.
import 'package:flutter/services.dart' show HapticFeedback, Uint8List;

import '../core/launch.dart';
import '../core/ui.dart';
import '../data/journey.dart';
import '../data/models.dart' show MealSlot;
import '../staff/staff_meal.dart';
import '../staff/staff_ui.dart';
import 'kitchen_holds.dart';
import 'kitchen_setup.dart';
import 'kitchen_state.dart';

/// Entry widget of the kitchen app: session check → sign-in → the five tabs.
class KitchenRoot extends StatelessWidget {
  const KitchenRoot({super.key});

  @override
  Widget build(BuildContext context) => StaffGate(
        state: context.kitchen,
        home: const KitchenShell(),
        login: StaffLogin(
          state: context.kitchen,
          badge: 'KITCHEN',
          icon: TIcons.chef,
          title: 'Your kitchen,\nmeal by meal.',
          message: 'Sign in with your TIFBOX kitchen account to see orders and what to cook.',
          joinText: 'Hi TIFBOX, I need help with my kitchen account.',
        ),
      );
}

String meals(int n) => '$n ${n == 1 ? 'meal' : 'meals'}';
int _count(Iterable<StaffMeal> l) => l.fold(0, (a, m) => a + m.qty);
const _why = ['Kitchen is closed', 'Too many orders', 'Ingredients not available', 'Address is too far'];

// ============================================================ Tabs

class KitchenShell extends StatefulWidget {
  const KitchenShell({super.key, this.initialTab = 0});
  final int initialTab;

  static void switchTab(BuildContext context, int i, {MealSlot? slot}) => context.findAncestorStateOfType<_KitchenShellState>()?.select(i, slot);

  @override
  State<KitchenShell> createState() => _KitchenShellState();
}

class _KitchenShellState extends State<KitchenShell> {
  late int _i = widget.initialTab;
  final _cooking = GlobalKey<_CookingScreenState>();

  void select(int i, [MealSlot? slot]) {
    setState(() => _i = i);
    if (slot != null) _cooking.currentState?.show(slot);
  }

  @override
  Widget build(BuildContext context) {
    final k = context.kitchen;
    if (k.newOrders > 0) {
      final n = k.newOrders;
      k.newOrders = 0;
      HapticFeedback.heavyImpact();
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? showTSnack(context, n == 1 ? 'You have a new order' : 'You have $n new orders', tone: SnackTone.success, action: 'View', onAction: () => select(1)) : null);
    }
    return Scaffold(
      body: IndexedStack(index: _i, children: [const KitchenHome(), const NewOrdersScreen(), CookingScreen(key: _cooking), const KitchenBoxesScreen(), const KitchenMoreScreen()]),
      bottomNavigationBar: TBottomNav(index: _i, onTap: select, items: [
        const TNavItem(TIcons.dashboard, TIcons.dashboard, 'Home'),
        TNavItem(TIcons.bellRing, TIcons.bellRing, 'Orders', badge: k.data.orders.length),
        const TNavItem(TIcons.cooking, TIcons.cooking, 'Cooking'),
        const TNavItem(TIcons.recycle, TIcons.recycle, 'Boxes'),
        const TNavItem(TIcons.store, TIcons.store, 'Kitchen'),
      ]),
    );
  }
}

// ============================================================ Home

class KitchenHome extends StatelessWidget {
  const KitchenHome({super.key});

  @override
  Widget build(BuildContext context) {
    final k = context.kitchen;
    final d = k.data;
    final today = k.on(KitchenState.today);
    final tomorrow = _count(k.on(KitchenState.today.add(const Duration(days: 1))));
    final noRider = today.where((m) => m.riderId == null && m.stage.index < MealStage.onTheWay.index);
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: k.refresh,
        child: ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, TSpace.md, TSpace.page, TSpace.xl), children: [
          Row(children: [
            Initials(d.kitchen.name, size: 44),
            const SizedBox(width: TSpace.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(d.kitchen.name, style: TText.headline, maxLines: 1, overflow: TextOverflow.ellipsis),
                Text('${weekday(KitchenState.today)}, ${monthDay(KitchenState.today)}', style: TText.bodySm.muted),
              ]),
            ),
          ]),
          const SizedBox(height: TSpace.lg),
          StaleNotice(k),
          if (!d.kitchen.active || !d.kitchen.approved)
            Padding(
              padding: const EdgeInsets.only(bottom: TSpace.lg),
              child: TNotice(d.kitchen.approved ? 'Customers cannot order from you right now. Message TIFBOX to open your kitchen again.' : 'TIFBOX is still checking your kitchen. New customers cannot order yet.', icon: TIcons.alert, tone: Tone.warning),
            ),
          if (k.hold case final h?)
            Padding(
              padding: const EdgeInsets.only(bottom: TSpace.lg),
              child: Pressable(
                onTap: () => context.push<void>(const KitchenHoldsScreen()),
                child: TNotice('${h.slotText}, ${h.everyone ? 'all customers' : '${h.customers.length} ${h.customers.length == 1 ? 'customer' : 'customers'}'}. Tap to see it or to start again.', title: h.now ? 'Deliveries are on hold ${h.days}' : 'Hold planned ${h.days}', icon: TIcons.pauseCircle, tone: Tone.warning),
              ),
            ),
          if (d.orders.isNotEmpty)
            HeroCard(
              onTap: () => KitchenShell.switchTab(context, 1),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('WAITING FOR YOUR ANSWER', style: TText.overline.tint(TColors.inversePrimary)),
                    const SizedBox(height: TSpace.xs),
                    Text(d.orders.length == 1 ? '1 new order' : '${d.orders.length} new orders', style: TText.headlineLg.tint(Colors.white)),
                    Text('First meal: ${_first(d.orders)}', style: TText.bodySm.tint(TColors.inversePrimary)),
                  ]),
                ),
                const Icon(TIcons.arrowRight, color: Colors.white),
              ]),
            )
          else
            TCard(
              child: Row(children: [
                const IconWell(TIcons.checkCircle, color: TColors.success, background: TColors.successContainer),
                const SizedBox(width: TSpace.md),
                Expanded(child: Text('No new orders waiting. They appear here by themselves.', style: TText.titleSm)),
              ]),
            ),
          const SizedBox(height: TSpace.lg),
          StatGrid([
            StatTile(TIcons.cooking, 'Meals today', '${_count(today)}', TColors.primary, onTap: () => KitchenShell.switchTab(context, 2)),
            StatTile(TIcons.calendar, 'Meals tomorrow', '$tomorrow', TColors.tertiary, onTap: () => KitchenShell.switchTab(context, 2)),
            StatTile(TIcons.package, 'Delivered today', '${_count(today.where((m) => m.stage.isDone))}', TColors.success),
            StatTile(TIcons.recycle, 'Boxes with riders', '${k.boxesOut}', TColors.warning, onTap: () => KitchenShell.switchTab(context, 3)),
          ]),
          if (noRider.isNotEmpty) ...[
            const SizedBox(height: TSpace.lg),
            TNotice('${meals(_count(noRider))} today ${_count(noRider) == 1 ? 'has' : 'have'} no rider yet. Choose one on the Cooking tab.', icon: TIcons.bike, tone: Tone.warning),
          ],
          const SizedBox(height: TSpace.section),
          const SectionHeader.flush('Today by meal'),
          if (today.isEmpty) const TNotice('Nothing to cook today.', icon: TIcons.calendar),
          for (final s in MealSlot.values)
            if (today.where((m) => m.slot == s).toList() case final l when l.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: TSpace.sm),
                child: TCard(
                  onTap: () => KitchenShell.switchTab(context, 2, slot: s),
                  child: Row(children: [
                    IconWell(s.icon),
                    const SizedBox(width: TSpace.md),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [Expanded(child: Text(s.label, style: TText.titleSm)), Text('${_packed(l)} of ${_count(l)} packed', style: TText.label.muted)]),
                        const SizedBox(height: TSpace.sm),
                        SegmentProgress(done: _packed(l), total: _count(l)),
                      ]),
                    ),
                  ]),
                ),
              ),
        ]),
      ),
    );
  }

  static int _packed(List<StaffMeal> l) => _count(l.where((m) => m.stage.index >= MealStage.packed.index));

  static String _first(List<KitchenOrder> orders) {
    final m = orders.map((o) => o.meals.first).reduce((a, b) => b.date.isBefore(a.date) || (b.date == a.date && b.slot.index < a.slot.index) ? b : a);
    return '${friendlyDate(m.date)}, ${m.slot.label}';
  }
}

// ============================================================ New orders

class NewOrdersScreen extends StatelessWidget {
  const NewOrdersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final k = context.kitchen;
    final orders = k.data.orders;
    return Scaffold(
      appBar: const TAppBar(title: 'New orders', subtitle: 'Accept so the customer knows you will cook', large: true, showBack: false),
      body: RefreshIndicator(
        onRefresh: k.refresh,
        child: ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
          StaleNotice(k),
          if (orders.isEmpty) const EmptyState(compact: true, icon: TIcons.taskDone, title: 'No new orders', message: 'New orders appear here by themselves while the app is open.'),
          for (final o in orders) Padding(padding: const EdgeInsets.only(bottom: TSpace.md), child: _OrderCard(o, key: ValueKey(o.id))),
        ]),
      ),
    );
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard(this.o, {super.key});
  final KitchenOrder o;

  Future<void> _reject(BuildContext context) async {
    final k = context.kitchenRead;
    final why = await askReason(context, title: 'Reject this order?', subtitle: 'The whole order is cancelled and the customer is told.', reasons: _why);
    if (why == null || !context.mounted) return;
    if (!await showTConfirm(context, title: 'Reject the whole order?', message: 'All ${meals(o.meals.length)} for ${o.customer} are cancelled. This cannot be undone.${o.payment?.paid == true ? ' TIFBOX returns the UPI payment to the customer.' : ''}', confirm: 'Reject order', cancel: 'Go back', destructive: true, icon: TIcons.block) || !context.mounted) return;
    await tryAct(context, () => k.act(() => k.api.reject(o, why)), done: 'Order rejected');
  }

  @override
  Widget build(BuildContext context) {
    final k = context.kitchenRead;
    final first = o.meals.first, last = o.meals.last;
    return TCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(o.customer, style: TText.titleMd)),
          Text(o.ref, style: TText.mono),
        ]),
        Text('Ordered ${friendlyDate(o.placed)}, ${clock(o.placed)}', style: TText.bodySm.muted),
        const SizedBox(height: TSpace.md),
        BillRow('Meal', o.qty > 1 ? '${o.dish} × ${o.qty}' : o.dish),
        if (o.plan.isNotEmpty) BillRow('Plan', o.plan),
        BillRow('Meals', '${o.meals.length} · ${[for (final s in MealSlot.values) if (o.slots.contains(s)) s.label].join(' and ')}'),
        BillRow('Days', first.date == last.date ? friendlyDate(first.date) : '${friendlyDate(first.date)} to ${monthDay(last.date)}'),
        if (o.share != null && o.share! > 0) BillRow('Your share', rupees(o.share!), bold: true),
        if (o.address.isNotEmpty) ...[
          const SizedBox(height: TSpace.sm),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(TIcons.mapPin, size: TIcon.sm, color: TColors.primary),
            const SizedBox(width: TSpace.sm),
            Expanded(child: Text(o.address, style: TText.bodySm.muted)),
          ]),
        ],
        if (o.payment case final p?) ...[const SizedBox(height: TSpace.lg), _PaymentPart(o, p)],
        const SizedBox(height: TSpace.lg),
        Row(children: [
          Expanded(child: TButton('Reject', variant: TButtonVariant.danger, size: TButtonSize.md, onPressed: () => _reject(context))),
          const SizedBox(width: TSpace.sm),
          Expanded(flex: 2, child: BusyButton('Accept', icon: TIcons.check, size: TButtonSize.md, onPressed: !o.canAccept ? null : () => tryAct(context, () => k.act(() => k.api.accept(o)), done: 'Accepted. It is on your cooking list.'))),
        ]),
      ]),
    );
  }
}

/// The UPI payment of a new order: look for it in the bank app, then answer.
class _PaymentPart extends StatelessWidget {
  const _PaymentPart(this.o, this.p);
  final KitchenOrder o;
  final KitchenPayment p;

  static const _reasons = ['The money has not arrived in our account', 'The amount is not right', 'The UPI number does not match', 'The screenshot is not readable'];

  Future<void> _received(BuildContext context) async {
    final k = context.kitchenRead;
    if (!await showTConfirm(context, title: 'Has ${rupees(p.amount)} arrived?', message: 'Look in your own bank or UPI app, not only at the screenshot. UPI number ${p.reference ?? ''}. This cannot be undone.', confirm: 'Yes, it arrived', cancel: 'Go back', icon: TIcons.bank) || !context.mounted) return;
    await tryAct(context, () => k.act(() => k.api.reviewPayment(p.id!, received: true)), done: 'Payment confirmed. You can accept the order.');
  }

  Future<void> _missing(BuildContext context) async {
    final k = context.kitchenRead;
    final why = await askReason(context, title: 'Payment not found?', subtitle: 'The customer reads this and can send it again.', reasons: _reasons);
    if (why == null || !context.mounted) return;
    await tryAct(context, () => k.act(() => k.api.reviewPayment(p.id!, received: false, reason: why)), done: 'The customer is told');
  }

  @override
  Widget build(BuildContext context) {
    if (p.paid) return TNotice('${rupees(p.amount)} received by UPI. The rider collects no cash.', icon: TIcons.checkCircle, tone: Tone.success);
    if (!p.toCheck) return TNotice('The customer pays ${rupees(p.amount)} by UPI. You can accept the order after the payment.', title: 'Waiting for the payment', icon: TIcons.hourglass);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const TNotice('Look for it in your bank or UPI app before you accept the order.', title: 'Check this UPI payment', icon: TIcons.bank, tone: Tone.warning),
      const SizedBox(height: TSpace.sm),
      BillRow('Amount', rupees(p.amount), bold: true),
      if (p.reference != null) BillRow('UPI number', p.reference!),
      if (p.sent case final t?) BillRow('Sent', '${friendlyDate(t)}, ${clock(t)}'),
      if (p.proof case final path?) TButton.text('See the screenshot', icon: TIcons.photos, onPressed: () => showTSheet<void>(context, title: 'Payment screenshot', subtitle: '${o.customer}, ${rupees(p.amount)}', scrollable: true, builder: (_) => _Proof(path))),
      Row(children: [
        Expanded(child: TButton.secondary('Not found', size: TButtonSize.md, onPressed: () => _missing(context))),
        const SizedBox(width: TSpace.sm),
        Expanded(child: TButton.tonal('Received', expand: true, icon: TIcons.check, onPressed: () => _received(context))),
      ]),
    ]);
  }
}

class _Proof extends StatefulWidget {
  const _Proof(this.path);
  final String path;

  @override
  State<_Proof> createState() => _ProofState();
}

class _ProofState extends State<_Proof> {
  late Future<Uint8List> _photo = context.kitchenRead.api.paymentProof(widget.path);

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _photo,
        builder: (context, s) => s.hasError
            ? ErrorState(title: 'No screenshot', message: s.error is ApiException ? (s.error! as ApiException).message : 'Please try again.', onRetry: () => setState(() => _photo = context.kitchenRead.api.paymentProof(widget.path)))
            : s.hasData
                ? ClipRRect(borderRadius: BorderRadius.circular(TRadius.md), child: InteractiveViewer(child: Image.memory(s.data!, fit: BoxFit.contain, semanticLabel: 'Payment screenshot', errorBuilder: (_, _, _) => const TNotice('This file is not a picture.', icon: TIcons.alert, tone: Tone.warning))))
                : const SizedBox(height: 240, child: Center(child: TSpinner())),
      );
}

// ============================================================ Cooking

class CookingScreen extends StatefulWidget {
  const CookingScreen({super.key});

  @override
  State<CookingScreen> createState() => _CookingScreenState();
}

class _CookingScreenState extends State<CookingScreen> {
  DateTime? _day;
  MealSlot? _slot;

  void show(MealSlot slot) => setState(() {
        _day = null;
        _slot = slot;
      });

  @override
  Widget build(BuildContext context) {
    final k = context.kitchen;
    final days = k.days;
    final day = days.contains(_day) ? _day! : KitchenState.today;
    final all = k.on(day);
    final slots = [for (final s in MealSlot.values) if (all.any((m) => m.slot == s)) s];
    // Opens on the first meal of the day that still has work.
    final slot = slots.contains(_slot) ? _slot : slots.where((s) => all.any((m) => m.slot == s && m.stage.index < MealStage.onTheWay.index)).firstOrNull ?? slots.firstOrNull;
    final list = all.where((m) => m.slot == slot).toList();
    final later = day.isAfter(KitchenState.today);
    List<StaffMeal> at(Set<MealStage> s) => list.where((m) => s.contains(m.stage)).toList();
    final toStart = at({MealStage.scheduled, MealStage.accepted}), cooking = at({MealStage.cooking}), packed = at({MealStage.packed}), out = at({MealStage.onTheWay}), done = at({MealStage.delivered, MealStage.boxBack});
    final waiting = k.data.orders.where((o) => o.meals.any((m) => m.date == day && m.slot == slot)).length;
    final riders = {for (final m in packed) m.riderId};
    return Scaffold(
      appBar: TAppBar(title: 'Cooking', subtitle: slot == null ? friendlyDate(day) : '${friendlyDate(day)} · ${meals(_count(list))}', large: true, showBack: false),
      body: Column(children: [
        ChipRail(labels: [for (final d in days) friendlyDate(d)], index: days.indexOf(day), onChanged: (i) => setState(() => _day = days[i])),
        if (slots.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.md),
            child: TSegmented(labels: [for (final s in slots) s.label], index: slots.indexOf(slot!), onChanged: (i) => setState(() => _slot = slots[i])),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: k.refresh,
            child: ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
              StaleNotice(k),
              if (list.isEmpty) EmptyState(compact: true, icon: TIcons.cooking, title: 'Nothing to cook', message: 'No accepted meals for ${friendlyDate(day).toLowerCase()}.'),
              if (list.isNotEmpty) _ToCook(list),
              if (waiting > 0) Padding(padding: const EdgeInsets.only(top: TSpace.md), child: TNotice(waiting == 1 ? '1 new order for this meal is waiting for your answer.' : '$waiting new orders for this meal are waiting for your answer.', icon: TIcons.bellRing, tone: Tone.warning)),
              if (later && list.isNotEmpty) ...[
                const SizedBox(height: TSpace.xl),
                const SectionHeader.flush('Planned', subtitle: 'You can start cooking on the day itself'),
                for (final m in list) _MealRow(m),
              ] else ...[
                _group('To start', toStart, 'Start cooking', TIcons.flame, MealStage.cooking),
                _group('Cooking', cooking, 'Packed', TIcons.packed, MealStage.packed),
                if (packed.isNotEmpty) ...[
                  const SizedBox(height: TSpace.xl),
                  SectionHeader.flush('Packed (${_count(packed)})', subtitle: 'Give these to the rider'),
                  for (final r in riders) _RiderGroup(rider: k.rider(r), riderId: r, list: packed.where((m) => m.riderId == r).toList()),
                ],
                _group('On the way', out),
                _group('Delivered', done),
              ],
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _group(String title, List<StaffMeal> list, [String? action, IconData? icon, MealStage? to]) => list.isEmpty
      ? const SizedBox.shrink()
      : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SizedBox(height: TSpace.xl),
          SectionHeader.flush('$title (${_count(list)})'),
          for (final m in list) _MealRow(m, action: action, to: to),
          if (action != null && list.length > 1) BusyButton('$action: all ${list.length}', icon: icon, size: TButtonSize.md, onPressed: () => _moveAll(context, list, to!, title: '$action: all ${list.length}?')),
        ]);
}

/// Moves several meals one by one, and says how many did not work.
Future<void> _moveAll(BuildContext context, List<StaffMeal> list, MealStage to, {required String title, String message = 'Customers can see this step. It cannot be taken back.', String confirm = 'Yes, all'}) async {
  if (!await showTConfirm(context, title: title, message: message, confirm: confirm, icon: TIcons.checkCircle) || !context.mounted) return;
  final k = context.kitchenRead;
  final bad = <String>[];
  await k.act(() async {
    for (final m in list) {
      try {
        await k.api.move(m, to);
      } on ApiException catch (e) {
        bad.add(e.message);
        // Offline: the rest would fail in the same way, one timeout at a time.
        if (e.kind != ApiFailure.rejected) break;
      }
    }
  });
  if (context.mounted && bad.isNotEmpty) showTSnack(context, 'Not all meals were changed: ${bad.first}', tone: SnackTone.error);
}

class _ToCook extends StatelessWidget {
  const _ToCook(this.list);
  final List<StaffMeal> list;

  @override
  Widget build(BuildContext context) {
    final dishes = <String, int>{};
    for (final m in list) {
      dishes[m.dish] = (dishes[m.dish] ?? 0) + m.qty;
    }
    return HeroCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('IN TOTAL', style: TText.overline.tint(TColors.inversePrimary)),
        const SizedBox(height: TSpace.sm),
        for (final e in dishes.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: TSpace.xs),
            child: Row(children: [Expanded(child: Text(e.key, style: TText.titleMd.tint(Colors.white))), Text('${e.value}', style: TText.headline.tint(Colors.white))]),
          ),
      ]),
    );
  }
}

class _MealRow extends StatelessWidget {
  const _MealRow(this.m, {this.action, this.to});
  final StaffMeal m;
  final String? action;
  final MealStage? to;

  @override
  Widget build(BuildContext context) {
    final k = context.kitchen;
    return Padding(
      padding: const EdgeInsets.only(bottom: TSpace.sm),
      child: TCard(
        padding: const EdgeInsets.fromLTRB(TSpace.lg, TSpace.md, TSpace.md, TSpace.md),
        onTap: () => showTSheet<void>(context, title: m.customer, subtitle: '${m.ref} · ${m.when}', scrollable: true, builder: (_) => _MealSheet(m.id)),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(m.title, style: TText.titleSm),
              Text('${m.customer} · ${k.rider(m.riderId)?.name ?? (m.riderId == null ? 'no rider yet' : 'rider chosen')}', style: TText.bodySm.muted, maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
          const SizedBox(width: TSpace.sm),
          if (action != null)
            BusyButton(action!, variant: TButtonVariant.tonal, size: TButtonSize.sm, expand: false, onPressed: () => tryAct(context, () => k.act(() => k.api.move(m, to!))))
          else
            const Icon(TIcons.chevronRight, size: TIcon.md, color: TColors.outline),
        ]),
      ),
    );
  }
}

class _RiderGroup extends StatelessWidget {
  const _RiderGroup({required this.rider, required this.riderId, required this.list});
  final Rider? rider;
  final String? riderId;
  final List<StaffMeal> list;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: TSpace.md),
        child: TCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              IconWell(TIcons.bike, color: riderId == null ? TColors.warning : TColors.primary, background: riderId == null ? TColors.warningContainer : TColors.secondaryContainer),
              const SizedBox(width: TSpace.md),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(riderId == null ? 'No rider yet' : rider?.name ?? 'Rider', style: TText.titleMd),
                  Text(riderId == null ? meals(_count(list)) : '${meals(_count(list))} · ${rider?.onDuty == true ? 'on duty' : 'not on duty'}', style: TText.bodySm.muted),
                ]),
              ),
              if (rider?.phone != null) TIconButton(TIcons.phone, tooltip: 'Call rider', background: TColors.surfaceContainer, onPressed: () => callNumber(context, rider!.phone!)),
            ]),
            const SizedBox(height: TSpace.sm),
            for (final m in list)
              TListTile(title: m.customer, subtitle: '${m.title} · ${m.address}', inset: false, dense: true, onTap: () => showTSheet<void>(context, title: m.customer, subtitle: '${m.ref} · ${m.when}', scrollable: true, builder: (_) => _MealSheet(m.id))),
            const SizedBox(height: TSpace.sm),
            if (riderId == null)
              TButton('Choose rider', icon: TIcons.bike, size: TButtonSize.md, expand: true, onPressed: () => chooseRider(context, list))
            else
              BusyButton('Given to ${rider?.name.split(' ').first ?? 'the rider'}', icon: TIcons.handover, size: TButtonSize.md, onPressed: () => _moveAll(context, list, MealStage.onTheWay, title: 'All ${meals(_count(list))} handed over?', message: 'Customers are told that their meal is on the way.', confirm: 'Yes, handed over')),
          ]),
        ),
      );
}

/// Picks a rider for the orders of [list]. It counts for every meal of those
/// orders that is still to come.
Future<void> chooseRider(BuildContext context, List<StaffMeal> list) async {
  final k = context.kitchenRead;
  final current = {for (final m in list) m.riderId}.singleOrNull;
  final id = await showTSheet<String>(
    context,
    title: 'Choose a rider',
    subtitle: 'Also for the remaining meals of ${list.length == 1 ? 'this order' : 'these orders'}',
    scrollable: true,
    builder: (ctx) => Column(children: [
      if (k.data.riders.isEmpty) const TNotice('There are no riders yet. Add one under Kitchen, Riders.', icon: TIcons.bike),
      for (final r in k.data.riders)
        Padding(
          padding: const EdgeInsets.only(bottom: TSpace.sm),
          child: TSelectCard(
            selected: r.id == current,
            icon: TIcons.bike,
            onTap: () => Navigator.pop(ctx, r.id),
            trailing: r.onDuty ? const TBadge.status('On duty') : null,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(r.name, style: TText.titleSm), Text(r.ours ? 'Your kitchen\'s rider' : 'TIFBOX rider', style: TText.bodySm.muted)]),
          ),
        ),
    ]),
  );
  if (id == null || !context.mounted) return;
  await tryAct(context, () => k.act(() async {
    for (final order in {for (final m in list) m.orderId}) {
      await k.api.assign(order, id);
    }
  }), done: '${k.rider(id)?.name ?? 'Rider'} is assigned');
}

class _MealSheet extends StatelessWidget {
  const _MealSheet(this.id);
  final String id;

  @override
  Widget build(BuildContext context) {
    final k = context.kitchen;
    final m = k.byId(id);
    if (m == null) return const TNotice('This meal is no longer with your kitchen.', icon: TIcons.info);
    final early = m.stage.index < MealStage.onTheWay.index;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [TBadge.status(m.stage.label, tone: m.stage.tone), const Spacer(), Text(friendlyDate(m.date), style: TText.label.muted)]),
      const SizedBox(height: TSpace.md),
      BillRow('Meal', m.title),
      if (m.plan.isNotEmpty) BillRow('Plan', m.plan),
      BillRow('Rider', k.rider(m.riderId)?.name ?? (m.riderId == null ? 'Not chosen' : 'Chosen by TIFBOX')),
      if (m.deliveredAt != null && m.stage.isDone) BillRow('Delivered', clock(m.deliveredAt!)),
      const SizedBox(height: TSpace.sm),
      Text(m.address, style: TText.body.muted),
      const SizedBox(height: TSpace.lg),
      Row(children: [
        Expanded(child: TButton.secondary('Call', icon: TIcons.phone, size: TButtonSize.md, onPressed: m.customerPhone == null ? null : () => callNumber(context, m.customerPhone!))),
        if (m.stage.isOpen) ...[const SizedBox(width: TSpace.sm), Expanded(child: TButton.secondary(m.riderId == null ? 'Choose rider' : 'Change rider', icon: TIcons.bike, size: TButtonSize.md, onPressed: () => chooseRider(context, [m])))],
      ]),
      // Without a rider nobody else can finish it.
      if (m.stage == MealStage.onTheWay && m.riderId == null) ...[
        const SizedBox(height: TSpace.sm),
        BusyButton('We delivered it ourselves', icon: TIcons.check, size: TButtonSize.md, onPressed: () => tryAct(context, () => k.act(() => k.api.move(m, MealStage.delivered)))),
      ],
      if (early)
        Center(
          child: TButton.text('Cancel this meal', icon: TIcons.block, onPressed: () async {
            final why = await askReason(context, title: 'Cancel this meal?', subtitle: 'Only this meal. The rest of the order goes on.', reasons: _why);
            if (why == null || !context.mounted) return;
            if (!await showTConfirm(context, title: 'Cancel this meal?', message: '${m.customer}, ${friendlyDate(m.date)}, ${m.slot.label}. The customer is told. This cannot be undone.', confirm: 'Cancel meal', cancel: 'Go back', destructive: true, icon: TIcons.block) || !context.mounted) return;
            if (await tryAct(context, () => k.act(() => k.api.cancelMeal(m, why)), done: 'Meal cancelled') && context.mounted) Navigator.pop(context);
          }),
        ),
    ]);
  }
}

// ============================================================ Boxes

class KitchenBoxesScreen extends StatelessWidget {
  const KitchenBoxesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final k = context.kitchen;
    final today = KitchenState.today;
    // Riders who carry meals today and have no count yet.
    final missing = <(Rider, bool, int)>[];
    for (final evening in [false, true]) {
      final byRider = <String, int>{};
      for (final m in k.on(today).where((m) => (m.slot == MealSlot.dinner) == evening && m.riderId != null)) {
        byRider[m.riderId!] = (byRider[m.riderId!] ?? 0) + m.qty;
      }
      for (final e in byRider.entries) {
        final r = k.rider(e.key);
        if (r != null && !k.data.handovers.any((h) => h.date == today && h.evening == evening && h.riderId == r.id)) missing.add((r, evening, e.value));
      }
    }
    final open = k.data.handovers.where((h) => !h.closed).toList(), closed = k.data.handovers.where((h) => h.closed).toList();
    void edit({Handover? h, Rider? r, bool evening = false, int suggested = 0}) => showTSheet<void>(context,
        title: h?.riderName ?? r?.name ?? 'Rider', subtitle: '${friendlyDate(h?.date ?? today)}, ${(h?.evening ?? evening) ? 'Dinner' : 'Lunch'}', builder: (_) => _BoxForm(date: h?.date ?? today, evening: h?.evening ?? evening, riderId: h?.riderId ?? r!.id, given: h?.given ?? suggested, back: h?.back ?? 0));
    return Scaffold(
      appBar: TAppBar(title: 'Tiffin boxes', subtitle: '${k.boxesOut} still with riders', large: true, showBack: false),
      body: RefreshIndicator(
        onRefresh: k.refresh,
        child: ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
          StaleNotice(k),
          if (missing.isNotEmpty) const SectionHeader.flush('Count for today', subtitle: 'The rider confirms your number'),
          for (final (r, evening, n) in missing)
            Padding(
              padding: const EdgeInsets.only(bottom: TSpace.sm),
              child: TCard(
                child: Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(r.name, style: TText.titleSm), Text('${evening ? 'Dinner' : 'Lunch'} · carries ${meals(n)}', style: TText.bodySm.muted)])),
                  TButton.tonal('Add count', size: TButtonSize.sm, onPressed: () => edit(r: r, evening: evening, suggested: n)),
                ]),
              ),
            ),
          if (missing.isNotEmpty) const SizedBox(height: TSpace.xl),
          const SectionHeader.flush('Not back yet'),
          if (open.isEmpty) const TNotice('All counted boxes are back.', icon: TIcons.checkCircle),
          for (final h in open) _HandoverCard(h, onTap: () => edit(h: h)),
          if (closed.isNotEmpty) ...[
            const SizedBox(height: TSpace.xl),
            const SectionHeader.flush('Complete', subtitle: 'Last two weeks'),
            for (final h in closed) _HandoverCard(h, onTap: () => edit(h: h)),
          ],
        ]),
      ),
    );
  }
}

class _HandoverCard extends StatelessWidget {
  const _HandoverCard(this.h, {required this.onTap});
  final Handover h;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: TSpace.sm),
        child: TCard(
          onTap: onTap,
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(h.riderName ?? 'Rider', style: TText.titleSm),
                Text('${friendlyDate(h.date)}, ${h.half}', style: TText.bodySm.muted),
                const SizedBox(height: TSpace.xs),
                Text('${h.back} of ${h.given} back', style: TText.label),
              ]),
            ),
            const SizedBox(width: TSpace.sm),
            TBadge.status(h.closed ? 'Complete' : h.waitsForRider ? 'Rider to confirm' : 'Boxes out', tone: h.closed ? Tone.success : h.waitsForRider ? Tone.neutral : Tone.warning),
          ]),
        ),
      );
}

class _BoxForm extends StatefulWidget {
  const _BoxForm({required this.date, required this.evening, required this.riderId, required this.given, required this.back});
  final DateTime date;
  final bool evening;
  final String riderId;
  final int given;
  final int back;

  @override
  State<_BoxForm> createState() => _BoxFormState();
}

class _BoxFormState extends State<_BoxForm> {
  late int _given = widget.given;
  late int _back = widget.back;

  @override
  Widget build(BuildContext context) => Column(children: [
        CountField(label: 'Given to the rider', value: _given, onChanged: (v) => setState(() {
          _given = v;
          if (_back > v) _back = v;
        })),
        const SizedBox(height: TSpace.lg),
        CountField(label: 'Back in the kitchen', subtitle: 'In total', value: _back, max: _given, onChanged: (v) => setState(() => _back = v)),
        const SizedBox(height: TSpace.xl),
        BusyButton('Save', onPressed: _given == 0 && widget.given == 0
            ? null
            : () async {
                final k = context.kitchenRead;
                if (await tryAct(context, () => k.act(() => k.api.saveBoxes(date: widget.date, evening: widget.evening, riderId: widget.riderId, given: _given, back: _back))) && context.mounted) Navigator.pop(context);
              }),
      ]);
}
