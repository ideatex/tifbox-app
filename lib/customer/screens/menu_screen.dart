import '../../core/ui.dart';
import '../../data/app_state.dart';
import '../../data/mock_data.dart' show planPrice, plansFor;
import '../../data/models.dart';
import '../widgets/kitchen_cards.dart';
import 'checkout_screens.dart';

const orderSteps = ['Slots', 'Meals', 'Plan', 'Checkout'];

// ============================================================ 18 Menu & meal selection

/// Choose Meal Slot (multi-select) → Choose Meal Type (Student / Office /
/// Healthy) with quantity. Operates on the cart's kitchen.
/// Starts (or continues) an order with [k]. If the cart already holds meals
/// from another kitchen, asks before replacing it, so nothing is lost silently.
/// Returns false when the customer keeps their current cart.
Future<bool> confirmStartCart(BuildContext context, Kitchen k) async {
  final app = context.appRead;
  final current = app.cart.kitchen;
  if (current != null && current.id != k.id && !app.cart.isEmpty) {
    final ok = await showTConfirm(
      context,
      title: 'Start a new cart?',
      message: 'Your cart has meals from ${current.name}. Ordering from ${k.name} will clear it.',
      confirm: 'Start new cart',
      icon: Icons.remove_shopping_cart_rounded,
    );
    if (!ok) return false;
  }
  app.startCart(k);
  return true;
}

/// Every "order from this kitchen" entry point (cards, detail, plans, search)
/// goes through here. Pass [meal] to open its details sheet on arrival.
Future<void> orderFrom(BuildContext context, Kitchen k, {Meal? meal}) async {
  if (await confirmStartCart(context, k) && context.mounted) context.push(MenuScreen(openMeal: meal));
}

class MenuScreen extends StatefulWidget {
  const MenuScreen({super.key, this.openMeal});

  /// Opens this meal's details sheet once the menu is on screen (used by
  /// search, so a meal result goes straight to "Add to cart").
  final Meal? openMeal;

  @override
  State<MenuScreen> createState() => _MenuScreenState();
}

class _MenuScreenState extends State<MenuScreen> {
  ThaliType? _type; // null = all

  @override
  void initState() {
    super.initState();
    final m = widget.openMeal;
    if (m != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final app = context.appRead;
        // Make sure a slot this meal is served in is selected, or the sheet
        // would have nothing to add to.
        if (!m.slots.any(app.cart.slots.contains)) app.toggleSlot(m.slots.first);
        showMealSheet(context, m);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final cart = app.cart;
    final k = cart.kitchen;
    if (k == null) {
      return Scaffold(
        appBar: const TAppBar(title: 'Select Meals'),
        body: EmptyState(icon: Icons.storefront_rounded, title: 'Pick a kitchen first', message: 'Choose a kitchen to see its daily thalis.', actionLabel: 'Go back', onAction: () => Navigator.pop(context)),
      );
    }
    final meals = k.meals.where((m) => _type == null || m.type == _type).toList();
    final slotNames = MealSlot.values.where(cart.slots.contains).map((s) => s.label).join(' & ');
    final count = cart.itemCount;

    return Scaffold(
      backgroundColor: TColors.canvas,
      appBar: TAppBar(title: 'Select Meals', subtitle: k.name, background: TColors.canvas),
      body: ListView(padding: const EdgeInsets.only(bottom: TSpace.xl), children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: TSpace.page),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const StepProgress(step: 2, total: 4, labels: orderSteps),
        const SizedBox(height: TSpace.xl),
        Row(children: [
          Expanded(child: Text('1. Choose meal slots', style: TText.sectionTitle)),
          const TBadge('Multi-slot enabled', tone: Tone.success, icon: Icons.done_all_rounded, dense: true),
        ]),
        const SizedBox(height: TSpace.xs),
        Text('Pick one or more. Each slot is delivered separately.', style: TText.bodySm.muted),
        const SizedBox(height: TSpace.md),
        Row(children: [
          for (final s in MealSlot.values) ...[
            Expanded(child: _SlotToggle(slot: s, selected: cart.slots.contains(s), enabled: k.slots.contains(s), time: k.timings[s] ?? s.window, onTap: () => app.toggleSlot(s))),
            if (s != MealSlot.dinner) const SizedBox(width: TSpace.sm),
          ],
        ]),
        const SizedBox(height: TSpace.xl),
        Text('2. Choose your thali', style: TText.sectionTitle),
          ]),
        ),
        const SizedBox(height: TSpace.md),
        // Runs edge to edge like every other rail.
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: TSpace.page),
          child: Row(children: [
            TChip('All Thalis', selected: _type == null, onTap: () => setState(() => _type = null)),
            for (final t in ThaliType.values) ...[
              const SizedBox(width: TSpace.sm),
              TChip(t.label, icon: t.icon, selected: _type == t, onTap: () => setState(() => _type = t)),
            ],
          ]),
        ),
        const SizedBox(height: TSpace.md),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: TSpace.page),
          child: AnimatedSwitcher(
          duration: TMotion.surfaceEnter,
          child: Column(key: ValueKey(_type), children: [
            for (final m in meals) ...[
              MealCard(
                meal: m,
                qty: cart.qtyFor(m.id),
                showSlots: true,
                note: m.slots.intersection(cart.slots).isEmpty ? 'Not served at $slotNames' : null,
                onTap: () => showMealSheet(context, m),
                onQty: m.slots.intersection(cart.slots).isEmpty
                    ? null
                    : (q) {
                        app.setMealQty(m, q);
                      },
              ),
              if (m != meals.last) const DashedDivider(),
            ],
          ]),
        )),
      ]),
      bottomNavigationBar: AnimatedSwitcher(
        duration: TMotion.surfaceEnter,
        transitionBuilder: (c, a) => SizeTransition(sizeFactor: a, alignment: Alignment.topCenter, child: c),
        child: StickyBar(
          key: ValueKey(count == 0),
          child: count == 0
              ? Row(children: [
                  const Icon(Icons.touch_app_rounded, color: TColors.outline),
                  const SizedBox(width: TSpace.sm),
                  Expanded(child: Text('Add a thali to continue', style: TText.body.muted)),
                ])
              : TButton(
                  'Choose plan · $count ${count == 1 ? 'meal' : 'meals'}',
                  trailingText: rupees(cart.lines.fold<int>(0, (a, l) => a + l.$2.price * l.$3)),
                  onPressed: () => context.push(const PlanScreen()),
                ),
        ),
      ),
    );
  }
}

// ============================================================ Meal details sheet

/// Meal details & customisation ("Make it your way" in the reference):
/// photo, what is in the tiffin, which slots to deliver it in, quantity, and
/// a price-in-button CTA that writes straight to the cart.
Future<void> showMealSheet(BuildContext context, Meal m) =>
    showTSheet(context, title: m.name, subtitle: context.appRead.cart.kitchen?.name, builder: (_) => _MealSheet(m));

class _MealSheet extends StatefulWidget {
  const _MealSheet(this.m);
  final Meal m;

  @override
  State<_MealSheet> createState() => _MealSheetState();
}

class _MealSheetState extends State<_MealSheet> {
  late final Cart _cart = context.appRead.cart;
  late final List<MealSlot> _eligible = MealSlot.values.where((s) => _cart.slots.contains(s) && widget.m.slots.contains(s)).toList();
  late final Set<MealSlot> _chosen = {
    for (final s in _eligible)
      if (_cart.qty[(s, widget.m.id)] != null) s,
  };
  late int _q = _cart.qtyFor(widget.m.id).clamp(1, 9);
  late final bool _inCart = _chosen.isNotEmpty;

  @override
  void initState() {
    super.initState();
    if (_chosen.isEmpty) _chosen.addAll(_eligible);
  }

  void _save() {
    final app = context.appRead;
    for (final s in _eligible) {
      app.setLineQty(s, widget.m, _chosen.contains(s) ? _q : 0);
    }
    Navigator.pop(context);
    final n = _q * _chosen.length;
    showTSnack(context, _chosen.isEmpty ? '${widget.m.name} removed' : 'Added $n × ${widget.m.name}', tone: SnackTone.success);
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    final parts = m.description.split(RegExp(r',\s*|\s+&\s+')).where((p) => p.trim().isNotEmpty).toList();
    final total = m.price * _q * _chosen.length;
    final label = _chosen.isEmpty ? (_inCart ? 'Remove from cart' : 'Choose a slot') : (_inCart ? 'Update cart' : 'Add to cart');
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Flexible(
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            FoodImage(m.image, height: MediaQuery.sizeOf(context).height < 720 ? 120 : 180, width: double.infinity, radius: TRadius.lg, semanticLabel: m.name),
            const SizedBox(height: TSpace.md),
            Row(children: [
              VegMark(veg: m.veg),
              const SizedBox(width: TSpace.sm),
              TBadge(m.type.tag, tone: m.type == ThaliType.office ? Tone.brand : m.type == ThaliType.healthy ? Tone.success : Tone.peach, dense: true),
              const Spacer(),
              Text(rupees(m.price), style: TText.headlineSm.brand),
              if (m.kcal != null) Text('  ·  ${m.kcal} kcal', style: TText.bodySm.muted),
            ]),
            const SizedBox(height: TSpace.lg),
            Text("What's in your tiffin", style: TText.titleMd),
            const SizedBox(height: TSpace.sm),
            for (final p in parts)
              Padding(
                padding: const EdgeInsets.only(bottom: TSpace.sm),
                child: Row(children: [
                  const Icon(Icons.check_circle_rounded, size: TIcon.sm, color: TColors.success),
                  const SizedBox(width: TSpace.sm),
                  Expanded(child: Text(p.trim(), style: TText.body)),
                ]),
              ),
            const SizedBox(height: TSpace.md),
            Row(children: [
              Expanded(child: Text('Deliver in', style: TText.titleMd)),
              Text('Required', style: TText.label.muted),
            ]),
            const SizedBox(height: TSpace.sm),
            if (_eligible.isEmpty)
              Text('Not served in the slots you picked. Add ${m.slots.map((s) => s.label).join(' or ')} above first.', style: TText.bodySm.tint(TColors.warning))
            else
              Wrap(spacing: TSpace.sm, runSpacing: TSpace.sm, children: [
                for (final s in _eligible)
                  TChip(s.label, icon: s.icon, selected: _chosen.contains(s), onTap: () => setState(() => _chosen.contains(s) ? _chosen.remove(s) : _chosen.add(s))),
              ]),
            const SizedBox(height: TSpace.lg),
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Quantity', style: TText.titleMd),
                  Text('per slot', style: TText.bodySm.muted),
                ]),
              ),
              QuantityStepper(value: _q, min: 1, onChanged: (q) => setState(() => _q = q)),
            ]),
          ]),
        ),
      ),
      const SizedBox(height: TSpace.lg),
      TButton(
        label,
        trailingText: _chosen.isEmpty ? null : rupees(total),
        variant: _chosen.isEmpty && _inCart ? TButtonVariant.danger : TButtonVariant.primary,
        onPressed: _chosen.isEmpty && !_inCart ? null : _save,
      ),
    ]);
  }
}

class _SlotToggle extends StatelessWidget {
  const _SlotToggle({required this.slot, required this.selected, required this.enabled, required this.time, required this.onTap});
  final MealSlot slot;
  final bool selected;
  final bool enabled;
  final String time;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        selected: selected,
        enabled: enabled,
        label: '${slot.label}, $time',
        child: Opacity(
          opacity: enabled ? 1 : TOpacity.disabled,
          child: Pressable(
            onTap: enabled ? onTap : () => showTSnack(context, '${slot.label} is not served by this kitchen'),
            child: AnimatedContainer(
              duration: TMotion.surfaceEnter,
              curve: TMotion.enterCurve,
              padding: const EdgeInsets.symmetric(vertical: TSpace.md, horizontal: TSpace.xs),
              decoration: BoxDecoration(
                color: selected ? TColors.secondaryContainer : TColors.surface,
                borderRadius: TRadius.card,
                border: Border.all(color: selected ? TColors.primary : TColors.outlineVariant, width: selected ? 1.6 : 1),
                boxShadow: selected ? null : TShadow.soft,
              ),
              child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
                Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(slot.icon, color: TColors.primary, size: TIcon.lg),
                  const SizedBox(height: TSpace.xs),
                  Text(slot.label, style: TText.titleSm.tint(selected ? TColors.onSecondaryContainer : TColors.onSurface)),
                  const SizedBox(height: TSpace.xxs),
                  Text(enabled ? time : 'Not served', style: TText.caption.muted, textAlign: TextAlign.center),
                ]),
                Positioned(
                  top: -6,
                  right: -2,
                  child: AnimatedScale(
                    scale: selected ? 1 : 0,
                    duration: TMotion.surfaceEnter,
                    curve: Curves.easeOutBack,
                    child: const CircleAvatar(radius: 10, backgroundColor: TColors.primary, child: Icon(Icons.check_rounded, size: TIcon.xs, color: Colors.white)),
                  ),
                ),
              ]),
            ),
          ),
        ),
      );
}

// ============================================================ 19 Plan selection

/// Selects a plan; if the applied promo stops applying, says so.
void _choosePlan(BuildContext context, PlanKind kind) {
  final dropped = context.appRead.setPlan(kind);
  if (dropped != null) showTSnack(context, '$dropped removed: it does not apply to this plan');
}

class PlanScreen extends StatelessWidget {
  const PlanScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final cart = app.cart;
    if (cart.kitchen == null || cart.isEmpty) {
      return Scaffold(
        appBar: const TAppBar(title: 'Tiffin Plans'),
        body: EmptyState(icon: Icons.bento_rounded, title: 'Add a thali first', message: 'Plans are priced per thali, so pick your meals before choosing a plan.', actionLabel: 'Back to meals', onAction: () => Navigator.pop(context)),
      );
    }
    final firstId = cart.qty.entries.firstWhere((e) => e.value > 0).key.$2;
    final meal = cart.meal(firstId);
    final times = cart.timesFor(firstId).clamp(1, 3);
    final plans = plansFor(meal);
    final trial = plans.firstWhere((p) => p.kind == PlanKind.trial);

    Widget durationGroup(PlanKind kind) {
      final group = plans.where((p) => p.kind == kind).toList();
      return Padding(
        padding: const EdgeInsets.only(bottom: TSpace.xl),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('${kind.label} Plans (${kind.days} Days Validity)', style: TText.sectionTitle)),
            if (group.first.saveTag != null) TBadge.status(group.first.saveTag!, tone: Tone.success),
          ]),
          const SizedBox(height: TSpace.md),
          Row(children: [
            for (final p in group) ...[
              Expanded(
                child: _PlanTile(
                  title: p.timesLabel,
                  meals: '${p.meals} meals',
                  price: rupees(p.price),
                  perMeal: '${rupees(p.price / p.meals)}/meal',
                  selected: cart.plan == kind && p.timesPerDay == times,
                  enabled: p.timesPerDay == times,
                  onTap: () {
                    if (p.timesPerDay != times) {
                      showTSnack(context, '${p.timesLabel} needs ${p.timesPerDay} slot${p.timesPerDay > 1 ? 's' : ''}. Go back to change slots.', action: 'Change', onAction: () => Navigator.pop(context));
                    } else {
                      _choosePlan(context, kind);
                    }
                  },
                ),
              ),
              if (p != group.last) const SizedBox(width: TSpace.sm),
            ],
          ]),
        ]),
      );
    }

    final selected = cart.plan;
    final summary = selected == PlanKind.single ? 'Single Order · Today' : '${planPrice(meal, selected, times).title} · ${selected == PlanKind.trial ? 3 : selected.days} Days';

    return Scaffold(
      appBar: TAppBar(title: 'Tiffin Plans', subtitle: '${meal.name} · ${cart.kitchen!.name}'),
      body: ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
        const StepProgress(step: 3, total: 4, labels: orderSteps),
        const SizedBox(height: TSpace.lg),
        TNotice('You picked ${MealSlot.values.where(cart.slots.contains).map((s) => s.label).join(' & ')}, so ${['One', 'Two', 'Three'][times - 1]} Time plans apply.'),
        const SizedBox(height: TSpace.lg),
        _PlanRow(
          icon: Icons.shopping_bag_rounded,
          title: 'Single Order',
          subtitle: 'Just this order, delivered today',
          price: rupees(cart.lines.fold<int>(0, (a, l) => a + l.$2.price * l.$3)),
          selected: selected == PlanKind.single,
          onTap: () => _choosePlan(context, PlanKind.single),
        ),
        const SizedBox(height: TSpace.md),
        _PlanRow(
            enabled: times == 1,
            icon: Icons.science_rounded,
            badge: 'TRIAL PLAN',
            title: '3-Day Starter Tiffin',
            subtitle: times == 1 ? 'Valid 3 days · 1 meal/day' : 'Trial covers one slot only',
            price: rupees(trial.price),
            selected: selected == PlanKind.trial,
            onTap: times == 1 ? () => _choosePlan(context, PlanKind.trial) : () => showTSnack(context, 'The trial covers one slot. Keep a single slot to try it.'),
          ),
        const SizedBox(height: TSpace.xl),
        durationGroup(PlanKind.weekly),
        durationGroup(PlanKind.halfMonthly),
        durationGroup(PlanKind.monthly),
        TCard(
          shadow: false,
          color: TColors.surfaceContainer,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final t in const [
              (Icons.pause_circle_rounded, 'Hold anytime: skipped meals extend your validity'),
              (Icons.payments_rounded, 'Pay by Cash on Delivery on your first tiffin'),
              (Icons.recycling_rounded, 'Steel tiffin collected on your next delivery'),
            ])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: TSpace.xs),
                child: Row(children: [Icon(t.$1, size: TIcon.md, color: TColors.primary), const SizedBox(width: TSpace.sm), Expanded(child: Text(t.$2, style: TText.bodySm))]),
              ),
          ]),
        ),
      ]),
      bottomNavigationBar: StickyBar(
        top: Row(children: [
          const Icon(Icons.bento_rounded, size: TIcon.sm, color: TColors.primary),
          const SizedBox(width: TSpace.sm),
          Expanded(child: Text(summary, style: TText.bodySm.muted, maxLines: 1, overflow: TextOverflow.ellipsis)),
        ]),
        child: TButton('Continue to cart', trailingText: rupees(cart.itemTotal), onPressed: () => context.push(const CartScreen())),
      ),
    );
  }
}

class _PlanRow extends StatelessWidget {
  const _PlanRow({required this.icon, required this.title, required this.subtitle, required this.price, required this.selected, required this.onTap, this.badge, this.enabled = true});
  final bool enabled;
  final IconData icon;
  final String title;
  final String subtitle;
  final String price;
  final bool selected;
  final VoidCallback onTap;
  final String? badge;

  @override
  Widget build(BuildContext context) => TSelectCard(
        selected: selected,
        enabled: enabled,
        icon: icon,
        onTap: onTap,
        trailing: Text(price, style: TText.headlineSm),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (badge != null) ...[TBadge.status(badge!, tone: Tone.brand), const SizedBox(height: TSpace.xs)],
          Text(title, style: TText.titleMd),
          Text(subtitle, style: TText.bodySm.muted),
        ]),
      );
}

class _PlanTile extends StatelessWidget {
  const _PlanTile({required this.title, required this.meals, required this.price, required this.perMeal, required this.selected, required this.enabled, required this.onTap});
  final String title;
  final String meals;
  final String price;
  final String perMeal;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        selected: selected,
        enabled: enabled,
        child: Opacity(
          opacity: enabled ? 1 : TOpacity.disabled,
          child: Pressable(
            onTap: onTap,
            child: AnimatedContainer(
              duration: TMotion.surfaceEnter,
              padding: const EdgeInsets.symmetric(vertical: TSpace.md, horizontal: TSpace.sm),
              decoration: BoxDecoration(
                color: selected ? TColors.primary : TColors.surface,
                borderRadius: TRadius.card,
                border: Border.all(color: selected ? TColors.primary : TColors.outlineVariant),
                
              ),
              child: Column(children: [
                Text(title, style: TText.label.tint(selected ? Colors.white : TColors.onSurfaceVariant)),
                const SizedBox(height: TSpace.xs),
                Text(price, style: TText.headlineSm.tint(selected ? Colors.white : TColors.onSurface)),
                Text(meals, style: TText.bodySm.tint(selected ? Colors.white : TColors.onSurfaceVariant)),
                const SizedBox(height: TSpace.xxs),
                Text(perMeal, style: TText.caption.copyWith(color: selected ? TColors.inversePrimary : TColors.outline)),
              ]),
            ),
          ),
        ),
      );
}
