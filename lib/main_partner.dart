import 'app.dart';
import 'data/live_api.dart';
import 'partner/partner_app.dart';
import 'partner/partner_live.dart';
import 'partner/partner_state.dart';

/// TIFBOX rider app.  Run: flutter run -t lib/main_partner.dart
/// With SUPABASE_URL and SUPABASE_ANON_KEY set it talks to Supabase; a debug
/// build without them uses sample data.
void main() => runStaffApp(title: 'TIFBOX Rider', partner: LiveConfig.isSet ? PartnerState(LivePartnerApi()) : null, home: const PartnerRoot());
