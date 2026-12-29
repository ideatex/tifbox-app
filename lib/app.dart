// The app frame shared by the customer, rider and kitchen apps.
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'core/ui.dart';
import 'customer/screens/start_screens.dart';
import 'data/app_state.dart';
import 'data/live_api.dart';
import 'dev/screen_catalog.dart';
import 'kitchen/kitchen_state.dart';
import 'partner/partner_state.dart';

/// Demo data in a release build has to be asked for by name.
const _demo = bool.fromEnvironment('DEMO');

/// False for a release build that is neither connected nor a demo.
bool get canStart => LiveConfig.isSet || _demo || !kReleaseMode;

void prepareScreen() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    systemNavigationBarColor: TColors.surface,
    systemNavigationBarIconBrightness: Brightness.dark,
  ));
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
}

/// Starts the rider or kitchen app.
void runStaffApp({required String title, required Widget home, PartnerState? partner, KitchenState? kitchen}) {
  prepareScreen();
  runApp(TifboxApp(title: title, state: AppState(), partner: partner ?? PartnerState(), kitchen: kitchen, home: canStart ? home : const SetupNeededScreen()));
}

class TifboxApp extends StatefulWidget {
  const TifboxApp({super.key, required this.state, required this.partner, this.kitchen, this.title = 'TIFBOX', this.home = const LoaderScreen()});
  final AppState state;
  final PartnerState partner;
  final KitchenState? kitchen;
  final String title;
  final Widget home;

  @override
  State<TifboxApp> createState() => _TifboxAppState();
}

class _TifboxAppState extends State<TifboxApp> with WidgetsBindingObserver {
  late final _kitchen = widget.kitchen ?? KitchenState();

  /// Registered before MaterialApp's own observer, so links that arrive while
  /// the app is open come here instead of being pushed as unknown pages.
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Future<bool> didPushRouteInformation(RouteInformation info) async {
    widget.state.openLink(info.uri);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: widget.state,
      child: PartnerScope(
        state: widget.partner,
        child: KitchenScope(
          state: _kitchen,
          child: MaterialApp(
            title: widget.title,
            debugShowCheckedModeBanner: false,
            theme: TTheme.light(),
            themeMode: ThemeMode.light,
            // Respect user font scaling but cap it so layouts stay intact.
            builder: (context, child) {
              final mq = MediaQuery.of(context);
              final app = MediaQuery(data: mq.copyWith(textScaler: mq.textScaler.clamp(minScaleFactor: 1, maxScaleFactor: 1.3)), child: child!);
              return devFrame(app);
            },
            // The link that started the app is remembered; the first page is
            // always the loader, which checks who is signed in.
            onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) => widget.home),
            onGenerateInitialRoutes: (link) {
              final uri = Uri.tryParse(link);
              if (uri != null) widget.state.openLink(uri);
              return [MaterialPageRoute<void>(builder: (_) => widget.home)];
            },
          ),
        ),
      ),
    );
  }
}
