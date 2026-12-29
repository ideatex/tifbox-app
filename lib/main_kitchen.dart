import 'app.dart';
import 'data/live_api.dart';
import 'kitchen/kitchen_app.dart';
import 'kitchen/kitchen_live.dart';
import 'kitchen/kitchen_state.dart';

/// TIFBOX kitchen app.  Run: flutter run -t lib/main_kitchen.dart
/// With SUPABASE_URL and SUPABASE_ANON_KEY set it talks to Supabase; a debug
/// build without them uses sample data.
void main() => runStaffApp(title: 'TIFBOX Kitchen', kitchen: LiveConfig.isSet ? KitchenState(LiveKitchenApi()) : null, home: const KitchenRoot());
