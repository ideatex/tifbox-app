import '../../core/ui.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import 'home_screen.dart';
import 'kitchen_screens.dart';

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
String _fmt(DateTime d) => '${_months[d.month - 1]} ${d.day}';

// ============================================================ 29 My subscriptions (tab)

class SubscriptionsScreen extends StatelessWidget {
  const SubscriptionsScreen({super.key, this.controller});
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    return Scaffold(
      appBar: TAppBar(
        title: 'My Subscriptions',
        large: true,
        showBack: false,
        actions: [TButton.text('New plan', icon: Icons.add_rounded, onPressed: () => context.push(const KitchenListingScreen()))],
      ),
      body: AsyncView<List<Subscription>>(
        key: ValueKey('subs-${app.scenario}-${app.subscriptions.map((s) => s.status.name).join()}'),
        load: () => context.api.subscriptions(),
        isEmpty: (l) => l.isEmpty,
        empty: EmptyState(
          icon: Icons.bento_rounded,
          title: 'No tiffin plans yet',
          message: 'Start with a ₹299 3-day trial or save up to 18% with a Monthly plan.',
          actionLabel: 'Explore plans',
          onAction: () => goHome(context),
        ),
        builder: (context, subs, _) => ListView(controller: controller, physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
          for (final s in subs) Padding(padding: const EdgeInsets.only(bottom: TSpace.lg), child: SubscriptionCard(s)),
          const TNotice('Going out of town? Hold your plan and skipped meals extend your validity automatically.', icon: Icons.lightbulb_rounded),
        ]),
      ),
    );
  }
}

class SubscriptionCard extends StatelessWidget {
  const SubscriptionCard(this.s, {super.key});
  final Subscription s;

  @override
  Widget build(BuildContext context) {
    final active = s.status == SubStatus.active;
    final pct = s.used / s.total;
    return TCard(
      onTap: () => context.push(SubscriptionDetailsScreen(id: s.id)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          TBadge.status(active ? 'Active' : 'On Hold', tone: active ? Tone.success : Tone.warning),
          const Spacer(),
          Text('#${s.id}', style: TText.mono),
        ]),
        const SizedBox(height: TSpace.md),
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.title, style: TText.headlineSm),
              const SizedBox(height: TSpace.xxs),
              Text('${s.kitchen.name} · ${s.meal}', style: TText.bodySm.muted),
              const SizedBox(height: TSpace.sm),
              Wrap(spacing: 4, children: [for (final sl in s.slots.keys) SlotTag(sl)]),
            ]),
          ),
          _Ring(value: pct, label: '${s.used}/${s.total}', color: active ? TColors.primary : TColors.warning),
        ]),
        const SizedBox(height: TSpace.md),
        Row(children: [
          Icon(active ? Icons.event_available_rounded : Icons.pause_circle_rounded, size: TIcon.sm, color: active ? TColors.onSurfaceVariant : TColors.warning),
          const SizedBox(width: TSpace.sm),
          Expanded(child: Text(active ? '${s.left} meals left · Ends ${s.validUntil}' : 'Resumes ${s.resumesOn ?? 'when you choose'}', style: TText.bodySm.tint(active ? TColors.onSurfaceVariant : TColors.warning))),
        ]),
        const SizedBox(height: TSpace.md),
        Row(children: [
          Expanded(
            child: active
                ? TButton.secondary('Hold', icon: Icons.pause_rounded, size: TButtonSize.md, onPressed: () => context.push(HoldResumeScreen(id: s.id)))
                : TButton('Resume Now', icon: Icons.play_arrow_rounded, size: TButtonSize.md, onPressed: () => _resume(context, s)),
          ),
          const SizedBox(width: TSpace.sm),
          Expanded(child: TButton.tonal('Details', expand: true, onPressed: () => context.push(SubscriptionDetailsScreen(id: s.id)))),
        ]),
      ]),
    );
  }
}

Future<void> _resume(BuildContext context, Subscription s) async {
  final ok = await showTConfirm(context, title: 'Resume ${s.title}?', message: 'Deliveries restart from tomorrow\'s first slot.', confirm: 'Resume plan', icon: Icons.play_circle_rounded);
  if (!ok || !context.mounted) return;
  context.appRead.setSubscriptionStatus(s.id, SubStatus.active);
  showTSnack(context, 'Plan resumed. See you tomorrow!', tone: SnackTone.success);
}

class _Ring extends StatelessWidget {
  const _Ring({required this.value, required this.label, required this.color});
  final double value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Semantics(
        label: '$label meals used',
        child: TProgressRing(
          value,
          color: color,
          child: Column(mainAxisSize: MainAxisSize.min, children: [Text(label, style: TText.titleSm), Text('used', style: TText.caption.muted)]),
        ),
      );
}

// ============================================================ 30 Subscription details

class SubscriptionDetailsScreen extends StatelessWidget {
  const SubscriptionDetailsScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final s = app.subscriptions.firstWhere((x) => x.id == id);
    final active = s.status == SubStatus.active;
    return Scaffold(
      appBar: const TAppBar(title: 'Subscription Details'),
      body: ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
        EspressoCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text('SUB #${s.id}', style: TText.mono.copyWith(color: TColors.inversePrimary)),
              const Spacer(),
              TBadge.status(active ? 'Active' : 'On Hold', tone: active ? Tone.success : Tone.warning),
            ]),
            const SizedBox(height: TSpace.sm),
            Text(s.title, style: TText.headlineLg.tint(Colors.white)),
            Text('${s.kitchen.name} · ${s.meal}', style: TText.bodySm.tint(TColors.inversePrimary)),
            const SizedBox(height: TSpace.lg),
            Row(children: [
              Expanded(child: _Stat('Meals Remaining', '${s.left} / ${s.total}')),
              Expanded(child: _Stat(active ? 'Valid Until' : 'Resumes On', active ? s.validUntil : (s.resumesOn ?? '—'))),
            ]),
            const SizedBox(height: TSpace.md),
            TProgressLine(s.used / s.total, color: TColors.primaryContainer, track: TColors.onDarkFaint),
          ]),
        ),
        const SizedBox(height: TSpace.lg),
        TCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Daily Meal Slots', style: TText.sectionTitle),
            const SizedBox(height: TSpace.sm),
            for (final e in s.slots.entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: TSpace.sm),
                child: Row(children: [
                  IconWell(e.key.icon),
                  const SizedBox(width: TSpace.md),
                  Expanded(child: Text('${e.key.label} Slot', style: TText.titleSm)),
                  Text(e.value, style: TText.mono.copyWith(color: TColors.onSurface)),
                ]),
              ),
          ]),
        ),
        const SizedBox(height: TSpace.lg),
        TCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Upcoming Deliveries', style: TText.sectionTitle),
            const SizedBox(height: TSpace.md),
            // The whole week fits: seven equal days from edge to edge.
            Row(children: [
              for (var i = 0; i < 7; i++) ...[
                if (i > 0) const SizedBox(width: TSpace.xs),
                Expanded(child: Builder(builder: (context) {
                  final d = DateTime.now().add(Duration(days: i + 1));
                  final held = !active && i < 2;
                  return Container(
                    padding: const EdgeInsets.symmetric(vertical: TSpace.sm),
                    decoration: BoxDecoration(
                      color: held ? TColors.warningContainer : i == 0 ? TColors.secondaryContainer : TColors.surfaceLow,
                      borderRadius: BorderRadius.circular(TRadius.md),
                    ),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text(['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][d.weekday - 1], style: TText.label.muted),
                      Text('${d.day}', style: TText.headlineSm),
                      Icon(held ? Icons.pause_rounded : Icons.check_rounded, size: TIcon.xs, color: held ? TColors.warning : TColors.success),
                    ]),
                  );
                })),
              ],
            ]),
          ]),
        ),
        const SizedBox(height: TSpace.lg),
        TCard(
          child: Row(children: [
            const IconWell(Icons.home_rounded),
            const SizedBox(width: TSpace.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Delivery Address', style: TText.titleSm),
                Text('Home · 42 Indiranagar 12th Main, Bengaluru 560038', style: TText.bodySm.muted),
              ]),
            ),
          ]),
        ),
      ]),
      bottomNavigationBar: StickyBar(
        child: active
            ? TButton('Hold or Resume Plan', icon: Icons.pause_circle_rounded, onPressed: () => context.push(HoldResumeScreen(id: s.id)))
            : TButton('Resume Plan Now', icon: Icons.play_arrow_rounded, onPressed: () => _resume(context, s)),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TText.bodySm.tint(TColors.inversePrimary)),
        Text(value, style: TText.headline.tint(Colors.white)),
      ]);
}

// ============================================================ 31 Hold / resume

class HoldResumeScreen extends StatefulWidget {
  const HoldResumeScreen({super.key, required this.id});
  final String id;

  @override
  State<HoldResumeScreen> createState() => _HoldResumeScreenState();
}

class _HoldResumeScreenState extends State<HoldResumeScreen> {
  late DateTime _from = DateTime.now().add(const Duration(days: 1));
  late DateTime _to = DateTime.now().add(const Duration(days: 4));
  late final Set<MealSlot> _slots = context.appRead.subscriptions.firstWhere((s) => s.id == widget.id).slots.keys.toSet();
  final _reason = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final r = await showDateRangePicker(
      context: context,
      firstDate: now.add(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 60)),
      initialDateRange: DateTimeRange(start: _from, end: _to),
      helpText: 'Hold from → Resume on',
    );
    if (r != null) {
      setState(() {
        _from = r.start;
        _to = r.end;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.app.subscriptions.firstWhere((x) => x.id == widget.id);
    final days = _to.difference(_from).inDays;
    final skipped = days * _slots.length;
    return Scaffold(
      appBar: TAppBar(title: 'Hold / Resume Plan', subtitle: '${s.title} · ${s.kitchen.name}'),
      body: ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
        const TNotice('Skipped meals automatically extend your plan validity.', icon: Icons.event_repeat_rounded, tone: Tone.success),
        const SizedBox(height: TSpace.lg),
        Row(children: [
          Expanded(child: _DateBox(label: 'Hold From', value: _fmt(_from), onTap: _pickRange)),
          const Padding(padding: EdgeInsets.symmetric(horizontal: TSpace.sm), child: Icon(Icons.arrow_forward_rounded, color: TColors.outline)),
          Expanded(child: _DateBox(label: 'Resume On', value: _fmt(_to), onTap: _pickRange)),
        ]),
        const SizedBox(height: TSpace.xl),
        Text('Slots to Pause', style: TText.sectionTitle),
        const SizedBox(height: TSpace.md),
        Wrap(spacing: TSpace.sm, children: [
          for (final sl in s.slots.keys)
            TChip(sl.label, icon: sl.icon, selected: _slots.contains(sl), onTap: () => setState(() {
                  if (_slots.contains(sl)) {
                    if (_slots.length > 1) _slots.remove(sl);
                  } else {
                    _slots.add(sl);
                  }
                })),
        ]),
        const SizedBox(height: TSpace.xl),
        TTextField(label: 'Reason (Optional)', hint: 'Travelling out of town', controller: _reason, icon: Icons.edit_note_rounded),
        const SizedBox(height: TSpace.xl),
        TCard(
          child: Column(children: [
            BillRow('Pause duration', '$days ${days == 1 ? 'day' : 'days'}'),
            BillRow('Meals skipped', '$skipped'),
            BillRow('New validity', 'Extended by $days days', valueColor: TColors.success),
          ]),
        ),
      ]),
      bottomNavigationBar: StickyBar(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TButton('Confirm Hold Dates', loading: _busy, onPressed: days < 1
              ? null
              : () async {
                  setState(() => _busy = true);
                  await Future<void>.delayed(const Duration(milliseconds: 600));
                  if (!context.mounted) return;
                  context.appRead.setSubscriptionStatus(s.id, SubStatus.onHold, resumesOn: _fmt(_to));
                  showTSnack(context, 'Plan on hold until ${_fmt(_to)}', tone: SnackTone.success);
                  Navigator.pop(context);
                }),
          if (s.status == SubStatus.onHold) ...[
            const SizedBox(height: TSpace.sm),
            TButton.text('Resume Plan Immediately', onPressed: () {
              context.appRead.setSubscriptionStatus(s.id, SubStatus.active);
              Navigator.pop(context);
            }),
          ],
        ]),
      ),
    );
  }
}

class _DateBox extends StatelessWidget {
  const _DateBox({required this.label, required this.value, required this.onTap});
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TCard(
        onTap: onTap,
        padding: const EdgeInsets.all(TSpace.lg),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TText.label.muted),
          const SizedBox(height: TSpace.xs),
          Row(children: [const Icon(Icons.calendar_today_rounded, size: TIcon.sm, color: TColors.primary), const SizedBox(width: TSpace.sm), Text(value, style: TText.titleMd)]),
        ]),
      );
}
