import '../../core/ui.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import 'order_screens.dart';
import 'shell.dart';

// ============================================================ 32 Notifications (tab)

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key, this.controller});
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    return Scaffold(
      appBar: TAppBar(
        title: 'Notifications',
        large: true,
        showBack: false,
        actions: [if (app.unreadCount > 0) TButton.text('Mark all read', onPressed: app.markAllRead)],
      ),
      body: AsyncView<List<AppNotification>>(
        key: ValueKey('notif-${app.scenario}'),
        load: () => context.api.notifications(),
        isEmpty: (l) => l.isEmpty,
        empty: const EmptyState(tone: StateTone.success, icon: Icons.notifications_active_rounded, title: "You're all caught up", message: 'Order updates, tiffin pickups and offers will appear here.'),
        builder: (context, _, _) {
          final list = app.notifications;
          final unread = list.where((n) => !n.read).toList();
          final earlier = list.where((n) => n.read).toList();
          return ListView(controller: controller, physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
            if (unread.isNotEmpty) ...[Text('NEW', style: TText.overline.brand), const SizedBox(height: TSpace.sm)],
            for (final n in unread) _NotifTile(n),
            if (earlier.isNotEmpty) ...[const SizedBox(height: TSpace.md), Text('EARLIER', style: TText.overline.muted), const SizedBox(height: TSpace.sm)],
            for (final n in earlier) _NotifTile(n),
          ]);
        },
      ),
    );
  }
}

class _NotifTile extends StatelessWidget {
  const _NotifTile(this.n);
  final AppNotification n;

  @override
  Widget build(BuildContext context) {
    final app = context.appRead;
    final (color, bg) = switch (n.kind) {
      NotifKind.order => (TColors.primary, TColors.secondaryContainer),
      NotifKind.offer => (TColors.tertiary, TColors.tertiaryContainer),
      NotifKind.tiffin => (TColors.success, TColors.successContainer),
      NotifKind.plan => (TColors.warning, TColors.warningContainer),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: TSpace.sm),
      child: Dismissible(
        key: ValueKey(n.id),
        direction: DismissDirection.endToStart,
        background: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: TSpace.xl),
          decoration: BoxDecoration(color: TColors.errorContainer, borderRadius: TRadius.card),
          child: const Icon(Icons.delete_rounded, color: TColors.error),
        ),
        onDismissed: (_) {
          final i = app.notifications.indexOf(n);
          app.update(() => app.notifications.remove(n));
          showTSnack(context, 'Notification removed', action: 'Undo', onAction: () => app.update(() => app.notifications.insert(i, n)));
        },
        child: TCard(
          color: n.read ? TColors.surface : TColors.primaryTint,
          onTap: () => context.push(NotificationDetailScreen(id: n.id)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            IconWell(n.icon, color: color, background: bg),
            const SizedBox(width: TSpace.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(n.title, style: TText.titleSm)),
                  const SizedBox(width: TSpace.sm),
                  // Dot before the time, so times share one right edge.
                  if (!n.read) const Padding(padding: EdgeInsets.only(right: TSpace.xs), child: CircleAvatar(radius: 4, backgroundColor: TColors.primary)),
                  Text(n.ago, style: TText.bodySm.muted),
                ]),
                const SizedBox(height: TSpace.xxs),
                Text(n.body, style: TText.bodySm.muted, maxLines: 3, overflow: TextOverflow.ellipsis),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

// ============================================================ 33 Notification details

class NotificationDetailScreen extends StatefulWidget {
  const NotificationDetailScreen({super.key, required this.id});
  final String id;

  @override
  State<NotificationDetailScreen> createState() => _NotificationDetailScreenState();
}

class _NotificationDetailScreenState extends State<NotificationDetailScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final app = context.appRead;
      final i = app.notifications.indexWhere((n) => n.id == widget.id);
      if (i < 0) return;
      final n = app.notifications[i];
      if (!n.read) {
        app.update(() => app.notifications[i] = AppNotification(id: n.id, kind: n.kind, title: n.title, body: n.body, ago: n.ago, read: true, orderId: n.orderId));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final f = app.notifications.where((n) => n.id == widget.id);
    if (f.isEmpty) return const Scaffold(appBar: TAppBar(title: 'Notification'), body: EmptyState(icon: Icons.notifications_off_rounded, title: 'Notification removed', message: 'This notification is no longer available.'));
    final n = f.first;
    final isOrder = n.kind == NotifKind.order && n.orderId != null;
    return Scaffold(
      appBar: const TAppBar(title: 'Notification'),
      body: ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, TSpace.sm, TSpace.page, TSpace.xl), children: [
        Center(child: IconWell(n.icon, size: 64, background: TColors.secondaryContainer)),
        const SizedBox(height: TSpace.lg),
        Center(child: Text(n.orderId != null ? 'ORDER #${n.orderId} · ${n.ago.toUpperCase()}' : n.ago.toUpperCase(), style: TText.mono)),
        const SizedBox(height: TSpace.sm),
        Text(isOrder ? 'Your Lunch Tiffin is on the way!' : n.title, style: TText.display, textAlign: TextAlign.center),
        const SizedBox(height: TSpace.md),
        Text(
          isOrder ? 'Delivery partner Ramesh has picked up your Lunch Office Thali from Amma\'s Spice Kitchen and is heading to 42 Indiranagar 12th Main.' : n.body,
          style: TText.bodyLg.muted,
          textAlign: TextAlign.center,
        ),
        if (isOrder) ...[
          const SizedBox(height: TSpace.xl),
          const TNotice('Please keep ₹216 ready in cash for your Lunch & Dinner order.', title: 'Cash on Delivery Reminder', icon: Icons.payments_rounded, tone: Tone.warning),
        ],
      ]),
      bottomNavigationBar: StickyBar(
        child: isOrder
            ? TButton('Track Live Order', icon: Icons.near_me_rounded, onPressed: () => context.push(TrackingScreen(orderId: n.orderId!)))
            : n.kind == NotifKind.offer
                ? TButton('Explore Weekly Plans', onPressed: () {
                    Navigator.pop(context);
                    CustomerShell.switchTab(context, 0);
                  })
                : TButton.secondary('Back to Notifications', onPressed: () => Navigator.pop(context)),
      ),
    );
  }
}
