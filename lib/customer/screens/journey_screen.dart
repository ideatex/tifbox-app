import '../../core/ui.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import 'journey_steps.dart';
import 'shell.dart';
import 'upi_payment_screen.dart';

/// Opens the order journey from anywhere in the app. With a [kitchen] it
/// starts at the meals of that kitchen, and with a [meal] of it at that meal's
/// plans, so nobody picks the same meal twice. Otherwise where it was left.
void startOrder(BuildContext context, {Kitchen? kitchen, Meal? meal}) {
  final app = context.appRead;
  if (kitchen != null && meal != null) {
    app.pickKitchen(kitchen);
    app.pickCategory(MealCategory.of(kitchen, meal));
    app.goToStep(app.furthestStep.index < JourneyStep.plan.index ? app.furthestStep : JourneyStep.plan);
  } else if (kitchen != null) {
    app.pickKitchen(kitchen);
    app.goToStep(app.furthestStep.index < JourneyStep.category.index ? app.furthestStep : JourneyStep.category);
  } else if (!app.journey.started) {
    app.goToStep(app.furthestStep);
  }
  context.push(JourneyScreen(fromMeal: meal != null));
}

/// The one way to order: Location → Kitchen → Meal → Plan → Payment. All
/// choices live in [AppState.journey], so moving between steps, leaving and
/// coming back, or restarting the app never loses them.
class JourneyScreen extends StatefulWidget {
  const JourneyScreen({super.key, this.fromMeal = false});

  /// Opened by tapping a meal. Back from its plans then returns to the page
  /// with that meal, not to a meal step the customer never saw.
  final bool fromMeal;

  @override
  State<JourneyScreen> createState() => _JourneyScreenState();
}

class _JourneyScreenState extends State<JourneyScreen> {
  late bool _fromMeal = widget.fromMeal;

  static void _close(BuildContext context) => Navigator.of(context).canPop() ? Navigator.of(context).pop() : context.resetTo(const CustomerShell());

  @override
  Widget build(BuildContext context) => AppSelect(
        select: (a) => (a.journey.step, a.placing),
        builder: (context, app, v) => _page(context, app, v.$1),
      );

  Widget _page(BuildContext context, AppState app, JourneyStep step) {
    // Once an earlier step was opened, Back goes through the steps again.
    if (step.index < JourneyStep.plan.index) _fromMeal = false;
    final leave = _fromMeal && step == JourneyStep.plan;
    final back = step.index == 0
        ? null
        : leave
            ? () => _close(context)
            : () => app.goToStep(JourneyStep.values[step.index - 1]);
    return PopScope(
      canPop: back == null || leave,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !app.placing) back?.call();
      },
      child: Scaffold(
        appBar: TAppBar(
          title: 'Order your tiffin',
          showBack: back != null,
          backTooltip: 'Go back',
          onBack: back == null || app.placing ? null : back,
          actions: [TIconButton(TIcons.close, tooltip: 'Close', onPressed: () => _close(context))],
        ),
        // Steps change places with a short fade. Nothing slides.
        body: AnimatedSwitcher(
          duration: TMotion.of(context, TMotion.surfaceExit),
          child: KeyedSubtree(
            key: ValueKey(step),
            child: switch (step) {
              JourneyStep.location => const LocationStep(),
              JourneyStep.kitchen => KitchenStep(onBack: back!),
              JourneyStep.category => CategoryStep(onBack: back!),
              JourneyStep.plan => PlanStep(onBack: back!),
              JourneyStep.payment => PaymentStep(onBack: back!),
            },
          ),
        ),
      ),
    );
  }
}

// ============================================================ Order placed

class OrderPlacedScreen extends StatelessWidget {
  const OrderPlacedScreen(this.placed, {super.key});
  final PlacedOrder placed;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final o = app.orders.where((o) => o.id == placed.id).firstOrNull;
    final upi = o != null && o.waitsForUpi;
    void open(int tab) {
      app.recovered = null;
      context.resetTo(CustomerShell(initialTab: tab));
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) open(0);
      },
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, TSpace.lg, TSpace.page, TSpace.xl), children: [
            Center(
              child: SizedBox(
                width: 210,
                height: 172,
                child: Stack(alignment: Alignment.topCenter, children: const [
                  Reveal(child: FoodImage(ImageRef.asset('assets/food/papad_thali.jpg'), width: 150, height: 150, circle: true)),
                  Positioned(right: 20, bottom: 0, child: SuccessCheck(size: 64)),
                ]),
              ),
            ),
            const SizedBox(height: TSpace.md),
            Text(placed.earlier ? 'Your earlier order went through' : upi ? 'One step left' : 'Order placed!', style: TText.display, textAlign: TextAlign.center),
            const SizedBox(height: TSpace.sm),
            Text(
              placed.earlier ? 'We found the order you sent before. Nothing was ordered twice.' : upi ? 'Your order is saved. Pay the kitchen by UPI so that it can start.' : o != null && {for (final d in o.deliveries) d.kitchen?.id}.length > 1 ? 'Both kitchens have your order and will confirm it soon.' : 'The kitchen has your order and will confirm it soon.',
              style: TText.bodyLg.muted,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: TSpace.sm),
            const SectionHeader.flush('Your order'),
            TCard(
              child: Column(children: [
                BillRow('Order reference', '#${placed.ref}'),
                if (o != null) ...[
                  if (o.deliveries.isEmpty) BillRow('Kitchen', o.kitchen.name) else for (final d in o.deliveries) BillRow(d.slot.label, d.kitchenName, sub: 'To ${d.address.label}'),
                  if (o.planTitle != null) BillRow('Plan', o.planTitle!),
                  BillRow('Meal', o.mealsLabel),
                  BillRow('Slots', o.slotsLabel),
                  BillRow('First delivery', o.dateLabel),
                ],
                const DashedDivider(),
                if (o != null && o.discount > 0) BillRow('Offer', rupees(-o.discount), valueColor: TColors.success),
                if (o != null && o.walletUsed > 0) BillRow('Wallet credit used', rupees(-o.walletUsed), valueColor: TColors.success),
                BillRow(o?.upi == true ? (o!.pay == PayState.paid ? 'Paid by UPI' : 'To pay by UPI') : 'To pay in cash', rupees(placed.total), bold: true),
              ]),
            ),
            const SizedBox(height: TSpace.lg),
            placed.total == 0
                ? const TNotice('Your wallet credit covers this order. There is nothing to pay at the door.', icon: TIcons.wallet, tone: Tone.success)
                : o?.upi == true
                ? TNotice(o!.pay == PayState.paid ? 'The kitchen has received your payment.' : o.pay == PayState.checking ? 'The kitchen is checking your payment.' : 'The order ends by itself if no payment arrives before the cut-off for your first meal.', icon: TIcons.mobile)
                : const TNotice('Pay the delivery partner in cash. Your order shows as paid once they record it.', icon: TIcons.cash),
          ]),
        ),
        bottomNavigationBar: StickyBar(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (upi) TButton('Pay ${rupees(placed.total)} by UPI', icon: TIcons.mobile, onPressed: () => context.push(UpiPaymentScreen(orderId: placed.id))) else TButton('View my orders', onPressed: () => open(1)),
            const SizedBox(height: TSpace.sm),
            if (upi) TButton.secondary('Pay later from My Orders', onPressed: () => open(1)) else TButton.secondary('View my subscriptions', onPressed: () => open(2)),
          ]),
        ),
      ),
    );
  }
}
