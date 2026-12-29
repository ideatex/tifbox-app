import '../../core/ui.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import 'order_screens.dart';
import 'shell.dart';
import 'upi_payment_screen.dart';

// ============================================================ 32 Notifications (tab)

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key, this.controller});
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) => AppSelect(
        select: (a) => (a.scenario, a.offerAlerts, a.hiddenAlerts.length, AppState.stamp(a.notifications)),
        builder: (context, app, _) => _page(context, app),
      );

  Widget _page(BuildContext context, AppState app) {
    return Scaffold(
      appBar: TAppBar(
        title: 'Notifications',
        large: true,
        showBack: false,
        actions: [if (app.unreadCount > 0) TButton.text('Mark all read', onPressed: app.markAllRead)],
      ),
      body: AsyncView<List<AppNotification>>(
        key: ValueKey('notif-${app.scenario}'),
        load: app.loadAlerts,
        cached: () => app.knownAlerts,
        onRefresh: app.forget,
        isEmpty: (_) => app.scenario == DemoScenario.empty || app.alerts.isEmpty,
        empty: const EmptyState(tone: StateTone.success, icon: TIcons.bellRing, title: "You're all caught up", message: 'Order, plan and payment updates will appear here.'),
        builder: (context, _, _) {
          final list = app.alerts;
          final unread = list.where((n) => !n.read).toList();
          final earlier = list.where((n) => n.read).toList();
          return ListView(controller: controller, physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
            if (unread.isNotEmpty) SectionHeader.flush('New', trailing: TBadge('${unread.length}', tone: Tone.peach)),
            for (final n in unread) _NotifTile(n),
            if (earlier.isNotEmpty) const SectionHeader.flush('Earlier'),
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
      NotifKind.payment => (TColors.success, TColors.successContainer),
      NotifKind.general => (TColors.primary, TColors.secondaryContainer),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: TSpace.md),
      child: Dismissible(
        key: ValueKey(n.id),
        direction: DismissDirection.endToStart,
        background: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: TSpace.xl),
          decoration: BoxDecoration(color: TColors.errorContainer, borderRadius: TRadius.card),
          child: const Icon(TIcons.trash, color: TColors.error),
        ),
        onDismissed: (_) {
          app
            ..markRead([n.id])
            ..hideAlert(n.id);
          showTSnack(context, 'Notification removed', action: 'Undo', onAction: () => app.hideAlert(n.id, hide: false));
        },
        child: TCard(
          onTap: () => context.push(NotificationDetailScreen(id: n.id)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            IconWell(n.icon, size: 48, color: color, background: bg),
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
      context.appRead.markRead([widget.id]);
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final f = app.notifications.where((n) => n.id == widget.id);
    if (f.isEmpty) return const Scaffold(appBar: TAppBar(title: 'Notification'), body: EmptyState(icon: TIcons.bellOff, title: 'Notification removed', message: 'This notification is no longer available.'));
    final n = f.first;
    final order = app.orders.where((o) => o.id == n.orderId).firstOrNull;
    final open = order != null && (order.state == OrderState.live || order.state == OrderState.scheduled);
    return Scaffold(
      appBar: const TAppBar(title: 'Notification'),
      body: ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, TSpace.sm, TSpace.page, TSpace.xl), children: [
        TCard(
          padding: const EdgeInsets.symmetric(horizontal: TSpace.page, vertical: TSpace.section),
          child: Column(children: [
        IconWell(n.icon, size: 88),
        const SizedBox(height: TSpace.lg),
        Center(child: Text(n.orderId != null ? 'ORDER #${orderRef(n.orderId!)} · ${n.ago.toUpperCase()}' : n.ago.toUpperCase(), style: TText.mono)),
        const SizedBox(height: TSpace.sm),
        Text(n.title, style: TText.headlineLg, textAlign: TextAlign.center),
        const SizedBox(height: TSpace.md),
        Text(
          n.body,
          style: TText.bodyLg.muted,
          textAlign: TextAlign.center,
        ),
          ]),
        ),
        if (open && !order.upi && order.pay != PayState.paid && order.total > 0) ...[
          const SizedBox(height: TSpace.lg),
          const TNotice('Please keep the amount ready in cash for the delivery partner.', title: 'Cash on Delivery', icon: TIcons.cash, tone: Tone.warning),
        ],
      ]),
      bottomNavigationBar: StickyBar(
        child: order != null
            ? order.waitsForUpi
                ? TButton('Pay ${rupees(order.total)} by UPI', icon: TIcons.mobile, onPressed: () => context.push(UpiPaymentScreen(orderId: order.id)))
                : open
                ? TButton('Track Live Order', icon: TIcons.navigation, onPressed: () => context.push(TrackingScreen(orderId: order.id)))
                : TButton('View order', icon: TIcons.receipt, onPressed: () => context.push(OrderDetailsScreen(orderId: order.id)))
            : n.kind == NotifKind.offer
                ? TButton('Explore kitchens', onPressed: () {
                    Navigator.pop(context);
                    CustomerShell.switchTab(context, 0);
                  })
                : TButton.secondary('Back to Notifications', onPressed: () => Navigator.pop(context)),
      ),
    );
  }
}
