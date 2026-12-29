// The "Kitchen" tab: meals, photos, delivery hours, earnings and details.
import 'package:flutter/services.dart';

import '../core/launch.dart';
import '../core/photo.dart';
import '../core/ui.dart';
import '../data/journey.dart';
import '../staff/staff_meal.dart';
import '../staff/staff_ui.dart';
import '../core/validate.dart';
import 'kitchen_holds.dart';
import 'kitchen_people.dart';
import 'kitchen_state.dart';

const _pad = EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl);

class KitchenMoreScreen extends StatelessWidget {
  const KitchenMoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final k = context.kitchen;
    final v = k.data.kitchen;
    return Scaffold(
      appBar: const TAppBar(title: 'Your kitchen', large: true, showBack: false),
      body: ListView(padding: _pad, children: [
        TCard(
          onTap: () => context.push<void>(const KitchenDetailsScreen()),
          child: Row(children: [
            Initials(v.name, size: 64),
            const SizedBox(width: TSpace.lg),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(v.name, style: TText.headlineSm),
                Text([v.contact, v.area].nonNulls.join(' · '), style: TText.bodySm.muted),
                const SizedBox(height: TSpace.sm),
                TBadge.status(!v.approved ? 'Being checked' : v.active ? 'Open for orders' : 'Closed by TIFBOX', tone: v.approved && v.active ? Tone.success : Tone.warning),
              ]),
            ),
            const Icon(TIcons.chevronRight, color: TColors.outline),
          ]),
        ),
        const SizedBox(height: TSpace.lg),
        TCard(
          padding: const EdgeInsets.symmetric(vertical: TSpace.xs),
          child: Column(children: [
            TListTile(icon: TIcons.user, title: 'Customers', subtitle: 'Plans, meals left, add someone', onTap: () => context.push<void>(const KitchenCustomersScreen())),
            TListTile(icon: TIcons.bike, title: 'Riders', subtitle: 'Who delivers for you', onTap: () => context.push<void>(const KitchenRidersScreen())),
            TListTile(icon: TIcons.pauseCircle, title: 'Meal holds', subtitle: k.hold == null ? 'Close for some days' : 'On hold ${k.hold!.days}', onTap: () => context.push<void>(const KitchenHoldsScreen())),
          ]),
        ),
        const SizedBox(height: TSpace.md),
        TCard(
          padding: const EdgeInsets.symmetric(vertical: TSpace.xs),
          child: Column(children: [
            TListTile(icon: TIcons.menuBook, title: 'Meals', subtitle: 'What customers can order from you', onTap: () => context.push<void>(const KitchenMealsScreen())),
            TListTile(icon: TIcons.photos, title: 'Photos', subtitle: 'What customers see', onTap: () => context.push<void>(const KitchenPhotosScreen())),
            TListTile(icon: TIcons.clock, title: 'Delivery hours', subtitle: 'Lunch and dinner', onTap: () => context.push<void>(const KitchenHoursScreen())),
            TListTile(icon: TIcons.mobile, title: 'UPI payments', subtitle: 'The UPI ID customers pay to', onTap: () => context.push<void>(const KitchenUpiScreen())),
            TListTile(icon: TIcons.wallet, title: 'Earnings and payouts', subtitle: 'Your share and what TIFBOX paid', onTap: () => context.push<void>(const KitchenEarningsScreen())),
          ]),
        ),
        const SizedBox(height: TSpace.md),
        TCard(
          padding: const EdgeInsets.symmetric(vertical: TSpace.xs),
          child: TListTile(icon: TIcons.support, title: 'TIFBOX support', subtitle: 'WhatsApp', onTap: () => openWhatsApp(context, supportWhatsApp, text: 'Hi TIFBOX, this is ${v.name}. I need help with ')),
        ),
        const SizedBox(height: TSpace.xl),
        TButton('Sign out', variant: TButtonVariant.danger, icon: TIcons.logOut, onPressed: () async {
          if (await showTConfirm(context, title: 'Sign out?', message: 'You need to sign in again to see new orders.', confirm: 'Sign out', destructive: true, icon: TIcons.logOut)) await k.signOut();
        }),
      ]),
    );
  }
}

// ============================================================ Details

class KitchenDetailsScreen extends StatefulWidget {
  const KitchenDetailsScreen({super.key});

  @override
  State<KitchenDetailsScreen> createState() => _KitchenDetailsScreenState();
}

class _KitchenDetailsScreenState extends State<KitchenDetailsScreen> {
  final _form = GlobalKey<FormState>();
  late final KitchenProfile _v = context.kitchenRead.data.kitchen;
  late final _name = TextEditingController(text: _v.name), _contact = TextEditingController(text: _v.contact), _phone = TextEditingController(text: _v.phone), _cuisine = TextEditingController(text: _v.cuisine), _about = TextEditingController(text: _v.about);

  @override
  void dispose() {
    for (final c in [_name, _contact, _phone, _cuisine, _about]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const TAppBar(title: 'Kitchen details'),
        body: Form(
          key: _form,
          child: ListView(padding: _pad, children: [
            const TNotice('Customers see these details.', icon: TIcons.eye),
            const SizedBox(height: TSpace.lg),
            TTextField(label: 'Kitchen name', controller: _name, icon: TIcons.store, maxLength: 60, textCapitalization: TextCapitalization.words, validator: (v) => (v ?? '').trim().length < 3 ? 'Enter the name of your kitchen' : null),
            const SizedBox(height: TSpace.lg),
            TTextField(label: 'Contact person', controller: _contact, icon: TIcons.user, textCapitalization: TextCapitalization.words, inputFormatters: [LengthLimitingTextInputFormatter(60)], validator: Check.name),
            const SizedBox(height: TSpace.lg),
            TTextField(label: 'Phone', helper: 'Your sign-in number stays the same.', controller: _phone, icon: TIcons.phone, keyboardType: TextInputType.phone, validator: Check.mobile),
            const SizedBox(height: TSpace.lg),
            TTextField(label: 'Type of food', hint: 'For example: North Indian', controller: _cuisine, icon: TIcons.soup, inputFormatters: [LengthLimitingTextInputFormatter(60)]),
            const SizedBox(height: TSpace.lg),
            TTextField(label: 'About your kitchen', hint: 'What makes your food special?', controller: _about, maxLines: 4, maxLength: 400, textCapitalization: TextCapitalization.sentences),
          ]),
        ),
        bottomNavigationBar: StickyBar(
          child: BusyButton('Save', onPressed: () async {
            if (!_form.currentState!.validate()) return;
            final k = context.kitchenRead;
            final ok = await tryAct(context, () => k.act(() => k.api.saveKitchen(name: _name.text.trim(), contact: _contact.text.trim(), phone: _phone.text.trim(), about: _about.text.trim(), cuisine: _cuisine.text.trim())), done: 'Saved');
            if (ok && context.mounted) Navigator.pop(context);
          }),
        ),
      );
}

// ============================================================ Meals

/// The kitchen's meals: the same records that customers see and order.
class KitchenMealsScreen extends StatelessWidget {
  const KitchenMealsScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const TAppBar(title: 'Meals'),
        body: _list(context),
      );

  Widget _list(BuildContext context) => AsyncView<List<KitchenMeal>>(
        load: context.kitchenRead.api.meals,
        isEmpty: (l) => l.isEmpty,
        empty: const EmptyState(icon: TIcons.menuBook, title: 'No meals yet', message: 'TIFBOX sets up your first meals and their prices with you.'),
        builder: (context, list, refresh) => ListView(padding: _pad, children: [
          for (final d in list)
            Padding(
              padding: const EdgeInsets.only(bottom: TSpace.md),
              child: TCard(
                padding: EdgeInsets.zero,
                child: Column(children: [
                  TListTile(
                    title: d.title,
                    subtitle: [d.description, if (d.kcal != null) '${d.kcal} kcal'].nonNulls.join(' · '),
                    trailing: VegMark(veg: d.veg),
                    onTap: () async {
                      if (await showTSheet<bool>(context, title: 'Edit meal', scrollable: true, builder: (_) => _MealForm(d)) == true) await refresh();
                    },
                  ),
                  TSwitchTile(
                    value: d.active,
                    title: d.active ? 'Customers can order this' : 'Switched off',
                    subtitle: d.price == null ? null : '${rupees(d.price!)} per meal, set by TIFBOX',
                    onChanged: (v) async {
                      if (!v && !await showTConfirm(context, title: 'Switch off ${d.title}?', message: 'New customers cannot order it. Running plans go on, so keep cooking for them.', confirm: 'Switch off')) return;
                      if (context.mounted && await tryAct(context, () => context.kitchenRead.api.saveMeal(KitchenMeal(id: d.id, type: d.type, title: d.title, description: d.description, veg: d.veg, kcal: d.kcal, price: d.price, active: v)))) await refresh();
                    },
                  ),
                ]),
              ),
            ),
        ]),
      );
}

class _MealForm extends StatefulWidget {
  const _MealForm(this.d);
  final KitchenMeal d;

  @override
  State<_MealForm> createState() => _MealFormState();
}

class _MealFormState extends State<_MealForm> {
  late final _title = TextEditingController(text: widget.d.title), _text = TextEditingController(text: widget.d.description), _kcal = TextEditingController(text: widget.d.kcal?.toString());
  late bool _veg = widget.d.veg;
  final _form = GlobalKey<FormState>();

  @override
  void dispose() {
    for (final c in [_title, _text, _kcal]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Form(
        key: _form,
        child: Column(children: [
          TTextField(label: 'Name', controller: _title, maxLength: 60, textCapitalization: TextCapitalization.words, validator: (v) => (v ?? '').trim().isEmpty ? 'Enter a name' : null),
          const SizedBox(height: TSpace.lg),
          TTextField(label: "What's in it", hint: '4 phulka, dal, sabzi, rice', controller: _text, maxLines: 3, maxLength: 300),
          const SizedBox(height: TSpace.lg),
          TTextField(label: 'Calories (optional)', controller: _kcal, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)]),
          TSwitchTile(value: _veg, onChanged: (v) => setState(() => _veg = v), title: 'Vegetarian', inset: false),
          const SizedBox(height: TSpace.lg),
          BusyButton('Save', onPressed: () async {
            if (!_form.currentState!.validate()) return;
            final d = widget.d;
            final next = KitchenMeal(id: d.id, type: d.type, title: _title.text.trim(), description: _text.text.trim().isEmpty ? null : _text.text.trim(), veg: _veg, kcal: int.tryParse(_kcal.text), price: d.price, active: d.active);
            if (await tryAct(context, () => context.kitchenRead.api.saveMeal(next)) && context.mounted) Navigator.pop(context, true);
          }),
        ]),
      );
}

// ============================================================ Photos

class KitchenPhotosScreen extends StatelessWidget {
  const KitchenPhotosScreen({super.key});

  Future<void> _add(BuildContext context, Future<void> Function() refresh) async {
    final f = await pickPhoto(context, title: 'Add a photo', subtitle: 'Your own food, in good light');
    if (f == null || !context.mounted) return;
    if (await tryAct(context, () => context.kitchenRead.api.addPhoto(f.bytes, f.type), done: 'Photo sent. TIFBOX checks it before customers see it.')) await refresh();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const TAppBar(title: 'Photos'),
        body: AsyncView<List<KitchenPhoto>>(
          load: context.kitchenRead.api.photos,
          builder: (context, list, refresh) => ListView(padding: _pad, children: [
            const TNotice('TIFBOX checks each photo before customers see it.', icon: TIcons.shieldCheck),
            const SizedBox(height: TSpace.lg),
            BusyButton('Add photo', icon: TIcons.camera, onPressed: () => _add(context, refresh)),
            const SizedBox(height: TSpace.lg),
            if (list.isEmpty) const EmptyState(compact: true, icon: TIcons.photos, title: 'No photos yet', message: 'Customers choose more easily when they see your food.'),
            for (final p in list)
              Padding(
                padding: const EdgeInsets.only(bottom: TSpace.md),
                child: TCard(
                  padding: const EdgeInsets.all(TSpace.sm),
                  child: Column(children: [
                    LayoutBuilder(builder: (_, c) => FoodImage(p.image, height: 170, width: c.maxWidth, radius: TRadius.md)),
                    Padding(
                      padding: const EdgeInsets.only(left: TSpace.sm, top: TSpace.xs),
                      child: Row(children: [
                        TBadge.status(p.approved ? 'Shown to customers' : 'Being checked', tone: p.approved ? Tone.success : Tone.warning),
                        const Spacer(),
                        TButton.text('Remove', icon: TIcons.trash, onPressed: () async {
                          if (!await showTConfirm(context, title: 'Remove this photo?', message: 'Customers no longer see it.', confirm: 'Remove', destructive: true, icon: TIcons.trash) || !context.mounted) return;
                          if (await tryAct(context, () => context.kitchenRead.api.removePhoto(p), done: 'Photo removed')) await refresh();
                        }),
                      ]),
                    ),
                  ]),
                ),
              ),
          ]),
        ),
      );
}

// ============================================================ Hours

class KitchenHoursScreen extends StatefulWidget {
  const KitchenHoursScreen({super.key});

  @override
  State<KitchenHoursScreen> createState() => _KitchenHoursScreenState();
}

class _KitchenHoursScreenState extends State<KitchenHoursScreen> {
  List<SlotHours>? _h;

  static String _at(int m) => clock(DateTime(2000, 1, 1, m ~/ 60, m % 60));

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const TAppBar(title: 'Delivery hours'),
        body: AsyncView<List<SlotHours>>(
          refreshable: false,
          load: () async {
            final h = await context.kitchenRead.api.hours();
            if (mounted) setState(() => _h = List.of(h));
            return h;
          },
          builder: (context, _, _) => ListView(padding: _pad, children: [
            const TNotice('Customers can only order the meals you switch on. Running plans go on.', icon: TIcons.info),
            const SizedBox(height: TSpace.lg),
            for (final (i, h) in _h!.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: TSpace.md),
                child: TCard(
                  child: Column(children: [
                    TSwitchTile(value: h.active, title: h.slot.label, leading: IconWell(h.slot.icon), inset: false, onChanged: (v) => setState(() => _h![i] = h.copyWith(active: v))),
                    if (h.active)
                      Row(children: [
                        for (final start in [true, false]) ...[
                          if (!start) const SizedBox(width: TSpace.sm),
                          Expanded(
                            child: TButton.secondary('${start ? 'From' : 'To'} ${_at(start ? h.start : h.end)}', size: TButtonSize.md, onPressed: () async {
                              final m = start ? h.start : h.end;
                              final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60), helpText: '${h.slot.label}: ${start ? 'earliest' : 'latest'} delivery');
                              if (t == null || !mounted) return;
                              final v = t.hour * 60 + t.minute;
                              setState(() => _h![i] = start ? _h![i].copyWith(start: v) : _h![i].copyWith(end: v));
                            }),
                          ),
                        ],
                      ]),
                    if (h.active && h.cutoff != null)
                      Padding(
                        padding: const EdgeInsets.only(top: TSpace.sm),
                        child: Text('Orders for the same day close at ${_at(h.cutoff!)}. Delivery ${h.dayNames}. TIFBOX sets both.', style: TText.bodySm.muted),
                      ),
                    if (h.active && h.end <= h.start) Padding(padding: const EdgeInsets.only(top: TSpace.sm), child: Text('The end must be later than the start.', style: TText.bodySm.tint(TColors.error))),
                  ]),
                ),
              ),
          ]),
        ),
        bottomNavigationBar: _h == null
            ? null
            : StickyBar(
                child: BusyButton('Save hours', onPressed: _h!.any((h) => h.active && h.end <= h.start)
                    ? null
                    : () async {
                        if (_h!.every((h) => !h.active) && !await showTConfirm(context, title: 'Switch off every meal?', message: 'No new customer can order from you.', confirm: 'Switch off', destructive: true, icon: TIcons.alert)) return;
                        if (context.mounted && await tryAct(context, () => context.kitchenRead.api.saveHours(_h!), done: 'Hours saved') && context.mounted) Navigator.pop(context);
                      }),
              ),
      );
}

// ============================================================ UPI

class KitchenUpiScreen extends StatefulWidget {
  const KitchenUpiScreen({super.key});

  @override
  State<KitchenUpiScreen> createState() => _KitchenUpiScreenState();
}

class _KitchenUpiScreenState extends State<KitchenUpiScreen> {
  final _form = GlobalKey<FormState>();
  final _id = TextEditingController(), _name = TextEditingController();
  String? _saved;
  bool _loaded = false;

  @override
  void dispose() {
    _id.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<({String? id, String? name})> _load() async {
    final u = await context.kitchenRead.api.upi();
    if (mounted) {
      setState(() {
        _id.text = _saved = u.id ?? '';
        _name.text = u.name ?? context.kitchenRead.data.kitchen.name;
        _loaded = true;
      });
    }
    return u;
  }

  Future<void> _save(String? id) async {
    final api = context.kitchenRead.api;
    if (await tryAct(context, () => api.saveUpi(id, id == null ? null : tidy(_name.text)), done: id == null ? 'UPI is switched off' : 'Customers can now pay by UPI') && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const TAppBar(title: 'UPI payments'),
        body: AsyncView<({String? id, String? name})>(
          load: _load,
          refreshable: false,
          builder: (context, u, _) => Form(
            key: _form,
            child: ListView(padding: _pad, children: [
              const TNotice('Customers pay you directly. You check that the money has arrived before you accept the order.', icon: TIcons.shieldCheck),
              const SizedBox(height: TSpace.lg),
              TTextField(label: 'UPI ID', hint: 'name@bank', controller: _id, icon: TIcons.mobile, keyboardType: TextInputType.emailAddress, helper: 'Check it letter by letter. The money goes to this ID.', validator: Check.upiId),
              const SizedBox(height: TSpace.lg),
              TTextField(label: 'Name on the account', controller: _name, icon: TIcons.user, maxLength: 60, textCapitalization: TextCapitalization.words, helper: 'Customers see it in their UPI app.', validator: (v) => tidy(v).length < 2 ? 'Enter the name on the account' : null),
              if ((_saved ?? '').isNotEmpty) ...[
                const SizedBox(height: TSpace.lg),
                Center(
                  child: TButton.text('Stop taking UPI payments', icon: TIcons.block, onPressed: () async {
                    if (await showTConfirm(context, title: 'Stop taking UPI?', message: 'New customers can only pay in cash. Orders that still wait for a UPI payment cannot be paid by UPI any more.', confirm: 'Stop UPI', destructive: true, icon: TIcons.block) && mounted) await _save(null);
                  }),
                ),
              ],
            ]),
          ),
        ),
        bottomNavigationBar: !_loaded
            ? null
            : StickyBar(
                child: BusyButton('Save', onPressed: () async {
                  if (!_form.currentState!.validate()) return;
                  final id = _id.text.trim().toLowerCase();
                  if ((_saved ?? '').isNotEmpty && id != _saved && !await showTConfirm(context, title: 'Change the UPI ID?', message: 'From now on customers pay to $id.', confirm: 'Change it', icon: TIcons.mobile)) return;
                  if (mounted) await _save(id);
                }),
              ),
      );
}

// ============================================================ Earnings

class KitchenEarningsScreen extends StatefulWidget {
  const KitchenEarningsScreen({super.key});

  @override
  State<KitchenEarningsScreen> createState() => _KitchenEarningsScreenState();
}

class _KitchenEarningsScreenState extends State<KitchenEarningsScreen> {
  int _i = 0;

  @override
  Widget build(BuildContext context) {
    final t = KitchenState.today;
    final ranges = [
      ('This month', DateTime(t.year, t.month), t),
      ('Last month', DateTime(t.year, t.month - 1), DateTime(t.year, t.month, 0)),
      ('Last 12 months', DateTime(t.year, t.month - 11), t),
    ];
    final (_, from, to) = ranges[_i];
    return Scaffold(
      appBar: const TAppBar(title: 'Earnings and payouts'),
      body: Column(children: [
        ChipRail(labels: [for (final r in ranges) r.$1], index: _i, onChanged: (i) => setState(() => _i = i)),
        Expanded(
          child: AsyncView<Earnings>(
            key: ValueKey(_i),
            load: () => context.kitchenRead.api.earnings(from, to),
            builder: (context, e, _) => ListView(padding: _pad, children: [
              HeroCard(
                child: Row(children: [
                  for (final (l, v) in [('Your share', rupees(e.share)), ('Paid to you', rupees(e.paid))])
                    Expanded(child: Column(children: [Text(v, style: TText.headlineLg.tint(Colors.white)), Text(l, style: TText.bodySm.tint(TColors.inversePrimary))])),
                ]),
              ),
              const SizedBox(height: TSpace.lg),
              TCard(child: Column(children: [
                BillRow('Period', '${monthDay(from)} ${from.year} to ${monthDay(to)}'),
                BillRow('Orders placed', '${e.orders}'),
                BillRow('Meals delivered', '${e.delivered}'),
              ])),
              if (e.received > 0) ...[
                const SizedBox(height: TSpace.lg),
                TNotice('Customers paid you ${rupees(e.received)} by UPI for these orders. TIFBOX counts it when it works out your payout.', title: 'Received by UPI', icon: TIcons.mobile, tone: Tone.success),
              ],
              const SizedBox(height: TSpace.lg),
              const TNotice('Your share counts whole orders on the day they were placed, also meals still to come. Cancelled orders are left out. TIFBOX decides the amount and day of each payout.', icon: TIcons.info),
              if (e.unpriced > 0) ...[const SizedBox(height: TSpace.sm), TNotice('${e.unpriced} ${e.unpriced == 1 ? 'order has' : 'orders have'} no kitchen price yet and are not counted. Ask TIFBOX.', icon: TIcons.alert, tone: Tone.warning)],
              const SizedBox(height: TSpace.xl),
              const SectionHeader.flush('Payouts'),
              if (e.payouts.isEmpty) const TNotice('No payouts in this period.', icon: TIcons.bank),
              for (final p in e.payouts)
                Padding(
                  padding: const EdgeInsets.only(bottom: TSpace.sm),
                  child: TCard(
                    child: Row(children: [
                      const IconWell(TIcons.bank, color: TColors.success, background: TColors.successContainer),
                      const SizedBox(width: TSpace.md),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${monthDay(p.date)} ${p.date.year}', style: TText.titleSm),
                          if ([p.reference, p.note].nonNulls.isNotEmpty) Text([p.reference, p.note].nonNulls.join(' · '), style: TText.bodySm.muted),
                        ]),
                      ),
                      Text(rupees(p.amount), style: TText.titleMd),
                    ]),
                  ),
                ),
            ]),
          ),
        ),
      ]),
    );
  }
}
