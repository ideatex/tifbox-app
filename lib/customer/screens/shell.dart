import 'dart:async';

import '../../core/ui.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import 'home_screen.dart';
import 'notification_screens.dart';
import 'order_screens.dart';
import 'profile_screens.dart';
import 'subscription_screens.dart';

/// Root of the signed-in customer app. A tab is built when it is first opened
/// and keeps its state after that; one that is not on screen stands still.
/// Tapping the active tab again scrolls it back to the top.
class CustomerShell extends StatefulWidget {
  const CustomerShell({super.key, this.initialTab = 0});
  final int initialTab;

  static void switchTab(BuildContext context, int i) => context.findAncestorStateOfType<_CustomerShellState>()?.select(i);

  @override
  State<CustomerShell> createState() => _CustomerShellState();
}

class _CustomerShellState extends State<CustomerShell> with WidgetsBindingObserver {
  late int _i = widget.initialTab;
  final _controllers = List.generate(5, (_) => ScrollController());

  late final _tabs = [
    HomeScreen(controller: _controllers[0]),
    OrdersScreen(controller: _controllers[1]),
    SubscriptionsScreen(controller: _controllers[2]),
    NotificationsScreen(controller: _controllers[3]),
    ProfileScreen(controller: _controllers[4]),
  ];
  late final _opened = {_i};

  void _go(int i) => setState(() {
        _i = i;
        _opened.add(i);
      });

  void select(int i) {
    if (i == _i) {
      final c = _controllers[i];
      if (c.hasClients) c.animateTo(0, duration: TMotion.emphasis, curve: TMotion.enterCurve);
      return;
    }
    _go(i);
  }

  VoidCallback? _stopWatching;
  late final AppState _app = context.appRead;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _stopWatching = _app.api.watchAccount(() => unawaited(_app.refreshAccount()));
    _app.addListener(_checkLink);
    _checkLink();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_app.resumed());
  }

  void _checkLink() {
    if (_app.pendingLink == null) return;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => _openLink())
      ..ensureVisualUpdate();
  }

  void _openLink() {
    if (!mounted) return;
    final link = _app.pendingLink;
    if (link == null) return;
    _app.pendingLink = null;
    final here = ModalRoute.of(context);
    Navigator.of(context).popUntil((r) => r == here || r.isFirst);
    if (_i != link.tab) _go(link.tab);
    if (link == AppLink.help) context.push(const HelpSupportScreen());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopWatching?.call();
    _app.removeListener(_checkLink);
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _i == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _go(0);
      },
      child: Scaffold(
        body: IndexedStack(index: _i, children: [
          for (var i = 0; i < _tabs.length; i++) TickerMode(enabled: i == _i, child: _opened.contains(i) ? _tabs[i] : const SizedBox.shrink()),
        ]),
        bottomNavigationBar: AppSelect(
          select: (a) => (a.orders.where((o) => o.state == OrderState.live).length, a.unreadCount),
          builder: (context, _, counts) => TBottomNav(
            index: _i,
            onTap: select,
            items: [
              const TNavItem(TIcons.home, TIcons.home, 'Home'),
              TNavItem(TIcons.receipt, TIcons.receipt, 'Orders', badge: counts.$1),
              const TNavItem(TIcons.tiffin, TIcons.tiffin, 'Plans'),
              TNavItem(TIcons.bell, TIcons.bell, 'Alerts', badge: counts.$2),
              const TNavItem(TIcons.user, TIcons.user, 'Profile'),
            ],
          ),
        ),
      ),
    );
  }
}
