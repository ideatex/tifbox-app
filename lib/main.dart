import 'package:flutter/services.dart';

import 'core/ui.dart';
import 'customer/screens/onboarding_screens.dart';
import 'data/app_state.dart';
import 'dev/screen_catalog.dart';
import 'partner/partner_state.dart';

/// TIFBOX customer app.  Run: flutter run
/// Delivery Partner app: flutter run -t lib/main_partner.dart
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    systemNavigationBarColor: TColors.surface,
    systemNavigationBarIconBrightness: Brightness.dark,
  ));
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  final state = AppState();
  final partner = PartnerState();
  runApp(TifboxApp(state: state, partner: partner, home: devScreenFromUrl(state, partner) ?? const SplashScreen()));
}

class TifboxApp extends StatelessWidget {
  const TifboxApp({super.key, required this.state, required this.partner, this.home = const SplashScreen()});
  final AppState state;
  final PartnerState partner;
  final Widget home;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: state,
      child: PartnerScope(
        state: partner,
        child: MaterialApp(
          title: 'TIFBOX',
          debugShowCheckedModeBanner: false,
          theme: TTheme.light(),
          themeMode: ThemeMode.light,
          // Respect user font scaling but cap it so layouts stay intact.
          builder: (context, child) {
            final mq = MediaQuery.of(context);
            final app = MediaQuery(data: mq.copyWith(textScaler: mq.textScaler.clamp(minScaleFactor: 1, maxScaleFactor: 1.3)), child: child!);
            return devFrame(app);
          },
          home: home,
        ),
      ),
    );
  }
}
