// Customers and riders of the kitchen: lists, details and the two forms.
import 'package:flutter/services.dart';

import '../core/launch.dart';
import '../core/ui.dart';
import '../core/validate.dart';
import '../data/journey.dart';
import '../staff/staff_ui.dart';
import 'kitchen_holds.dart';
import 'kitchen_state.dart';

const _pad = EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl);

/// "3 of 7 meals left, until Jan 5".
String planLine(CustomerPlan p) => p.running ? '${p.left} of ${p.total} meals left, until ${monthDay(p.ends)}' : 'Ended ${monthDay(p.ends)}';

// ============================================================ Customers

class KitchenCustomersScreen extends StatefulWidget {
  const KitchenCustomersScreen({super.key});

  @override
  State<KitchenCustomersScreen> createState() => _KitchenCustomersScreenState();
}

class _KitchenCustomersScreenState extends State<KitchenCustomersScreen> {
  final _list = GlobalKey<AsyncViewState<List<KitchenCustomer>>>();
  final _find = TextEditingController();
  int _show = 0;

  @override
  void dispose() {
    _find.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    if (await context.push<bool>(const CustomerFormScreen()) == true && mounted) await _list.currentState?.reload();
  }

  bool _match(KitchenCustomer c) {
    final q = _find.text.trim().toLowerCase(), d = q.replaceAll(RegExp(r'\D'), '');
    if (_show == 1 && c.running.isEmpty || _show == 2 && c.running.isNotEmpty) return false;
    return q.isEmpty || c.name.toLowerCase().contains(q) || d.isNotEmpty && (c.phone ?? '').replaceAll(RegExp(r'\D'), '').contains(d);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const TAppBar(title: 'Customers'),
        body: AsyncView<List<KitchenCustomer>>(
          key: _list,
          load: context.kitchenRead.api.customers,
          skeleton: const ListSkeleton(rows: 6, height: 84),
          isEmpty: (l) => l.isEmpty,
          empty: const EmptyState(icon: TIcons.user, title: 'No customers yet', message: 'People who order from you appear here. You can also add someone yourself.'),
          builder: (context, all, refresh) {
            final list = all.where(_match).toList();
            return Column(children: [
              Padding(padding: const EdgeInsets.symmetric(horizontal: TSpace.page), child: TSearchField(controller: _find, hint: 'Name or mobile number', onChanged: (_) => setState(() {}))),
              const SizedBox(height: TSpace.sm),
              ChipRail(labels: ['All (${all.length})', 'With a plan', 'Without a plan'], index: _show, onChanged: (i) => setState(() => _show = i)),
              Expanded(
                child: list.isEmpty
                    ? const SingleChildScrollView(child: EmptyState(compact: true, icon: TIcons.searchOff, title: 'Nobody found', message: 'Try another name or number.'))
                    : ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: _pad,
                        itemCount: list.length,
                        itemBuilder: (context, i) {
                          final c = list[i], p = c.running.firstOrNull;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: TSpace.sm),
                            child: TCard(
                              onTap: () async {
                                if (await context.push<bool>(CustomerScreen(c)) == true) await refresh();
                              },
                              child: Row(children: [
                                Initials(c.name, size: 44),
                                const SizedBox(width: TSpace.md),
                                Expanded(
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text(c.name, style: TText.titleMd, maxLines: 1, overflow: TextOverflow.ellipsis),
                                    Text(p == null ? 'No running plan' : planLine(p), style: TText.bodySm.muted),
                                    if (p?.onHold ?? false) Text('On hold ${p!.holdDays}', style: TText.bodySm.tint(TColors.warning)),
                                  ]),
                                ),
                                const Icon(TIcons.chevronRight, size: TIcon.md, color: TColors.outline),
                              ]),
                            ),
                          );
                        },
                      ),
              ),
            ]);
          },
        ),
        bottomNavigationBar: StickyBar(child: TButton('Add customer', icon: TIcons.plus, onPressed: _add)),
      );
}

/// One customer with every plan at this kitchen. Closes with true when
/// something was changed.
class CustomerScreen extends StatelessWidget {
  const CustomerScreen(this.c, {super.key});
  final KitchenCustomer c;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: TAppBar(title: 'Customer', actions: [
          if (c.canEdit)
            TIconButton(TIcons.edit, tooltip: 'Edit', onPressed: () async {
              if (await context.push<bool>(CustomerFormScreen(edit: c)) == true && context.mounted) Navigator.pop(context, true);
            }),
        ]),
        body: ListView(padding: _pad, children: [
          TCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Initials(c.name, size: 56),
                const SizedBox(width: TSpace.md),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(c.name, style: TText.headlineSm),
                    Text([mobileText(c.phone), c.area].nonNulls.where((x) => x.isNotEmpty).join(' · '), style: TText.bodySm.muted),
                  ]),
                ),
              ]),
              if (c.phone != null) ...[const SizedBox(height: TSpace.md), TButton.secondary('Call', icon: TIcons.phone, size: TButtonSize.md, onPressed: () => callNumber(context, c.phone!))],
            ]),
          ),
          if (c.canEdit) ...[
            const SizedBox(height: TSpace.md),
            const TNotice('This customer has not opened the TIFBOX app yet. They sign in with this number and a code, and then order a plan. No second registration is needed.', icon: TIcons.mobile),
          ],
          const SizedBox(height: TSpace.lg),
          const SectionHeader.flush('Plans'),
          if (c.plans.isEmpty) const TNotice('No plan with your kitchen yet.', icon: TIcons.plan),
          for (final p in c.plans)
            Padding(
              padding: const EdgeInsets.only(bottom: TSpace.md),
              child: TCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text(p.title, style: TText.titleMd)),
                    TBadge.status(!p.running ? 'Ended' : p.onHold ? 'On hold' : 'Running', tone: !p.running ? Tone.neutral : p.onHold ? Tone.warning : Tone.success),
                  ]),
                  Text(p.meal, style: TText.bodySm.muted),
                  const SizedBox(height: TSpace.sm),
                  BillRow('Meals left', '${p.left} of ${p.total}'),
                  BillRow('Last day', '${monthDay(p.ends)} ${p.ends.year}', sub: p.addedDays == 0 ? null : '${p.addedDays} ${p.addedDays == 1 ? 'day' : 'days'} added for days you were closed'),
                  if (p.running && p.next != null) BillRow('Next delivery', friendlyDate(p.next!)),
                  if (p.skipped > 0) BillRow('Paused by the customer', '${p.skipped} ${p.skipped == 1 ? 'meal' : 'meals'}'),
                  if (p.onHold) BillRow('Your hold', p.holdDays),
                ]),
              ),
            ),
        ]),
        bottomNavigationBar: c.running.isEmpty
            ? null
            : StickyBar(
                child: TButton.secondary('Hold deliveries', icon: TIcons.pauseCircle, onPressed: () async {
                  if (await context.push<bool>(HoldFormScreen(only: c)) == true && context.mounted) Navigator.pop(context, true);
                }),
              ),
      );
}

/// Adds a customer, or corrects one who has not signed in yet.
class CustomerFormScreen extends StatefulWidget {
  const CustomerFormScreen({super.key, this.edit});
  final KitchenCustomer? edit;

  @override
  State<CustomerFormScreen> createState() => _CustomerFormScreenState();
}

class _CustomerFormScreenState extends State<CustomerFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.edit?.name), _phone = TextEditingController(text: mobileDigits(widget.edit?.phone));
  final _address = TextEditingController(), _pin = TextEditingController();
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _phone, _address, _pin]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _error = null);
    if (!_form.currentState!.validate()) return;
    final api = context.kitchenRead.api, c = widget.edit;
    final address = tidy(_address.text);
    try {
      c == null
          ? await api.addCustomer(name: tidy(_name.text), phone: _phone.text, address: address.isEmpty ? null : address, pincode: _pin.text.isEmpty ? null : _pin.text)
          : await api.updateCustomer(c.id, name: tidy(_name.text), phone: _phone.text);
      if (!mounted) return;
      showTSnack(context, c == null ? '${tidy(_name.text)} was added' : 'Saved', tone: SnackTone.success);
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: TAppBar(title: widget.edit == null ? 'Add customer' : 'Edit customer'),
        body: Form(
          key: _form,
          child: ListView(padding: _pad, children: [
            if (_error case final e?) ...[TNotice(e, icon: TIcons.alert, tone: Tone.error), const SizedBox(height: TSpace.lg)],
            _NameField(_name),
            const SizedBox(height: TSpace.lg),
            _MobileField(_phone, helper: 'They sign in with this number.'),
            if (widget.edit == null) ...[
              const SizedBox(height: TSpace.lg),
              TTextField(
                label: 'Address (optional)',
                hint: 'Flat, building and street',
                controller: _address,
                icon: TIcons.home,
                textCapitalization: TextCapitalization.words,
                inputFormatters: [LengthLimitingTextInputFormatter(200)],
                validator: (v) => tidy(v).isEmpty ? (_pin.text.isEmpty ? null : 'Enter the address for this pincode') : Check.address(v),
              ),
              const SizedBox(height: TSpace.lg),
              TTextField(label: 'Pincode (optional)', hint: '6 digits', controller: _pin, icon: TIcons.mapPin, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)], validator: Check.pincode),
              const SizedBox(height: TSpace.lg),
              const TNotice('Please ask the customer first. They order and pay for a plan themselves in the TIFBOX app.', icon: TIcons.info),
            ],
          ]),
        ),
        bottomNavigationBar: StickyBar(child: BusyButton(widget.edit == null ? 'Add customer' : 'Save', onPressed: _save)),
      );
}

class _NameField extends StatelessWidget {
  const _NameField(this.c);
  final TextEditingController c;

  @override
  Widget build(BuildContext context) => TTextField(
        label: 'Full name',
        hint: 'First and last name',
        controller: c,
        icon: TIcons.idCard,
        keyboardType: TextInputType.name,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.next,
        inputFormatters: [LengthLimitingTextInputFormatter(60)],
        validator: Check.name,
      );
}

class _MobileField extends StatelessWidget {
  const _MobileField(this.c, {required this.helper});
  final TextEditingController c;
  final String helper;

  @override
  Widget build(BuildContext context) => TTextField(
        label: 'Mobile number',
        hint: '10-digit number',
        prefixText: '+91',
        helper: helper,
        controller: c,
        icon: TIcons.mobile,
        keyboardType: TextInputType.phone,
        inputFormatters: [MobileFormatter()],
        validator: Check.mobile,
      );
}

// ============================================================ Riders

class KitchenRidersScreen extends StatelessWidget {
  const KitchenRidersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final k = context.kitchen, d = k.data;
    final mine = [...d.riders.where((r) => r.ours), ...d.offRiders], others = d.riders.where((r) => !r.ours).toList();
    Widget card(Rider r) => Padding(
          padding: const EdgeInsets.only(bottom: TSpace.sm),
          child: TCard(
            onTap: r.mine ? () => context.push<void>(RiderFormScreen(edit: r)) : null,
            child: Row(children: [
              Initials(r.name, size: 44),
              const SizedBox(width: TSpace.md),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(r.name, style: TText.titleMd),
                  Text([mobileText(r.phone), r.vehicle].nonNulls.where((x) => x.isNotEmpty).join(' · '), style: TText.bodySm.muted),
                  if (!r.mine) Text('Managed by TIFBOX', style: TText.bodySm.muted),
                ]),
              ),
              const SizedBox(width: TSpace.sm),
              TBadge.status(!r.active ? 'Off' : r.onDuty ? 'On duty' : 'Off duty', tone: r.active && r.onDuty ? Tone.success : Tone.neutral),
            ]),
          ),
        );
    return Scaffold(
      appBar: const TAppBar(title: 'Riders'),
      body: RefreshIndicator(
        onRefresh: k.refresh,
        child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: _pad, children: [
          StaleNotice(k),
          const SectionHeader.flush('Your riders'),
          if (mine.isEmpty) const TNotice('Riders you add here deliver only for your kitchen. They sign in to the TIFBOX rider app with their number and a code.', icon: TIcons.bike),
          for (final r in mine) card(r),
          if (others.isNotEmpty) ...[const SizedBox(height: TSpace.lg), const SectionHeader.flush('TIFBOX riders'), for (final r in others) card(r)],
        ]),
      ),
      bottomNavigationBar: StickyBar(child: TButton('Add rider', icon: TIcons.plus, onPressed: () => context.push<void>(const RiderFormScreen()))),
    );
  }
}

class RiderFormScreen extends StatefulWidget {
  const RiderFormScreen({super.key, this.edit});
  final Rider? edit;

  @override
  State<RiderFormScreen> createState() => _RiderFormScreenState();
}

class _RiderFormScreenState extends State<RiderFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.edit?.name), _phone = TextEditingController(text: mobileDigits(widget.edit?.phone)), _licence = TextEditingController(text: widget.edit?.licence);
  late String? _vehicle = widget.edit?.vehicle;
  bool _tried = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _phone, _licence]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _do(Future<String> Function(KitchenState k) work) async {
    setState(() => _error = null);
    final k = context.kitchenRead;
    try {
      final done = await k.act(() => work(k));
      if (!mounted) return;
      showTSnack(context, done, tone: SnackTone.success);
      Navigator.pop(context);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _save() async {
    setState(() => _tried = true);
    if (!_form.currentState!.validate() || !Rider.vehicles.contains(_vehicle)) return;
    final licence = tidy(_licence.text).toUpperCase();
    await _do((k) async {
      await k.api.saveRider(id: widget.edit?.id, name: tidy(_name.text), phone: _phone.text, vehicle: _vehicle!, licence: licence.isEmpty ? null : licence);
      return widget.edit == null ? '${tidy(_name.text)} can now sign in to the rider app' : 'Saved';
    });
  }

  Future<void> _switch(Rider r) async {
    if (r.active && !await showTConfirm(context, title: 'Switch off ${r.name}?', message: 'They can no longer sign in, and their planned meals need another rider.', confirm: 'Switch off', destructive: true, icon: TIcons.power)) return;
    await _do((k) async {
      final n = await k.api.setRiderActive(r.id, !r.active);
      return !r.active ? '${r.name} can ride again' : n == 0 ? '${r.name} is switched off' : '${r.name} is switched off. $n ${n == 1 ? 'meal needs' : 'meals need'} a rider.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.edit;
    return Scaffold(
      appBar: TAppBar(title: r == null ? 'Add rider' : 'Edit rider'),
      body: Form(
        key: _form,
        child: ListView(padding: _pad, children: [
          if (_error case final e?) ...[TNotice(e, icon: TIcons.alert, tone: Tone.error), const SizedBox(height: TSpace.lg)],
          _NameField(_name),
          const SizedBox(height: TSpace.lg),
          _MobileField(_phone, helper: 'They sign in with this number.'),
          const SizedBox(height: TSpace.lg),
          Text('Vehicle', style: TText.label),
          const SizedBox(height: TSpace.sm),
          Wrap(spacing: TSpace.sm, runSpacing: TSpace.sm, children: [for (final v in Rider.vehicles) TChip(v, selected: _vehicle == v, onTap: () => setState(() => _vehicle = v))]),
          if (_tried && !Rider.vehicles.contains(_vehicle)) Padding(padding: const EdgeInsets.only(top: TSpace.sm), child: Text('Choose the vehicle', style: TText.bodySm.tint(TColors.error))),
          const SizedBox(height: TSpace.lg),
          TTextField(
            label: 'Driving licence number (optional)',
            hint: 'RJ14 20200012345',
            controller: _licence,
            icon: TIcons.document,
            textCapitalization: TextCapitalization.characters,
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9 /-]')), LengthLimitingTextInputFormatter(20)],
            validator: (v) => tidy(v).isEmpty || tidy(v).length >= 5 ? null : 'Check the licence number',
          ),
          if (r != null) ...[
            const SizedBox(height: TSpace.xl),
            BusyButton(r.active ? 'Switch off this rider' : 'Switch on again', variant: r.active ? TButtonVariant.danger : TButtonVariant.secondary, icon: TIcons.power, onPressed: () => _switch(r)),
          ],
        ]),
      ),
      bottomNavigationBar: StickyBar(child: BusyButton(r == null ? 'Add rider' : 'Save', onPressed: _save)),
    );
  }
}
