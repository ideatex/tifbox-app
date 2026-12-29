# TIFBOX mobile apps

Three Flutter apps share this project:

| App | Entry point | Data |
|---|---|---|
| Customer | `lib/main.dart` | Supabase (live) or built-in sample data (demo) |
| Rider | `lib/main_partner.dart` | Supabase (live) or sample data (demo) |
| Kitchen | `lib/main_kitchen.dart` | Supabase (live) or sample data (demo) |

The rider and kitchen apps are described in [docs/STAFF_APPS.md](docs/STAFF_APPS.md).

## Backend

The apps use the Supabase project in `env.json`. It is installed from
[one file](supabase/migrations/20261229000000_tifbox_backend.sql) and described in
[database_migration/README.md](../database_migration/README.md), with what is left to do before customers can sign in.

## Run and build

```sh
# Live. env.json holds the project's address and its public anon key, never a service-role key
flutter run --dart-define-from-file=env.json
flutter build apk --dart-define-from-file=env.json

# Demo, with sample kitchens (only the map pictures use the network)
flutter run
flutter build apk --dart-define=DEMO=true

# Rider or kitchen app: the same commands with the entry point
flutter run -t lib/main_partner.dart
flutter build apk -t lib/main_kitchen.dart --dart-define=DEMO=true
```

On Android the entry point also sets the app's id and name, so all three install side by side. Every build writes
`app-release.apk`, so copy one before building the next.

A release build with neither shows a "setup needed" screen, so sample data can't reach customers by accident.
Maps come from OpenStreetMap's public server, which is for light use. For a launch, add
`--dart-define=MAP_TILES=https://…/{z}/{x}/{y}.png` with a tile provider's address.

Use the **anon** key only. Never put the service-role key in the app.

The release build is signed with a public test key until you add your own. **Do this before giving the apps to anyone outside the team:**

```
keytool -genkey -v -keystore android/tifbox.jks -keyalg RSA -keysize 4096 -validity 10000 -alias tifbox
```

Then write `android/key.properties` with `storeFile=tifbox.jks`, `storePassword=`, `keyAlias=tifbox` and `keyPassword=`. Keep both files and
the passwords in a safe place outside the project too: without them the apps can never be updated.

## Test the OTP login

**Demo build:** enter any 10-digit mobile number and tap "Login with Mobile OTP". No SMS is sent. The code is `123456`, and
"Fill in" enters it for you. Any other code shows the error.

**Live build, without SMS:** the demo code does not work here. In the Supabase dashboard, open Authentication → Sign In /
Providers → Phone and add a test phone number with a fixed code. The app needs no change. A new
number gets an account and is asked for a name. Remove test numbers before launch.

## Customer flow

Loader → Splash → Sign in → Location → Kitchen → Meal category → Plan → Payment (cash on delivery, or UPI to the kitchen) → Confirmation

Each step's choices live in one place (`Journey` in `lib/data/journey.dart`), so Back keeps them. An unfinished
journey is saved on the phone and checked again on the next launch. Signing out clears it.

## Where things are

| Path | What it holds |
|---|---|
| `lib/data/live_api.dart` | All Supabase queries and function calls |
| `lib/data/app_state.dart` | App state, and the demo version of the same API |
| `lib/customer/screens/start_screens.dart` | Loader and splash |
| `lib/customer/screens/journey_screen.dart`, `journey_steps.dart` | The five ordering steps and the confirmation |
| `lib/core/` | Design tokens and shared widgets |
| `assets/brand/`, `assets/food/` | Logo, and food photos with their credits |
| `docs/` | Design specification and notes |

## Test

```sh
flutter analyze
flutter test
flutter test tool/shots_test.dart --dart-define=SIZE=360x690   # screenshots in build/shots
```

`supabase/tests/*.sql` test the database functions and access rules, and `tool/*_live_test.dart` run the real queries of the apps.
Both use a local database with sample data (see `tifbox_admin/docs/DEVELOPMENT.md`), never the live project.
