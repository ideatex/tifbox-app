import 'app.dart';
import 'core/ui.dart' show runApp;
import 'customer/screens/start_screens.dart';
import 'data/app_state.dart';
import 'data/live_api.dart';
import 'data/local_store.dart';
import 'data/places.dart';
import 'dev/screen_catalog.dart';
import 'partner/partner_state.dart';

export 'app.dart' show TifboxApp;

/// TIFBOX customer app.  Run: flutter run
/// With SUPABASE_URL and SUPABASE_ANON_KEY set it talks to Supabase; a debug
/// build without them uses built-in demo data.
/// Rider app: lib/main_partner.dart. Kitchen app: lib/main_kitchen.dart.
void main() {
  prepareScreen();
  final live = LiveConfig.isSet;
  final state = live ? AppState(api: LiveApi.new, store: PrefsStore(), places: DevicePlaces()) : AppState();
  final partner = PartnerState();
  runApp(TifboxApp(state: state, partner: partner, home: !canStart ? const SetupNeededScreen() : (live ? null : devScreenFromUrl(state, partner)) ?? const LoaderScreen()));
}
