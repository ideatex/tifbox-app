import '../core/ui.dart';
import '../customer/widgets/cart_bar.dart';
import '../customer/widgets/filter_bar.dart';
import '../customer/widgets/kitchen_cards.dart';
import '../data/app_state.dart';
import '../data/mock_data.dart' show kitchens;
import '../data/models.dart';

/// Living style guide: every token and component rendered from code, so
/// design and engineering review the same source of truth.
class DesignSystemGallery extends StatelessWidget {
  const DesignSystemGallery({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: const TAppBar(title: 'TIFBOX Design System'),
        body: const Column(children: [
          TabBar(isScrollable: true, tabAlignment: TabAlignment.start, padding: EdgeInsets.only(left: TSpace.xs), tabs: [
            Tab(text: 'Foundations'),
            Tab(text: 'Controls'),
            Tab(text: 'Content'),
            Tab(text: 'Feedback'),
            Tab(text: 'Motion'),
          ]),
          Expanded(child: TabBarView(children: [_Foundations(), _Controls(), _Content(), _Feedback(), _Motion()])),
        ]),
      ),
    );
  }
}

class _Page extends StatelessWidget {
  const _Page(this.children);
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(TSpace.page), children: children);
}

class _H extends StatelessWidget {
  const _H(this.t, [this.sub]);
  final String t;
  final String? sub;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: TSpace.xl, bottom: TSpace.md),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t, style: TText.headlineSm),
          if (sub != null) Text(sub!, style: TText.bodySm.muted),
        ]),
      );
}

class _Foundations extends StatelessWidget {
  const _Foundations();

  @override
  Widget build(BuildContext context) {
    const colors = [
      ('primary', TColors.primary, '#A23700 · CTAs, links'),
      ('primaryContainer', TColors.primaryContainer, '#C84B0F · logo'),
      ('espresso', TColors.espresso, '#251208 · hero, pills'),
      ('secondaryContainer', TColors.secondaryContainer, '#FFDBCE · selection'),
      ('success', TColors.success, '#1E7A46 · verified, veg, rating'),
      ('warning', TColors.warning, '#9A4A00 · hold, scheduled'),
      ('error', TColors.error, '#BA1A1A · errors'),
      ('nonVeg', TColors.nonVeg, '#B3261E · non-veg mark'),
      ('canvas', TColors.canvas, '#FFFFFF · browsing screens'),
      ('surfaceLow', TColors.surfaceLow, '#FAF5F2 · cart, orders, account'),
      ('surface', TColors.surface, '#FFFFFF · cards'),
      ('surfaceContainer', TColors.surfaceContainer, '#F5ECE6 · chips, wells'),
      ('outlineVariant', TColors.outlineVariant, '#E6D8D1 · borders'),
      ('onSurface', TColors.onSurface, '#251914 · text'),
      ('onSurfaceVariant', TColors.onSurfaceVariant, '#594139 · secondary text'),
    ];
    final type = [
      ('display 28/34', TText.display),
      ('headlineLg 24/30', TText.headlineLg),
      ('headline 20/26', TText.headline),
      ('headlineSm 18/24', TText.headlineSm),
      ('sectionTitle 16/22', TText.sectionTitle),
      ('titleMd 15/20', TText.titleMd),
      ('body 14/20', TText.body),
      ('bodySm 12/16', TText.bodySm),
      ('label 12/16', TText.label),
      ('mono 12/16', TText.mono),
    ];
    return _Page([
      const _H('Colour', 'Warm terracotta + espresso on cream, from the website'),
      for (final (n, c, d) in colors)
        Padding(
          padding: const EdgeInsets.only(bottom: TSpace.sm),
          child: Row(children: [
            Container(width: 48, height: 48, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(TRadius.md), border: Border.all(color: TColors.outlineVariant))),
            const SizedBox(width: TSpace.md),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(n, style: TText.titleSm), Text(d, style: TText.bodySm.muted)])),
          ]),
        ),
      const _H('Typography', 'Radio Canada Big (display/headline) · Red Hat Text (body) · Source Code Pro (numbers)'),
      for (final (n, s) in type) Padding(padding: const EdgeInsets.only(bottom: TSpace.sm), child: Row(children: [SizedBox(width: 130, child: Text(n, style: TText.bodySm.muted)), Expanded(child: Text('Ghar ka khana', style: s))])),
      const _H('Radius & elevation'),
      Wrap(spacing: TSpace.md, runSpacing: TSpace.md, children: [
        for (final (n, r, sh) in [('sm 8 · soft', TRadius.sm, TShadow.soft), ('md 12 · lifted', TRadius.md, TShadow.lifted), ('lg 16 · up', TRadius.lg, TShadow.up), ('xl 24 · flat', TRadius.xl, <BoxShadow>[])])
          Container(
            width: 150,
            height: 80,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: TColors.surface, borderRadius: BorderRadius.circular(r), boxShadow: sh),
            child: Text(n, style: TText.label),
          ),
      ]),
      const _H('Spacing', '4 · 8 · 12 · 16 · 20 (page) · 24 · 28 (section)'),
      for (final v in const [4.0, 8.0, 12.0, 16.0, 20.0, 24.0, 28.0])
        Padding(padding: const EdgeInsets.only(bottom: TSpace.sm), child: Row(children: [SizedBox(width: 40, child: Text('${v.round()}', style: TText.mono)), Container(width: v * 6, height: 10, color: TColors.secondaryContainer)])),
    ]);
  }
}

class _Controls extends StatefulWidget {
  const _Controls();

  @override
  State<_Controls> createState() => _ControlsState();
}

class _ControlsState extends State<_Controls> {
  int _q = 0;
  String _pick = 'Nearest First';
  KitchenFilter _filter = const KitchenFilter();
  bool _chip = true;
  bool _fav = false;
  bool _loading = false;
  int _seg = 0;
  int _slot = 1;
  int _card = 0;
  bool _on = true;

  @override
  Widget build(BuildContext context) => _Page([
        const _H('Buttons', 'Corners 12 · 52 / 44 / 36 high · press, focus, loading and disabled built in'),
        TButton('Primary · Place Order', onPressed: () {}),
        const SizedBox(height: TSpace.sm),
        TButton('Price-in-button CTA', trailingText: '₹270', onPressed: () {}),
        const SizedBox(height: TSpace.sm),
        TButton.secondary('Secondary · View Plans', onPressed: () {}),
        const SizedBox(height: TSpace.sm),
        TButton('Loading state', loading: _loading, onPressed: () async {
          setState(() => _loading = true);
          await Future<void>.delayed(const Duration(seconds: 2));
          if (mounted) setState(() => _loading = false);
        }),
        const SizedBox(height: TSpace.sm),
        const TButton('Disabled'),
        const SizedBox(height: TSpace.sm),
        Wrap(spacing: TSpace.sm, runSpacing: TSpace.sm, children: [
          TButton.tonal('Tonal', onPressed: () {}),
          TButton('Espresso', variant: TButtonVariant.espresso, size: TButtonSize.md, expand: false, onPressed: () {}),
          TButton('WhatsApp', variant: TButtonVariant.success, size: TButtonSize.md, expand: false, icon: Icons.chat_rounded, onPressed: () {}),
          TButton('Delete', variant: TButtonVariant.danger, size: TButtonSize.md, expand: false, onPressed: () {}),
          TButton.text('Text link', onPressed: () {}),
        ]),
        const _H('Segmented control', 'Sliding thumb · Orders, tracking, kitchen sections'),
        TSegmented(labels: const ['Active', 'Past'], badges: const [2, 0], index: _seg, onChanged: (i) => setState(() => _seg = i)),
        const SizedBox(height: TSpace.sm),
        TSegmented(tonal: true, labels: const ['Breakfast', 'Lunch', 'Dinner'], enabled: const [true, true, false], index: _slot, onChanged: (i) => setState(() => _slot = i)),
        const _H('Switch, checkbox, radio', 'The whole row is the target'),
        TSwitchTile(inset: false, value: _on, onChanged: (v) => setState(() => _on = v), title: 'Order status alerts', subtitle: 'Push & SMS updates'),
        const TSwitchTile(inset: false, value: true, onChanged: null, title: 'Disabled'),
        TCheckTile(value: _on, onChanged: (v) => setState(() => _on = v), title: 'Tiffin bag sealed & hot'),
        const _H('Selectable card', 'Address, plan and payment all use it'),
        for (final (i, l) in const ['Home', 'Office'].indexed) ...[
          TSelectCard(selected: _card == i, icon: i == 0 ? Icons.home_rounded : Icons.work_rounded, onTap: () => setState(() => _card = i), child: Text(l, style: TText.titleMd)),
          const SizedBox(height: TSpace.sm),
        ],
        const TSelectCard(selected: false, enabled: false, icon: Icons.science_rounded, child: Text('Not available')),
        const _H('Icon buttons'),
        Row(children: [
          TIconButton(Icons.notifications_rounded, dot: true, onPressed: () {}),
          TIconButton(Icons.shopping_bag_rounded, badge: 2, onPressed: () {}),
          TIconButton(Icons.arrow_back_rounded, onPressed: () {}),
          FavoriteButton(active: _fav, onChanged: () => setState(() => _fav = !_fav)),
        ]),
        const _H('Chips'),
        Wrap(spacing: TSpace.sm, runSpacing: TSpace.sm, children: [
          TChip('Pure Veg', selected: _chip, onTap: () => setState(() => _chip = !_chip)),
          TChip('Lunch', icon: Icons.wb_sunny_rounded, selected: false, onTap: () {}),
          const TChip('Disabled', selected: false, onTap: null),
          for (final s in MealSlot.values) SlotTag(s, available: s != MealSlot.breakfast),
        ]),
        const _H('Filter bar', 'Home and the kitchen list share it. Active toggles show ✕.'),
        SizedBox(height: KitchenFilterBar.height, child: KitchenFilterBar(filter: _filter, onChanged: (f) => setState(() => _filter = f))),
        for (final o in const ['Nearest First', 'Highest Rated']) OptionRow(label: o, radio: true, selected: _pick == o, onTap: () => setState(() => _pick = o)),
        const _H('Inputs'),
        const TTextField(label: 'Mobile Number', hint: '10-digit mobile number', prefixText: '+91', icon: Icons.phone_android_rounded),
        const SizedBox(height: TSpace.lg),
        const TTextField(label: 'With help', hint: 'you@example.com', helper: 'We only use it for receipts'),
        const SizedBox(height: TSpace.lg),
        const TTextField(label: 'Error', initialValue: 'TIF', errorText: 'This code is not valid'),
        const SizedBox(height: TSpace.lg),
        const TTextField(label: 'Success', initialValue: 'TIFBOX20', success: true),
        const SizedBox(height: TSpace.lg),
        const TTextField(label: 'Disabled', initialValue: 'Bengaluru', enabled: false),
        const SizedBox(height: TSpace.lg),
        const PasswordField(),
        const SizedBox(height: TSpace.lg),
        SearchLauncher(onTap: () {}),
        const SizedBox(height: TSpace.lg),
        OtpInput(onCompleted: (_) {}),
        const _H('Quantity stepper', 'ADD turns into − n + inside the same box'),
        Row(children: [QuantityStepper(value: _q, onChanged: (v) => setState(() => _q = v)), const SizedBox(width: TSpace.lg), const Text('Tap to try')]),
        const _H('Slide to confirm', 'Partner app: irreversible actions'),
        SlideToConfirm(label: 'Slide to confirm pickup', onConfirmed: () => showTSnack(context, 'Confirmed', tone: SnackTone.success)),
        const SizedBox(height: TSpace.xl),
      ]);
}

class _Content extends StatelessWidget {
  const _Content();

  @override
  Widget build(BuildContext context) => _Page([
        const _H('Badges'),
        Wrap(spacing: TSpace.sm, runSpacing: TSpace.sm, crossAxisAlignment: WrapCrossAlignment.center, children: const [
          TBadge.offer('20% OFF'),
          TBadge('FREE DELIVERY', tone: Tone.success),
          TBadge.status('Active', tone: Tone.success),
          TBadge.status('On Hold', tone: Tone.warning),
          TBadge.status('Live', tone: Tone.brand),
          TBadge('Bestseller', tone: Tone.peach),
          RatingPill(4.9),
          RatingPill(4.8, count: 315, inline: true),
          VerifiedBadge(withLabel: true),
          DietBadge(Diet.pureVeg),
          DietBadge(Diet.both),
          PhotoPill('1.2 km', icon: Icons.near_me_rounded),
        ]),
        const _H('Image carousel', 'Swipe · dots · counter · scrim'),
        const ImageCarousel(images: [ImageRef.asset('assets/images/curry_bowl.png'), ImageRef.art(2), ImageRef.art(5)], height: 180, radius: TRadius.lg),
        const _H('Food artwork', 'Drawn in code; only where a meal has no photo'),
        const Row(children: [FoodArt(seed: 1, width: 96, height: 96), SizedBox(width: TSpace.sm), FoodArt(seed: 2, width: 96, height: 96), SizedBox(width: TSpace.sm), FoodArt(seed: 5, width: 96, height: 96)]),
        const _H('Kitchen card', 'Offer on the photo; the whole card is the button'),
        KitchenCard(kitchens.first),
        const _H('Dish row', 'ADD overlaps the photo'),
        MealCard(meal: kitchens.first.meals.first, qty: 0, onQty: (_) {}),
        const _H('Cart bar', 'Shows on every tab once the cart has a meal'),
        const CartBar(),
        const _H('Cards'),
        const TCard(child: Text('TCard · white, 16 radius, soft shadow')),
        const SizedBox(height: TSpace.md),
        EspressoCard(child: Text('EspressoCard · hero / status / promo', style: TText.titleMd.tint(Colors.white))),
        const SizedBox(height: TSpace.md),
        ExpandableCard(header: Text('ExpandableCard · tap me', style: TText.titleSm), body: Text('Body animates open with AnimatedSize and the chevron rotates.', style: TText.body.muted)),
        const _H('List tile'),
        const TCard(padding: EdgeInsets.zero, child: TListTile(icon: Icons.location_on_rounded, title: 'Manage Addresses', subtitle: '2 saved', onTap: _noop)),
        const _H('Timeline'),
        const TCard(
          child: TrackingTimeline(steps: [
            TimelineStep(title: 'Vendor Accepted', state: TStepState.done, time: '10:18 AM'),
            TimelineStep(title: 'Preparing', state: TStepState.done, time: '11:20 AM'),
            TimelineStep(title: 'Order Picked Up', state: TStepState.current, time: '12:18 PM', icon: Icons.two_wheeler_rounded, subtitle: 'Partner: Ramesh'),
            TimelineStep(title: 'Delivered', state: TStepState.pending, time: 'Est. 12:30 PM'),
          ]),
        ),
        const SizedBox(height: TSpace.md),
        const SegmentProgress(done: 6, total: 8),
        const _H('Bottom navigation'),
        TBottomNav(index: 0, onTap: (_) {}, items: const [
          TNavItem(Icons.home_outlined, Icons.home_rounded, 'Home'),
          TNavItem(Icons.receipt_long_outlined, Icons.receipt_long_rounded, 'Orders', badge: 1),
          TNavItem(Icons.bento_outlined, Icons.bento_rounded, 'Plans'),
          TNavItem(Icons.notifications_none_rounded, Icons.notifications_rounded, 'Alerts', badge: 2),
          TNavItem(Icons.person_outline_rounded, Icons.person_rounded, 'Profile'),
        ]),
        const SizedBox(height: TSpace.xl),
      ]);
}

void _noop() {}

class _Feedback extends StatelessWidget {
  const _Feedback();

  @override
  Widget build(BuildContext context) => _Page([
        const _H('Notices', 'For things that stay true; snackbars are for things that just happened'),
        for (final (t, m) in const [(Tone.neutral, 'Two Time plans apply.'), (Tone.success, 'Exact amount received'), (Tone.warning, '₹216 still to collect'), (Tone.error, 'Short by ₹16')]) ...[TNotice(m, tone: t), const SizedBox(height: TSpace.sm)],
        const _H('Progress'),
        const TProgressLine(.36),
        const SizedBox(height: TSpace.md),
        TProgressRing(.36, child: Text('5/14', style: TText.titleSm)),
        const _H('Snackbars'),
        Wrap(spacing: TSpace.sm, runSpacing: TSpace.sm, children: [
          TButton.tonal('Info', onPressed: () => showTSnack(context, 'Showing kitchens within 5 km')),
          TButton.tonal('Success', onPressed: () => showTSnack(context, 'Address saved', tone: SnackTone.success)),
          TButton.tonal('Error', onPressed: () => showTSnack(context, 'Order not placed', tone: SnackTone.error, action: 'Retry')),
        ]),
        const _H('Dialog & bottom sheet'),
        Wrap(spacing: TSpace.sm, runSpacing: TSpace.sm, children: [
          TButton.tonal('Confirm dialog', onPressed: () => showTConfirm(context, title: 'Log out of TIFBOX?', message: 'Your plans keep running.', confirm: 'Log Out', destructive: true, icon: Icons.logout_rounded)),
          TButton.tonal('Bottom sheet', onPressed: () => showTSheet(context, title: 'Filter & Sort', builder: (_) => const Padding(padding: EdgeInsets.only(bottom: TSpace.xl), child: Text('Sheet content')))),
        ]),
        const _H('Loading · skeleton'),
        const Shimmer(child: KitchenCardSkeleton()),
        const _H('Empty state'),
        const TCard(child: EmptyState(compact: true, icon: Icons.receipt_long_rounded, title: 'No active orders', message: 'Your live tiffins show here.', actionLabel: 'Order a tiffin')),
        const _H('Error states', 'Pass the caught error: the kind picks art and copy. Never show raw messages.'),
        TCard(child: ErrorState(compact: true, error: const ApiException('offline', kind: ApiFailure.offline), onRetry: () {})),
        const SizedBox(height: TSpace.md),
        TCard(child: ErrorState(compact: true, error: const ApiException('timeout', kind: ApiFailure.timeout), onRetry: () {})),
        const SizedBox(height: TSpace.md),
        TCard(child: ErrorState(compact: true, error: const ApiException('500'), onRetry: () {})),
        const _H('Search highlight'),
        HighlightText('Healthy Thali · Annapurna', query: 'thali', style: TText.titleMd),
        const SizedBox(height: TSpace.xl),
      ]);
}

class _Motion extends StatefulWidget {
  const _Motion();

  @override
  State<_Motion> createState() => _MotionState();
}

class _MotionState extends State<_Motion> {
  int _k = 0;
  int _n = 1;
  final _shake = ShakeController();

  @override
  Widget build(BuildContext context) => _Page([
        const _H('Tokens', 'state-change 120ms ease-out · surface-enter 240ms (0.2,0,0,1) · surface-exit 160ms (0.3,0,1,1)'),
        const _H('Success'),
        Center(child: SuccessCheck(key: ValueKey(_k))),
        TButton.tonal('Replay', onPressed: () => setState(() => _k++)),
        const _H('Error shake'),
        Shake(controller: _shake, child: const TTextField(label: 'Promo code', hint: 'INVALID')),
        const SizedBox(height: TSpace.sm),
        TButton.tonal('Shake', onPressed: _shake.shake),
        const _H('Live pulse'),
        const Row(children: [PulseDot(), SizedBox(width: TSpace.sm), Text('Lunch slot open now')]),
        const _H('Cart badge + price roll', 'CountBadge pops when the count goes up; RollingText slides the new amount in.'),
        Row(children: [
          TIconButton(Icons.shopping_bag_rounded, tooltip: 'Cart', badge: _n, onPressed: () {}),
          const SizedBox(width: TSpace.md),
          Expanded(child: TButton('Add', trailingText: rupees(135 * _n), onPressed: () => setState(() => _n++))),
        ]),
        const _H('Reduced motion', 'TMotion.reduced(context) / TMotion.of(context, d): loops stop, slides become fades, entrances jump to the end.'),
        const _H('Press'),
        TCard(onTap: () {}, child: const Text('Press and hold: card scales to 0.985')),
        const SizedBox(height: TSpace.xl),
      ]);
}
