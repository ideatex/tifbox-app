# TIFBOX Mobile — Design Specification

> **Section 14 (v8) is the current design.** Where sections 1–13 name other colours, fonts, icons, sizes or screen layouts, section 14 wins.

Flutter Material 3 · Android-first · primary artboard **390 × 844**
Customer app (`lib/main.dart`) and Delivery Partner app (`lib/main_partner.dart`) share one design system (`lib/core`).

Source of truth for brand: the TIFBOX website screens (tailwind config in the supplied screen file). Every token below is copied from it; the app adapts layout and interaction for touch, not the brand.

---

## 1. Design principles

| Keep from the website | Improve for mobile |
|---|---|
| Terracotta + espresso on warm cream | Thumb-zone CTAs in sticky footers |
| Radio Canada Big headlines, Red Hat Text body | 48 dp minimum touch targets everywhere |
| 16 px card radius, soft warm shadows | Docked white bottom navigation instead of top nav |
| Kitchen card anatomy (photo, offer, name, verified, rating, slots, Order Now) | Swipeable photo carousels, sticky search, pull-to-refresh |
| Flow: kitchen → slot → thali → plan → COD | Step progress, one primary action per screen, skeleton loading |

Food-first: photos lead every kitchen and meal surface. Kitchen-first: the verified home kitchen is the unit of trust, so the verified seal and FSSAI badge appear on every kitchen surface. Subscription-first: plans are offered on Home, the kitchen detail, the menu and the cart.

---

## 2. Design system

### 2.1 Colour (`TColors`)

| Role | Hex | Use |
|---|---|---|
| primary | `#A23700` | Primary buttons, links, active nav, selected borders |
| primaryContainer | `#C84B0F` | Logo tile, progress on dark |
| espresso | `#251208` | Dark promo/hero cards, photo pills |
| espresso gradient | `#4A2511 → #1C110C` radial, top-right | Promo banner, live tracking, COD sheet |
| secondaryContainer | `#FFDBCE` | Selected chips, "open now" slot, selected chips |
| onSecondaryContainer | `#5A1B00` | Text on peach |
| success | `#1E7A46` | Verified seal, veg mark, rating block, completed steps |
| warning | `#9A4A00` | On hold, scheduled, tiffin to collect |
| error | `#BA1A1A` | Errors, destructive actions |
| nonVeg | `#B3261E` | Non-veg mark |
| tertiary / tertiaryContainer | `#005BB0` / `#DDE9FB` | Information, offers in Alerts, keyboard focus ring |
| canvas | `#FFFFFF` | Browsing screens |
| surfaceLow | `#FAF5F2` | Cart, orders, plans and account screens |
| primaryTint / successTint | `#FFF7F3` / `#F2FAF5` | Selected or unread card / applied offer |
| disabled / onDisabled | `#EFE2DA` / `#8C7167` | Buttons and chips that cannot be used |
| surface | `#FFFFFF` | Cards, sheets, nav bar |
| surfaceContainer | `#F5ECE6` | Icon wells, neutral chips, skeleton base |
| outlineVariant | `#E6D8D1` | Borders, dividers |
| onSurface / onSurfaceVariant | `#251914` / `#594139` | Primary / secondary text |

Contrast: body text `#251914` on `#FAF5F2` ≈ 15:1; secondary `#594139` on white ≈ 9:1; white on primary `#A23700` ≈ 6.4:1 (all pass WCAG AA).

### 2.2 Typography (`TText`)

| Token | Font | Size/Line | Weight | Use |
|---|---|---|---|---|
| display | Radio Canada Big | 28/34, −0.5 | 700 | Screen heroes (Welcome, Success) |
| headlineLg | Radio Canada Big | 24/30 | 700 | Large app bars, kitchen name |
| headline | Radio Canada Big | 20/26 | 700 | Greeting, prices in footers |
| headlineSm | Radio Canada Big | 18/24 | 600 | App bar titles, card headings |
| sectionTitle | Radio Canada Big | 16/22 | 600 | Section headers |
| cardTitle | Radio Canada Big | 15/20 | 600 | Kitchen/meal names in cards |
| titleMd / titleSm | Red Hat Text | 15/20, 14/18 | 600 | Row titles |
| body / bodySm | Red Hat Text | 14/20, 12/16 | 400 | Body, captions |
| label | Red Hat Text | 12/16 | 600 | Buttons (small), chips, badges |
| caption / micro | Red Hat Text | 11/14, 10/12 | 500 / 700 | Meta lines / counters (smallest allowed) |
| overline | Red Hat Text | 11/14, +0.8 | 700 | "LIVE NOW", "LUNCH SLOT" |
| mono | Source Code Pro | 12/16 | 600 | Order IDs, timestamps |

Emphasis inside a role uses `.medium` (600) or `.strong` (700), never a new size.

Text scales with system settings, capped at 1.3× so cards keep their layout.

### 2.3 Spacing, radius, elevation

- Spacing (`TSpace`): 2 · 4 · 8 · 12 · 16 · **20 page margin** · 24 · **28 between Home sections**.
- Radius (`TRadius`): **8** ADD, rating block, thumbnails · **12** buttons, inputs, search · **16** cards and photos · **24** sheets, dialogs, hero panels · pill for chips, badges and segmented controls.
- Shadows (`TShadow`): `soft` resting cards and header buttons · `lifted` floating over content (ADD on a photo, cart bar, map button) · `up` bottom navigation. Buttons and espresso cards are flat or `soft`.
- Borders: white cards, icon buttons and dividers use the 1 px `hairline` (`#EFE5DF`).
- Icons (`TIcon`): 14 · 16 · 20 · 24 · 32 · 48.

### 2.4 Components (`lib/core/widgets`)

| Component | Variants / states | Notes |
|---|---|---|
| **TButton** | primary, secondary (outline), tonal, espresso, text, danger, success · 52 / 44 / 36 high · loading · disabled · `trailingText` price-in-button | 12 corners at every size, flat. Disabled is the solid `disabled` pair. Loading swaps the label for a spinner without resizing. |
| **TSegmented** | primary, `tonal` (second control under a primary one), per-segment `enabled`, count badge | Sliding thumb (240 ms). |
| **TSwitchTile · TCheckTile · OptionRow · TRadioMark · TCheckMark** | on, off, disabled | The whole row is the 48 dp target. |
| **TSelectCard** | idle, selected, unavailable | Address, plan and payment. Selected = terracotta border + faint tint + filled radio. |
| **TNotice** | neutral, success, warning, error, optional title | Messages that stay true. Snackbars are for things that just happened. |
| **TProgressLine · TProgressRing** | any colour | Fill animates once; instant under reduced motion. |
| **TIconButton** | filled (white + soft shadow) / plain · dot badge · count badge | 40 visual, 48 touch. |
| **FavoriteButton** | on / off | Heart bounce 1 → 1.35 → 0.9 → 1, 420 ms. |
| **TCard / EspressoCard / ExpandableCard** | tappable, bordered (selected), tinted | Expandable: AnimatedSize + 180° chevron. |
| **KitchenCard** (+ Featured, Row variants) | with/without offer, favourite on/off | See §3.13. |
| **MealCard** | idle, in cart (terracotta stepper), unavailable | ADD turns into − n + in place. |
| **TBadge** | offer, status (Active/On Hold/Live), tone: brand, success, warning, error, neutral, espresso, peach, info | Uppercase for offers/status. |
| **RatingPill** | block (green, white text) / inline (★ 4.9 (420)) | |
| **VerifiedBadge · VegMark · DietBadge** | veg, non-veg, both | FSSAI-style square with dot/triangle. |
| **SlotTag** | available / unavailable (struck through) | Keeps card height stable. |
| **TChip** | idle, selected (check, or ✕ for quick filters), disabled | 38 high. |
| **Inputs** | TTextField (label above), PasswordField, phone (+91), SearchLauncher, TSearchField, OtpInput (6 boxes, shake on error), QuantityStepper | States: idle, focused, helper, error, success, disabled. Search bar and search field share one shape. |
| **Bottom sheet** `showTSheet` | title, subtitle, close, scrollable | 24 px top radius, drag handle, keyboard-safe. |
| **Dialog** `showTConfirm` | default / destructive | Icon well + title + message + actions. |
| **Snackbar** `showTSnack` | info, success, error (+ optional action) | Floating espresso bar, tone icon. |
| **ImageCarousel** | 1–5 photos, dots, "1/3" counter, bottom scrim, overlay slots | Used by kitchen card and detail hero. |
| **TBottomNav** | 5 items, count badges | Docked, white, 62 high; a terracotta marker slides to the active tab. |
| **StickyBar** | CTA footer with optional top line | Safe-area aware. |
| **TrackingTimeline · SegmentProgress** | done / current (pulsing) / pending | 8 stages. |
| **Shimmer + SkeletonBox, KitchenCardSkeleton, ListSkeleton** | | One animation per screen. |
| **EmptyState · ErrorState · AsyncView** | loading → data / empty / error, pull-to-refresh | Every data screen uses AsyncView. |
| **SuccessCheck · Shake · PulseDot · SlideToConfirm** | | Micro-interactions (§5). |

Navigation components: TAppBar (circular back, title + subtitle, actions), SliverAppBar with collapsing carousel (kitchen detail), pinned search header (Home), StepProgress (order flow, partner flow).

Icons: Material Symbols Rounded via Flutter `Icons.*_rounded`, matching the website's Material Symbols.

---

## 3. Customer app — screens

> **Changed by §13.** Welcome, Onboarding, Location Permission, the map, Menu, Cart, Checkout and guest browsing were removed, and the ordering screens below were replaced by the five steps in §13.

Bottom navigation (signed-in shell): **Home · Orders · Plans (Subscriptions) · Alerts (Notifications) · Profile**. Labels are shortened to fit 78 px tabs at 390 wide; screen-reader labels use the full names. The Kitchens tab from the website moves to Home ("See all") because the brief asks for Notifications in the bar.

Guest browsing: Welcome → onboarding → location → Home works without an account. Login is requested at **Place Order** (and from Welcome/Profile), so first-time users see food before a form.

Every data screen has the three states below unless noted. Preview them from **Settings → Preview screen states** (Normal / Slow loading / Empty / Error).

---

### 3.1 Splash
- **Purpose:** Brand moment while the session and location load.
- **Layout:** Full-bleed espresso radial gradient · centred 96 px terracotta logo tile (bento icon) · "TIFBOX" display · "Homemade tiffin delivery" · bottom: animated 3-dot loader + "Finding nearby kitchens...".
- **Hierarchy:** Scaffold › Gradient › Column(Logo, Wordmark, Tagline, Spacer, Loader, Caption).
- **Navigation:** Auto after 2.2 s → Welcome (new user) or Home (signed in).
- **Interactions:** Logo elastic scale-in, wordmark fade.
- **Loading / Empty / Error:** It is the loading state. If bootstrapping fails, continue to Welcome; Home shows its own error state.

### 3.2 Welcome
- **Purpose:** Value proposition and entry.
- **Layout:** Logo + "Sign in" link · full-width food photo (24 radius) with floating "Verified Home Kitchens" card · display headline "Wholesome home food, every single day." · body · primary "Get started →".
- **Navigation:** Get started → Onboarding · Sign in → Login.
- **Interactions:** Floating card slides up on entry.
- **States:** Static. If the image fails, branded food art is shown.

### 3.3 Onboarding (Discover Kitchens · Choose Meals)
- **Purpose:** Explain verified kitchens, then slots/thalis/plans/COD.
- **Layout:** Page dots + Skip · PageView of two pages (visual, headline, body) · footer Back (hidden on page 1) + Next/Continue.
- **Hierarchy:** Page 1 visual is a mini kitchen card (Within 5 km, Verified, rating). Page 2 shows slot tiles and thali chips.
- **Navigation:** Swipe or Next · Continue/Skip → Location Permission.
- **States:** Static.

### 3.4 Location Permission
- **Purpose:** Get GPS to find kitchens in the delivery radius.
- **Layout:** Back · Step 1 of 2 progress · animated radar rings around a terracotta pin · "Allow location access" · reasons (1–10 km radius, accurate doorstep & tiffin pickup) · primary "Allow location access" · text "Enter location manually".
- **Navigation:** Allow → system prompt → Select Location (GPS) · Denied → snackbar with "Enter manually" action · Manual → Select Location (search focused).
- **Interactions:** Radar pulse loops; button shows spinner while the system prompt is open.
- **Error:** Permission denied permanently → snackbar explains, manual entry stays available.

### 3.5 Select Delivery Location (map)
- **Purpose:** Confirm the exact drop point.
- **Layout:** Full-screen map · top: back + search field · centre pin with "Deliver here" label · "Current location" pill · bottom sheet: selected address, area · pincode · kitchens available, "Flat / House No. & Landmark" field, "Confirm location".
- **Navigation:** Confirm → Home (first run) or back to caller.
- **Interactions:** Dragging the map lifts the pin ("Release to set") and the address skeleton shimmers while reverse-geocoding.
- **Loading:** Address skeleton. **Empty:** "No kitchens deliver here yet". Keep confirm enabled but warn. **Error:** Geocoder fails → keep the last address and show a snackbar.
- **Flutter:** Replace `_MapPainter` with `GoogleMap` (custom cream map style), `onCameraIdle` → reverse geocode.

### 3.6 Login
- **Layout:** Back · logo · "Welcome back" · body · Mobile Number or Email · Password (show/hide, "Forgot password?" in label row) · primary "Login to TIFBOX" · secondary "Login with Mobile OTP" · footer "New to TIFBOX? Create an account".
- **Navigation:** Success → Home, or returns to Checkout when opened as a gate · OTP → OTP screen · Forgot → Forgot Password · Create → Registration.
- **Interactions:** Inline validation on submit with haptic; button loading.
- **Error:** Field errors inline; server errors as error snackbar.

### 3.7 Registration
- **Layout:** "Create Account" bar · "Join TIFBOX" · Full Name · Mobile (+91 prefix, 10 digits) · Email (optional) · Password (min 8) · terms checkbox with links · "Create Account & Verify OTP" · "Already have an account? Sign in".
- **Navigation:** → OTP (phone).
- **States:** Validation inline; CTA disabled until terms accepted.

### 3.8 OTP Verification
- **Layout:** SMS icon well · "Enter 6-digit OTP" · "We sent a code to +91 …" + "Change number" · 6 OTP boxes · resend countdown (00:30 → "Resend OTP") · sticky "Verify & Continue".
- **Interactions:** Auto-advance boxes, paste/SMS autofill (`oneTimeCode`), auto-submit on the 6th digit, active box ring.
- **Error:** Wrong code → boxes turn red, shake, haptic, "Incorrect code. 2 attempts left." (demo: any code except `123456`).

### 3.9 Forgot Password
- **Layout:** Lock-reset icon · "Find your account" · Mobile or Email · sticky "Send Reset Code".
- **Navigation:** → OTP (reset mode) → Reset Password.

### 3.10 Reset Password
- **Layout:** "Create new password" · New Password · Confirm Password · live checklist (8+ chars, contains number, passwords match) · sticky "Update Password & Login" (enabled when valid).
- **Navigation:** → Home with success snackbar.

### 3.11 Home
- **Purpose:** Discover kitchens and start an order in as few taps as possible.
- **Layout (top → bottom):**
  1. Location header: peach icon well, "Deliver to · within 5 km" label, "**Home** · address ▾" (1 line) · Favourites · Cart (count badge).
  2. Greeting "Good afternoon, Aarav" (headline-lg, time-aware) + "What tiffin are you craving today?"
  3. **Pinned** search launcher + espresso filter button (stays on top while scrolling).
  4. Promotional banner carousel (88% width peek, auto-advance 5 s, dots): espresso "FIRST TIFFIN OFFER", terracotta "TRIAL PACK", espresso "HEALTHY WEEK".
  5. Available Meal Slots: 3 tiles. The current slot is peach with a pulsing "Open now".
  6. Categories **4 × 2 grid** of circular tiles (all visible, no sideways scroll): Student Thali, Office Thali, Healthy, Pure Veg, Top Rated, Offers, South Indian, North Indian.
  7. Recently Ordered rail (only if history exists) with "Reorder".
  8. Featured Kitchens rail (264 px cards).
  9. Offers rail: coupon cards, tap to copy code.
  10. Nearby Kitchens: full KitchenCards (first 3) + count subtitle.
  11. Popular Kitchens: compact rows sorted by orders.
  12. "Explore all N kitchens".
- **Navigation:** Location → Change Location · Search → Search · Filter → Filter sheet → Listing · Slot/Category → filtered Listing · Card → Kitchen Detail · Order Now → Menu · Cart → Cart.
- **Interactions:** Pull to refresh, staggered card press, favourite bounce, banner swipe.
- **Loading:** Full-page skeleton matching the layout. **Empty:** "No kitchens in your area yet" + "Change location". **Error:** Offline illustration + "Try again", pull to refresh.

### 3.12 Kitchen Listing (Nearby Kitchens)
- **Layout:** App bar "Nearby Kitchens" / "Verified kitchens within 5 km" + Search + Filter (badge = active filters) · quick filter chips (All, Pure Veg, Rating 4.5+, Offers, Breakfast, Lunch, Dinner) · result count + sort · KitchenCard list.
- **Variants:** "Saved Kitchens" (favourites only), category title.
- **Interactions:** Chips toggle instantly; cards fade/rise in, staggered.
- **Loading:** 3 KitchenCard skeletons. **Empty:** "No kitchens match these filters" + Reset (favourites: "No saved kitchens yet"). **Error:** standard.

### 3.13 Kitchen Card (component)
Mobile version of the website card, enhanced:
- **Photo area (176 h):** swipeable 3–5 photo carousel · offer badge top-left (or FREE DELIVERY) · favourite top-right · distance pill bottom-left · dots centre · "1/3" counter bottom-right · bottom scrim.
- **Body:** Name (headline 17) + verified seal · veg mark + "Cuisine · Diet" · rating block + review count (right) · dashed divider · slot tags B/L/D (unavailable struck through) · "from ₹99/meal" · **View Plans** (secondary) + **Order Now →** (primary).
- **Interactions:** Card press scale 0.985 → detail (Hero photo transition). Order Now starts the cart → Menu.
- **Accessibility:** Whole card announced as "Name, cuisine, diet, rated 4.9, 1.2 km away".

### 3.14 Search
- **Layout:** Back + autofocus search field (clear button) · idle: Recent Searches chips + "Clear all", Suggestions list · typing (300 ms debounce): "Matching Meals & Kitchens" mixing KitchenRows and meal rows (veg mark, kitchen, price, slots).
- **Empty:** "No results for 'x'" with tips. **Loading:** list skeleton. **Error:** compact error with retry.

### 3.15 Filter & Sort (bottom sheet)
- **Layout:** Sort By chips · Distance slider 1–10 km + value badge · Dietary (Pure Veg / Non-Veg / Both) · Meal Slots · Cuisine & Rating · footer Reset + "Show N Matching Kitchens" (live count; disabled at 0).
- **Interactions:** Count updates as you change filters.

### 3.16 Change Location
- **Layout:** Search launcher → map · "Use Current Location" row · Discovery Radius chips (2/5/8/10 km) + caption · Saved Addresses (radio cards) · sticky "Confirm Location".
- **Empty:** No saved addresses → inline empty state.

### 3.17 Kitchen Detail
- **Purpose:** Build trust and start an order or plan.
- **Layout:**
  1. Full-bleed 300 h photo carousel (Hero from card). A floating top bar (back · share · favourite) sits over the photo and turns solid with the kitchen name once scrolled.
  2. **Info card overlapping the photo by 56 px** (radius 20): offer badge · name + verified · diet · cuisine · distance · three stats split by hairlines: **Rating** ★ 4.9 (420) → Reviews · **Delivery** 25–35 min · **Thali from** ₹99/meal · FSSAI badge.
  3. Address row with "Directions" · **WhatsApp** (green) + **Call Kitchen**.
  4. **Segmented jump bar: Meals · Plans · Reviews · About** (scrolls to the section under the top bar).
  5. Menu: segmented Breakfast/Lunch/Dinner → MealCards for that slot.
  6. Subscription Plans: Trial, Weekly, Half Monthly, Monthly with "from" prices; "Save 18%".
  7. Customer Reviews: 2 previews + "See all 420".
  8. About Kitchen (3 lines, "Read more") + trust chips · Daily Meal Timings.
  9. Similar Kitchens rail.
  - Sticky footer: **View Plans** (scrolls to plans) + **Select Meals →**.
- **Loading:** Hero + header skeleton. **Error:** full-screen error with retry. **Empty:** menu slot with no meals → inline "Not served in this slot".

### 3.18 Choose Meal Slot + Choose Meal Type (Menu & Meal Selection)
- **Purpose:** Steps 1–2 of the order flow.
- **Layout:** "Select Meals" / kitchen · StepProgress (Slots · Meals · Plan · Checkout) · **1. Choose meal slots**: 3 toggle cards (multi-select, check badge, time, "Not served" disabled) + "Multi-slot enabled" · **2. Choose your thali**: chips All / Student / Office / Healthy · MealCards (tag, veg, name, price, kcal, description, slot tags, photo, stepper).
- **Tap a thali → Meal details sheet** ("make it your way"): photo · veg mark, tag, price, kcal · *What's in your tiffin* checklist · **Deliver in** slot chips (required) · quantity per slot · **Add to cart / Update cart ····· ₹270** (or Remove from cart when no slot is chosen). Writes straight to the cart; snackbar "Added 2 × Office Thali".
- **Sticky bar:** **Choose plan · 2 meals ····· ₹270**. With no meals: "Add a thali to continue".
- **Interactions:** Selecting a slot adds already-chosen meals to it; "+ Add" morphs to stepper; total animates.
- **Empty:** No kitchen in cart → "Pick a kitchen first".

### 3.19 Choose Plan
- **Layout:** StepProgress 3/4 · info banner ("You picked Lunch & Dinner, so Two Time plans apply") · **Single Order** row · **Trial** row (3-Day Starter ₹299; disabled for more than one slot) · Weekly / Half Monthly / Monthly groups, each One / Two / Three Time tiles (price, meals, ₹/meal). The matching tile is selectable; others are dimmed with guidance · benefits card (hold anytime, COD, steel tiffin).
- **Sticky:** plan summary line + **Continue to cart ····· ₹1,590**.
- **Interactions:** Selected tile fills terracotta; tapping a dimmed tile shows a snackbar with a "Change" action.

### 3.20 Customer Reviews
- **Layout:** Rating summary (4.9, stars, verified orders, animated distribution bars) · star filter chips · review cards (initials, name, rating, thali · plan · time, quote).
- **Empty:** "No reviews yet". Filtered empty: "No reviews with this rating".

### 3.21 Cart / Order Summary
- **Layout:** "FROM" kitchen card (+ Add more) · Plan summary (peach, "Change") · items grouped by slot ("LUNCH SLOT · 12:30 PM"): photo, veg mark, name, line price, light stepper · **inline promo**: code field + Apply (enabled once typed) + "See all offers" sheet; applied state is a green card with savings and ✕ · Bill Summary · COD note.
- **Sticky:** **Select delivery address ····· ₹270**.
- **Interactions:** Removing the last item asks for confirmation; invalid promo shakes the field with an inline error.
- **Empty:** "Your cart is empty" + Browse kitchens.

### 3.22 Delivery Address
- **Layout:** "+ Add New" · StepProgress 4/4 · address radio cards (label, default, line, phone) · Delivery Instructions quick chips (Ring bell once, Leave at security, Call on arrival, Keep steel tiffin outside) + textarea (160 chars).
- **Sticky:** **Proceed to checkout ····· ₹270** (disabled without an address).
- **Empty:** "Add a delivery address" + add (opens address sheet).

### 3.23 Checkout (COD)
- **Layout:** Delivering-to card (address, notes, Change) · Selected Meals card (slot · thali, slot time, stepper) + plan line (Change plan) · Payment Method: Cash on Delivery (selected, only option) + note · promo · Price Summary.
- **Sticky:** "Pay in cash when your tiffin arrives" + **Place order ····· ₹216**.
- **Flow:** Place → login gate if needed → **COD Confirmation** → place → Order Success.
- **Error:** Placement fails → error snackbar with Retry; the cart is kept.

### 3.24 COD Confirmation (bottom sheet)
- **Layout:** Espresso card "Cash to keep ready ₹216" · 3 reassurance rows (partner collects at door, exact change, receipt in app) · checkbox "I will keep ₹216 cash ready" · **Confirm & Place Order** · Go back.

### 3.25 Order Success
- **Layout:** Animated success check with confetti ring · "ORDER #TFB-8492" badge · "Order Confirmed!" · "{Kitchen} has received your Lunch & Dinner order." · summary (payment, plan, each slot window, deliver to) · **Track Live Order** · **Back to Home**.
- **Navigation:** The stack is cleared to Home, so Back never returns to checkout.

### 3.26 My Orders (tab)
- **Layout:** Large title · **segmented Active (count) | Past** · Active: LIVE NOW expandable live cards (#id · LIVE pulse, status badge, kitchen, meals · COD, per-slot stage + time + 8-segment progress; expanded: timeline + Order Details + Track Live) and UPCOMING compact cards · Past: compact **PastOrderCard**s (photo, kitchen, date · meals, status, total) with **Reorder | Rate order** split actions, plus "Filter by meal slot" → Order History.
- **Empty:** no orders at all → "No orders yet"; empty tab → inline compact empty state.

### 3.27 Order Details
- **Layout:** #id · placed time · help · kitchen card (status, call) · Items Ordered by slot · Delivery Address · Payment (item total, fee, promo, cash payable/paid).
- **Sticky:** Live → **Track Live Progress (Lunch & Dinner)** · Completed → **Rate Meal** + **Reorder**.
- **Error:** "Order not found".

### 3.28 Track Order (Live Tracking)
- **Layout:** Segmented slot switcher (Lunch · 6/8 | Dinner · 2/8) · espresso status card (slot · thali, current stage, ETA · partner, progress) · route strip (kitchen → rider → home) while on the way · **rider card** (initials, name, rating, call + WhatsApp chat) until delivered · **timeline of 8 stages with timestamps**: Order Placed → Vendor Accepted → Preparing → Order Ready → Handed Over → Order Picked Up → Delivered → Tiffin Returned · tiffin return reminder · links to order details and kitchen.
- **Interactions:** Current stage pulses; steps animate in; new stages arrive with a haptic tick (live updates via socket/FCM; the demo advances every 4 s for new orders).
- **Error:** "Order not found" with retry.

### 3.29 Order History
- **Layout:** Slot filter chips · PastOrderCards (same component as the Orders Past tab).
- **Rate Meal sheet:** 5 animated stars + label, quick tags, optional text, Submit (disabled until rated).
- **Empty:** "No past orders".

### 3.30 My Subscriptions (tab)
- **Layout:** Large title + "+ New Plan" · subscription cards (status badge, #id, plan name, kitchen · meal, slot tags, animated usage ring "9/14", meals left · end date or resume date, Hold / Resume Now + Details) · hold tip.
- **Empty:** "No tiffin plans yet" + Explore plans.

### 3.31 Subscription Details
- **Layout:** Espresso hero (SUB #, status, plan, kitchen, meals remaining, valid until, progress) · Daily Meal Slots · Upcoming Deliveries strip (7 days; held days amber) · Delivery Address.
- **Sticky:** **Hold or Resume Plan** / **Resume Plan Now**.

### 3.32 Hold / Resume Plan
- **Layout:** Green info "Skipped meals extend validity" · Hold From → Resume On date boxes (date-range picker) · Slots to Pause chips · Reason · summary (duration, meals skipped, new validity).
- **Sticky:** **Confirm Hold Dates** (+ "Resume Plan Immediately" when on hold).

### 3.33 Notifications (tab)
- **Layout:** Large title + "Mark all read" · NEW / EARLIER groups · tiles (tinted icon by type: order, offer, tiffin, plan; title, time, 2-line body, unread dot). Swipe left to delete, with Undo.
- **Empty:** "You're all caught up".

### 3.34 Notification Details
- **Layout:** Large icon · ORDER # · time · headline · body · COD reminder card (order type).
- **Sticky:** Track Live Order / Explore Weekly Plans / Back. Opening marks it read.

### 3.35 Profile (tab)
- **Layout:** Profile card (initials, name, phone, email, edit) or a sign-in card for guests · **espresso summary card** with three tappable stats (active plans, delivered, saved kitchens) · Account list with right-aligned values ("2 saved", "1 active") (Addresses, Subscriptions, Orders, Saved Kitchens, Reviews) · Support list (Help & Support, Settings) · **Log Out** (danger) · version.
- **Edit profile sheet:** name, email, phone (locked).

### 3.36 Manage Addresses
- **Layout:** Address cards (icon, label, Default / Set Default, line, phone, Edit, Delete with confirmation) · sticky **+ Add New Address**.
- **Address sheet:** Pick on map · Save as chips (Home/Office/Hostel/Other) · full address (validated) · phone · default switch · Save.
- **Empty:** "No saved addresses".

### 3.37 My Reviews
- **Layout:** Review cards with kitchen name, rating, thali · date, quote. **Empty:** "No reviews yet" + Rate past orders.

### 3.38 Help & Support
- **Layout:** Two action cards: WhatsApp Support (replies in 2 mins), Call Helpline (7 AM – 10 PM) · FAQ expandable cards (pause plan, tiffin collection, payment methods, multi-slot, verification).

### 3.39 Settings
- **Layout:** Notifications switches (Order Status Alerts, Tiffin Return Reminders, Promotional Offers) · Account (Change Password, Language, Terms, App Version) · Design & QA section (state preview, Design System gallery, Partner app; remove in release) · Log Out.

---

## 4. Delivery Partner app — screens

> Replaced on 2026-12-28. The rider app now shows only data from the database. See [STAFF_APPS.md](STAFF_APPS.md).

Same tokens, more espresso and larger targets for use on the move. Bottom navigation: **Dashboard · Today · Assigned · History · Profile**. Irreversible actions use **Slide to confirm**.

### P1 Login
- Espresso header (logo + PARTNER badge, rider icon, "Deliver happiness, one tiffin at a time.") · registered mobile (+91) · Send OTP → inline OTP step (6 boxes, change number) · "Apply to deliver".
- **Error:** unregistered/invalid number inline; wrong OTP shakes.

### P2 Dashboard
- Greeting, partner ID, rating, alerts dot · **Online/Offline** card (pulsing dot, switch) · **Next task** espresso card (pickup or drop, address, km, window, COD) · stats grid (deliveries x/y, COD collected, earnings, tiffins collected) · Today by slot (progress per slot) · COD-to-collect warning.
- **Empty:** "All caught up!" card. Pull to refresh.

### P3 Today's Deliveries
- Chips Active / To Pickup / On the way / Delivered · DeliveryCards (slot · window, status badge, kitchen leg → customer leg with check states, order #, km, "Collect tiffin", COD/Prepaid).
- **Empty:** per filter, with "View assigned".

### P4 Assigned Orders
- New assignment cards with a 60 s accept countdown ring and earning, **Reject** (confirm) + **Accept Order**.
- **Empty:** "No new assignments". **Offline:** "You're offline" + Go online.

### P5 Pickup Details
- StepProgress Pickup · Deliver · Collect · kitchen card (Call Kitchen, Navigate) · pickup checklist (each item + "bag sealed & hot") · drop preview.
- **Sticky:** **Slide to confirm pickup** (enabled when all are ticked) → Delivery Details.

### P6 Delivery Details
- Espresso "Deliver to" card (customer, address, landmark, Call, Navigate) · customer note · items, COD amount or Prepaid, collect-empty-tiffin flag.
- **Sticky:** "I've Arrived" → **Collect ₹X Cash** (COD) or **Slide to mark delivered** (prepaid).

### P7 COD Collection
- Espresso amount card (₹216) · Cash received field + quick chips (Exact, rounded, ₹500) · live change/short calculation (green/red) · Empty tiffin collected switch.
- **Sticky:** **Slide: cash collected & delivered** (enabled when received ≥ due) → success (today's totals, Next Delivery).

### P8 History
- Today / This week · espresso summary (deliveries, COD, earned) · per-delivery rows (customer, #, slot, time, COD, +earning) or per-day rows.
- **Empty:** "No completed deliveries yet".

### P9 Profile
- Partner card (rating, Verified Partner) · COD to deposit reminder · vehicle, documents, payout, shift · Partner Support (WhatsApp), Emergency SOS · Log Out.

---

## 5. Micro-interactions

| Interaction | Spec | Implementation |
|---|---|---|
| Button press | Scale 0.97 (cards 0.985), opacity 0.92, 120 ms ease-out; selection haptic; primary uses light impact | `Pressable`, `TButton` |
| Loading (button) | Label cross-fades to 20 px spinner, width stays fixed | `TButton(loading:)` |
| Skeleton | Warm shimmer sweep, 1.3 s loop, shapes mirror final layout | `Shimmer`, `SkeletonBox` |
| Success | Elastic circle pop → check stroke draws → 12-dot brand burst; medium haptic | `SuccessCheck` |
| Error | Damped horizontal shake (420 ms, 3 cycles) + heavy haptic + red border/text | `Shake`, `OtpInput`, promo field |
| Pull to refresh | Terracotta indicator on white; medium haptic; silent reload keeps content | `AsyncView` |
| Card expansion | AnimatedSize 240 ms (0.2,0,0,1) + chevron 180° rotation | `ExpandableCard` |
| Add to cart | "+ Add" scales/fades into the stepper; count slides vertically | `QuantityStepper` |
| Favourite | Heart 1 → 1.35 → 0.9 → 1 bounce | `FavoriteButton` |
| Page transition | Incoming fades + slides 6% from right, outgoing dims to 92% | `TPageTransitions` |
| Live status | Pulsing dot on the current stage, "Open now", LIVE | `PulseDot` |
| Slide to confirm | Track tints with progress; snap back under 85%; heavy haptic on confirm | `SlideToConfirm` |
| Lists | Items fade and rise 24 px, staggered 70 ms | Kitchen listing, timeline |

Motion tokens: `stateChange 120ms ease-out` · `surfaceEnter 240ms cubic(0.2,0,0,1)` · `surfaceExit 160ms cubic(0.3,0,1,1)`.

---

## 6. Accessibility

- 48 dp minimum targets (icon buttons draw 40, hit 48).
- Semantics on cards, slot toggles (selected/enabled), timeline steps ("Preparing, completed, 11:20 AM"), rating ("Rated 4.9 out of 5"), veg marks, nav badges ("Orders, 1 new").
- Colour is never the only signal: veg uses shape (dot vs triangle), unavailable slots are struck through, statuses carry text.
- Text scaling honoured up to 1.3×; contrast AA or better.
- OTP supports paste and SMS autofill; forms use autofill hints.

---

## 7. Flutter implementation notes

- Structure: `lib/core` (tokens, theme, widgets) · `lib/data` (models, mock data, `Api`, `AppState`) · `lib/customer/screens` · `lib/partner` · `lib/design_system/gallery.dart`.
- Replace `Api` (mock, `lib/data/app_state.dart`) with HTTP calls. Every screen already handles loading, empty and error.
- Fonts are bundled in `assets/fonts` (Radio Canada Big 600/700, Red Hat Text 400–700, Source Code Pro 600) — no runtime download. Neither brand font has a ₹ glyph, so **Noto Sans 400/700** is the declared `fontFamilyFallback` for every text style. Avoid ★ and other symbols in text; use `Icons.star_rounded`.
- Screenshots: `flutter test tool/shots_test.dart [--dart-define=SHOTS=home,detail]` renders catalog screens at 390×844 @2x with real fonts into `build/shots/` (no browser needed).
- Map: swap `_MapPainter` for `google_maps_flutter`; location via `geolocator`.
- Images: kitchen photos are `ImageRef.network(url)`. Branded food art covers missing or failed photos.
- Dev: on web, `?screen=<name>&frame=1` opens any screen in a 390×844 frame (`lib/dev/screen_catalog.dart`).


---

## 8. v2 refinement — reference-inspired (Dec 2026)

A food-delivery UI reference video was used as the visual direction. Its patterns were translated into TIFBOX's own brand (terracotta, espresso, cream, Radio Canada Big / Red Hat Text); its colours, content and features were not copied.

| Reference pattern | TIFBOX implementation |
|---|---|
| Floating dark pill tab bar | `TBottomNav` espresso pill, terracotta active capsule, labels kept (customer + partner) |
| Rounded-rect buttons, soft glow, price inside the CTA | `TButton` radius 14, tucked glow, `trailingText` on Menu, Plan, Cart, Address, Checkout, meal sheet |
| Info card overlapping the hero photo with 3 stats | Kitchen Detail `_InfoCard` (Rating · Delivery · Thali from) |
| Meals / Reviews / Info pill tabs | Kitchen Detail segmented jump bar; `TSegmented` component |
| Item customisation sheet | Meal details sheet: contents, slot choice, quantity, price CTA |
| Inline promo field + "See your offers" + applied chip | Cart/Checkout `PromoCard` |
| Light "− 2 +" stepper | `QuantityStepper`: white pill, neutral minus, terracotta plus |
| Active / Past orders with Reorder · Rate | Orders tab + `PastOrderCard` |
| Rider card with call + chat | Tracking `_RiderCard` (call + WhatsApp) |
| Dark wallet/summary card, grouped rows with values | Profile espresso summary card, `TListTile.value`, square icon wells |
| "Deliver to" header, dark filter square, 4-up category grid | Home header, espresso filter button, 4 × 2 categories |
| Hairline-bordered white cards on warm canvas | `TCard` / `TIconButton` hairline, `StickyBar` floats on the page |

Not adopted, by decision: in-app rider chat (TIFBOX uses WhatsApp, which already works), card/wallet payments (TIFBOX is COD-only), runtime theme editor, and dark mode (all colour tokens are compile-time constants today; dark mode needs a token refactor and is the main follow-up).

## 9. v3 refinement: system rules, search, states and motion (Dec 2026)

Builds on sections 1–8. Brand fonts, colours and every business workflow are unchanged.

### 9.1 Typography roles added
| Role | Spec | Use |
|---|---|---|
| `TText.caption` | Red Hat Text 11/14, w500, +0.2 | Meta lines: distance, "from", step labels, slot times |
| `TText.micro` | Red Hat Text 10/12, w700, +0.3 | Counters and nav labels only. **Nothing in the app is smaller than 10 sp.** |

All 25 ad-hoc `fontSize:` overrides (9–11.5 sp) were replaced with these roles. The nav badge moved from 9 sp to 10 sp.

### 9.2 Icons
- One library: Material Symbols **Rounded**. `_outlined` appears only for *unselected* bottom-nav tabs, where outline vs filled carries the selected state.
- Sizes come from `TIcon`: xs 14 (with captions), sm 16 (chips, inline), md 20 (tiles, buttons), lg 24 (app bar, nav), xl 32 (wells).
- Icon-only buttons always carry a tooltip, which doubles as the screen-reader label. A badge count is read out with it ("Cart, 2").

### 9.3 Search
- **Transition:** the Home bar and the Search field share a Hero, so the bar grows into the input.
- **Idle:**
  - Recent searches: up to 6, newest first, de-duplicated, each removable with an ✕, plus Clear all.
  - "Browse by type" chips.
  - "Popular near you" list.
  - Every shortcut is tested to return results.
- **Results:**
  - Grouped into **Kitchens** and **Meals** with count badges.
  - The matched text is drawn in terracotta bold (`HighlightText`).
  - A live-region result count is announced to screen readers.
  - Scrolling dismisses the keyboard.
- **Meal result:** opens the kitchen's menu with that meal's sheet already up, so it's one tap to "Add to cart". It used to take three screens.
- **No results:** "Browse all kitchens" is the primary action, "Clear search" the secondary.

### 9.4 Filters
- The last applied filter lives in `AppState.kitchenFilter`. Since v4, Home filters its own feed in place with the shared filter bar (see 10.2).
- The kitchen list writes quick-chip changes back to the same filter.

### 9.5 States
- **`EmptyState`:**
  - Layered art: halo, white disc, icon, three brand crumbs.
  - `tone`: brand / error / success.
  - Optional `secondaryLabel` for a quieter second way out.
- **`ErrorState(error: e)`:** the failure kind picks the art and copy, and raw exception text is never shown.

  | `ApiFailure` | Art | Title |
  |---|---|---|
  | offline | wifi-off | You're offline |
  | timeout | hourglass | This is taking too long |
  | server (default) | cloud-off | Our kitchen's server hiccuped |

  The real HTTP client must map socket errors → offline, timeouts → timeout and 5xx → server.
- **Order failure:**
  - A sheet ("Order wasn't placed" → "Nothing was charged") replaces the raw snackbar.
  - Try again re-submits without asking for COD confirmation again. Back to cart keeps everything.
- **Plan purchase:** the success screen adds a green "Plan activated" card (plan · meals · valid till) that opens the subscription.

### 9.6 Journey
- **`orderFrom(context, kitchen, meal:)`** is the single entry to ordering. Cards, detail, plan rows, search and reorder all use it.
- If the cart holds meals from another kitchen, **"Start a new cart?"** asks first. It used to be cleared silently.
- Tapping a meal on kitchen detail opens that meal's sheet straight away.

### 9.7 Motion
| Interaction | Spec |
|---|---|
| Cart / filter badge (`CountBadge`) | Scale 1 → 1.35 → 1, 320 ms, ease-out then elastic; only when the count rises |
| Price in CTA (`RollingText`) | Old value slides up and out, new one rises in, 240 ms |
| Search | Hero bar → field |
| Plan activated | Fade and rise 12 px, 520 ms |

**Reduced motion:** `TMotion.reduced(context)` / `TMotion.of(context, d)` follow Android "Remove animations" and iOS "Reduce Motion".
- The shimmer becomes a static skeleton.
- The carousel stops auto-advancing.
- Page slides become crossfades.
- List staggers, empty-state entrances and the success tick jump to their end state.
- The press-scale and the tracking rider's glide are switched off.

A test checks that no frame is scheduled while the app is idle with reduced motion on.

## 10. v4: food-app conventions (Dec 2026)

Reference: the interaction conventions of leading Indian food-ordering apps, Swiggy in particular. Patterns only: Tifbox keeps its own logo, terracotta/cream palette, fonts, copy and artwork. This section replaces the earlier navigation, kitchen card, meal card, stepper and filter specs where they differ.

### 10.1 Foundations
| Token / rule | Value |
|---|---|
| `TColors.canvas` | White, for browsing: Home, kitchen list, search, kitchen page, menu |
| `TColors.surfaceLow` | Cream, for grouped tasks: cart, checkout, orders, plans, account |
| `TShadow.lifted` | Controls on a photo, cart bar |
| `TText.bodySm` | Weight 400 → 500 for legibility at 12 sp |
| `StickyBar` | Always white with a hairline top |

### 10.2 Components
- **`CartBar`**: "2 meals | ₹270 · View cart". Above the bottom nav on every tab, and at the foot of the kitchen list, search and that kitchen's page. Hidden while the cart is empty.
- **`QuantityStepper`**: one control everywhere. ADD turns into − n + inside the same box.
- **`TBottomNav`**: docked, white, 62 dp, with a terracotta marker that slides to the active tab.
- **`KitchenCard`**: photo with the offer set on it, then name, rating · distance · price, cuisine · meals. The whole card is the button.
- **`MealCard`**: a dish row, separated by dashed rules, with ADD overlapping the photo.
- **`KitchenFilterBar`**: Filter · Sort · quick toggles. Shared by Home and the kitchen list. Active toggles show ✕.
- **`FilterSheetBody`**: groups on the left (a dot marks active ones), choices on the right, live result count on the button.
- **`FoodArt`**: thali illustration drawn in code; used only when there is no photo.

### 10.3 Journey
| Before | Now |
|---|---|
| Kitchen page → Select Meals → ADD | ADD directly on the kitchen page, into the slot being viewed |
| Cart → address screen → checkout | Cart → checkout. The address shows above the button with **Change**; the address screen is a required step only when no address is saved |
| Home repeats kitchens in three sections | One feed, filtered in place, with a pinned filter row |
| Total only | "To pay in cash", the old total struck through, and a "You save ₹…" band |

`AppState.setMenuQty` keeps the cart's slots equal to the slots that hold items. If a second slot is added to a trial (which covers one slot), the cart returns to a single order and the customer is told.

## 11. v5: consistency audit (Dec 2026)

Every screen was checked for styling that bypassed the tokens. Section 2 is the current specification; it was rewritten with this pass.

| Found | Now |
|---|---|
| 9 corner radii (8 to 32) | 4 steps + pill |
| 7 shadows, 3 on buttons and banners | 3 elevations; buttons are flat |
| Hard-coded colours in 11 places on screens, 3 different star yellows | All from `TColors`; ratings are the green star everywhere |
| 9 one-off font sizes, about 25 one-off icon sizes | `TText` and `TIcon` steps only |
| Radio, checkbox, switch, notice and "selected card" rebuilt per screen | One component each in `core/widgets/controls.dart` |
| Home search bar and Search field had different shapes | Same 12 corners, so one turns cleanly into the other |
| Small buttons were pills, large ones rounded | Same corners at every size; pills are for chips and badges |
| Disabled was a faded colour | Solid `disabled` / `onDisabled` pair |
| No keyboard or switch-access focus | `Pressable` takes focus, shows a blue ring, and Enter activates |
| Header buttons 12 dp from the edge, content 20 | Both on the 20 dp margin |

**Icon wells:** rounded square in menu rows, circle everywhere else.

**Staying consistent:** `test/design_system_test.dart` fails, naming the file and line, if a screen hard-codes a colour, font size, corner, shadow, gap or icon size, or uses a raw Material control outside `lib/core`.

## 12. v6: alignment audit (Dec 2026)

Every screen was opened at 360×690, 390×844 and 430×932 with a 44 dp status bar, a 34 dp gesture bar and a real back button, measured, then reviewed by eye.

**Rules**
- **One margin.** Page content, headers, floating bars and sheets start and end 20 dp from the edge. Only rails run edge to edge, and they start on the margin.
- **Flush edges.** A control's 48 dp tap area may reach past the margin; what you see may not. Use `edge: TButtonEdge.start / .end` on `TButton.text` and `TIconButton`.
- **Section rhythm.** `SectionHeader` carries 12 dp above and below and is at least 48 tall, with or without a link. Put `TSpace.lg` before it and nothing after.
- **Card padding.** 16, or 12 when the card leads with a photo.
- **Fields and large buttons** are both 52 tall, so they line up side by side.
- **Sheets** (`showTSheet`) stop above the gesture bar and rise above the keyboard.
- **Labels never truncate on buttons.** They scale down slightly instead.
- **Primary actions stay on screen** at 360×690; content above them scrolls.

**Checks:** `test/alignment_test.dart` fails if a page-level block or back button leaves the margin, or fixed text sits under a system bar. `flutter test tool/align_audit_test.dart` lists every near miss in `build/align.txt`; rails, tab-bar labels and nested insets appear there by design.

---

## 13. v7: one guided journey (Dec 2026)

**Loader → Splash → Sign in → Location → Kitchen → Meal category → Plan → Payment → Confirmation.**
Cart, promo codes, single orders and guest checkout are gone; every order is one of the five plans the business sells.

**Frame**
- One `JourneyScreen` holds all five ordering steps: `StepHeader`, scrolling content, `StepBar` with the choice and one coral button at the bottom. No step numbers or progress bar (see §15).
- Back moves one step and never drops a choice. "Change" on the payment step opens any earlier step.
- Changing an earlier choice clears only the later choices that no longer fit it.

**Rules**
- Tapping a meal on a kitchen page or in search opens the Plan step with that meal chosen. Back returns to that page. The Meal step appears only when no meal was tapped ("Order from this kitchen") or after "Change".
- Meal categories, plans, prices, start-date limits and slots come from the database. Nothing is listed in the code.
- A plan asks only for what it needs: a one-time plan needs one slot, a two-time plan two. Continue is off until a plan is picked. Then the button names what is missing ("Choose a start date"); the first tap leads there, the next one explains it.
- Payment shows the full summary and one confirmation. It says cash is *due*, never *paid*, until the rider's collection is recorded.
- The button locks on the first tap, and every attempt carries the same request id, so a retry cannot place a second order.

**From the reference video:** cream background, coral actions, large rounded kitchen cards with swipeable photos, step progress, fixed bottom bar. **Kept from TIFBOX:** logo, colours, fonts and wording.

**Components added:** `StepHeader`, `StepBar`, `TSpinner`, `SelectKitchenCard`, `KitchenRating`, `LocationPicker`, `RadiusPicker`, `AddressOptionCard`. **Removed:** cart bar, quantity stepper.

---

## 14. v8: full redesign from the reference video (Dec 2026)

The flow, business rules and backend calls of v7 are unchanged. Everything the customer sees is new.

**From the video:** cream pages, white cards, navy text, coral actions, Poppins, line icons, large food photos with white titles on them, small uppercase section labels, green prices and tags, the red "try first" card, numbered progress circles, filled coral selection, blush-to-yellow tips.
**TIFBOX's own:** the real tiffin-carrier logo, its green and orange, tiffin plans and wording.

### 14.1 Foundations

| Role | Value | Use |
|---|---|---|
| `primary` | `#D23F2B` coral | Actions, selection, plan prices |
| `success` | `#147A36` green | Price per meal, veg, rating, done |
| `primaryContainer` | `#F36C21` logo orange | Artwork only |
| `secondaryContainer` | `#FCE1DB` blush | Icon wells, tags, quiet buttons |
| `canvas` / `surface` | `#FFF5EB` / `#FFFFFF` | Every page / every card and bar |
| `onSurface` / `onSurfaceVariant` | `#171A2B` / `#5B6073` | Text / secondary text |

- **Type:** Poppins 400–700, bundled. `overline` is the section label.
- **Corners:** 10 tags, 16 buttons and fields, 22 cards and photos, 30 sheets.
- **Icons:** `TIcons` only (Lucide line icons, plus five solid marks). A test rejects any other icon.
- **Photos:** 17 bundled food photos, credits in `assets/food/CREDITS.md`. They illustrate cuisines, demo kitchens and dishes without a photo. A real kitchen without photos shows a TIFBOX tile, never a stock photo.

### 14.2 New shared components

`PhotoCard` (words on a photo) · `HeroCard` (coral card) · `TagOnEdge` (tag over a card's edge) · `RecommendedTag` · `Reveal` (staggered entrance) · `TMap`, `TMapPin`, `MapPin` (street map) · `FromPrice` · plate artwork in `EmptyState`.

### 14.3 Screens

| Screen | What changed |
|---|---|
| Launch, loader, splash | Cream launch screen and new app icon; the logo springs in while a full thali rises and turns into place |
| Sign in | Food photo with the logo, form on a rounded sheet |
| Register, code, passwords | Centred title, icon beside the heading, white fields and code boxes |
| Home | Greeting, address line, photo banner, round cuisine tiles, red trial card, tall photo rail, photo kitchen cards. An unfinished order replaces the banner with its progress |
| Search, filters, sort | Photo tiles to browse by type, larger results, coral chips and ticks |
| Location | Map of the chosen address; full-screen map to place the pin exactly |
| Kitchen | Name on the photo, distance, rating, slots, price and one button |
| Meal | Wide photo cards with contents and price |
| Plan | Red trial card, "Best value" tag, coral price, date and slot cards |
| Payment, confirmation | Photo summary, separate choices, price and payment blocks |
| Kitchen page | Name on the photo, three fact tiles, dish cards, map of the area |
| Orders, tracking | Live progress on the card; tracking opens on a map with a status card over it |
| Plans, hold | Photo header, usage ring, highlighted next delivery |
| Alerts, profile, addresses, reviews, help, settings | Grouped sections, coral profile card with stats, map on each address, photo banner in Help |
| Partner app | Same system: status tiles, coral task cards, new header |

### 14.4 Maps

- `TMap` draws OpenStreetMap tiles with the credit always visible. Offline it shows a plain street pattern, and pins still work.
- **OpenStreetMap's public server is for light use.** Before a wide launch, build with a tile provider: `--dart-define=MAP_TILES=https://…/{z}/{x}/{y}.png`.
- Tracking shows the kitchen, the customer and the order's stage. It shows no rider position, because no rider location is recorded.
- A kitchen's position is rounded to about 100 m, since kitchens are people's homes.

### 14.5 Motion

Replaced by §15. The pin still lifts while the map moves. All motion is skipped when the phone asks for reduced motion.

---

## 15. v9: a still, fast interface (Dec 2026)

These rules replace every earlier note about press scale, bounces, shakes, staggered entrances and step progress. `docs/PERFORMANCE_AUDIT.md` has the reasons and measurements; `test/performance_test.dart` fails when one is broken.

**Nothing moves when it is tapped**
- Press feedback is a dim (`TOpacity.pressed`), never a change of size.
- Selection is painted over a card or fills a chip. It never adds a border, icon or width to the layout.
- A bar at the bottom keeps its height: `StepBar.top` always holds a line, either the choice or what to choose next.
- A loading button keeps its label's space under the spinner.
- The page scrolls by itself only after a button that says where it leads.
- A message that may appear under a field has its space kept free.

**Motion that remains:** short fades for steps and loaded content, page transitions, sheets, the segmented thumb, the rolling price, the success tick, the live dot.

**Loading**
- Placeholders are only for data the app has never seen. Screens read through `AppState.load…` and pass `cached:` to `AsyncView`.
- Filters and sorting work on what is loaded.
- A failed refresh keeps what is on screen and says so.

**Rebuilding:** screens and small parts listen with `AppSelect`, not `context.app`, when they need only a few values.

**Meal slots:** lunch and dinner only (`MealSlot.offered`). `MealSlot.breakfast` exists only to name old records.

## 16. v10: sign-in by code, people and meal holds (28 Dec 2026)

Replaces 3.6 to 3.10 for customers. There is no email, password, registration or reset screen in the customer app.

- **Sign in or join:** mobile number, "Send code". A pasted "+91" number loses its country code, not its last digits.
- **Code:** 6 digits, sent when complete. Works for 10 minutes, 5 wrong tries, a new code after 60 seconds, 5 codes an hour.
- **Your name:** only for a new number, cannot be skipped. Letters only.
- **Messages:** every field says what to enter, in one line below it ("Enter a 6-digit pincode"). All rules are in
  `lib/core/validate.dart`, and the database checks them again.
- **Kitchen app:** Customers, Riders and Meal holds are on the Kitchen tab. A running or coming hold also shows on Today.
- **Kitchen closed, in the customer app:** closed days stay visible in the date list, marked "Closed", and cannot be chosen.
  A running plan says which days are left out, that no meal is lost, and the new end date.

## 17. v11: two addresses, and dates that never move by themselves (28 Dec 2026)

The order journey keeps its steps. Everything here happens inside "Plan" and "Payment".

- **Two addresses.** Plans with lunch and dinner show one card, "Same address for both", switched on. Switched off, the customer picks the
  meal's other address. If the first kitchen delivers there, nothing more is asked. If not, a sheet says so by name and lists only kitchens
  that deliver that meal to that address, with distance, rating, hours and meals. Nothing is chosen until "Continue". With no such kitchen,
  the sheet says so and offers another address.
- **One price.** The plan costs what the first kitchen asks. A second kitchen never changes the total.
- **Dates.** The date strip shows only days on which every chosen meal can be delivered. If a chosen date stops being possible, the app shows
  the cut-off alert with "Select Next Available Date" and "Choose Another Date". Closing it changes nothing. The app never picks another date,
  meal or kitchen on its own. The check runs again before payment, and once more in the database.
- **Pop-ups** come from `showTDialog` in `core/widgets/feedback.dart`.
- **Orders and plans** name the kitchen and address of each meal when they differ. A meal without a kitchen reads "We are finding a kitchen
  for you".
