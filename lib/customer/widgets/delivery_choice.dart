// Two choices the plan step can need: a second address for one of the two
// daily meals (with a kitchen that really goes there), and another date when
// the chosen one is not possible.
import '../../core/ui.dart';
import '../../data/app_state.dart';
import '../../data/live_api.dart' show LiveApi;
import '../../data/models.dart';
import 'kitchen_cards.dart';
import 'location_picker.dart';

String minutesText(int m) => LiveApi.clockText('${m ~/ 60}:${(m % 60).toString().padLeft(2, '0')}');

/// The meal of a two-meal plan that is not [s].
MealSlot otherMeal(MealSlot s) => s == MealSlot.lunch ? MealSlot.dinner : MealSlot.lunch;

// ============================================================ Another date

enum DateChoice { next, another }

/// Says why [m] is not possible. Closing it changes nothing: only the customer
/// moves an order to another date.
Future<DateChoice?> showDateAlert(BuildContext context, MissedDay m, {required String kitchen, required int cutoff, DateTime? next}) {
  final meal = m.slot.label, day = friendlyDate(m.day), when = day.contains(',') ? 'on $day' : day.toLowerCase();
  final (title, message) = switch (m.why) {
    DayState.cutoff => ('$meal for today is closed', 'The order cut-off time for this meal has passed. Please select the next available delivery date or choose another preferred date.'),
    DayState.weekday || DayState.closed => ('No ${meal.toLowerCase()} $when', '$kitchen does not deliver ${meal.toLowerCase()} on that day. Please select the next available delivery date or choose another preferred date.'),
    _ => ('That date is not possible', 'Please select the next available delivery date or choose another preferred date.'),
  };
  final facts = [
    if (m.why == DayState.cutoff) '$meal orders close at ${minutesText(cutoff)}.',
    next == null ? 'No date is open in the next ${BookingRules.daysAhead} days.' : 'Next available: ${friendlyDate(next)}.',
  ].join('\n');
  return showTDialog<DateChoice>(context, title: title, message: message, detail: facts, icon: TIcons.clock, actions: (ctx) => [
        if (next != null) TButton('Select Next Available Date', size: TButtonSize.md, onPressed: () => Navigator.pop(ctx, DateChoice.next)),
        TButton.secondary('Choose Another Date', size: TButtonSize.md, onPressed: () => Navigator.pop(ctx, DateChoice.another)),
      ]);
}

// ============================================================ Second address

/// Asks which meal goes to a second address and where, and finds a kitchen for
/// it. Returns null when the customer changed nothing.
Future<OtherDelivery?> chooseSecondDelivery(BuildContext context) async {
  final app = context.appRead;
  while (true) {
    final found = await showTSheet<KitchensFound>(context, title: 'Second address', subtitle: 'Your two meals can go to different places.', scrollable: true, builder: (_) => const _AddressSheet());
    if (found == null || !context.mounted) return null;
    final main = app.journey.kitchen!;
    // The kitchen that was chosen first keeps the meal whenever it can.
    if (found.kitchens.where((k) => k.kitchen.id == main.id).firstOrNull case final own?) {
      return OtherDelivery(slot: found.slot, address: found.address, kitchen: own.kitchen);
    }
    final r = await showKitchenChoice(context, found);
    if (!context.mounted || r == null) return null;
    if (r.$1 case final k?) return OtherDelivery(slot: found.slot, address: found.address, kitchen: k.kitchen);
  }
}

/// The pop-up of kitchens for the second address. Gives back the confirmed one,
/// an empty answer to try another address, or null when it was closed.
Future<(DeliveryKitchen?,)?> showKitchenChoice(BuildContext context, KitchensFound found) =>
    showTSheet<(DeliveryKitchen?,)>(context, title: 'Choose a kitchen for ${found.slot.label.toLowerCase()}', builder: (_) => _KitchenSheet(found));

typedef KitchensFound = ({MealSlot slot, Address address, List<DeliveryKitchen> kitchens});

class _AddressSheet extends StatefulWidget {
  const _AddressSheet();

  @override
  State<_AddressSheet> createState() => _AddressSheetState();
}

class _AddressSheetState extends State<_AddressSheet> {
  late MealSlot _slot = context.appRead.journey.other?.slot ?? MealSlot.dinner;
  String? _checking;

  /// The address no kitchen reaches, or why it could not be checked.
  ({Address address, String text, bool failed})? _no;

  Future<void> _use(Address a) async {
    if (_checking != null) return;
    final app = context.appRead;
    if (!a.hasPin) {
      final saved = await _form(existing: a);
      if (saved == null || !mounted) return;
      a = saved;
    }
    setState(() {
      _checking = a.id;
      _no = null;
    });
    ({Address address, String text, bool failed})? no;
    try {
      final slot = _slot, list = await app.kitchensFor(a, slot);
      // Known from here on, so the dates below are right at once.
      if (list.isNotEmpty) await Future.wait([for (final k in list) app.warmRules(k.kitchen)]);
      if (!mounted) return;
      if (list.isNotEmpty) {
        Navigator.pop<KitchensFound>(context, (slot: slot, address: a, kitchens: list));
        return;
      }
      no = (address: a, text: 'No kitchen delivers ${slot.label.toLowerCase()} with this meal and plan to ${a.label} yet. Try another address, or send both meals to ${app.deliveryAddress!.label}.', failed: false);
    } on ApiException catch (e) {
      no = (address: a, text: e.message, failed: true);
    }
    if (mounted) {
      setState(() {
        _checking = null;
        _no = no;
      });
    }
  }

  /// A new address never replaces the first one, even when it is made the default.
  Future<Address?> _form({Address? existing}) async {
    final app = context.appRead, first = app.deliveryAddress;
    final a = await showAddressForm(context, existing: existing);
    if (a != null && first != null && app.deliveryAddress?.id != first.id) app.update(() => app.deliveryAddress = first);
    return a;
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app, first = app.deliveryAddress!;
    final list = app.addresses.where((a) => a.id != first.id).toList();
    final stays = otherMeal(_slot).label.toLowerCase();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Which meal goes to another address?', style: TText.label),
      const SizedBox(height: TSpace.sm),
      Wrap(spacing: TSpace.sm, runSpacing: TSpace.sm, children: [
        for (final s in MealSlot.offered)
          TChip(s.label, icon: s.icon, selected: _slot == s, onTap: () => _checking != null ? null : setState(() {
            _slot = s;
            _no = null;
          })),
      ]),
      const SizedBox(height: TSpace.md),
      Text('Your $stays still goes to ${first.label}.', style: TText.bodySm.muted),
      if (_no case final no?) ...[
        const SizedBox(height: TSpace.md),
        Semantics(liveRegion: true, child: TNotice(no.text, title: no.failed ? "We couldn't check ${no.address.label}" : 'No kitchen for ${no.address.label}', icon: no.failed ? TIcons.wifiOff : TIcons.store, tone: no.failed ? Tone.error : Tone.warning)),
      ],
      const SizedBox(height: TSpace.lg),
      for (final a in list)
        Padding(
          padding: const EdgeInsets.only(bottom: TSpace.md),
          child: Stack(children: [
            AddressOptionCard(address: a, selected: _checking == a.id || (_checking == null && app.journey.other?.address.id == a.id), onTap: () => _use(a)),
            if (_checking == a.id) const Positioned(right: TSpace.lg, bottom: TSpace.md, child: TSpinner(size: TIcon.sm)),
          ]),
        ),
      if (list.isEmpty) const Padding(padding: EdgeInsets.only(bottom: TSpace.md), child: TNotice('Add the second address first. We then check which kitchens go there.', icon: TIcons.building)),
      TButton.secondary('Add a new address', icon: TIcons.plus, size: TButtonSize.md, onPressed: _checking != null ? null : () async {
        final a = await _form();
        if (a != null && mounted) await _use(a);
      }),
    ]);
  }
}

/// Only kitchens that deliver to the second address, and one clear button.
class _KitchenSheet extends StatefulWidget {
  const _KitchenSheet(this.found);
  final KitchensFound found;

  @override
  State<_KitchenSheet> createState() => _KitchenSheetState();
}

class _KitchenSheetState extends State<_KitchenSheet> {
  DeliveryKitchen? _k;

  @override
  Widget build(BuildContext context) {
    final f = widget.found, main = context.appRead.journey.kitchen!, meal = f.slot.label.toLowerCase();
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Flexible(
        child: ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
          TNotice('Choose who cooks your $meal there. ${main.name} still cooks your ${otherMeal(f.slot).label.toLowerCase()}, and the price of your plan stays the same.',
              title: '${main.name} does not deliver to ${f.address.label}', icon: TIcons.store, tone: Tone.warning),
          const SizedBox(height: TSpace.lg),
          Text(f.kitchens.length == 1 ? '1 kitchen delivers to ${f.address.label}' : '${f.kitchens.length} kitchens deliver to ${f.address.label}', style: TText.label),
          const SizedBox(height: TSpace.sm),
          for (final k in f.kitchens)
            Padding(
              padding: const EdgeInsets.only(bottom: TSpace.md),
              child: _KitchenOption(k, slot: f.slot, selected: _k == k, onTap: k.next == null ? null : () => setState(() => _k = k)),
            ),
        ]),
      ),
      const SizedBox(height: TSpace.sm),
      TButton(_k == null ? 'Select a kitchen' : 'Confirm and continue', onPressed: _k == null ? null : () => Navigator.pop<(DeliveryKitchen?,)>(context, (_k,))),
      TButton.text('Choose another address', onPressed: () => Navigator.pop<(DeliveryKitchen?,)>(context, (null,))),
    ]);
  }
}

class _KitchenOption extends StatelessWidget {
  const _KitchenOption(this.d, {required this.slot, required this.selected, required this.onTap});
  final DeliveryKitchen d;
  final MealSlot slot;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final k = d.kitchen, app = context.appRead;
    final cutoff = app.knownRulesOf(k)?.cutoffFor(slot);
    final hours = k.timings[slot] ?? slot.window;
    return Semantics(
      selected: selected,
      child: TCard(
        onTap: onTap,
        border: selected ? TColors.primary : null,
        padding: const EdgeInsets.all(TSpace.md),
        child: Opacity(
          opacity: onTap == null ? TOpacity.disabled : 1,
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            FoodImage(k.images.firstOrNull ?? const ImageRef.none(), width: 72, height: 72, radius: TRadius.md),
            const SizedBox(width: TSpace.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(k.name, style: TText.titleMd, maxLines: 2, overflow: TextOverflow.ellipsis),
                const SizedBox(height: TSpace.xs),
                Wrap(spacing: TSpace.md, runSpacing: TSpace.xs, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  KitchenRating(k, showCount: true),
                  Text(k.distance, style: TText.bodySm.muted),
                  DietBadge(k.diet, compact: true),
                ]),
                const SizedBox(height: TSpace.sm),
                Text(d.meal ?? app.journey.category!.type.label, style: TText.titleSm),
                Text('Meals: ${[for (final t in d.types) t.label.replaceAll(' Thali', '')].join(', ')}', style: TText.bodySm.muted),
                Text('${slot.label} $hours${cutoff == null ? '' : ' · order by ${minutesText(cutoff)}'}', style: TText.bodySm.muted),
                const SizedBox(height: TSpace.sm),
                if (d.next == null)
                  Text('Not taking orders right now', style: TText.label.tint(TColors.error))
                else if (app.journey.start != null && d.onStart)
                  Text('Available on your start date', style: TText.label.tint(TColors.success))
                else
                  Text('Available ${_from(d.next!)}', style: TText.label.tint(TColors.success)),
              ]),
            ),
            const SizedBox(width: TSpace.sm),
            TRadioMark(selected, enabled: onTap != null),
          ]),
        ),
      ),
    );
  }

  static String _from(DateTime d) {
    final f = friendlyDate(d);
    return 'from ${f.contains(',') ? f : f.toLowerCase()}';
  }
}
