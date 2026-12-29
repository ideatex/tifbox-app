import 'package:flutter/services.dart';

import '../../core/launch.dart';
import '../../core/ui.dart';
import '../../core/validate.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../design_system/gallery.dart';
import '../../partner/partner_app.dart';
import '../widgets/location_picker.dart';
import 'auth_screens.dart';
import 'kitchen_detail_screen.dart';
import 'kitchen_screens.dart';
import 'order_screens.dart';
import 'shell.dart';

Future<void> confirmLogout(BuildContext context) async {
  final ok = await showTConfirm(context, title: 'Log out of TIFBOX?', message: 'Your active plans keep running. Sign in again anytime to track them.', confirm: 'Log Out', icon: TIcons.logOut, destructive: true);
  if (!ok || !context.mounted) return;
  await context.appRead.logout();
  if (context.mounted) context.resetTo(const LoginScreen());
}

// ============================================================ 34 My profile (tab)

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, this.controller});
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) => AppSelect(
        select: (a) => (a.userName, a.phone, a.email, a.loggedIn, a.walletBalance, a.addresses.length, AppState.stamp(a.orders), AppState.stamp(a.subscriptions)),
        builder: (context, app, _) => _page(context, app),
      );

  Widget _page(BuildContext context, AppState app) {
    final activePlans = app.subscriptions.where((s) => s.status == SubStatus.active).length;
    final delivered = app.orders.where((o) => o.state == OrderState.completed).length;
    return Scaffold(
      appBar: TAppBar(title: 'My Profile', large: true, showBack: false, actions: [
        TIconButton(TIcons.settings, tooltip: 'Settings', onPressed: () => context.push(const SettingsScreen())),
      ]),
      body: ListView(controller: controller, padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
        HeroCard(
          padding: const EdgeInsets.all(TSpace.page),
          child: Column(children: [
            Row(children: [
              Container(
                padding: const EdgeInsets.all(TSpace.xxs + 1),
                decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                child: Initials(app.userName, size: 64),
              ),
              const SizedBox(width: TSpace.lg),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(app.userName, style: TText.headline.tint(Colors.white)),
                  const SizedBox(height: TSpace.xxs),
                  if (app.phone.isNotEmpty) Text(app.phone, style: TText.bodySm.tint(Colors.white)),
                  if (app.email.isNotEmpty) Text(app.email, style: TText.bodySm.tint(Colors.white), overflow: TextOverflow.ellipsis),
                ]),
              ),
              TIconButton(TIcons.edit, edge: TButtonEdge.end, tooltip: 'Edit profile', color: TColors.primary, onPressed: () => _editProfile(context)),
            ]),
            const SizedBox(height: TSpace.page),
            IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final (i, (v, l, go)) in [
                  ('$activePlans', 'Active plans', () => CustomerShell.switchTab(context, 2)),
                  ('$delivered', 'Delivered', () => context.push(const OrderHistoryScreen())),
                  (null, 'Saved kitchens', () => context.push(const KitchenListingScreen(favoritesOnly: true))),
                ].indexed) ...[
                  if (i > 0) const SizedBox(width: TSpace.sm),
                  Expanded(
                    // Only the number of saved kitchens listens to the hearts.
                    child: AppSelect(
                      select: (a) => v ?? '${a.favorites.length}',
                      builder: (context, _, v) => Pressable(
                      onTap: go,
                      semanticLabel: '$v $l',
                      child: ExcludeSemantics(
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: TSpace.md, horizontal: TSpace.xs),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(TRadius.md)),
                          child: Column(children: [
                            Text(v, style: TText.headlineLg.brand),
                            Text(l, style: TText.caption.muted, textAlign: TextAlign.center),
                          ]),
                        ),
                      ),
                      ),
                    ),
                  ),
                ],
              ]),
            ),
          ]),
        ),
        const SizedBox(height: TSpace.sm),
        const SectionHeader.flush('Your tiffins'),
        TCard(
          padding: const EdgeInsets.symmetric(vertical: TSpace.xs),
          child: Column(children: [
            TListTile(icon: TIcons.mapPin, title: 'Manage Addresses', value: '${app.addresses.length} saved', onTap: () => context.push(const ManageAddressesScreen())),
            TListTile(icon: TIcons.tiffin, title: 'My Subscriptions', value: '$activePlans active', onTap: () => CustomerShell.switchTab(context, 2)),
            TListTile(icon: TIcons.history, title: 'Order History', onTap: () => context.push(const OrderHistoryScreen())),
            AppSelect(select: (a) => a.favorites.length, builder: (context, _, n) => TListTile(icon: TIcons.heartFill, title: 'Saved Kitchens', value: '$n', onTap: () => context.push(const KitchenListingScreen(favoritesOnly: true)))),
            if (app.walletBalance > 0) TListTile(icon: TIcons.wallet, title: 'Wallet credit', value: rupees(app.walletBalance)),
            TListTile(icon: TIcons.star, title: 'My Reviews', onTap: () => context.push(const MyReviewsScreen())),
          ]),
        ),
        const SizedBox(height: TSpace.sm),
        const SectionHeader.flush('Help and settings'),
        TCard(
          padding: const EdgeInsets.symmetric(vertical: TSpace.xs),
          child: Column(children: [
            TListTile(icon: TIcons.support, title: 'Help & Support', subtitle: 'WhatsApp, call or write to us', onTap: () => context.push(const HelpSupportScreen())),
            TListTile(icon: TIcons.sliders, title: 'Settings & Preferences', onTap: () => context.push(const SettingsScreen())),
          ]),
        ),
        const SizedBox(height: TSpace.lg),
        if (app.loggedIn) TButton('Log Out', variant: TButtonVariant.danger, icon: TIcons.logOut, onPressed: () => confirmLogout(context)),
        const SizedBox(height: TSpace.md),
        Center(child: Text('TIFBOX v$appVersion', style: TText.bodySm.muted)),
      ]),
    );
  }

  void _editProfile(BuildContext context) => showTSheet(context, title: 'Edit Profile', builder: (_) => _ProfileForm(onSaved: () => showTSnack(context, 'Profile updated', tone: SnackTone.success)));
}

class _ProfileForm extends StatefulWidget {
  const _ProfileForm({required this.onSaved});
  final VoidCallback onSaved;

  @override
  State<_ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends State<_ProfileForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: context.appRead.userName);
  late final _email = TextEditingController(text: context.appRead.email);

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Form(
        key: _form,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TTextField(
            label: 'Full name',
            hint: 'First and last name',
            controller: _name,
            icon: TIcons.idCard,
            keyboardType: TextInputType.name,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            inputFormatters: [LengthLimitingTextInputFormatter(60)],
            validator: Check.name,
          ),
          const SizedBox(height: TSpace.lg),
          TTextField(
            label: 'Email (optional)',
            hint: 'name@example.com',
            controller: _email,
            icon: TIcons.mail,
            keyboardType: TextInputType.emailAddress,
            inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'\s')), LengthLimitingTextInputFormatter(120)],
            validator: Check.email,
          ),
          const SizedBox(height: TSpace.lg),
          TTextField(label: 'Mobile number', initialValue: context.appRead.phone, icon: TIcons.mobile, readOnly: true, helper: 'You sign in with this number.', suffix: const Icon(TIcons.lock, size: TIcon.md)),
          const SizedBox(height: TSpace.xl),
          _AsyncButton('Save changes', () async {
            if (!_form.currentState!.validate()) return;
            await context.appRead.saveProfile(name: tidy(_name.text), email: _email.text.trim());
            if (!context.mounted) return;
            Navigator.pop(context);
            widget.onSaved();
          }),
        ]),
      );
}

/// A button that shows progress while [run] works and reports a failure.
class _AsyncButton extends StatefulWidget {
  const _AsyncButton(this.label, this.run);
  final String label;
  final Future<void> Function() run;

  @override
  State<_AsyncButton> createState() => _AsyncButtonState();
}

class _AsyncButtonState extends State<_AsyncButton> {
  bool _busy = false;
  String? _error;

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        if (_error != null) ...[TNotice(_error!, tone: Tone.error, icon: TIcons.alert), const SizedBox(height: TSpace.md)],
        TButton(widget.label, loading: _busy, onPressed: () async {
          setState(() {
            _busy = true;
            _error = null;
          });
          try {
            await widget.run();
          } catch (e) {
            if (mounted) setState(() => _error = '$e');
          } finally {
            if (mounted) setState(() => _busy = false);
          }
        }),
      ]);
}

/// Runs an address change and reports a failure in words.
Future<void> _try(BuildContext context, Future<void> Function() run) async {
  try {
    await run();
  } catch (e) {
    if (context.mounted) showTSnack(context, '$e', tone: SnackTone.error);
  }
}

// ============================================================ 35 Manage addresses

class ManageAddressesScreen extends StatelessWidget {
  const ManageAddressesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    return Scaffold(
      appBar: const TAppBar(title: 'Manage Addresses'),
      body: AsyncView<List<Address>>(
        key: ValueKey('addr-${app.scenario}'),
        load: app.loadAddresses,
        cached: () => app.knownAddresses,
        onRefresh: app.forget,
        isEmpty: (_) => app.addresses.isEmpty,
        empty: EmptyState(icon: TIcons.mapPinPlus, title: 'No saved addresses', message: 'Save Home, Office or Hostel to check out faster.', actionLabel: 'Add address', onAction: () => showAddressForm(context)),
        builder: (context, _, _) => ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), physics: const AlwaysScrollableScrollPhysics(), children: [
          for (final a in app.addresses)
            Padding(
              padding: const EdgeInsets.only(bottom: TSpace.md),
              child: TCard(
                padding: EdgeInsets.zero,
                clip: true,
                child: Column(children: [
                  if (a.hasPin) SizedBox(height: 116, child: AbsorbPointer(child: TMap(key: ValueKey('${a.lat},${a.lng}'), label: 'Map of ${a.label}', pins: [TMapPin(a.lat!, a.lng!, a.icon, a.label)]))),
                  Padding(padding: const EdgeInsets.fromLTRB(TSpace.lg, TSpace.lg, TSpace.lg, TSpace.sm), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    IconWell(a.icon),
                    const SizedBox(width: TSpace.md),
                    Text(a.label, style: TText.titleMd),
                    const SizedBox(width: TSpace.sm),
                    if (a.isDefault) const TBadge.status('Default', tone: Tone.neutral),
                    const Spacer(),
                    if (!a.isDefault)
                      TButton.text('Set Default', edge: TButtonEdge.end, onPressed: () => _try(context, () => app.saveAddress(a.copyWith(isDefault: true)))),
                  ]),
                  const SizedBox(height: TSpace.sm),
                  Text(a.full, style: TText.body.muted),
                  if (a.phone.isNotEmpty) Text('Phone: ${a.phone}', style: TText.bodySm.muted),
                  const Divider(height: TSpace.xl),
                  Row(children: [
                    TButton.text('Edit', edge: TButtonEdge.start, icon: TIcons.edit, onPressed: () => showAddressForm(context, existing: a)),
                    const SizedBox(width: TSpace.lg),
                    TButton(
                      'Delete',
                      variant: TButtonVariant.text,
                      size: TButtonSize.sm,
                      expand: false,
                      icon: TIcons.trash,
                      onPressed: () async {
                        final ok = await showTConfirm(context, title: 'Delete ${a.label} address?', message: a.full, confirm: 'Delete', icon: TIcons.trash, destructive: true);
                        if (ok && context.mounted) await _try(context, () => app.deleteAddress(a.id));
                      },
                    ),
                  ]),
                  ])),
                ]),
              ),
            ),
        ]),
      ),
      bottomNavigationBar: StickyBar(child: TButton('Add new address', icon: TIcons.plus, onPressed: () => showAddressForm(context))),
    );
  }
}

// ============================================================ 36 My reviews

class MyReviewsScreen extends StatelessWidget {
  const MyReviewsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    return Scaffold(
      appBar: const TAppBar(title: 'My Reviews'),
      body: AsyncView<List<Review>>(
        key: ValueKey('myrev-${app.scenario}-${app.myReviews.length}'),
        load: app.loadMyReviews,
        cached: () => app.knownMyReviews,
        onRefresh: app.forget,
        isEmpty: (l) => l.isEmpty,
        empty: EmptyState(icon: TIcons.review, title: 'No reviews yet', message: 'Rate a delivered meal to help home cooks and other customers.', actionLabel: 'Rate past orders', onAction: () => context.replace(const OrderHistoryScreen())),
        builder: (context, list, _) => ListView.separated(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl),
          itemCount: list.length,
          separatorBuilder: (_, _) => const SizedBox(height: TSpace.md),
          itemBuilder: (_, i) => ReviewCard(list[i], showKitchen: true),
        ),
      ),
    );
  }
}

// ============================================================ 37 Help & support

class HelpSupportScreen extends StatelessWidget {
  const HelpSupportScreen({super.key});

  static const _faqs = [
    ('How do I pause my tiffin subscription?', 'Go to Plans → Subscription Details → Hold or Resume Plan. Held meals are not delivered, and your plan keeps its end date.'),
    ('When is the empty tiffin box collected?', 'Our delivery partner collects your previous tiffin box during your next meal delivery, or at the end of your plan.'),
    ('What payment methods are accepted?', 'Cash on Delivery: you pay the delivery partner in cash. Many kitchens also take UPI: you pay the kitchen with your UPI app, send the 12-digit number and a screenshot, and the kitchen confirms it.'),
    ('Can I order Lunch and Dinner together?', 'Yes. Choose a Weekly or Monthly Two Time plan to get both every day. Each meal is delivered and tracked on its own.'),
    ('How are kitchens verified?', 'Kitchens with the green tick have been checked by the TIFBOX team.'),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const TAppBar(title: 'Help & Support'),
        body: ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
          const PhotoCard(
            height: 148,
            image: ImageRef.asset('assets/food/curries.jpg'),
            title: 'How can we help?',
            text: 'Talk to the TIFBOX team about an order, a plan or a kitchen.',
          ),
          const SizedBox(height: TSpace.md),
          IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: TCard(
                onTap: () => openWhatsApp(context, supportWhatsApp, text: 'Hi TIFBOX, I need help.'),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const IconWell(TIcons.chat, color: TColors.success, background: TColors.successContainer),
                  const SizedBox(height: TSpace.md),
                  Text('WhatsApp Support', style: TText.titleSm),
                  Text('Chat with our team', style: TText.bodySm.muted),
                ]),
              ),
            ),
            const SizedBox(width: TSpace.md),
            Expanded(
              child: TCard(
                onTap: () => callNumber(context, supportPhone),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const IconWell(TIcons.phone),
                  const SizedBox(height: TSpace.md),
                  Text('Call us', style: TText.titleSm),
                  Text('Talk to our team', style: TText.bodySm.muted),
                ]),
              ),
            ),
          ])),
          const SizedBox(height: TSpace.md),
          TCard(
            padding: const EdgeInsets.symmetric(vertical: TSpace.xs),
            child: Column(children: [
              TListTile(icon: TIcons.edit, title: 'Write to us', subtitle: 'Send a message to the TIFBOX team', onTap: () => showContactSheet(context)),
              TListTile(icon: TIcons.mail, title: 'Email', subtitle: supportEmail, onTap: () => sendEmail(context, supportEmail)),
            ]),
          ),
          const SizedBox(height: TSpace.md),
          const SectionHeader.flush('Frequently Asked Questions'),
          for (final (q, a) in _faqs)
            Padding(
              padding: const EdgeInsets.only(bottom: TSpace.sm),
              child: ExpandableCard(
                header: Text(q, style: TText.titleSm),
                body: Text(a, style: TText.body.muted),
              ),
            ),
        ]),
      );
}

/// Sends a message that the admin panel lists under Support.
Future<void> showContactSheet(BuildContext context) => showTSheet<void>(context, title: 'Write to us', scrollable: true, builder: (_) => const _ContactForm());

class _ContactForm extends StatefulWidget {
  const _ContactForm();

  @override
  State<_ContactForm> createState() => _ContactFormState();
}

class _ContactFormState extends State<_ContactForm> {
  static const _topics = {'order': 'An order', 'plan': 'My plan', 'delivery': 'Delivery', 'payment': 'Payment', 'refund': 'Refund', 'kitchen': 'A kitchen', 'general': 'Something else'};
  final _form = GlobalKey<FormState>();
  final _text = TextEditingController();
  String _topic = 'order';
  String? _ref;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_ref case final ref?) {
      return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TNotice('Your reference is $ref. Our team will reply on your registered number or email.', title: 'Message sent', tone: Tone.success, icon: TIcons.checkCircle),
        const SizedBox(height: TSpace.lg),
        TButton('Done', onPressed: () => Navigator.pop(context)),
      ]);
    }
    return Form(
      key: _form,
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('What is it about?', style: TText.titleSm),
        const SizedBox(height: TSpace.sm),
        Wrap(spacing: TSpace.sm, runSpacing: TSpace.sm, children: [
          for (final e in _topics.entries) TChip(e.value, selected: _topic == e.key, onTap: () => setState(() => _topic = e.key)),
        ]),
        const SizedBox(height: TSpace.lg),
        TTextField(
          label: 'Your message',
          hint: 'Tell us what happened',
          controller: _text,
          maxLines: 4,
          maxLength: 1000,
          validator: Check.message,
        ),
        const SizedBox(height: TSpace.lg),
        _AsyncButton('Send message', () async {
          if (!_form.currentState!.validate()) return;
          final ref = await context.api.contactSupport(topic: _topic, message: _text.text.trim());
          if (mounted) setState(() => _ref = ref);
        }),
      ]),
    );
  }
}

/// Accounts are closed by the team, because plans and cash may still be open.
Future<void> _askToDelete(BuildContext context) async {
  final ok = await showTConfirm(context,
      title: 'Delete your account?', message: 'We send your request to the TIFBOX team. They will contact you to settle any running plan, then delete your account.', confirm: 'Send request', icon: TIcons.trash, destructive: true);
  if (!ok || !context.mounted) return;
  await _try(context, () async {
    final ref = await context.api.contactSupport(topic: 'delete_account', message: 'Please delete my TIFBOX account.');
    if (context.mounted) showTSnack(context, 'Request sent. Reference $ref', tone: SnackTone.success);
  });
}

// ============================================================ 38 Settings

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    return Scaffold(
      appBar: const TAppBar(title: 'Settings'),
      body: ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
        const SectionHeader.flush('Notifications'),
        TCard(
          padding: const EdgeInsets.symmetric(vertical: TSpace.xs),
          child: TSwitchTile(value: app.offerAlerts, onChanged: app.setOfferAlerts, title: 'Offers in Alerts', subtitle: 'Order, plan and payment updates always show'),
        ),
        const SizedBox(height: TSpace.lg),
        const SectionHeader.flush('Account'),
        TCard(
          padding: const EdgeInsets.symmetric(vertical: TSpace.xs),
          child: Column(children: [
            TListTile(icon: TIcons.language, title: 'Language', subtitle: 'English', onTap: () => showTSnack(context, 'Hindi is not available yet')),
            TListTile(icon: TIcons.document, title: 'Terms of Service', onTap: () => openSite(context, '/terms')),
            TListTile(icon: TIcons.shieldCheck, title: 'Privacy Policy', onTap: () => openSite(context, '/privacy')),
            TListTile(icon: TIcons.receipt, title: 'Cancellation & Refunds', onTap: () => openSite(context, '/refund-policy')),
            if (app.loggedIn) TListTile(icon: TIcons.trash, title: 'Delete my account', onTap: () => _askToDelete(context)),
            const TListTile(icon: TIcons.info, title: 'App Version', trailing: Text('v$appVersion')),
          ]),
        ),
        const SizedBox(height: TSpace.lg),
        if (!context.api.isLive) ...[
        const SectionHeader.flush('Design & QA (demo builds only)'),
        TCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Preview screen states', style: TText.titleSm),
            Text('Every data screen switches between these states.', style: TText.bodySm.muted),
            const SizedBox(height: TSpace.md),
            Wrap(spacing: TSpace.sm, runSpacing: TSpace.sm, children: [
              for (final s in DemoScenario.values)
                TChip(switch (s) { DemoScenario.normal => 'Normal', DemoScenario.slow => 'Slow loading', DemoScenario.empty => 'Empty', DemoScenario.error => 'Error' },
                    selected: app.scenario == s, onTap: () => app.setScenario(s)),
            ]),
          ]),
        ),
        const SizedBox(height: TSpace.sm),
        TCard(
          padding: const EdgeInsets.symmetric(vertical: TSpace.xs),
          child: Column(children: [
            TListTile(icon: TIcons.palette, title: 'Design System', subtitle: 'Tokens, components & motion', onTap: () => context.push(const DesignSystemGallery())),
            TListTile(icon: TIcons.bike, title: 'Delivery Partner App', subtitle: 'Open the partner experience', onTap: () => context.push(const PartnerRoot())),
          ]),
        ),
        const SizedBox(height: TSpace.xl),
        ],
        if (app.loggedIn) TButton('Log Out of TIFBOX', variant: TButtonVariant.danger, icon: TIcons.logOut, onPressed: () => confirmLogout(context)),
      ]),
    );
  }
}
