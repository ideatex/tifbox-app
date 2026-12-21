import '../../core/ui.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import 'auth_screens.dart';
import 'kitchen_detail_screen.dart';
import 'kitchen_screens.dart';
import 'menu_screen.dart';
import 'order_screens.dart';
import 'profile_screens.dart';
import 'subscription_screens.dart';

// ============================================================ 21 Cart / order summary

class CartScreen extends StatelessWidget {
  const CartScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final cart = app.cart;
    if (cart.kitchen == null || cart.isEmpty) {
      return Scaffold(
        appBar: const TAppBar(title: 'Your Tiffin Cart'),
        body: EmptyState(
          icon: Icons.shopping_bag_rounded,
          title: 'Your cart is empty',
          message: 'Add Student, Office or Healthy thalis from a nearby kitchen.',
          actionLabel: 'Browse kitchens',
          onAction: () => context.replace(const KitchenListingScreen()),
        ),
      );
    }
    final k = cart.kitchen!;
    final a = app.deliveryAddress;
    final bySlot = <MealSlot, List<(MealSlot, Meal, int)>>{};
    for (final l in cart.lines) {
      bySlot.putIfAbsent(l.$1, () => []).add(l);
    }
    return Scaffold(
      appBar: const TAppBar(title: 'Your Tiffin Cart'),
      body: ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
        // Everything from this kitchen in one card, grouped by slot.
        TCard(
          padding: EdgeInsets.zero,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Pressable(
              scale: .99,
              onTap: () => context.push(KitchenDetailScreen(kitchenId: k.id)),
              semanticLabel: 'Open ${k.name}',
              child: Padding(
                padding: const EdgeInsets.all(TSpace.lg),
                child: Row(children: [
                  FoodImage(k.images.first, width: 44, height: 44, radius: TRadius.sm),
                  const SizedBox(width: TSpace.md),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [Flexible(child: Text(k.name, style: TText.cardTitle, overflow: TextOverflow.ellipsis)), const SizedBox(width: TSpace.xs), const VerifiedBadge(size: 16)]),
                      Text('${k.area} · ${k.distance}', style: TText.bodySm.muted, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ]),
                  ),
                ]),
              ),
            ),
            const Divider(),
            for (final e in bySlot.entries) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(TSpace.lg, TSpace.md, TSpace.lg, 0),
                child: Row(children: [
                  Icon(e.key.icon, size: TIcon.sm, color: TColors.onSurfaceVariant),
                  const SizedBox(width: TSpace.sm),
                  Text('${e.key.label} · ${_slotTime(e.key)}', style: TText.label.muted),
                ]),
              ),
              for (final l in e.value)
                Padding(
                  padding: const EdgeInsets.fromLTRB(TSpace.lg, TSpace.sm, TSpace.lg, TSpace.sm),
                  child: Row(children: [
                    VegMark(veg: l.$2.veg),
                    const SizedBox(width: TSpace.sm),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(l.$2.name, style: TText.titleSm, maxLines: 2, overflow: TextOverflow.ellipsis),
                        const SizedBox(height: TSpace.xxs),
                        RollingText(rupees(l.$2.price * l.$3), style: TText.label.muted),
                      ]),
                    ),
                    const SizedBox(width: TSpace.sm),
                    QuantityStepper(
                      value: l.$3,
                      compact: true,
                      onChanged: (q) async {
                        if (q == 0 && cart.lines.length == 1) {
                          final ok = await showTConfirm(context, title: 'Empty your cart?', message: 'This is the last item in your cart.', confirm: 'Remove item', icon: Icons.remove_shopping_cart_rounded, destructive: true);
                          if (!ok) return;
                        }
                        app.setLineQty(l.$1, l.$2, q);
                      },
                    ),
                  ]),
                ),
            ],
            const SizedBox(height: TSpace.sm),
            const Padding(padding: EdgeInsets.symmetric(horizontal: TSpace.lg), child: DashedDivider()),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: TSpace.lg),
              child: TButton.text('Add more meals', icon: Icons.add_rounded, onPressed: () => context.push(const MenuScreen())),
            ),
          ]),
        ),
        const SizedBox(height: TSpace.lg),
        _PlanSummaryCard(cart: cart),
        const SizedBox(height: TSpace.lg),
        const SizedBox(height: TSpace.sm),
        const PromoCard(),
        const SizedBox(height: TSpace.lg),
        BillCard(cart: cart),
        const SizedBox(height: TSpace.md),
        const _CodNote(),
      ]),
      // The address is already known for most customers, so the cart goes
      // straight to checkout; Change is here for when it is not the right one.
      bottomNavigationBar: a == null
          ? StickyBar(child: TButton('Select delivery address', trailingText: rupees(cart.total), onPressed: () => context.push(const DeliveryAddressScreen())))
          : StickyBar(
              top: _DeliverToRow(a),
              child: TButton('Proceed to checkout', trailingText: rupees(cart.total), onPressed: () => context.push(const CheckoutScreen())),
            ),
    );
  }
}

class _DeliverToRow extends StatelessWidget {
  const _DeliverToRow(this.a);
  final Address a;

  @override
  Widget build(BuildContext context) => Row(children: [
        const Icon(Icons.location_on_rounded, size: TIcon.md, color: TColors.primary),
        const SizedBox(width: TSpace.sm),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Deliver to ${a.label}', style: TText.titleSm),
            Text(a.line, style: TText.bodySm.muted, maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
        ),
        const SizedBox(width: TSpace.sm),
        TButton.text('Change', edge: TButtonEdge.end, onPressed: () => context.push(const DeliveryAddressScreen(picking: true))),
      ]);
}

String _slotTime(MealSlot s) => switch (s) {
      MealSlot.breakfast => '8:00 AM',
      MealSlot.lunch => '12:30 PM',
      MealSlot.dinner => '8:00 PM',
    };

class _PlanSummaryCard extends StatelessWidget {
  const _PlanSummaryCard({required this.cart});
  final Cart cart;

  @override
  Widget build(BuildContext context) => TCard(
        color: TColors.secondaryContainer,
        shadow: false,
        padding: const EdgeInsets.all(TSpace.lg),
        child: Row(children: [
          const IconWell(Icons.bento_rounded, background: TColors.surface),
          const SizedBox(width: TSpace.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('PLAN', style: TText.overline.tint(TColors.onSecondaryContainer)),
              Text(cart.planTitle, style: TText.titleMd.tint(TColors.onSecondaryContainer)),
              if (cart.plan != PlanKind.single) Text('${cart.plan == PlanKind.trial ? 3 : cart.plan.days} days validity · starts tomorrow', style: TText.bodySm.tint(TColors.onSecondaryContainer)),
            ]),
          ),
          TButton.text('Change', edge: TButtonEdge.end, onPressed: () => context.push(const PlanScreen())),
        ]),
      );
}

/// Inline promo entry (as in the reference basket): code field + Apply,
/// "See all offers" sheet, and a green confirmation once applied.
class PromoCard extends StatefulWidget {
  const PromoCard({super.key});

  @override
  State<PromoCard> createState() => _PromoCardState();
}

class _PromoCardState extends State<PromoCard> {
  final _c = TextEditingController();
  final _shake = ShakeController();
  String? _err;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _apply() {
    final code = _c.text.trim().toUpperCase();
    if (code.isEmpty) return;
    FocusScope.of(context).unfocus();
    final e = context.appRead.applyPromo(code);
    if (e == null) {
      _c.clear();
      setState(() => _err = null);
      showTSnack(context, '$code applied', tone: SnackTone.success);
    } else {
      setState(() => _err = e);
      _shake.shake();
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final cart = app.cart;
    if (cart.promo != null) {
      return TCard(
        border: TColors.success,
        color: TColors.successTint,
        padding: const EdgeInsets.all(TSpace.lg),
        child: Row(children: [
          const IconWell(Icons.check_circle_rounded, color: TColors.success, background: TColors.successContainer),
          const SizedBox(width: TSpace.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${cart.promo} applied', style: TText.titleSm.tint(TColors.success)),
              Text('You save ${rupees(cart.discount)} on this order', style: TText.bodySm.muted),
            ]),
          ),
          TIconButton(Icons.close_rounded, tooltip: 'Remove promo', filled: false, size: TIcon.md, edge: TButtonEdge.end, color: TColors.onSurfaceVariant, onPressed: app.removePromo),
        ]),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Promo code', style: TText.sectionTitle),
      const SizedBox(height: TSpace.sm),
      Shake(
        controller: _shake,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: TTextField(
              controller: _c,
              hint: 'Enter code',
              icon: Icons.confirmation_number_rounded,
              errorText: _err,
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _apply(),
              onChanged: (_) => setState(() => _err = null),
            ),
          ),
          const SizedBox(width: TSpace.sm),
          SizedBox(
            width: 92,
            child: TButton('Apply', variant: TButtonVariant.tonal, onPressed: _c.text.trim().isEmpty ? null : _apply),
          ),
        ]),
      ),
      TButton.text('See all offers', icon: Icons.local_offer_rounded, onPressed: () => showTSheet(context, title: 'Offers for you', builder: (ctx) => const _PromoSheet())),
    ]);
  }
}

class _PromoSheet extends StatefulWidget {
  const _PromoSheet();

  @override
  State<_PromoSheet> createState() => _PromoSheetState();
}

class _PromoSheetState extends State<_PromoSheet> {
  final _c = TextEditingController();
  final _shake = ShakeController();
  String? _err;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _apply(String code) {
    final e = context.appRead.applyPromo(code);
    if (e == null) {
      Navigator.pop(context);
      showTSnack(context, '$code applied', tone: SnackTone.success);
    } else {
      setState(() => _err = e);
      _shake.shake();
    }
  }

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Shake(
          controller: _shake,
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: TTextField(
                controller: _c,
                hint: 'Enter code',
                icon: Icons.confirmation_number_rounded,
                errorText: _err,
                autofocus: true,
                textCapitalization: TextCapitalization.characters,
                onSubmitted: _apply,
                onChanged: (_) => setState(() => _err = null),
              ),
            ),
            const SizedBox(width: TSpace.sm),
            SizedBox(width: 96, child: TButton('Apply', size: TButtonSize.lg, onPressed: () => _apply(_c.text))),
          ]),
        ),
        const SizedBox(height: TSpace.lg),
        Text('Available offers', style: TText.sectionTitle),
        const SizedBox(height: TSpace.sm),
        for (final (code, desc) in const [('TIFBOX20', '20% off single orders, up to ₹100'), ('TIFBOX25', '25% off Weekly, Half Monthly & Monthly plans')])
          TListTile(icon: Icons.local_offer_rounded, title: code, subtitle: desc, trailing: TButton.text('Apply', edge: TButtonEdge.end, onPressed: () => _apply(code))),
      ]);
}

class BillCard extends StatelessWidget {
  const BillCard({super.key, required this.cart});
  final Cart cart;

  @override
  Widget build(BuildContext context) {
    final saving = cart.discount;
    return TCard(
      padding: EdgeInsets.zero,
      clip: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.all(TSpace.lg),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Bill details', style: TText.sectionTitle),
            const SizedBox(height: TSpace.sm),
            BillRow(cart.plan == PlanKind.single ? 'Item total (${cart.itemCount} ${cart.itemCount == 1 ? 'meal' : 'meals'})' : 'Plan price', rupees(cart.itemTotal),
                sub: cart.plan == PlanKind.single ? null : cart.planTitle),
            const BillRow('Delivery fee', 'FREE', valueColor: TColors.success),
            const BillRow('Steel tiffin deposit', '₹0', sub: 'Returned on your next delivery'),
            if (saving > 0) BillRow('Promo discount (${cart.promo})', rupees(-saving), valueColor: TColors.success),
            const Padding(padding: EdgeInsets.symmetric(vertical: TSpace.sm), child: DashedDivider()),
            Row(children: [
              Expanded(child: Text('To pay in cash', style: TText.titleMd)),
              if (saving > 0) ...[
                Text(rupees(cart.itemTotal), semanticsLabel: 'Was ${rupees(cart.itemTotal)}', style: TText.body.muted.copyWith(decoration: TextDecoration.lineThrough)),
                const SizedBox(width: TSpace.sm),
              ],
              RollingText(rupees(cart.total), style: TText.headlineSm),
            ]),
          ]),
        ),
        AnimatedSize(
          duration: TMotion.of(context, TMotion.surfaceEnter),
          curve: TMotion.enterCurve,
          child: saving == 0
              ? const SizedBox(width: double.infinity)
              : Container(
                  width: double.infinity,
                  color: TColors.successContainer,
                  padding: const EdgeInsets.symmetric(horizontal: TSpace.lg, vertical: TSpace.md),
                  child: Row(children: [
                    const Icon(Icons.savings_rounded, size: TIcon.md, color: TColors.success),
                    const SizedBox(width: TSpace.sm),
                    Expanded(child: Text('You save ${rupees(saving)} on this order', style: TText.titleSm.tint(TColors.success))),
                  ]),
                ),
        ),
      ]),
    );
  }
}

class _CodNote extends StatelessWidget {
  const _CodNote();

  @override
  Widget build(BuildContext context) => Row(children: [
        const Icon(Icons.payments_rounded, size: TIcon.sm, color: TColors.onSurfaceVariant),
        const SizedBox(width: TSpace.sm),
        Expanded(child: Text('TIFBOX currently supports Cash on Delivery only.', style: TText.bodySm.muted)),
      ]);
}

// ============================================================ 22 Delivery address

class DeliveryAddressScreen extends StatefulWidget {
  const DeliveryAddressScreen({super.key, this.picking = false});

  /// Opened from the cart or checkout to change the address: saves and goes
  /// back instead of continuing to checkout.
  final bool picking;

  @override
  State<DeliveryAddressScreen> createState() => _DeliveryAddressScreenState();
}

class _DeliveryAddressScreenState extends State<DeliveryAddressScreen> {
  late final _notes = TextEditingController(text: context.appRead.cart.notes);

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final sel = app.deliveryAddress?.id;
    return Scaffold(
      appBar: TAppBar(title: 'Delivery Address', actions: [TButton.text('Add new', icon: Icons.add_rounded, onPressed: () => showAddressForm(context))]),
      body: ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
        if (!widget.picking) ...[const StepProgress(step: 4, total: 4, labels: orderSteps), const SizedBox(height: TSpace.lg)],
        if (app.addresses.isEmpty)
          EmptyState(compact: true, icon: Icons.add_location_alt_rounded, title: 'Add a delivery address', message: 'We deliver to homes, offices and hostels within your radius.', actionLabel: 'Add address', onAction: () => showAddressForm(context)),
        for (final a in app.addresses)
          Padding(
            padding: const EdgeInsets.only(bottom: TSpace.md),
            child: AddressOptionCard(address: a, selected: sel == a.id, showPhone: true, onTap: () => app.update(() => app.deliveryAddress = a)),
          ),
        if (app.deliveryAddress != null && !app.addresses.any((a) => a.id == app.deliveryAddress!.id))
          Padding(
            padding: const EdgeInsets.only(bottom: TSpace.md),
            child: AddressOptionCard(address: app.deliveryAddress!, selected: true, onTap: () {}),
          ),
        const SizedBox(height: TSpace.md),
        Text('Delivery Instructions (Optional)', style: TText.sectionTitle),
        const SizedBox(height: TSpace.md),
        Wrap(spacing: TSpace.sm, runSpacing: TSpace.sm, children: [
          for (final q in const ['Ring bell once', 'Leave at security desk', 'Call on arrival', 'Keep the steel tiffin outside'])
            TChip(q, selected: _notes.text.contains(q), onTap: () => setState(() {
                  final t = _notes.text;
                  _notes.text = t.contains(q) ? t.replaceAll(q, '').replaceAll(RegExp(r'^[ .,]+|[ .,]+$'), '').replaceAll(RegExp(r'\.\s*\.'), '.') : (t.isEmpty ? q : '$t. $q');
                })),
        ]),
        const SizedBox(height: TSpace.md),
        TTextField(controller: _notes, maxLines: 3, maxLength: 160, hint: 'Ring bell once or leave tiffin at security desk...', onChanged: (_) => setState(() {})),
      ]),
      bottomNavigationBar: StickyBar(
        child: TButton(widget.picking ? 'Deliver here' : 'Proceed to checkout', trailingText: widget.picking ? null : rupees(app.cart.total), onPressed: app.deliveryAddress == null
            ? null
            : () {
                app.update(() => app.cart.notes = _notes.text.trim());
                widget.picking ? Navigator.pop(context) : context.push(const CheckoutScreen());
              }),
      ),
    );
  }
}

// ============================================================ 23 Checkout (COD)

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  bool _placing = false;

  Future<void> _place({bool confirmed = false}) async {
    final app = context.appRead;
    if (!confirmed) {
      if (!await ensureLoggedIn(context)) return;
      if (!mounted) return;
      final ok = await showCodConfirmation(context, app.cart.total);
      if (ok != true || !mounted) return;
    }
    setState(() => _placing = true);
    try {
      await app.api.placeOrder();
      final order = app.placeOrder();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => OrderSuccessScreen(order: order)), (r) => r.isFirst);
    } catch (e) {
      if (mounted) {
        setState(() => _placing = false);
        final retry = await showOrderFailedSheet(context, e);
        if (retry == true && mounted) await _place(confirmed: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final cart = app.cart;
    final a = app.deliveryAddress;
    if (cart.kitchen == null || cart.isEmpty) {
      return Scaffold(appBar: const TAppBar(title: 'Checkout'), body: EmptyState(icon: Icons.shopping_bag_rounded, title: 'Nothing to check out', message: 'Your cart is empty. Pick a kitchen and add a thali to continue.', actionLabel: 'Browse kitchens', onAction: () => context.replace(const KitchenListingScreen())));
    }
    return Scaffold(
      appBar: TAppBar(title: 'Checkout', subtitle: cart.kitchen!.name),
      body: ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
        // Delivery
        TCard(
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const IconWell(Icons.location_on_rounded),
            const SizedBox(width: TSpace.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Delivering to ${a?.label ?? '—'}', style: TText.titleMd),
                Text(a?.line ?? 'Add an address', style: TText.bodySm.muted),
                if (cart.notes.isNotEmpty) ...[
                  const SizedBox(height: TSpace.sm),
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Icon(Icons.sticky_note_2_rounded, size: TIcon.xs, color: TColors.primary),
                    const SizedBox(width: TSpace.xs),
                    Expanded(child: Text(cart.notes, style: TText.bodySm)),
                  ]),
                ],
              ]),
            ),
            TButton.text('Change', edge: TButtonEdge.end, onPressed: () => context.push(const DeliveryAddressScreen(picking: true))),
          ]),
        ),
        const SizedBox(height: TSpace.lg),
        // Selected meals & slots
        TCard(
          // Header and footer rows hold 48 dp links, which bring their own air.
          padding: const EdgeInsets.fromLTRB(TSpace.lg, TSpace.xs, TSpace.lg, TSpace.xs),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text('Selected Meals', style: TText.sectionTitle)),
              TButton.text('Edit', edge: TButtonEdge.end, onPressed: () => context.push(const MenuScreen())),
            ]),
            for (final l in cart.lines)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: TSpace.sm),
                child: Row(children: [
                  IconWell(l.$1.icon),
                  const SizedBox(width: TSpace.md),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${l.$1.label} · ${l.$2.name}', style: TText.titleSm),
                      Text('${_slotTime(l.$1)} · ${rupees(l.$2.price)} each', style: TText.bodySm.muted),
                    ]),
                  ),
                  const SizedBox(width: TSpace.sm),
                  QuantityStepper(value: l.$3, min: 1, compact: true, onChanged: (q) => app.setLineQty(l.$1, l.$2, q)),
                ]),
              ),
            const Divider(height: TSpace.xl),
            Row(children: [
              const Icon(Icons.bento_rounded, size: TIcon.md, color: TColors.primary),
              const SizedBox(width: TSpace.sm),
              Expanded(child: Text(cart.planTitle, style: TText.titleSm)),
              TButton.text('Change plan', edge: TButtonEdge.end, onPressed: () => context.push(const PlanScreen())),
            ]),
          ]),
        ),
        const SizedBox(height: TSpace.lg),
        // Payment
        Text('Payment Method', style: TText.sectionTitle),
        const SizedBox(height: TSpace.md),
        TSelectCard(
          selected: true,
          icon: Icons.payments_rounded,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Cash on Delivery (COD)', style: TText.titleMd),
            Text('Pay ${rupees(cart.total)} in cash when your tiffin arrives', style: TText.bodySm.muted),
          ]),
        ),
        const SizedBox(height: TSpace.sm),
        Row(children: [
          const Icon(Icons.info_outline_rounded, size: TIcon.sm, color: TColors.onSurfaceVariant),
          const SizedBox(width: TSpace.sm),
          Expanded(child: Text('TIFBOX currently supports Cash on Delivery only for all single meals and tiffin plans.', style: TText.bodySm.muted)),
        ]),
        const SizedBox(height: TSpace.lg),
        const PromoCard(),
        const SizedBox(height: TSpace.lg),
        BillCard(cart: cart),
      ]),
      bottomNavigationBar: StickyBar(
        top: Row(children: [
          const Icon(Icons.payments_rounded, size: TIcon.sm, color: TColors.success),
          const SizedBox(width: TSpace.sm),
          Expanded(child: Text('Pay in cash when your tiffin arrives', style: TText.bodySm.muted)),
        ]),
        child: TButton('Place order', trailingText: rupees(cart.total), loading: _placing, onPressed: a == null ? null : _place),
      ),
    );
  }
}

/// COD Confirmation: asks the customer to keep exact cash ready.
Future<bool?> showCodConfirmation(BuildContext context, int amount) {
  return showTSheet<bool>(
    context,
    title: 'Confirm Cash on Delivery',
    subtitle: 'Pay when your first tiffin arrives',
    builder: (ctx) => _CodSheet(amount: amount),
  );
}

class _CodSheet extends StatefulWidget {
  const _CodSheet({required this.amount});
  final int amount;

  @override
  State<_CodSheet> createState() => _CodSheetState();
}

class _CodSheetState extends State<_CodSheet> {
  bool _ack = true;

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: TSpace.sm),
        EspressoCard(
          child: Row(children: [
            const IconWell(Icons.payments_rounded, color: Colors.white, background: TColors.primary),
            const SizedBox(width: TSpace.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Cash to keep ready', style: TText.bodySm.tint(TColors.inversePrimary)),
                Text(rupees(widget.amount), style: TText.display.tint(Colors.white)),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: TSpace.lg),
        for (final t in const [
          (Icons.two_wheeler_rounded, 'Our delivery partner will collect cash at your door.'),
          (Icons.currency_rupee_rounded, 'Exact change helps your partner finish deliveries on time.'),
          (Icons.receipt_long_rounded, 'You will get a receipt in the app after payment.'),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: TSpace.sm),
            child: Row(children: [Icon(t.$1, size: TIcon.md, color: TColors.primary), const SizedBox(width: TSpace.sm), Expanded(child: Text(t.$2, style: TText.body))]),
          ),
        const SizedBox(height: TSpace.xs),
        TCheckTile(value: _ack, onChanged: (v) => setState(() => _ack = v), title: 'I will keep ${rupees(widget.amount)} cash ready'),
        const SizedBox(height: TSpace.sm),
        TButton('Confirm & Place Order', onPressed: _ack ? () => Navigator.pop(context, true) : null),
        const SizedBox(height: TSpace.xs),
        TButton.text('Go back', onPressed: () => Navigator.pop(context, false)),
      ]);
}

// ============================================================ 24 Order success

class OrderSuccessScreen extends StatelessWidget {
  const OrderSuccessScreen({super.key, required this.order});
  final Order order;

  @override
  Widget build(BuildContext context) {
    final o = order;
    final sub = o.planTitle == null ? null : context.app.subscriptions.where((s) => s.title == o.planTitle && s.kitchen.id == o.kitchen.id).firstOrNull;
    return PopScope(
      canPop: true,
      child: Scaffold(
        backgroundColor: TColors.surface,
        body: SafeArea(
          // The summary scrolls when it must (small phones, large text, plan
          // card); the two buttons always stay in reach.
          child: Column(children: [
            Expanded(child: LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: TSpace.page),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight),
                child: IntrinsicHeight(
                  child: Column(children: [
              const Spacer(),
              if (MediaQuery.sizeOf(context).height < 720) const SizedBox(height: 96, child: FittedBox(child: SuccessCheck())) else const SuccessCheck(),
              TBadge('ORDER #${o.id}', tone: Tone.neutral),
              const SizedBox(height: TSpace.md),
              Text('Order Confirmed!', style: TText.display, textAlign: TextAlign.center),
              const SizedBox(height: TSpace.sm),
              Text('${o.kitchen.name} has received your ${o.slotsLabel} order.', style: TText.bodyLg.muted, textAlign: TextAlign.center),
              const SizedBox(height: TSpace.xl),
              TCard(
                color: TColors.surfaceLow,
                shadow: false,
                child: Column(children: [
                  BillRow('Payment Method', 'Cash on Delivery (${rupees(o.total)})'),
                  if (o.planTitle != null) BillRow('Plan', o.planTitle!),
                  for (final t in o.tracking) BillRow('${t.slot.label} Slot', 'Today · ${t.window}'),
                  BillRow('Deliver to', o.address.label),
                ]),
              ),
              if (sub != null) ...[
                const SizedBox(height: TSpace.md),
                _PlanActivated(sub),
              ],
              const SizedBox(height: TSpace.lg),
              const Spacer(),
                  ]),
                ),
              ),
            ),
            )),
            Padding(
              padding: const EdgeInsets.fromLTRB(TSpace.page, TSpace.md, TSpace.page, TSpace.lg),
              child: Column(children: [
                TButton('Track Live Order', icon: Icons.near_me_rounded, onPressed: () => context.replace(TrackingScreen(orderId: o.id))),
                const SizedBox(height: TSpace.md),
                TButton.secondary('Back to Home', onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}


/// Shown when the order request fails. States plainly that nothing was
/// charged and the cart is kept, then offers Retry or Back to cart.
Future<bool?> showOrderFailedSheet(BuildContext context, Object error) {
  final offline = error is ApiException && error.kind == ApiFailure.offline;
  return showTSheet<bool>(
    context,
    title: "Order wasn't placed",
    builder: (sheet) => Column(mainAxisSize: MainAxisSize.min, children: [
      EmptyState(
        compact: true,
        tone: StateTone.error,
        icon: offline ? Icons.wifi_off_rounded : Icons.receipt_long_rounded,
        title: 'Nothing was charged',
        message: offline
            ? "You seem to be offline, so the kitchen didn't get your order. Your cart is saved."
            : "We couldn't confirm your order with the kitchen. Your cart is saved, so try again.",
      ),
      TButton('Try again', icon: Icons.refresh_rounded, onPressed: () => Navigator.pop(sheet, true)),
      const SizedBox(height: TSpace.md),
      TButton.secondary('Back to cart', onPressed: () => Navigator.pop(sheet, false)),
    ]),
  );
}


/// Subscription activation feedback on the success screen: the plan the
/// customer just bought is live, with a shortcut to manage it.
class _PlanActivated extends StatelessWidget {
  const _PlanActivated(this.s);
  final Subscription s;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: TMotion.of(context, const Duration(milliseconds: 520)),
        curve: TMotion.enterCurve,
        builder: (context, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 12 * (1 - v)), child: child)),
        child: TCard(
          color: TColors.successContainer,
          shadow: false,
          border: Colors.transparent,
          padding: const EdgeInsets.fromLTRB(TSpace.md, TSpace.md, TSpace.xs, TSpace.md),
          onTap: () => context.push(SubscriptionDetailsScreen(id: s.id)),
          child: Row(children: [
            const IconWell(Icons.event_available_rounded, color: TColors.success, background: TColors.surface),
            const SizedBox(width: TSpace.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Plan activated', style: TText.titleSm.tint(TColors.success)),
                Text('${s.title} · ${s.total} meals · till ${s.validUntil}', style: TText.bodySm.muted, maxLines: 2, overflow: TextOverflow.ellipsis),
              ]),
            ),
            const Icon(Icons.chevron_right_rounded, color: TColors.success),
          ]),
        ),
      );
}
