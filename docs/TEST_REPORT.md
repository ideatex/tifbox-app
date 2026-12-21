# TIFBOX mobile app: functional, integration and workflow test report

**App:** `tifbox_app` (Flutter 3.44.8 / Dart 3.12.2, Material 3). Customer app (`lib/main.dart`) and Delivery Partner app (`lib/main_partner.dart`).
**Backend reviewed:** `F:\tifbox_updated` (Vite/React web app with a Supabase database and a Node/Express API in `server/index.js`).
**Date:** 20 Dec 2026

---

## 1. Summary

| | Result |
|---|---|
| Automated tests | **338 / 338 pass**: 294 screen-state tests, 27 business-logic tests, 17 end-to-end workflow tests |
| Static analysis | `flutter analyze`: no issues |
| Visual regression | 49 / 49 screens rendered at 390×844 |
| Defects found and fixed | **8** (1 critical, 3 high, 2 medium, 2 low) plus 1 release-config fix |
| Open blockers | **3 critical**: no backend connection, no sign-in security, no data persistence |
| **Deployment readiness** | **Not ready for real customers.** The app's screens and in-app logic work. It does not yet talk to the TIFBOX backend, so nothing a customer does reaches a kitchen. |

**What "pass" means here.** Every result below comes from the app's own code running against its built-in demo data layer (`lib/data/app_state.dart`, class `Api`). The app contains **no HTTP client and no connection to the TIFBOX API or Supabase**. So the results prove that the screens, navigation, validation and pricing logic behave correctly. They do **not** prove that orders, payments or subscriptions work end to end, because the backend half of every workflow does not exist in the app yet. Per the testing guidelines, no backend workflow is marked as passed.

---

## 2. Test environment and limits

| Item | Status |
|---|---|
| Test runner | Flutter widget-test engine (real app widgets, real gestures, Android-style system back) |
| Screen sizes covered | 360×690 (small Android), 390×844 (reference), 430×932 (large), and 1.3× system text size |
| Physical Android / iOS device | **Not available.** No device, emulator or AVD on this machine |
| Android APK / iOS build | **Not built.** The C: drive is full (about 209 MB free), so Gradle cannot run |
| Backend API | **Not run.** Starting `tifbox_updated/server` needs its `.env` secrets, which point at the live Supabase project. Those were deliberately not read or used. |
| Payment gateway sandbox | **Not applicable.** The app has Cash on Delivery only, and the web platform's Razorpay endpoints are marked deprecated |
| Push notifications, deep links | **Not testable.** Neither is implemented |

Each of these is an **environment limit, not an app defect**, except where section 8 says otherwise.

---

## 3. Inventory

### 3.1 Screens (49)

| Area | Screens |
|---|---|
| Onboarding and auth (8) | Splash, Onboarding, Welcome, Login, Register, OTP, Forgot password, Reset password |
| Location (2) | Location permission, Select location |
| Discovery (5) | Home, Kitchen listing, Search, Filter sheet, Kitchen detail |
| Ordering (6) | Menu, Meal details sheet, Plans, Cart, Address select, Checkout (+ COD confirm sheet) |
| Post-order (5) | Order success, Orders (Active/Past), Live tracking, Order details, Order history |
| Subscriptions (3) | My subscriptions, Subscription details, Hold/Resume |
| Account (9) | Notifications, Profile, Edit profile, Manage addresses (+ form), Favourites, My reviews, Rate order sheet, Help, Settings |
| Delivery partner (11) | Login/OTP, Dashboard, Assignments, Pickup details, Delivery details, COD collection, Success, History, Earnings, Profile |

### 3.2 Features and where their data comes from

| Feature | Data source in the app | Backend equivalent in `tifbox_updated` |
|---|---|---|
| Sign up / login / OTP | Simulated: any password of 8+ characters works, and any 6-digit OTP except `000000` | `POST /api/auth/send-otp`, `POST /api/auth/verify-otp` (Twilio), Supabase `signInWithPassword` / `signUp` |
| Location / serviceability | Hard-coded radius | `POST /api/location/check`, tables `zones`, `zone_areas` |
| Kitchens, menus, slots | `lib/data/mock_data.dart` | `GET /api/vendors`, `/api/vendors/featured`, `/api/vendors/:slug`, `/api/vendors/:id/meals`, `/api/vendors/:id/slots` |
| Plans and prices | Computed in the app | `GET /api/plans`, tables `plans`, `vendor_plans`, `vendor_prices` |
| Promo codes | Hard-coded `TIFBOX20`, `TIFBOX25` | Table `coupons` |
| Place order | Kept in memory only | `POST /api/order/create`, tables `orders`, `meals_ledger` |
| Payment | Cash on Delivery only | `GET /api/payment/verify-status/:orderId`, table `payments` (gateway deprecated) |
| Subscriptions, hold/resume | Kept in memory only | Table `subscriptions` (web client writes to it directly) |
| Addresses | Kept in memory only | Table `addresses` |
| Order tracking | Timer-driven demo | `GET /api/delivery/orders`, `POST /api/delivery/orders/update-status` |
| Partner assignments, pickup, COD | Kept in memory only | `/api/delivery/*`, `/api/vendor/orders/*`, tables `tiffin_handovers`, `duty_sessions` |
| Reviews, notifications, favourites | Kept in memory only | **No backend table or endpoint exists** |
| Wallet, pay-later credit, referrals | Not in the app | Tables `wallet_transactions`, `user_credits`, `monthly_credits`, `referrals` |

---

## 4. Screen-by-screen results

All 49 screens were rendered in three data states (**loaded, empty, error**) and at the three extra size/text settings above (294 tests).

| Check | Result |
|---|---|
| Renders without exceptions or layout overflow, every state | Pass, 49/49 |
| Loading skeleton → content | Pass |
| Empty state has a message and a next action | Pass |
| Error state has a message and **Try again**, and retry recovers | Pass (workflow test) |
| Small screen 360×690 | Pass after fixes made in the design pass (promo carousel, featured rail, partner cards) |
| 1.3× system text size | Pass after the same fixes |
| ₹ and ★ glyphs render | Pass (Noto Sans fallback bundled, because the brand fonts lack ₹) |
| Touch targets ≥ 48 dp; semantic labels on icon buttons, steppers, stars | Pass by inspection; star and stepper labels are used by the tests |

---

## 5. End-to-end workflow results (`test/flows_test.dart`)

Each workflow is driven through the real screens by tapping, typing, sliding and pressing system back. The result is then checked against app state, not just against what is on screen.

| # | Workflow | Result |
|---|---|---|
| 1 | Login: rejects a short password, then signs in and lands on Home | Pass (app logic) |
| 2 | Register: required-field errors → OTP → wrong code `000000` rejected → right code signs in | Pass (app logic) |
| 3 | Logout: confirm dialog → Welcome screen, session cleared | Pass |
| 4 | **Full order:** Home → kitchen → Select Meals → meal sheet → plan → cart → invalid promo rejected → `TIFBOX20` applied → address → checkout → COD confirm → "Order Confirmed!" → live tracking. The order total equals the cart total after discount, and the cart is emptied. | Pass (app logic) |
| 5 | Buy a weekly plan → it appears in My Subscriptions | Pass **after fix B1** |
| 6 | Removing the last cart item asks first; Cancel keeps it, Remove empties the cart | Pass |
| 7 | Kitchen detail: favourite toggles; Select Meals opens the menu | Pass |
| 8 | Past order → Rate (4 stars) → review saved; Reorder → cart refilled | Pass |
| 9 | Subscription Hold → On hold → Resume → Active | Pass |
| 10 | Address: short address rejected → add Hostel address → delete with confirm | Pass |
| 11 | Address with an invalid phone is not saved | Pass **after fix B6** |
| 12 | Notifications: Mark all read → unread count 0 | Pass |
| 13 | Android back on another tab returns to Home instead of closing the app | Pass |
| 14 | Network error state → Try again → content loads | Pass |
| 15 | Partner: accept one assignment, reject another | Pass **after fix B5** (crashed before) |
| 16 | Partner pickup: slider stays locked until every checklist item is ticked | Pass |
| 17 | Partner COD: short cash refused; exact cash marks the order delivered and adds it to collected cash | Pass |

**Business logic (`test/logic_test.dart`, 27 tests):** price formatting; cart totals by slot and quantity; quantity limits; kitchen switching; every promo rule; order creation and ID uniqueness; subscription creation; hold/resume; address default handling; logout; kitchen filters and sorting. All pass.

**"Pass (app logic)"** means the mobile side behaves correctly. The same workflow against the real backend is **untested**, because the app has no backend connection (see O1).

---

## 6. Backend, payments and subscriptions

| Area | Status | Notes |
|---|---|---|
| API integration | **Not implemented** | No HTTP package or API client, and no base URL or environment config |
| Database consistency | **Untestable** | Nothing is written to Supabase, so app data cannot be compared with database data |
| Authentication tokens | **Not implemented** | No JWT or Supabase session; no token refresh or expiry handling |
| Payments | COD flow works in the app | No gateway. Online payment, refunds, failed/duplicate payment and webhooks are untestable. The web platform has also retired Razorpay (`MockPayment` page), so the business needs to decide the online payment plan. |
| Subscriptions | Creation, hold and resume work in memory | Renewal, expiry, meals-ledger deduction and billing all live on the server and are untested |
| Taxes and fees | Not modelled | No GST line; delivery fee shown as FREE. Needs confirming against `vendor_prices` and system settings. |
| Coupons | Two hard-coded codes | The real system has a `coupons` table; codes must come from the server |

---

## 7. Device, performance and security

**Device compatibility.** Layout passes on small, reference and large Android sizes and at 1.3× text. Untested: real devices, Android versions, iOS, notches and gesture bars on hardware, low-memory kill and restore, poor-network behaviour against a real server.

**Performance (static review only; no device profiling was possible).**
- All periodic timers (OTP resend, promo carousel, tracking, partner accept countdown) are cancelled when their screens close. No leaks were found.
- Images load from the network with placeholders and precaching. Lists build lazily.
- Still to measure on a device: cold start, scrolling jank, memory, and battery during live tracking.

**Security.**

| Finding | Severity |
|---|---|
| Any credentials sign in; OTP is not verified with a server | Critical (O2) |
| No secure token storage, because no tokens exist yet | Critical (O2) |
| Release build signed with the debug key (`android/app/build.gradle.kts`) | High (O6) |
| Share links use `tifboxmeals.com` while the live domain is `tifbox.in` | Medium (O7) |
| No secrets in the mobile code base | Pass |
| Main AndroidManifest lacked the `INTERNET` permission, so release builds could not reach any API | **Fixed (B9)** |

---

## 8. Defects found and fixed

| ID | Screen / area | Steps to reproduce | Expected | Actual (before fix) | Severity | Evidence | Fix |
|---|---|---|---|---|---|---|---|
| B5 | Partner → Assignments | Open Assignments → tap **Accept Order** (or Reject) | Order moves to Active | App throws `UnsupportedError: Cannot modify an unmodifiable list`, and the partner cannot accept any order | **Critical** | flows test #15 | `partner_state.dart`: copy the seed list into a growable list |
| B1 | Checkout → Subscriptions | Choose any weekly/monthly plan → place order → open Plans tab | New subscription listed | No subscription created, so the customer paid for a plan they cannot see or manage | High | logic test; flows test #5 | `app_state.dart`: `placeOrder` creates a subscription for plan purchases |
| B2 | Orders | Place many orders in one session | Unique order IDs | IDs came from a random number and could repeat | High | logic test (60 orders) | IDs are now sequential after the highest existing ID |
| B3 | Plans / Cart | Apply `TIFBOX25` on a weekly plan → switch to Single Order | Promo removed with a notice | 25% discount stayed on a single order | High | logic test | `setPlan` drops promos that no longer qualify, and the user sees a snackbar |
| B4 | Cart → Promo | Choose a weekly plan → apply `TIFBOX20` | Rejected ("single orders only", as the offer text says) | Discount applied to plans | Medium | logic test | One `promoError` rule set is used for apply and for plan changes |
| B6 | Profile → Addresses | Add address → phone `abc` → Save | Validation error | Saved with an invalid phone, so the rider could not call | Medium | flows test #11 | Phone validator (Indian mobile, +91 optional) |
| B7 | Profile → Addresses | Delete the default address | Another address becomes default | No default left; checkout had no address | Low | logic test | Promote the first remaining address |
| B8 | Subscriptions | Act on a subscription that no longer exists (stale screen) | Nothing happens | `RangeError` crash | Low | logic test | Early return when the ID is not found |
| B9 | Android release config | Build a release APK and call any API | Network works | `INTERNET` permission only in debug/profile manifests | Medium (latent) | Manifest review | Permission added to `src/main/AndroidManifest.xml` |

Defects fixed in the earlier design pass (₹/★ glyphs missing; overflow at 360 px and 1.3× text in 5 places) remain covered by the screen tests.

**Regression after all fixes:** `flutter analyze` is clean, `flutter test` passes 338/338, and all 49 screenshots regenerated. No existing test had to be changed to pass.

---

## 9. Open issues (not fixed; each needs a decision or a larger piece of work)

| ID | Issue | Severity | What it needs |
|---|---|---|---|
| O1 | No backend integration: every screen reads demo data | **Critical** | An API layer (HTTP + Supabase client) that replaces `Api` in `app_state.dart`. The screens already load through one `AsyncView` pattern, so they need little change. |
| O2 | Auth is simulated; no real OTP, password check or session | **Critical** | Wire to `/api/auth/send-otp` and `/verify-otp` or Supabase auth; store the session in secure storage |
| O3 | Nothing persists: closing the app loses orders, cart, addresses and login | **Critical** | Comes with O1; plus a local cache for the cart and session |
| O4 | No online payment | High | Business decision; the web app has also retired Razorpay |
| O5 | Reviews, notifications and favourites have no backend | High | New tables/endpoints, or hide these features for launch |
| O6 | Release signed with the debug key; no store signing | High | Release keystore and signing config |
| O7 | Domain mismatch in share links (`tifboxmeals.com` vs `tifbox.in`); package id `com.tifboxmeals.tifbox` | Medium | Confirm the brand domain and package id before the first store upload (the id cannot change later) |
| O8 | GST and delivery fee not modelled | Medium | Take both from the server price response |
| O9 | Promo codes hard-coded | Medium | Read from `coupons` |
| O10 | No push notifications or deep links | Medium | FCM/APNs and an app-links setup |
| O11 | Wallet, pay-later credit and referrals exist on web, not in the app | Low | Product decision |

---

## 10. Untested items and why

| Item | Reason |
|---|---|
| Real API calls, database writes, data consistency | App has no backend client (O1); the backend needs production secrets to run |
| Online payments, refunds, gateway failures | No gateway in the app or on the current web platform |
| Physical devices, OS versions, iOS | No device or emulator available; C: drive full, so no build |
| Push notifications, deep links, background restore | Not implemented |
| On-device performance and battery | No device |
| Multi-user and concurrency (two partners accepting one order) | Server-side behaviour; no server connection |

---

## 11. Deployment readiness

**Verdict: not ready for real customers.**

The mobile front end is in good shape: all 49 screens work in every state and size tested, the core ordering, plan, subscription and partner workflows behave correctly, and the 8 defects found are fixed with tests that guard against regressions. However, the app is a fully working front end on demo data. Before release it needs, in order:

1. The API layer and real authentication (O1, O2, O3).
2. Then a second round of this test plan against a **staging** Supabase project with dedicated test accounts.
3. Store signing and the domain/package-id decision (O6, O7).
4. A device pass on at least one low-end and one current Android phone.

### How to re-run

```bash
cd tifbox_app
flutter analyze
flutter test                      # 338 tests: screens, logic, workflows
flutter test test/flows_test.dart # workflows only
flutter test tool/shots_test.dart # screenshots → build/shots
```
