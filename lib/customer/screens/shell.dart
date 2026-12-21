import '../../core/ui.dart';
import '../../data/app_state.dart';
import '../widgets/cart_bar.dart';
import 'home_screen.dart';
import 'notification_screens.dart';
import 'order_screens.dart';
import 'profile_screens.dart';
import 'subscription_screens.dart';

/// Root of the signed-in customer app. Tabs keep their state (IndexedStack);
/// tapping the active tab again scrolls it back to the top.
class CustomerShell extends StatefulWidget {
  const CustomerShell({super.key, this.initialTab = 0});
  final int initialTab;

  static void switchTab(BuildContext context, int i) => context.findAncestorStateOfType<_CustomerShellState>()?.select(i);

  @override
  State<CustomerShell> createState() => _CustomerShellState();
}

class _CustomerShellState extends State<CustomerShell> {
  late int _i = widget.initialTab;
  final _controllers = List.generate(5, (_) => ScrollController());

  void select(int i) {
    if (i == _i) {
      final c = _controllers[i];
      if (c.hasClients) c.animateTo(0, duration: TMotion.emphasis, curve: TMotion.enterCurve);
      return;
    }
    setState(() => _i = i);
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final live = app.orders.where((o) => o.state.name == 'live').length;
    return PopScope(
      canPop: _i == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _i = 0);
      },
      child: Scaffold(
        backgroundColor: _i == 0 ? TColors.canvas : null,
        body: IndexedStack(index: _i, children: [
          HomeScreen(controller: _controllers[0]),
          OrdersScreen(controller: _controllers[1]),
          SubscriptionsScreen(controller: _controllers[2]),
          NotificationsScreen(controller: _controllers[3]),
          ProfileScreen(controller: _controllers[4]),
        ]),
        bottomNavigationBar: Column(mainAxisSize: MainAxisSize.min, children: [
          const CartBar(),
          TBottomNav(
          index: _i,
          onTap: select,
          items: [
            const TNavItem(Icons.home_outlined, Icons.home_rounded, 'Home'),
            TNavItem(Icons.receipt_long_outlined, Icons.receipt_long_rounded, 'Orders', badge: live),
            const TNavItem(Icons.bento_outlined, Icons.bento_rounded, 'Plans'),
            TNavItem(Icons.notifications_none_rounded, Icons.notifications_rounded, 'Alerts', badge: app.unreadCount),
            const TNavItem(Icons.person_outline_rounded, Icons.person_rounded, 'Profile'),
          ],
        ),
        ]),
      ),
    );
  }
}
