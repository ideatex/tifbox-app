import '../../core/launch.dart';
import '../../core/ui.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../design_system/gallery.dart';
import '../../partner/partner_app.dart';
import 'auth_screens.dart';
import 'kitchen_detail_screen.dart';
import 'kitchen_screens.dart';
import 'onboarding_screens.dart';
import 'order_screens.dart';
import 'shell.dart';

/// Indian mobile number, with or without +91 and spaces.
String? phoneError(String? v) {
  var d = (v ?? '').replaceAll(RegExp(r'\D'), '');
  if (d.length == 12 && d.startsWith('91')) d = d.substring(2);
  return RegExp(r'^[6-9]\d{9}$').hasMatch(d) ? null : 'Enter a valid 10-digit mobile number';
}

Future<void> confirmLogout(BuildContext context) async {
  final ok = await showTConfirm(context, title: 'Log out of TIFBOX?', message: 'Your active plans keep running. Sign in again anytime to track them.', confirm: 'Log Out', icon: Icons.logout_rounded, destructive: true);
  if (!ok || !context.mounted) return;
  context.appRead.logout();
  context.resetTo(const WelcomeScreen());
}

// ============================================================ 34 My profile (tab)

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, this.controller});
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final activePlans = app.subscriptions.where((s) => s.status == SubStatus.active).length;
    final delivered = app.orders.where((o) => o.state == OrderState.completed).length;
    return Scaffold(
      appBar: TAppBar(title: 'My Profile', large: true, showBack: false, actions: [
        TIconButton(Icons.settings_rounded, tooltip: 'Settings', onPressed: () => context.push(const SettingsScreen())),
      ]),
      body: ListView(controller: controller, padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
        if (!app.loggedIn)
          TCard(
            child: Column(children: [
              const IconWell(Icons.person_rounded, size: 64, background: TColors.secondaryContainer),
              const SizedBox(height: TSpace.md),
              Text('Sign in to TIFBOX', style: TText.headlineSm),
              const SizedBox(height: TSpace.xs),
              Text('Track orders, manage plans and save addresses.', style: TText.body.muted, textAlign: TextAlign.center),
              const SizedBox(height: TSpace.lg),
              TButton('Login / Sign up', onPressed: () => ensureLoggedIn(context)),
            ]),
          )
        else
          TCard(
            child: Row(children: [
              Initials(app.userName, size: 64),
              const SizedBox(width: TSpace.lg),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(app.userName, style: TText.headlineSm),
                  const SizedBox(height: TSpace.xxs),
                  Text(app.phone, style: TText.bodySm.muted),
                  Text(app.email, style: TText.bodySm.muted, overflow: TextOverflow.ellipsis),
                ]),
              ),
              TIconButton(Icons.edit_rounded, edge: TButtonEdge.end, tooltip: 'Edit profile', color: TColors.primary, onPressed: () => _editProfile(context)),
            ]),
          ),
        const SizedBox(height: TSpace.md),
        // Dark summary card (reference "wallet" card): three tappable stats.
        EspressoCard(
          padding: const EdgeInsets.symmetric(vertical: TSpace.md, horizontal: TSpace.xs),
          child: IntrinsicHeight(
            child: Row(children: [
              for (final (i, (v, l, go)) in [
                ('$activePlans', 'Active plans', () => CustomerShell.switchTab(context, 2)),
                ('$delivered', 'Delivered', () => context.push(const OrderHistoryScreen())),
                ('${app.favorites.length}', 'Saved kitchens', () => context.push(const KitchenListingScreen(favoritesOnly: true))),
              ].indexed) ...[
                if (i > 0) VerticalDivider(width: 1, color: TColors.onDarkFaint),
                Expanded(
                  child: Pressable(
                    onTap: go,
                    semanticLabel: '$v $l',
                    child: ExcludeSemantics(
                      child: Column(children: [
                        Text(v, style: TText.headline.tint(Colors.white)),
                        const SizedBox(height: TSpace.xxs),
                        Text(l, style: TText.bodySm.tint(TColors.inversePrimary)),
                      ]),
                    ),
                  ),
                ),
              ],
            ]),
          ),
        ),
        const SizedBox(height: TSpace.lg),
        TCard(
          padding: const EdgeInsets.symmetric(vertical: TSpace.xs),
          child: Column(children: [
            TListTile(icon: Icons.location_on_rounded, title: 'Manage Addresses', value: '${app.addresses.length} saved', onTap: () => context.push(const ManageAddressesScreen())),
            TListTile(icon: Icons.bento_rounded, title: 'My Subscriptions', value: '$activePlans active', onTap: () => CustomerShell.switchTab(context, 2)),
            TListTile(icon: Icons.history_rounded, title: 'Order History', onTap: () => context.push(const OrderHistoryScreen())),
            TListTile(icon: Icons.favorite_rounded, title: 'Saved Kitchens', value: '${app.favorites.length}', onTap: () => context.push(const KitchenListingScreen(favoritesOnly: true))),
            TListTile(icon: Icons.star_rounded, title: 'My Reviews', onTap: () => context.push(const MyReviewsScreen())),
          ]),
        ),
        const SizedBox(height: TSpace.md),
        TCard(
          padding: const EdgeInsets.symmetric(vertical: TSpace.xs),
          child: Column(children: [
            TListTile(icon: Icons.support_agent_rounded, title: 'Help & Support', subtitle: 'WhatsApp replies in 2 mins', onTap: () => context.push(const HelpSupportScreen())),
            TListTile(icon: Icons.tune_rounded, title: 'Settings & Preferences', onTap: () => context.push(const SettingsScreen())),
          ]),
        ),
        const SizedBox(height: TSpace.lg),
        if (app.loggedIn) TButton('Log Out', variant: TButtonVariant.danger, icon: Icons.logout_rounded, onPressed: () => confirmLogout(context)),
        const SizedBox(height: TSpace.md),
        Center(child: Text('TIFBOX v2.4.0 · Made with love in Bengaluru', style: TText.bodySm.muted)),
      ]),
    );
  }

  void _editProfile(BuildContext context) {
    final app = context.appRead;
    final name = TextEditingController(text: app.userName);
    final email = TextEditingController(text: app.email);
    showTSheet(context, title: 'Edit Profile', builder: (ctx) => Column(mainAxisSize: MainAxisSize.min, children: [
          TTextField(label: 'Full Name', controller: name, icon: Icons.badge_rounded),
          const SizedBox(height: TSpace.lg),
          TTextField(label: 'Email Address', controller: email, icon: Icons.mail_rounded, keyboardType: TextInputType.emailAddress),
          const SizedBox(height: TSpace.lg),
          TTextField(label: 'Mobile Number', initialValue: app.phone, icon: Icons.phone_android_rounded, readOnly: true, suffix: const Icon(Icons.lock_rounded, size: TIcon.md)),
          const SizedBox(height: TSpace.xl),
          TButton('Save Changes', onPressed: () {
            app.update(() {
              app.userName = name.text.trim().isEmpty ? app.userName : name.text.trim();
              app.email = email.text.trim();
            });
            Navigator.pop(ctx);
            showTSnack(context, 'Profile updated', tone: SnackTone.success);
          }),
        ]));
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
        key: ValueKey('addr-${app.scenario}-${app.addresses.length}'),
        load: () => context.api.addresses(),
        isEmpty: (l) => l.isEmpty,
        empty: EmptyState(icon: Icons.add_location_alt_rounded, title: 'No saved addresses', message: 'Save Home, Office or Hostel to check out faster.', actionLabel: 'Add address', onAction: () => showAddressForm(context)),
        builder: (context, _, _) => ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), physics: const AlwaysScrollableScrollPhysics(), children: [
          for (final a in app.addresses)
            Padding(
              padding: const EdgeInsets.only(bottom: TSpace.md),
              child: TCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    IconWell(a.icon),
                    const SizedBox(width: TSpace.md),
                    Text(a.label, style: TText.titleMd),
                    const SizedBox(width: TSpace.sm),
                    if (a.isDefault) const TBadge.status('Default', tone: Tone.neutral),
                    const Spacer(),
                    if (!a.isDefault)
                      TButton.text('Set Default', edge: TButtonEdge.end, onPressed: () => app.saveAddress(Address(id: a.id, label: a.label, line: a.line, phone: a.phone, isDefault: true))),
                  ]),
                  const SizedBox(height: TSpace.sm),
                  Text(a.line, style: TText.body.muted),
                  Text('Phone: ${a.phone}', style: TText.bodySm.muted),
                  const Divider(height: TSpace.xl),
                  Row(children: [
                    TButton.text('Edit', edge: TButtonEdge.start, icon: Icons.edit_rounded, onPressed: () => showAddressForm(context, existing: a)),
                    const SizedBox(width: TSpace.lg),
                    TButton(
                      'Delete',
                      variant: TButtonVariant.text,
                      size: TButtonSize.sm,
                      expand: false,
                      icon: Icons.delete_outline_rounded,
                      onPressed: () async {
                        final ok = await showTConfirm(context, title: 'Delete ${a.label} address?', message: a.line, confirm: 'Delete', icon: Icons.delete_rounded, destructive: true);
                        if (ok) app.deleteAddress(a.id);
                      },
                    ),
                  ]),
                ]),
              ),
            ),
        ]),
      ),
      bottomNavigationBar: StickyBar(child: TButton('Add new address', icon: Icons.add_rounded, onPressed: () => showAddressForm(context))),
    );
  }
}

/// Add / edit address bottom sheet (used by Manage Addresses and checkout).
Future<void> showAddressForm(BuildContext context, {Address? existing}) =>
    showTSheet(context, title: existing == null ? 'Add Address' : 'Edit Address', builder: (_) => _AddressForm(existing: existing));

class _AddressForm extends StatefulWidget {
  const _AddressForm({this.existing});
  final Address? existing;

  @override
  State<_AddressForm> createState() => _AddressFormState();
}

class _AddressFormState extends State<_AddressForm> {
  final _form = GlobalKey<FormState>();
  late String _label = widget.existing?.label ?? 'Home';
  late final _line = TextEditingController(text: widget.existing?.line);
  late final _phone = TextEditingController(text: widget.existing?.phone ?? context.appRead.phone);
  late bool _default = widget.existing?.isDefault ?? context.appRead.addresses.isEmpty;

  @override
  void dispose() {
    _line.dispose();
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Form(
        key: _form,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          TButton.secondary('Pick on map', icon: Icons.map_rounded, size: TButtonSize.md, onPressed: () async {
            await context.push(const SelectLocationScreen(returnOnConfirm: true));
            if (!context.mounted) return;
            final a = context.appRead.deliveryAddress;
            if (a != null) setState(() => _line.text = a.line);
          }),
          const SizedBox(height: TSpace.lg),
          Text('Save as', style: TText.label),
          const SizedBox(height: TSpace.sm),
          Wrap(spacing: TSpace.sm, children: [for (final l in const ['Home', 'Office', 'Hostel', 'Other']) TChip(l, selected: _label == l, onTap: () => setState(() => _label = l))]),
          const SizedBox(height: TSpace.lg),
          TTextField(label: 'Full Address', hint: 'Flat, building, street, area, pincode', controller: _line, maxLines: 2, icon: Icons.home_work_rounded,
              validator: (v) => (v == null || v.trim().length < 10) ? 'Enter the full address with pincode' : null),
          const SizedBox(height: TSpace.lg),
          TTextField(label: 'Phone for delivery', controller: _phone, keyboardType: TextInputType.phone, icon: Icons.phone_rounded, validator: phoneError),
          TSwitchTile(inset: false, value: _default, onChanged: (v) => setState(() => _default = v), title: 'Set as default'),
          const SizedBox(height: TSpace.sm),
          TButton('Save Address', onPressed: () {
            if (!_form.currentState!.validate()) return;
            final a = Address(id: widget.existing?.id ?? 'a${DateTime.now().millisecondsSinceEpoch}', label: _label, line: _line.text.trim(), phone: _phone.text.trim(), isDefault: _default);
            final app = context.appRead;
            app.saveAddress(a);
            if (app.deliveryAddress == null || widget.existing == null) app.update(() => app.deliveryAddress = a);
            Navigator.pop(context);
            showTSnack(context, 'Address saved', tone: SnackTone.success);
          }),
        ]),
      );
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
        load: () => context.api.myReviews(),
        isEmpty: (l) => l.isEmpty,
        empty: EmptyState(icon: Icons.rate_review_rounded, title: 'No reviews yet', message: 'Rate a delivered meal to help home cooks and other customers.', actionLabel: 'Rate past orders', onAction: () => context.replace(const OrderHistoryScreen())),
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
    ('How do I pause my tiffin subscription?', 'Go to Plans → Subscription Details → Hold or Resume Plan. Any skipped meals extend your plan validity automatically.'),
    ('When is the empty tiffin box collected?', 'Our delivery partner collects your previous tiffin box during your next meal delivery, or at the end of your plan.'),
    ('What payment methods are accepted?', 'TIFBOX currently supports Cash on Delivery (COD) for all single orders and tiffin plans.'),
    ('Can I order Lunch and Dinner together?', 'Yes. Select multiple slots on the menu screen; each slot is cooked and delivered separately and tracked on its own timeline.'),
    ('How are kitchens verified?', 'Every kitchen is FSSAI registered, visited by our team for a hygiene check, and re-rated monthly from customer reviews.'),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const TAppBar(title: 'Help & Support'),
        body: ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
          IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: TCard(
                onTap: () => openWhatsApp(context, '+919876500000', text: 'Hi TIFBOX, I need help.'),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const IconWell(Icons.chat_rounded, color: TColors.success, background: TColors.successContainer),
                  const SizedBox(height: TSpace.md),
                  Text('WhatsApp Support', style: TText.titleSm),
                  Text('Replies in 2 mins', style: TText.bodySm.muted),
                ]),
              ),
            ),
            const SizedBox(width: TSpace.md),
            Expanded(
              child: TCard(
                onTap: () => callNumber(context, '+918000000000'),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const IconWell(Icons.call_rounded),
                  const SizedBox(height: TSpace.md),
                  Text('Call Helpline', style: TText.titleSm),
                  Text('7 AM – 10 PM', style: TText.bodySm.muted),
                ]),
              ),
            ),
          ])),
          const SizedBox(height: TSpace.xl),
          Text('Frequently Asked Questions', style: TText.sectionTitle),
          const SizedBox(height: TSpace.md),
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

// ============================================================ 38 Settings

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    Widget toggle(String title, String sub, bool v, void Function(bool) set) => TSwitchTile(value: v, onChanged: (x) => app.update(() => set(x)), title: title, subtitle: sub);
    return Scaffold(
      appBar: const TAppBar(title: 'Settings'),
      body: ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
        Text('NOTIFICATIONS', style: TText.overline.muted),
        const SizedBox(height: TSpace.sm),
        TCard(
          padding: const EdgeInsets.symmetric(vertical: TSpace.xs),
          child: Column(children: [
            toggle('Order Status Alerts', 'Push & SMS updates for every slot', app.orderAlerts, (x) => app.orderAlerts = x),
            toggle('Tiffin Return Reminders', 'Remind 30 mins before pickup', app.tiffinReminders, (x) => app.tiffinReminders = x),
            toggle('Promotional Offers', 'Weekly plan discounts & festival thalis', app.promoAlerts, (x) => app.promoAlerts = x),
          ]),
        ),
        const SizedBox(height: TSpace.lg),
        Text('ACCOUNT', style: TText.overline.muted),
        const SizedBox(height: TSpace.sm),
        TCard(
          padding: const EdgeInsets.symmetric(vertical: TSpace.xs),
          child: Column(children: [
            TListTile(icon: Icons.lock_rounded, title: 'Change Password', onTap: () => context.push(const ResetPasswordScreen())),
            TListTile(icon: Icons.translate_rounded, title: 'Language', subtitle: 'English', onTap: () => showTSnack(context, 'Hindi and Kannada are coming soon')),
            TListTile(icon: Icons.description_rounded, title: 'Terms & Privacy Policy', onTap: () {}),
            const TListTile(icon: Icons.info_rounded, title: 'App Version', trailing: Text('v2.4.0')),
          ]),
        ),
        const SizedBox(height: TSpace.lg),
        Text('DESIGN & QA (remove in release builds)', style: TText.overline.muted),
        const SizedBox(height: TSpace.sm),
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
            TListTile(icon: Icons.palette_rounded, title: 'Design System', subtitle: 'Tokens, components & motion', onTap: () => context.push(const DesignSystemGallery())),
            TListTile(icon: Icons.two_wheeler_rounded, title: 'Delivery Partner App', subtitle: 'Open the partner experience', onTap: () => context.push(const PartnerRoot())),
          ]),
        ),
        const SizedBox(height: TSpace.xl),
        if (app.loggedIn) TButton('Log Out of TIFBOX', variant: TButtonVariant.danger, icon: Icons.logout_rounded, onPressed: () => confirmLogout(context)),
      ]),
    );
  }
}
