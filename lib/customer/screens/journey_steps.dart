import 'dart:async';

import 'package:flutter/services.dart';

import '../../core/ui.dart';
import '../../core/validate.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../widgets/delivery_choice.dart';
import '../widgets/filter_bar.dart';
import '../widgets/kitchen_cards.dart';
import '../widgets/location_picker.dart';
import 'journey_screen.dart';

const _pagePad = EdgeInsets.fromLTRB(TSpace.page, TSpace.sm, TSpace.page, TSpace.xl);

/// "from tomorrow", "from Mon, Dec 28".
String _from(DateTime d) {
  final f = friendlyDate(d);
  return 'from ${f.contains(',') ? f : f.toLowerCase()}';
}

String _count(int n, String one) => '$n $one${n == 1 ? '' : 's'}';

/// "Something you chose is no longer on offer", shown above a step.
class _JourneyNotice extends StatelessWidget {
  const _JourneyNotice();

  @override
  Widget build(BuildContext context) {
    final note = context.app.journeyNotice;
    return note == null ? const SizedBox.shrink() : Padding(padding: const EdgeInsets.only(bottom: TSpace.lg), child: TNotice(note, tone: Tone.warning, icon: TIcons.info));
  }
}

// ============================================================ Step 1 · Location

class LocationStep extends StatefulWidget {
  const LocationStep({super.key, this.standalone = false});

  /// Opened from Home to change the address, outside the order journey.
  final bool standalone;

  @override
  State<LocationStep> createState() => _LocationStepState();
}

class _LocationStepState extends State<LocationStep> {
  /// Kitchens that reach the address. While [_checking] it is the last count,
  /// so nothing on the page comes and goes with every tap.
  late int? _near = _known();
  late bool _checking = _near == null;
  Object? _error;
  int _ask = 0;
  bool _busy = false;

  static int _open(List<Kitchen> l) => l.where((k) => k.available).length;
  int? _known() => switch (context.appRead.knownKitchens) { final l? => _open(l), null => null };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  /// Counts kitchens that reach the chosen address. A slower answer for an
  /// address chosen before is ignored.
  Future<void> _check() async {
    final app = context.appRead, me = ++_ask;
    final pin = app.deliveryAddress?.hasPin == true, known = pin ? _known() : null;
    setState(() {
      if (!pin || known != null) _near = known;
      _checking = pin && known == null;
      _error = null;
    });
    if (!pin) return;
    try {
      final n = _open(await app.loadKitchens());
      if (mounted && me == _ask) {
        setState(() {
          _near = n;
          _checking = false;
        });
      }
    } catch (e) {
      if (mounted && me == _ask) {
        setState(() {
          _error = e;
          _checking = false;
        });
      }
    }
  }

  Future<void> _use(Address a) async {
    final app = context.appRead;
    if (!a.hasPin || a.id.isEmpty) {
      final saved = a.id.isEmpty ? await showAddressForm(context, place: a) : await showAddressForm(context, existing: a);
      if (saved == null || !mounted) return;
      a = saved;
    }
    app.pickLocation(a);
    unawaited(_check());
  }

  Future<void> _next() async {
    final app = context.appRead;
    setState(() => _busy = true);
    try {
      final note = await app.recheckJourney();
      if (!mounted) return;
      if (widget.standalone) {
        if (note != null) showTSnack(context, note);
        Navigator.pop(context);
      } else {
        app.goToStep(JourneyStep.kitchen);
      }
    } catch (e) {
      if (mounted) showTSnack(context, '$e', tone: SnackTone.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _status(AppState app) {
    if (app.deliveryAddress?.hasPin != true) {
      return Text(app.deliveryAddress == null ? 'Choose where we should deliver' : 'Set the location of your address to continue', style: TText.bodySm.muted);
    }
    if (_error != null) return Text("Couldn't check kitchens near you", style: TText.bodySm.tint(TColors.error));
    if (_checking || _near == null) return Row(children: [const TSpinner(size: TIcon.sm), const SizedBox(width: TSpace.sm), Text('Checking kitchens near you…', style: TText.bodySm.muted)]);
    if (_near == 0) return Text('No kitchen reaches this address yet', style: TText.label.tint(TColors.error));
    return Row(children: [
      const Icon(TIcons.checkCircle, size: TIcon.sm, color: TColors.success),
      const SizedBox(width: TSpace.sm),
      Expanded(child: Text('${_count(_near!, 'kitchen')} within ${app.radiusKm.round()} km', style: TText.label.tint(TColors.success))),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final chosen = app.deliveryAddress;
    final ready = chosen?.hasPin == true && !_checking && (_near ?? 0) > 0;
    return Column(children: [
      Expanded(
        child: ListView(padding: _pagePad, keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, children: [
          if (!widget.standalone) ...[
            const StepHeader(icon: TIcons.mapPin, title: 'Delivery location', subtitle: 'We show kitchens that reach your door.'),
            const _JourneyNotice(),
          ],
          LocationPicker(onPicked: _use),
          if (chosen?.hasPin == true) ...[
            const SizedBox(height: TSpace.lg),
            _DeliveryMap(chosen!),
          ],
          const SizedBox(height: TSpace.sm),
          SectionHeader.flush('Saved addresses', action: 'Add new', onAction: () async {
            final a = await showAddressForm(context);
            if (a != null && mounted) unawaited(_use(a));
          }),
          if (app.addresses.isEmpty)
            const TNotice('No saved address yet. Detect your location or enter your area to add one.', icon: TIcons.building)
          else
            for (final a in app.addresses)
              Padding(
                padding: const EdgeInsets.only(bottom: TSpace.md),
                child: AddressOptionCard(address: a, selected: chosen?.id == a.id, onTap: () => _use(a)),
              ),
          RadiusPicker(
            value: app.radiusKm,
            onChanged: (r) {
              app.pickRadius(r);
              _check();
            },
          ),
          if (_near == 0) ...[
            const SizedBox(height: TSpace.lg),
            EmptyState(
              compact: true,
              icon: TIcons.store,
              title: 'We are not here yet',
              message: app.radiusKm < 10 ? 'No kitchen within ${app.radiusKm.round()} km delivers to this address. Try looking further.' : 'No kitchen delivers to this address yet. Try another address.',
              actionLabel: app.radiusKm < 10 ? 'Look within 10 km' : null,
              onAction: () {
                app.pickRadius(10);
                _check();
              },
            ),
          ],
        ]),
      ),
      StepBar(
        label: _error != null ? 'Try again' : widget.standalone ? 'Confirm location' : 'Continue',
        loading: _busy,
        onNext: _error != null ? _check : ready ? _next : null,
        top: _status(app),
      ),
    ]);
  }
}

/// Where the order goes, on a real map. The pin is set in the address form.
class _DeliveryMap extends StatelessWidget {
  const _DeliveryMap(this.a);
  final Address a;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 156,
        child: Stack(children: [
          Positioned.fill(child: AbsorbPointer(child: TMap(key: ValueKey('${a.lat},${a.lng}'), radius: TRadius.lg, label: 'Map of ${a.label}', pins: [TMapPin(a.lat!, a.lng!, a.icon, a.label)]))),
          Positioned(
            left: TSpace.md,
            bottom: TSpace.md,
            child: PhotoPill('Delivering to ${a.label}', icon: TIcons.mapPin),
          ),
        ]),
      );
}

// ============================================================ Step 2 · Kitchen

class KitchenStep extends StatefulWidget {
  const KitchenStep({super.key, required this.onBack});
  final VoidCallback onBack;

  @override
  State<KitchenStep> createState() => _KitchenStepState();
}

class _KitchenStepState extends State<KitchenStep> {
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final chosen = app.journey.kitchen;
    return Column(children: [
      Expanded(
        child: AsyncView<List<Kitchen>>(
          key: ValueKey('jk-${app.scenario}-${app.radiusKm}-${app.deliveryAddress?.id}'),
          load: app.loadKitchens,
          cached: () => app.knownKitchens,
          onRefresh: app.forget,
          skeleton: ListView.separated(
            physics: const NeverScrollableScrollPhysics(),
            padding: _pagePad,
            itemCount: 3,
            separatorBuilder: (_, _) => const SizedBox(height: TSpace.lg),
            itemBuilder: (_, _) => const Shimmer(child: KitchenCardSkeleton()),
          ),
          isEmpty: (l) => l.isEmpty,
          empty: EmptyState(
            icon: TIcons.store,
            title: 'No kitchens near this address',
            message: 'Try a wider radius or another address.',
            actionLabel: 'Change location',
            onAction: widget.onBack,
          ),
          builder: (context, all, _) {
            final q = _q.text.trim().toLowerCase();
            final list = app.kitchenFilter.apply(all).where((k) => q.isEmpty || '${k.name} ${k.vendorName ?? ''} ${k.cuisine} ${k.area}'.toLowerCase().contains(q)).toList();
            // Closed kitchens stay visible, after the ones that can be chosen.
            final sorted = [...list.where((k) => k.available), ...list.where((k) => !k.available)];
            return CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(TSpace.page, TSpace.sm, TSpace.page, 0),
                  sliver: SliverList.list(children: [
                    StepHeader(icon: TIcons.store, title: 'Pick your kitchen', subtitle: '${_count(all.length, 'home kitchen')} within ${app.radiusKm.round()} km of ${app.deliveryAddress?.label ?? 'you'}'),
                    const _JourneyNotice(),
                    TSearchField(controller: _q, hint: 'Search kitchen or cuisine', onChanged: (_) => setState(() {})),
                  ]),
                ),
                SliverToBoxAdapter(child: KitchenFilterBar(filter: app.kitchenFilter, onChanged: (f) => app.update(() => app.kitchenFilter = f))),
                if (sorted.isEmpty)
                  SliverToBoxAdapter(
                    child: EmptyState(
                      compact: true,
                      icon: TIcons.searchOff,
                      title: 'No kitchen matches',
                      message: 'Try another word or remove a filter.',
                      actionLabel: 'Show all kitchens',
                      onAction: () {
                        _q.clear();
                        app.update(() => app.kitchenFilter = const KitchenFilter());
                      },
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(TSpace.page, TSpace.sm, TSpace.page, TSpace.xl),
                    sliver: SliverList.separated(
                      itemCount: sorted.length,
                      separatorBuilder: (_, _) => const SizedBox(height: TSpace.lg),
                      itemBuilder: (_, i) => SelectKitchenCard(sorted[i], selected: chosen?.id == sorted[i].id, onSelect: () {
                        app
                          ..pickKitchen(sorted[i])
                          ..warm(() => app.loadMeals(sorted[i]));
                      }),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
      StepBar(
        label: 'Continue',
        onBack: widget.onBack,
        onNext: chosen == null ? null : () => app.goToStep(JourneyStep.category),
        top: chosen == null ? const _Missing('Select a kitchen to continue') : _Chosen(chosen.name),
      ),
    ]);
  }
}

/// What to do next, in the same place the choice will be shown.
class _Missing extends StatelessWidget {
  const _Missing(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(text, style: TText.bodySm.muted, maxLines: 1, overflow: TextOverflow.ellipsis);
}

/// "✓ Amma's Spice Kitchen" above the Continue button.
class _Chosen extends StatelessWidget {
  const _Chosen(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Row(children: [
        const Icon(TIcons.checkCircle, size: TIcon.sm, color: TColors.success),
        const SizedBox(width: TSpace.sm),
        Expanded(child: Text(text, style: TText.titleSm, maxLines: 1, overflow: TextOverflow.ellipsis)),
      ]);
}

// ============================================================ Step 3 · Meal category

class CategoryStep extends StatelessWidget {
  const CategoryStep({super.key, required this.onBack});
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final k = app.journey.kitchen!, chosen = app.journey.category;
    return Column(children: [
      Expanded(
        child: AsyncView<List<MealCategory>>(
          key: ValueKey('jc-${app.scenario}-${k.id}'),
          load: () => app.loadMeals(k),
          cached: () => app.knownMeals(k),
          onRefresh: app.forget,
          skeleton: const ListSkeleton(rows: 3, height: 190),
          isEmpty: (l) => l.isEmpty,
          empty: EmptyState(
            icon: TIcons.noMeals,
            title: 'No meals here right now',
            message: '${k.name} has no meals on sale at the moment. Please pick another kitchen.',
            actionLabel: 'Pick another kitchen',
            onAction: onBack,
          ),
          builder: (context, list, _) => ListView(padding: _pagePad, physics: const AlwaysScrollableScrollPhysics(), children: [
            StepHeader(icon: TIcons.menuBook, title: 'Choose your meal', subtitle: 'Fresh from ${k.name}'),
            const _JourneyNotice(),
            for (final c in list)
              Padding(
                padding: const EdgeInsets.only(bottom: TSpace.lg),
                child: _CategoryCard(c, selected: chosen?.type == c.type, onTap: !c.available ? null : () {
                  app
                    ..pickCategory(c)
                    ..warm(() => app.loadPlans(k, c.type));
                }),
              ),
          ]),
        ),
      ),
      StepBar(label: 'Continue', onBack: onBack, onNext: chosen == null ? null : () => app.goToStep(JourneyStep.plan), top: chosen == null ? const _Missing('Select a meal to continue') : _Chosen(chosen.name)),
    ]);
  }
}

/// The reference design's meal card: a wide photo with the name, what is
/// inside and the price on it.
class _CategoryCard extends StatelessWidget {
  const _CategoryCard(this.c, {required this.selected, required this.onTap});
  final MealCategory c;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final named = c.title != null && c.title != c.type.label;
    final about = c.description ?? c.includes;
    return Semantics(
      selected: selected,
      enabled: c.available,
      child: TCard(
        onTap: onTap,
        padding: EdgeInsets.zero,
        clip: true,
        border: selected ? TColors.primary : null,
        child: Opacity(
          opacity: c.available ? 1 : TOpacity.disabled,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            PhotoCard(
              image: c.image ?? ImageRef.art(c.type.index),
              radius: 0,
              height: 160,
              title: c.type.label,
              text: [if (named) c.title!, ?about].join(' · ').ifEmpty(null),
              topLeft: Container(
                padding: const EdgeInsets.all(TSpace.xs + 2),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(TRadius.sm)),
                child: VegMark(veg: c.veg),
              ),
              topRight: DecoratedBox(
                decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                child: Padding(padding: const EdgeInsets.all(TSpace.xs), child: TRadioMark(selected, enabled: c.available)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: TSpace.lg, vertical: TSpace.md),
              child: Row(children: [
                Expanded(child: Wrap(spacing: TSpace.xs, runSpacing: TSpace.xs, children: [for (final s in MealSlot.offered) if (c.slots.contains(s)) SlotTag(s, icon: false)])),
                const SizedBox(width: TSpace.sm),
                if (!c.available)
                  Text('Not available right now', style: TText.label.tint(TColors.error))
                else if (c.fromPerMeal != null)
                  Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    FromPrice(c.fromPerMeal!),
                    if (c.kcal != null) Text('${c.kcal} kcal', style: TText.caption.muted),
                  ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

extension on String {
  String? ifEmpty(String? other) => isEmpty ? other : this;
}

// ============================================================ Step 4 · Plan and schedule

/// The meal being ordered, above its plans, with a way to pick another.
class _ChosenMeal extends StatelessWidget {
  const _ChosenMeal(this.c, {required this.onChange});
  final MealCategory c;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: TSpace.lg),
        child: TCard(
          padding: const EdgeInsets.all(TSpace.md),
          child: Row(children: [
            FoodImage(c.image ?? ImageRef.art(c.type.index), width: 56, height: 56, radius: TRadius.md),
            const SizedBox(width: TSpace.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  VegMark(veg: c.veg),
                  const SizedBox(width: TSpace.sm),
                  Expanded(child: Text(c.name, style: TText.titleSm, maxLines: 1, overflow: TextOverflow.ellipsis)),
                ]),
                if (c.description ?? c.includes case final about?) Text(about, style: TText.bodySm.muted, maxLines: 1, overflow: TextOverflow.ellipsis),
              ]),
            ),
            TButton.text('Change', edge: TButtonEdge.end, onPressed: onChange),
          ]),
        ),
      );
}

class PlanStep extends StatefulWidget {
  const PlanStep({super.key, required this.onBack});
  final VoidCallback onBack;

  @override
  State<PlanStep> createState() => _PlanStepState();
}

class _PlanStepState extends State<PlanStep> {
  final _schedule = GlobalKey();
  bool _custom = false;
  bool _tried = false;

  @override
  void initState() {
    super.initState();
    final s = context.appRead.journey.start;
    _custom = _far(s);
    if (context.appRead.journey.missed != null) WidgetsBinding.instance.addPostFrameCallback((_) => _tellMissed());
  }

  /// Later than tomorrow: shown in the strip of dates.
  static bool _far(DateTime? d) => d != null && d.difference(dateOnly(indiaNow())).inHours > 36;

  /// The date closed while the customer was away or paying.
  Future<void> _tellMissed() async {
    final app = context.appRead, j = app.journey;
    try {
      if (app.knownKitchenRules(j.kitchen!) == null) await app.loadKitchenRules(j.kitchen!);
    } on ApiException {
      return; // The page shows the error, and the date is empty already.
    }
    if (!mounted) return;
    final m = app.takeMissed();
    if (m != null && j.plan != null) await _askDate(m);
  }

  /// Says that [m] is not possible and lets the customer decide. [slots] are
  /// the meals the next date is looked up for; none chosen yet means any.
  Future<void> _askDate(MissedDay m, {Set<MealSlot>? slots}) async {
    final app = context.appRead, j = app.journey, k = j.kitchen!;
    final rules = app.knownKitchenRules(k);
    if (rules == null) return;
    final want = slots ?? {...j.slots};
    final next = want.isEmpty ? [for (final s in k.slots) ?rules.nextDay({s})].fold<DateTime?>(null, (a, b) => a == null || b.isBefore(a) ? b : a) : rules.nextDay(want);
    final r = await showDateAlert(context, m, kitchen: j.kitchenFor(m.slot).name, cutoff: rules.cutoffFor(m.slot), next: next);
    if (!mounted || r == null || j.plan == null) return;
    if (j.plan!.mealsPerDay == 1 && slots?.length == 1) app.pickSlot(slots!.first);
    app.pickStart(r == DateChoice.next ? next : null);
    setState(() {
      _custom = r == DateChoice.another || _far(next);
      _tried = false;
    });
    _show();
  }

  /// After a change that may rule out the chosen date. The date is taken off
  /// at once, and the customer is told why.
  Future<void> _checkDate(BookingRules shown) async {
    final app = context.appRead;
    final m = app.missedDay(app.knownKitchenRules(app.journey.kitchen!) ?? shown);
    if (m == null) return;
    app.pickStart(null);
    await _askDate(m);
  }

  Future<void> _second(BookingRules rules) async {
    final app = context.appRead;
    final o = await chooseSecondDelivery(context);
    if (o == null || !mounted) return;
    app.pickOther(o);
    await _checkDate(rules);
  }

  /// Only after "Continue": choosing a plan never moves the page by itself.
  void _show() => WidgetsBinding.instance.addPostFrameCallback((_) {
        final c = _schedule.currentContext;
        if (c != null) Scrollable.ensureVisible(c, duration: TMotion.of(context, TMotion.emphasis), curve: TMotion.enterCurve, alignment: .05);
      });

  void _pick(PlanQuote p, BookingRules rules) {
    final app = context.appRead;
    app.pickPlan(p);
    final j = app.journey, k = j.kitchen!;
    // A kitchen with one slot leaves nothing to choose.
    if (p.mealsPerDay == 1 && k.slots.length == 1 && j.slots.isEmpty) app.pickSlot(k.slots.first);
    setState(() => _tried = false);
    // Two slots a day may rule out the date picked for one.
    unawaited(_checkDate(rules));
  }

  /// A meal tapped on a kitchen page may have been switched off since.
  static bool _onSale(List<MealCategory> meals, MealCategory c) => meals.any((m) => m.type == c.type && m.available);

  /// Whether the plan could start on [d]: with every chosen meal, or with any
  /// meal while none is chosen.
  bool _dayOpen(DateTime d, BookingRules rules) {
    final j = context.appRead.journey, now = rules.now;
    if (j.slots.isNotEmpty) return j.slots.every((s) => rules.isOpen(s, d, now));
    return j.kitchen!.slots.any((s) => rules.isOpen(s, d, now));
  }

  /// A date that is not possible is explained. The chosen meal stays as it is.
  void _pickDay(DateTime d, BookingRules rules) {
    final app = context.appRead, j = app.journey, now = rules.now;
    if (_dayOpen(d, rules)) {
      setState(() => _custom = _far(d));
      app.pickStart(d);
      return;
    }
    // Of several closed meals, the one that can be ordered the longest.
    final s = MealSlot.offered.lastWhere((s) => (j.slots.isEmpty ? j.kitchen!.slots : j.slots).contains(s) && !rules.isOpen(s, d, now));
    unawaited(_askDate((day: d, slot: s, why: rules.check(s, d, now))));
  }

  void _pickSlot(MealSlot s, DateTime? day, BookingRules rules) {
    final why = day == null ? DayState.open : rules.check(s, day, rules.now);
    if (why == DayState.open) {
      context.appRead.pickSlot(s);
    } else {
      unawaited(_askDate((day: day!, slot: s, why: why), slots: {s}));
    }
  }

  void _next() {
    final app = context.appRead;
    if (app.journey.scheduled) {
      // The cut-off may have passed while this page was open.
      final rules = app.knownKitchenRules(app.journey.kitchen!);
      if (rules != null && app.missedDay(rules) != null) {
        unawaited(_checkDate(rules));
        return;
      }
      app.goToStep(JourneyStep.payment);
      return;
    }
    // The first tap leads to the date and slot; after that, say what is missing.
    final seen = _scheduleSeen();
    if (seen) HapticFeedback.heavyImpact();
    setState(() => _tried = seen);
    _show();
  }

  /// Whether the slot choices are above the bottom bar already.
  bool _scheduleSeen() {
    final box = _schedule.currentContext?.findRenderObject() as RenderBox?;
    final page = Scrollable.maybeOf(_schedule.currentContext ?? context)?.context.findRenderObject() as RenderBox?;
    if (box == null || page == null) return false;
    return box.localToGlobal(Offset.zero, ancestor: page).dy < page.size.height * .5;
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final j = app.journey, k = j.kitchen!, c = j.category!, p = j.plan;
    return Column(children: [
      Expanded(
        child: AsyncView<(List<PlanQuote>, BookingRules)>(
          key: ValueKey('jp-${app.scenario}-${k.id}-${c.type}'),
          load: () async {
            final (q, r, meals) = await together(app.loadPlans(k, c.type), app.loadKitchenRules(k), app.loadMeals(k));
            return (_onSale(meals, c) ? q : const <PlanQuote>[], r);
          },
          cached: () => switch ((app.knownPlans(k, c.type), app.knownKitchenRules(k), app.knownMeals(k))) {
            (final q?, final r?, final meals?) => (_onSale(meals, c) ? q : const <PlanQuote>[], r),
            _ => null,
          },
          onRefresh: app.forget,
          skeleton: const ListSkeleton(rows: 4, height: 120),
          isEmpty: (d) => d.$1.isEmpty,
          empty: EmptyState(
            icon: TIcons.calendarOff,
            title: 'No plans for this meal',
            message: '${k.name} is not selling plans for ${c.type.label} right now. Please choose another meal.',
            actionLabel: 'Choose another meal',
            onAction: widget.onBack,
          ),
          builder: (context, d, _) {
            final plans = d.$1;
            // Follows the second kitchen at once, without loading the page again.
            final rules = app.knownKitchenRules(k) ?? d.$2;
            final trial = plans.where((x) => x.kind == PlanKind.trial);
            final rest = plans.where((x) => x.kind != PlanKind.trial).toList();
            final best = rest.isEmpty ? null : rest.reduce((a, b) => b.perMeal < a.perMeal ? b : a);
            return SingleChildScrollView(
              padding: _pagePad,
              physics: const AlwaysScrollableScrollPhysics(),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                StepHeader(icon: TIcons.plan, title: 'Choose your plan', subtitle: '${c.type.label} from ${k.name}'),
                _ChosenMeal(c, onChange: () => app.goToStep(JourneyStep.category)),
                const _JourneyNotice(),
                if (trial.isEmpty) const SectionHeader.flush('Plans available'),
                for (final t in trial) _TrialCard(t, selected: p?.id == t.id, onTap: () => _pick(t, rules)),
                if (trial.isNotEmpty && rest.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: TSpace.xl),
                    child: Row(children: [
                      const Expanded(child: Divider()),
                      Padding(padding: const EdgeInsets.symmetric(horizontal: TSpace.md), child: Text('OR SUBSCRIBE', style: TText.overline.muted)),
                      const Expanded(child: Divider()),
                    ]),
                  ),
                for (final x in rest)
                  Padding(
                    padding: const EdgeInsets.only(bottom: TSpace.lg),
                    child: _PlanCard(x, selected: p?.id == x.id, best: rest.length > 1 && x == best, onTap: () => _pick(x, rules)),
                  ),
                if (p != null) _scheduleSection(app, rules),
              ]),
            );
          },
        ),
      ),
      StepBar(
        label: p == null || j.scheduled ? 'Continue' : j.start == null ? 'Choose a start date' : 'Choose a time slot',
        onBack: widget.onBack,
        trailingText: p == null ? null : rupees(p.price),
        onNext: p == null ? null : _next,
        top: p == null ? const _Missing('Select a plan to continue') : _Chosen(!j.scheduled ? p.title : '${p.title} · ${_from(j.start!)}'),
      ),
    ]);
  }

  Widget _scheduleSection(AppState app, BookingRules rules) {
    final j = app.journey, p = j.plan!, k = j.kitchen!;
    final now = rules.now, today = dateOnly(now);
    final tomorrow = DateTime(today.year, today.month, today.day + 1);
    final two = p.mealsPerDay == 2;
    final day = j.start;
    final later = [for (var i = 2; i <= BookingRules.daysAhead; i++) DateTime(today.year, today.month, today.day + i)].where((d) => _dayOpen(d, rules)).toList();
    final off = _daysOff(j, rules);
    Widget error(String t) => Padding(
          padding: const EdgeInsets.only(top: TSpace.md),
          child: Semantics(liveRegion: true, child: TNotice(t, tone: Tone.error, icon: TIcons.alert)),
        );
    return Column(key: _schedule, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (two) ...[
        const SectionHeader.flush('Delivery address'),
        _TwoAddresses(
          onSecond: () => _second(rules),
          onSame: () {
            app.pickOther(null);
            unawaited(_checkDate(rules));
          },
        ),
        const SizedBox(height: TSpace.sm),
      ],
      SectionHeader.flush(p.kind == PlanKind.trial ? 'Delivery date' : 'Start date'),
      Wrap(spacing: TSpace.sm, runSpacing: TSpace.sm, children: [
        for (final (label, d) in [('Today', today), ('Tomorrow', tomorrow)])
          TChip(label, selected: !_custom && day == d, enabled: _dayOpen(d, rules), onTap: () => _pickDay(d, rules)),
        TChip('Custom', icon: TIcons.calendar, selected: _custom, onTap: () {
          setState(() => _custom = true);
          if (day == null || !day.isAfter(tomorrow)) app.pickStart(null);
        }),
      ]),
      if (off.isNotEmpty) ...[
        const SizedBox(height: TSpace.md),
        TNotice(p.kind == PlanKind.trial ? off.join(' ') : '${off.join(' ')} Your plan skips those days, and you lose no meal.', icon: TIcons.calendarOff, tone: Tone.warning),
      ] else if (!_dayOpen(today, rules)) ...[
        const SizedBox(height: TSpace.sm),
        Text('Orders for today are closed. ${_dayOpen(tomorrow, rules) ? 'You can start tomorrow or later.' : 'Please pick a later date.'}', style: TText.bodySm.muted),
      ],
      if (_custom && later.isEmpty) ...[
        const SizedBox(height: TSpace.md),
        const TNotice('No later date is open right now. Please choose another kitchen, or try again tomorrow.', icon: TIcons.calendarOff, tone: Tone.warning),
      ] else if (_custom) ...[
        const SizedBox(height: TSpace.md),
        SizedBox(
          height: MediaQuery.textScalerOf(context).scale(84),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: later.length,
            separatorBuilder: (_, _) => const SizedBox(width: TSpace.sm),
            itemBuilder: (_, i) {
              // Only dates that can really be ordered.
              final d = later[i], on = day == d;
              final ink = on ? TColors.onPrimary : TColors.onSurface;
              return Semantics(
                selected: on,
                button: true,
                label: friendlyDate(d),
                child: Pressable(
                  onTap: () => _pickDay(d, rules),
                  child: ExcludeSemantics(
                    child: AnimatedContainer(
                      duration: TMotion.stateChange,
                      width: 64,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: on ? TColors.primary : TColors.surface,
                        borderRadius: BorderRadius.circular(TRadius.md),
                        border: Border.all(color: on ? TColors.primary : TColors.outlineVariant),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Text(weekday(d), style: TText.caption.tint(on ? ink : TColors.onSurfaceVariant)),
                          Text('${d.day}', style: TText.headlineSm.tint(ink)),
                          Text(monthDay(d).split(' ').first, style: TText.caption.tint(on ? ink : TColors.onSurfaceVariant)),
                        ]),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
      if (_tried && day == null) error('Pick a date'),
      const SizedBox(height: TSpace.sm),
      SectionHeader.flush(
        two ? 'Your two daily slots' : 'Pick 1 time slot',
        trailing: Text('${j.slots.length}/${p.mealsPerDay} selected', style: TText.label.tint(j.slotsChosen ? TColors.success : TColors.onSurfaceVariant)),
      ),
      for (final s in MealSlot.offered.where((s) => two ? j.slots.contains(s) : k.slots.contains(s)))
        () {
          final open = day == null || rules.isOpen(s, day, now);
          return Padding(
            padding: const EdgeInsets.only(bottom: TSpace.md),
            child: TSelectCard(
              selected: j.slots.contains(s),
              enabled: open,
              icon: s.icon,
              onTap: two && open ? null : () => _pickSlot(s, day, rules),
              trailing: open ? null : TBadge.status(day == today ? 'Closed for today' : 'Closed that day', tone: Tone.neutral),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.label, style: TText.titleMd),
                Text(j.kitchenFor(s).timings[s] ?? s.window, style: TText.bodySm.muted),
              ]),
            ),
          );
        }(),
      if (_tried && !j.slotsChosen) error('Pick a time slot'),
    ]);
  }

  static const _weekdays = ['Mondays', 'Tuesdays', 'Wednesdays', 'Thursdays', 'Fridays', 'Saturdays', 'Sundays'];

  /// "Annapurna Rasoi does not deliver on Sundays.", for each kitchen and meal of the plan.
  static List<String> _daysOff(Journey j, BookingRules rules) {
    final out = <String, List<MealSlot>>{};
    for (final s in MealSlot.offered) {
      if (!(j.plan?.mealsPerDay == 2 ? j.slots : j.kitchen!.slots).contains(s)) continue;
      final own = rules.other?.$1 == s ? rules.other!.$2 : rules, days = own.weekdaysFor(s);
      final when = [
        if (days != null && days.isNotEmpty && days.length < 7) days.length < 4 ? 'other days than ${[for (final d in days.toList()..sort()) _weekdays[d - 1]].join(', ')}' : [for (var d = 1; d <= 7; d++) if (!days.contains(d)) _weekdays[d - 1]].join(', '),
        for (final b in own.breaks) if (b.slots.contains(s)) b.label,
      ];
      if (when.isNotEmpty) (out['${j.kitchenFor(s).name}|${when.join(', ')}'] ??= []).add(s);
    }
    final all = j.plan?.mealsPerDay == 2 ? 2 : j.kitchen!.slots.length;
    return [for (final e in out.entries) '${e.key.split('|').first} does not deliver ${e.value.length < all ? '${e.value.first.label.toLowerCase()} ' : ''}on ${e.key.split('|').last}.'];
  }
}

/// Where lunch and dinner of a two-meal plan go. One address unless the
/// customer asks for a second one.
class _TwoAddresses extends StatelessWidget {
  const _TwoAddresses({required this.onSecond, required this.onSame});
  final VoidCallback onSecond;
  final VoidCallback onSame;

  @override
  Widget build(BuildContext context) {
    final app = context.app, j = app.journey, o = j.other;
    return TCard(
      padding: const EdgeInsets.symmetric(horizontal: TSpace.lg, vertical: TSpace.sm),
      child: Column(children: [
        for (final s in MealSlot.offered)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: TSpace.sm),
            child: Row(children: [
              IconWell(s.icon),
              const SizedBox(width: TSpace.md),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${s.label} to ${app.addressFor(s).label}', style: TText.titleSm),
                  Text(o == null ? app.addressFor(s).full : '${j.kitchenFor(s).name}\n${app.addressFor(s).full}', style: TText.bodySm.muted, maxLines: o == null ? 1 : 3, overflow: TextOverflow.ellipsis),
                ]),
              ),
              if (o?.slot == s) ...[
                const SizedBox(width: TSpace.sm),
                Semantics(label: 'Change ${s.label.toLowerCase()} address', excludeSemantics: true, button: true, onTap: onSecond, child: TButton.text('Change', edge: TButtonEdge.end, onPressed: onSecond)),
              ],
            ]),
          ),
        const Divider(height: 1),
        TSwitchTile(inset: false, value: o == null, onChanged: (same) => same ? onSame() : onSecond(), title: 'Same address for both', subtitle: o == null ? 'Switch off to add a second address' : 'Switch on to use ${app.deliveryAddress!.label} for both'),
      ]),
    );
  }
}

/// The reference design's red "try first" card.
class _TrialCard extends StatelessWidget {
  const _TrialCard(this.p, {required this.selected, required this.onTap});
  final PlanQuote p;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        selected: selected,
        child: TCard(
            onTap: onTap,
            gradient: TColors.brandGradient,
            border: selected ? TColors.espresso : null,
            padding: const EdgeInsets.all(TSpace.page),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Expanded(child: Align(alignment: AlignmentDirectional.centerStart, child: RecommendedTag('Recommended'))),
                TRadioMark(selected, onColor: true),
              ]),
              const SizedBox(height: TSpace.md),
              Text('Try first at ${rupees(p.price)}', style: TText.display.onPrimary),
              const SizedBox(height: TSpace.xs),
              Text('Trial Plan · ${p.mealsLabel} · valid ${p.validity}', style: TText.body.onPrimary),
              const SizedBox(height: TSpace.md),
              for (final t in const ['No commitment', 'Free delivery to your door'])
                Padding(
                  padding: const EdgeInsets.only(top: TSpace.xs),
                  child: Row(children: [
                    const Icon(TIcons.check, size: TIcon.sm, color: Colors.white),
                    const SizedBox(width: TSpace.sm),
                    Expanded(child: Text(t, style: TText.bodySm.onPrimary)),
                  ]),
                ),
            ]),
          ),
      );
}

class _PlanCard extends StatelessWidget {
  const _PlanCard(this.p, {required this.selected, required this.best, required this.onTap});
  final PlanQuote p;
  final bool selected;
  final bool best;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        selected: selected,
        child: TagOnEdge.over(
          tag: best ? 'Best value' : null,
          child: TCard(
            onTap: onTap,
            border: selected ? TColors.primary : null,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p.title, style: TText.headlineSm),
                    const SizedBox(height: TSpace.xxs),
                    Text('${p.mealsLabel} · ${p.frequency}', style: TText.bodySm.muted),
                  ]),
                ),
                const SizedBox(width: TSpace.sm),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(rupees(p.price), style: TText.headlineLg.brand),
                  Text('${rupees(p.perMeal)}/meal', style: TText.label.tint(TColors.success)),
                ]),
              ]),
              const SizedBox(height: TSpace.md),
              TBadge('Valid ${p.validity}', tone: Tone.peach, icon: TIcons.calendarCheck, dense: true),
              const SizedBox(height: TSpace.sm),
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(
                  child: Column(children: [
                    for (final t in p.points)
                      Padding(
                        padding: const EdgeInsets.only(top: TSpace.xs + 2),
                        child: Row(children: [
                          const Icon(TIcons.check, size: TIcon.sm, color: TColors.success),
                          const SizedBox(width: TSpace.sm),
                          Expanded(child: Text(t, style: TText.bodySm)),
                        ]),
                      ),
                  ]),
                ),
                const SizedBox(width: TSpace.sm),
                TRadioMark(selected),
              ]),
            ]),
          ),
        ),
      );
}

// ============================================================ Step 5 · Payment

class PaymentStep extends StatefulWidget {
  const PaymentStep({super.key, required this.onBack});
  final VoidCallback onBack;

  @override
  State<PaymentStep> createState() => _PaymentStepState();
}

class _PaymentStepState extends State<PaymentStep> {
  final _form = GlobalKey<FormState>();
  final _phone = TextEditingController();
  late final bool _askPhone = !context.appRead.hasPhone;
  late BookingRules? _rules = context.appRead.knownKitchenRules(context.appRead.journey.kitchen!);
  bool _busy = false;
  ApiException? _error;

  @override
  void initState() {
    super.initState();
    context.appRead.loadKitchenRules(context.appRead.journey.kitchen!).then((r) {
      if (mounted) setState(() => _rules = r);
    }, onError: (Object _) {
      // The server checks these rules again when the order is placed.
    });
  }

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  /// The ways to pay for this order. Null while the rules are not known.
  List<PayBy>? get _ways => _rules?.ways(twoKitchens: context.appRead.journey.twoKitchens);

  Future<void> _confirm() async {
    if (_busy) return;
    if (_askPhone && !_form.currentState!.validate()) return;
    final app = context.appRead;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // The cut-off may have passed since the date was chosen. Ask the server
      // again before anything is sent; the plan step then offers other dates.
      final rules = app.knownKitchenRules(app.journey.kitchen!);
      if (rules != null && app.missedDay(rules) != null && await app.recheckJourney() != null) {
        if (mounted) setState(() => _busy = false);
        return;
      }
      if (_askPhone && !app.hasPhone) {
        await app.saveProfile(phone: mobileText(_phone.text));
      }
      if (_ways case [final only]) app.journey.payBy = only;
      final placed = await app.placeJourney();
      if (mounted) unawaited(context.resetTo(OrderPlacedScreen(placed)));
      return;
    } on ApiException catch (e) {
      if (e.kind == ApiFailure.rejected) {
        // Something changed on the server: refresh the choices, which may
        // move the customer back to the step that needs a new one.
        if (e.code?.startsWith('COUPON_') ?? false) app.removeCoupon();
        app.forget();
        await app.refreshAccount();
        try {
          final note = await app.recheckJourney();
          if (note == null) app.update(() => app.journeyNotice = e.message);
        } on ApiException {
          app.update(() => app.journeyNotice = e.message);
        }
      } else if (mounted) {
        setState(() => _error = e);
      }
    } catch (_) {
      if (mounted) setState(() => _error = const ApiException('Something went wrong.'));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final j = app.journey;
    // The journey is cleared just before this screen is replaced.
    if (!j.scheduled) return const Center(child: TSpinner());
    final c = j.category!, p = j.plan!, a = app.deliveryAddress!;
    final slots = MealSlot.offered.where(j.slots.contains).map((s) => s.label).join(' & ');
    final closed = _rules == null
        ? null
        : _rules!.paused
            ? 'TIFBOX is not taking orders right now. Your choices are saved, so please try again later.'
            : _ways!.isEmpty && app.cashDue > 0
                ? 'There is no way to pay for this order right now. Your choices are saved, so please try again later.'
                : null;
    final ways = _ways ?? const [PayBy.cash];
    final upi = app.cashDue > 0 && (ways.length == 1 ? ways.single : j.payBy) == PayBy.upi && ways.contains(PayBy.upi);
    void go(JourneyStep s) => _busy ? null : app.goToStep(s);
    return Column(children: [
      Expanded(
        child: SingleChildScrollView(
          padding: _pagePad,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const StepHeader(icon: TIcons.cash, title: 'Review and confirm', subtitle: 'Check your choices and how you pay.'),
            const _JourneyNotice(),
            PhotoCard(
              height: 148,
              image: c.image ?? ImageRef.art(c.type.index),
              title: p.title,
              text: '${c.type.label} from ${{for (final s in MealSlot.offered.where(j.slots.contains)) j.kitchenFor(s).name}.join(' & ')}',
              topRight: TBadge('Valid ${p.validity}', tone: Tone.peach, icon: TIcons.calendarCheck, dense: true),
            ),
            const SizedBox(height: TSpace.sm),
            const SectionHeader.flush('Your choices'),
            TCard(
              padding: const EdgeInsets.symmetric(horizontal: TSpace.lg, vertical: TSpace.xs),
              child: Column(children: [
                if (j.other == null)
                  _Review(icon: a.icon, label: 'Deliver to', value: a.label, detail: a.full, onChange: () => go(JourneyStep.location))
                else
                  for (final (i, s) in MealSlot.offered.indexed) ...[
                    if (i > 0) const Divider(height: 1),
                    _Review(icon: s.icon, label: '${s.label} to', value: app.addressFor(s).label, detail: '${app.addressFor(s).full}\nCooked by ${j.kitchenFor(s).name}', onChange: () => go(j.other!.slot == s ? JourneyStep.plan : JourneyStep.location)),
                  ],
                const Divider(height: 1),
                _Review(icon: TIcons.store, label: j.twoKitchens ? 'Kitchens' : 'Kitchen', value: {for (final s in MealSlot.offered.where(j.slots.contains)) j.kitchenFor(s).name}.join(' & '), onChange: () => go(JourneyStep.kitchen)),
                const Divider(height: 1),
                _Review(icon: c.type.icon, label: 'Meal', value: c.title == null || c.title == c.type.label ? c.type.label : '${c.type.label} · ${c.title}', onChange: () => go(JourneyStep.category)),
                const Divider(height: 1),
                _Review(
                  icon: TIcons.plan,
                  label: 'Plan',
                  value: p.title,
                  detail: '${p.mealsLabel} · ${p.frequency} · valid ${p.validity}\n$slots, ${_from(j.start!)}',
                  onChange: () => go(JourneyStep.plan),
                ),
              ]),
            ),
            if (_askPhone) ...[
              const SizedBox(height: TSpace.lg),
              Form(
                key: _form,
                child: TTextField(
                  label: 'Mobile number for delivery',
                  hint: '10-digit mobile number',
                  prefixText: '+91',
                  controller: _phone,
                  icon: TIcons.phone,
                  keyboardType: TextInputType.phone,
                  inputFormatters: [MobileFormatter()],
                  helper: 'The delivery partner calls this number.',
                  validator: Check.mobile,
                ),
              ),
            ],
            const SizedBox(height: TSpace.sm),
            const SectionHeader.flush('Savings'),
            _Savings(enabled: !_busy),
            const SizedBox(height: TSpace.sm),
            const SectionHeader.flush('Price details'),
            TCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                BillRow(p.title, rupees(p.price), sub: '${p.mealsLabel}, about ${rupees(p.perMeal)} each'),
                const BillRow('Delivery', 'Free', valueColor: TColors.success),
                if (j.coupon case final c?) BillRow('Offer ${c.code}', rupees(-c.off), valueColor: TColors.success),
                // Always listed when there is credit, so the switch above does
                // not push the total up and down.
                if (app.walletBalance > 0) BillRow('Wallet credit', app.walletUsed > 0 ? rupees(-app.walletUsed) : 'Not used', valueColor: app.walletUsed > 0 ? TColors.success : TColors.onSurfaceVariant),
                const DashedDivider(),
                BillRow('Total to pay', rupees(app.cashDue), bold: true),
              ]),
            ),
            const SizedBox(height: TSpace.sm),
            const SectionHeader.flush('Payment method'),
            if (app.cashDue == 0)
              const _PayCard(icon: TIcons.wallet, title: 'Wallet credit', text: 'Your credit covers this order. Nothing to pay at the door.', selected: true)
            else ...[
              if (ways.contains(PayBy.cash)) _PayCard(icon: TIcons.cash, title: 'Cash on Delivery', text: 'Pay the delivery partner in cash.', selected: !upi, onTap: _busy ? null : () => app.payBy(PayBy.cash)),
              if (ways.length > 1) const SizedBox(height: TSpace.sm),
              if (ways.contains(PayBy.upi)) _PayCard(icon: TIcons.mobile, title: 'UPI', text: 'Pay the kitchen with any UPI app after you place the order. It cooks once your payment is confirmed.', selected: upi, onTap: _busy ? null : () => app.payBy(PayBy.upi)),
              if (_rules?.kitchen.upi == true && j.twoKitchens) Padding(padding: const EdgeInsets.only(top: TSpace.sm), child: Text('UPI is not possible when two kitchens cook for you.', style: TText.bodySm.muted)),
            ],
            if (closed != null) ...[const SizedBox(height: TSpace.lg), TNotice(closed, tone: Tone.warning, icon: TIcons.pauseCircle)],
            if (_error case final e?) ...[
              const SizedBox(height: TSpace.lg),
              Semantics(
                liveRegion: true,
                child: TNotice('${e.message} Tap the button again: the same order is never placed twice.', title: "We couldn't confirm your order", tone: Tone.error, icon: TIcons.wifiOff),
              ),
            ],
          ]),
        ),
      ),
      StepBar(
        label: _error == null ? 'Place order' : 'Try again',
        loading: _busy,
        onBack: widget.onBack,
        trailingText: rupees(app.cashDue),
        onNext: closed == null ? _confirm : null,
        top: _Missing(app.cashDue == 0 ? 'Covered by your wallet credit' : upi ? 'You pay by UPI in the next step' : 'Pay in cash when your first tiffin arrives'),
      ),
    ]);
  }
}

class _PayCard extends StatelessWidget {
  const _PayCard({required this.icon, required this.title, required this.text, required this.selected, this.onTap});
  final IconData icon;
  final String title;
  final String text;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => TSelectCard(
        selected: selected,
        icon: icon,
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: TText.titleMd), Text(text, style: TText.bodySm.muted)]),
      );
}

/// Offer code and wallet credit. Both only change the total shown; the server
/// checks them again when the order is placed.
class _Savings extends StatefulWidget {
  const _Savings({required this.enabled});
  final bool enabled;

  @override
  State<_Savings> createState() => _SavingsState();
}

class _SavingsState extends State<_Savings> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _apply() async {
    if (_busy) return;
    if (_code.text.trim().isEmpty) {
      setState(() => _error = 'Type a code first');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.appRead.applyCoupon(_code.text);
      _code.clear();
    } on ApiException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final c = app.journey.coupon;
    return TCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (c != null)
          Row(children: [
            const IconWell(TIcons.tag, color: TColors.success, background: TColors.successContainer),
            const SizedBox(width: TSpace.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c.code, style: TText.titleSm),
                Text('You save ${rupees(c.off)}', style: TText.bodySm.muted),
              ]),
            ),
            TButton.text('Remove', edge: TButtonEdge.end, onPressed: widget.enabled ? app.removeCoupon : null),
          ])
        else ...[
          TTextField(
            label: 'Offer code',
            hint: 'Have a code? Type it here',
            controller: _code,
            icon: TIcons.tag,
            enabled: widget.enabled && !_busy,
            errorText: _error,
            textInputAction: TextInputAction.done,
            textCapitalization: TextCapitalization.characters,
            onChanged: (_) => _error == null ? null : setState(() => _error = null),
            onSubmitted: (_) => _apply(),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9_-]')), LengthLimitingTextInputFormatter(30)],
          ),
          const SizedBox(height: TSpace.sm),
          TButton.secondary('Apply code', loading: _busy, onPressed: widget.enabled ? _apply : null),
        ],
        if (app.walletBalance > 0) ...[
          const SizedBox(height: TSpace.sm),
          TSwitchTile(
            inset: false,
            value: app.journey.useWallet,
            onChanged: widget.enabled ? app.useWallet : null,
            title: 'Use wallet credit',
            subtitle: '${rupees(app.walletBalance)} available',
          ),
        ],
      ]),
    );
  }
}

class _Review extends StatelessWidget {
  const _Review({required this.icon, required this.label, required this.value, this.detail, required this.onChange});
  final IconData icon;
  final String label;
  final String value;
  final String? detail;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: TSpace.sm),
        child: Row(children: [
          IconWell(icon),
          const SizedBox(width: TSpace.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: TText.bodySm.muted),
              Text(value, style: TText.titleSm),
              if (detail != null) Text(detail!, style: TText.bodySm.muted),
            ]),
          ),
          const SizedBox(width: TSpace.sm),
          Semantics(label: 'Change $label', excludeSemantics: true, button: true, onTap: onChange, child: TButton.text('Change', edge: TButtonEdge.end, onPressed: onChange)),
        ]),
      );
}
