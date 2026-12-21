import 'package:flutter/services.dart';

import 'core/ui.dart';
import 'data/app_state.dart';
import 'main.dart';
import 'partner/partner_app.dart';
import 'partner/partner_state.dart';

/// TIFBOX Delivery Partner app.  Run: flutter run -t lib/main_partner.dart
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(statusBarColor: Colors.transparent));
  runApp(TifboxApp(state: AppState(), partner: PartnerState(), home: const PartnerRoot()));
}
