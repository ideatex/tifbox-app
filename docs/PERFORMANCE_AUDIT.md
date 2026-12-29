# Customer app: stability and speed audit

Audited 28 December 2026. Findings were recorded before the fixes were made.
Everything is measured by `test/performance_test.dart`, on the real screens.
"Live" numbers use the app's Supabase client against a simulated server that
takes 300 ms per answer, so they show how many round trips a screen waits for.

## 1. Findings

### Screen shaking

| # | Cause | Where | Measured |
|---|---|---|---|
| S1 | A selected card swaps a 1 px inner border for an outer one. Its content and everything below move. | `TCard`, used by every kitchen, meal, plan, slot and address card | 2 px |
| S2 | The bottom bar grows a line when something is chosen, so the page above it is resized. | `StepBar` on the Kitchen, Meal and Plan steps | 32 px |
| S3 | Choosing a plan scrolls the page away by itself. | `PlanStep._show` | 777 px |
| S4 | Every press shrinks the whole button, card or tab, then springs back. | `Pressable`, used by everything tappable | 1.5 to 10% of size |
| S5 | Hearts, badges, ticks and stars overshoot and wobble. A wrong code shakes the whole row. | `FavoriteButton`, `CountBadge`, `_Mark`, `Shake` | up to 35% |
| S6 | The Orders badge jumps sideways when its tab is opened. | `TBottomNav` | 14 px |
| S7 | Buttons that are not full width shrink to the size of the spinner. Filter chips grow when chosen and push their neighbours. | `TButton`, `TChip` | varies |
| S8 | Content slides up 22 px each time it is built, so it plays again on scrolling back and on each list item. Steps also slide in sideways. | `Reveal`, `JourneyScreen` | 22 to 47 px |
| S9 | The search button appears while typing and pushes the page down. The "no kitchens" notice vanishes and returns when the radius changes. | `LocationPicker`, `LocationStep` | 54 px or more |

### Loading

| # | Cause | Where | Measured |
|---|---|---|---|
| L1 | All five tabs load at launch, so the account is fetched twice. | `CustomerShell` | 14 requests |
| L2 | Tabs show placeholders for data the app already has. | `AsyncView` | 1500 ms |
| L3 | The reviews request is created inside `build`, so every scroll past the photo, heart or tap sends it again and collapses the section. | `_ReviewsPreview` | 4 loads on one page |
| L4 | A filter or a heart rebuilds the loader, so a loaded list is replaced by placeholders. | `KitchenListingScreen` | 1920 ms |
| L5 | Meals, plans and order rules are fetched again on every visit to a step. | `CategoryStep`, `PlanStep`, `PaymentStep` | 9 requests |
| L6 | Launch waits for profile, then account, then kitchens. A saved order is checked with four requests in a row. | `loadAccount`, `_rebuild` | 1200 ms to Home |
| L7 | A failed pull to refresh replaces good content with an error page. Pulling to refresh within a minute does nothing. | `AsyncView`, `LiveApi` | |
| L8 | Signed-out customers always wait 1.6 s on the splash. | `SplashScreen` | 1600 ms |

### Rendering

| # | Cause | Where | Measured |
|---|---|---|---|
| R1 | Nearly every screen listens to the whole app state. One heart rebuilds all five tabs. | `context.app` | 2315 widgets |
| R2 | Photos are decoded at full size, even for a 60 px thumbnail. A kitchen's own upload can be any size. | `FoodImage` | 3.2 MB each for our own |
| R3 | Every loading photo runs its own shimmer animation and offscreen layer. | `FoodImage` | |
| R4 | Animations in hidden tabs keep running. | `CustomerShell` | |
| R5 | The Orders tab builds every order at once. | `OrdersScreen` | up to 50 cards |

### Meals

| # | Finding |
|---|---|
| M1 | Breakfast is offered in filters, kitchen cards, meal timings, order history and demo data, and is assumed for any kitchen without saved hours. |

### Interface

| # | Finding |
|---|---|
| U1 | The step indicator takes 60 px at the top of every ordering step, "STEP n OF 5" repeats it, and the Home card shows it a third time. |

### Small phones

| # | Finding |
|---|---|
| V1 | At 320 px wide: the kitchen page placeholder overflows by 118 px, "My Subscriptions", "Recommended" and the search hints are cut, and map labels overlap the map credit. |

## 2. What was changed

| Finding | Fix |
|---|---|
| S1 | Selection is painted over the card and takes no space. |
| S2, S7, S9 | Bars, buttons, chips and the search button keep one size in every state. The bar's line says what to choose until something is chosen. |
| S3 | The page scrolls only after a tap on a button that names the place: "Choose a start date", "Choose a time slot". |
| S4, S5, S6 | A press dims instead of shrinking. Bounces and shakes are gone; a wrong code turns red and vibrates. |
| S8 | Content and steps fade in place, once. |
| L1, R4 | A tab is built when first opened. Hidden tabs do not animate. |
| L2, L4, L5 | Answers are shared between screens for one minute (`lib/data/recent.dart`). Older answers are shown while new ones load. Prices and rules are checked again when the order is placed. |
| L3 | Reviews are requested once per page. |
| L6, L8 | Independent requests are sent together. The splash takes 900 ms. |
| L7 | A failed refresh keeps the page and shows a message. Pulling to refresh always asks the server. |
| R1 | Screens and small parts listen only to the values they show (`AppSelect`). |
| R2, R3 | Photos are decoded at the size shown, over a plain tint. |
| R5 | Order lists build only what is on screen. |
| M1 | The app offers lunch and dinner only (`MealSlot.offered`), even if a kitchen has breakfast saved. A breakfast-only kitchen shows as not taking orders. Old breakfast records keep their name. The kitchen app and admin panel no longer offer breakfast either. |
| U1 | The step indicator, the "STEP n OF 5" labels and the Home copy are gone. Steps, back and "Change" work as before. |
| V1 | Fixed. Every screen is now also tested at 320×568, and at 360×690 with 1.3× text. |

No new packages, no database changes.

## 3. Before and after

| Measurement | Before | After |
|---|---|---|
| Movement when selecting a plan | 777 px | 0 |
| Movement when selecting a kitchen, meal or slot | 2 px | 0 |
| Movement when choosing an address | 10.9 px | 0 |
| Movement of the bottom tabs | 13.9 px | 0 |
| Page height lost on the first selection | 32 px | 0 |
| Wallet switch on Payment (the price in the button changes digits) | 28 px | 12.6 px |
| Widgets rebuilt by one heart | 2315 | 51 |
| Placeholders after a filter and a heart | 1920 ms | 0 |
| Placeholders when opening the other tabs | 1500 ms | 0 |
| Launch to kitchens on Home, signed in | 1200 ms | 900 ms |
| Splash, signed out | 1600 ms | 900 ms |
| Requests: launch | 14 | 10 |
| Requests: kitchen page | 3 | 1 |
| Requests: going back over meals, plans and payment | 8 | 0 |
| Requests: whole visit | 30 | 14 |

## 4. Limits

- Times come from a simulated server with a fixed delay. They show round trips, not real network or phone speed.
- Processor, memory and frame times were not measured on a phone. R2 to R5 are fixed by design, not by measurement. To measure: `flutter run --profile` on a low-end Android phone, with the Performance and Memory views open.

Run again: `flutter test test/performance_test.dart --dart-define=MEASURE=true`
