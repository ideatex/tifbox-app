# Rider and kitchen apps

Both apps are in this Flutter project and share its design. They use the same Supabase tables and functions as the
website's rider and kitchen pages, so all work shows in the admin panel. Nobody can register in them.
TIFBOX creates kitchen accounts in the admin panel. Riders are added there or by a kitchen.

| | Rider app | Kitchen app |
|---|---|---|
| Entry point | `lib/main_partner.dart` | `lib/main_kitchen.dart` |
| Android app id | `com.tifboxmeals.tifbox.rider` | `com.tifboxmeals.tifbox.kitchen` |
| Who can sign in | Role `delivery`, not blocked | Role `vendor`, not blocked, linked to a kitchen |
| Queries | `lib/partner/partner_live.dart` | `lib/kitchen/kitchen_live.dart` |
| Screens | `lib/partner/partner_app.dart` | `lib/kitchen/kitchen_app.dart`, `kitchen_setup.dart` |
| Shared | `lib/staff/`: sign-in, session, refresh, one model of a meal | |

## What each action writes

| In the app | In the database | In the admin panel |
|---|---|---|
| Rider starts or ends duty | `duty_sessions`, `profiles.is_on_duty` | Riders: On duty, Duty record with distance and cash |
| Rider picks up, delivers, cannot deliver, takes a box back | `panel_set_meal_status` | Meal and order status; the reason is in the order's log |
| Rider takes cash | `submit_cash_collection`, then Delivered | Cash collections, order Paid or Part paid |
| Kitchen accepts or rejects | `panel_set_meal_status` on the first meal | Order status |
| Kitchen cooks, packs, hands over | `panel_set_meal_status` | Meal status |
| Kitchen chooses a rider | `vendor_assign_delivery_partner` (all meals of the order still to come) | Rider on the order |
| Kitchen adds or corrects a customer | `kitchen_add_customer`, `kitchen_update_customer` | Customers, with "Added by" |
| Kitchen adds, changes or switches off a rider | `kitchen_save_rider`, `kitchen_set_rider_active` | Riders, with their kitchen |
| Kitchen holds deliveries, starts again | `kitchen_place_hold`, `kitchen_resume_hold` | Kitchen page: Meal holds. Running plans: status and moved meals |
| Box counts | `tiffin_handovers`, `confirm_handover_receipt`, `confirm_handover_return` | Boxes |
| Meals, hours, details | `vendor_meals`, `vendor_slots`, `vendors` | Meals, Kitchen page |
| Photos | storage `meal-images/vendors/<kitchen id>/`, `vendor_images` | Kitchen page: waits for approval |
| Earnings (read only) | `orders.vendor_price`, `vendor_payouts` | Same sums as Reports, Kitchens |

## Rules that are easy to break

- Cash is recorded before a meal is marked delivered. The amount due is read again first. If it is no longer the amount
  on screen, nothing is recorded. That stops a repeated tap from recording cash twice.
- After every change the app loads again, also after an error, because the server may have done it without us hearing back.
- `tiffin_handovers.vendor_id` is the kitchen's **account** id (`profiles.id`), not its id in `vendors`.
- A meal of an order that is not accepted yet is never on the cooking list.
- Kitchens cannot change prices, approve their own photos or see bank details through the app.

## People a kitchen adds

- Name and mobile number are enough. A number that already has an account is refused, without saying whose it is.
- The customer signs in to the TIFBOX app with that number and a code, and lands in the same account. The kitchen can correct
  the name or number only until then. A kitchen cannot order or pay for them.
- A rider added by a kitchen works for that kitchen only, and other kitchens do not see them. Riders of TIFBOX are changed in
  the admin panel. A rider on duty or with a meal on the way cannot be switched off.
- A kitchen can add 100 people a day.

## Orders with two kitchens

One plan can have lunch and dinner from two kitchens, or to two addresses. It stays one order, one plan and one payment.

- Each kitchen gets a card for its own meal only, with its own address and its own share. It cannot read the other kitchen's address, meals or
  delivery row. The order itself shows the plan price, and the share of its first kitchen.
- Each kitchen accepts for itself. The order counts as accepted when both have. If one turns its meal down, the other meal goes on, the customer
  is told, and the panel's Today page asks for a new kitchen. If both turn it down, the order is rejected.
- A kitchen gives riders to its own meals. The rider sees the address of that meal.
- "Delivery hours" shows the kitchen's cut-off and delivery days. TIFBOX sets them in the panel.
- `tool/two_addresses_live_test.dart` follows such an order through the customer, kitchen and rider apps.

## Meal holds

- Meals of the held days move to the first free days after the plan's last meal. The number of meals stays the same, nothing
  counts as eaten, and the plan ends later by the number of days without a delivery.
- A day counts once, however many holds touch it. The same request sent twice places one hold.
- A hold for all customers also covers people who order while it runs, and nobody can start a plan on such a day.
- Meals a customer paused, and meals already being cooked, are not moved.
- Starting again early (tomorrow at the earliest) returns the untouched meals to their own days and shortens the plan again.
- A hold lasts 31 days at most and starts within 60 days. Its history cannot be edited.

## Not in this version

- **No push notifications.** New orders and deliveries appear within 30 seconds while the app is open. Alerts on a
  closed phone need Firebase, a place to store device tokens and something that sends the messages.
- No offline mode. The last data stays on screen, and changes need a connection.
- No photo as proof of delivery, and no live rider position on a map.
- iOS: all three apps still share one bundle id. Each needs its own scheme before an iOS release.

## Before a live release

1. The backend is installed ([README](../../database_migration/README.md)). Riders and kitchens are added in the admin panel.
2. Give every kitchen that signs in a linked account. On the kitchen page of the admin panel, the button
   "Set new password" appears only when it has one. Kitchens added in the panel always do.
3. Build with the live keys and a release signing key.

## Test

```sh
flutter test                       # screens and flows with sample data

# Real queries against a LOCAL database, never the live project
cd ../tifbox_admin && npm run dev:stack
flutter test tool/staff_live_test.dart
# With freshly loaded sample data (dev/seed.sql):
flutter test tool/people_live_test.dart
```

The second one takes an order from new to box returned through both apps and reads the result as an admin.
The last one covers sign-in by code, adding customers and riders, and a hold on a 30-meal plan until its last delivery.
