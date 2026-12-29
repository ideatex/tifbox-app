# TIFBOX validation report

> **29 December 2026:** a security audit followed this report. Findings, fixes and newer test results: [SECURITY_AUDIT.md](SECURITY_AUDIT.md).

28 December 2026. For the TIFBOX owner and the people who maintain the apps.

## Result

The new backend is installed on Supabase project `fktnwofpgioeabmaybzh`, and the customer, kitchen and rider apps, the admin panel and the
website are built against it. On the real project, a cash order was followed from the address to delivery and payment, and a UPI order to
the confirmed payment and the kitchen's acceptance.

**It is not ready for customers yet.** Customers sign in with an SMS code, and no SMS service is connected. This part, and the apps on a real
phone, have not been tested on the real project.

## 1. Supabase set-up

| | |
|---|---|
| Tables | 43, all with access rules |
| Access rules | 90 |
| Functions and triggers | 141 and 22 |
| File folders | `meal-images` (public), `payment-proofs` (private) |
| Timed jobs | One: ends unpaid UPI orders every ten minutes |
| Live updates | 7 tables, among them orders, meals and notifications |
| Edge functions | None needed |

It was made for the apps, not copied: tables, columns and functions that only the old website used were left out. Details, roles and commands:
[database_migration/README.md](database_migration/README.md).

## 2. What the backend does

- Customer sign-in by number and code, with one account per number and a required name
- Addresses with a place on the map. Only kitchens that deliver there are offered
- Trial, weekly and monthly plans, for one or two meals a day. Lunch and dinner can go to two addresses and come from two kitchens
- Order times and closed days for each kitchen, checked by the database
- Cash on delivery: paid only when the rider records the cash
- UPI to the kitchen's own ID, with payment number and private screenshot. The kitchen or an admin confirms it before the order can start
- Pausing and resuming meals. When a kitchen closes for some days, the plan gets longer and no meal is lost
- Riders, tiffin boxes, duty times, tracking steps, messages, support, reviews, coupons, wallet, refunds, payouts and reports

## 3. Apps

| Part | State |
|---|---|
| Customer app | All screens on the new backend. New: paying by UPI |
| Kitchen app | New: check UPI payments, set the UPI ID, UPI in earnings |
| Rider app | On the new backend |
| Admin panel | New: UPI payments to check, UPI on or off, UPI in reports, a balance for each kitchen |
| Website | Redesigned to match the app, marketing only. Its single link to the backend is the contact form, which feeds Support in the panel |

## 4. Removed

- Website: old dashboards, web ordering, sign-in, database code, Express server, SQL files and about 50 packages. A full copy is in `F:\tifbox_backups`
- Panel: the workarounds for the old database's structure
- Old update files and the tool that would have moved the old data, now in `F:\tifbox_backups\old_project_tools`
- No app, setting or build contains the old project's address or a private key

## 5. Problems found and fixed in this round

| Problem | Effect |
|---|---|
| The first day of a plan could not be paused after the kitchen accepted the order | Customers would have paid for a meal they had cancelled in good time |
| Recording a refund failed | No refund could be entered |
| Settings let an admin switch off both ways to pay, or refused without saying why | Nobody could order, or the admin saw nothing happen |
| An admin made through Supabase was saved as a customer | The first admin could not have used the panel |
| The website said cash only, mentioned passwords and promised that old web accounts work in the app | Wrong information |
| "Share kitchen" copied a link to another domain | The link did not lead to the TIFBOX website |

## 6. Test results

| Test | Where | Result |
|---|---|---|
| Installation compared with its file | Real project | Everything in place |
| All roles through the real API: ordering, both ways to pay, private screenshots, pausing, delivery, refund, contact form, and 17 attempts to do or see something not allowed | Real project | 71 of 71 |
| Live updates connect | Real project | Passed |
| Database functions and access rules | Local copy | 286 of 286 |
| Apps with their real queries | Local copy | 31 of 31 |
| Admin panel in Chrome, each action checked in the database | Local copy | 380 of 380 |
| Every panel page at three widths | Local copy | 156 of 156 |
| App screens and flows | Sample data | 1,083 of 1,083 |
| Website: every page at three widths, links, search tags, plan picker, store buttons | Build | 17 of 17 pages |
| Website accessibility scan (axe), 14 pages at two widths | Build | No violations |
| Website speed (Lighthouse, simulated phone, before the last photo was made smaller) | This computer | Home 87, plans 96 |
| Website contact form to the support list, with its hourly limit | Local copy | Passed |

The test accounts on the real project were removed, and every table has as many rows as before.

## 7. Still open

**Needed before customers can use it**

1. Connect an SMS service in Supabase, then try the sign-in with a real number.
2. Make the first admin and add the kitchens (steps in [database_migration/README.md](database_migration/README.md)).
3. Install the live apps on a phone and place one real order of each kind.
4. Sign the Android apps with your own release key. They are signed with a test key now, which Google Play refuses.
5. Put the panel and the website online ([panel](tifbox_admin/docs/DEPLOYMENT.md), [website](tifbox_web/DEPLOYMENT.md)).

6. Put the store links in `tifbox_web/.env` once the apps are published. Until then the website says "Coming soon".

**Not built**

- Notifications on a locked phone. Messages appear inside the app.
- Automatic UPI confirmation. A person checks each payment. Automatic checking needs a payment company.
- The rider's live position on the map. The map shows the kitchen and the address.
- iPhone builds: they need a Mac.

**Worth knowing**

- Maps use OpenStreetMap's public server, which is only for light use. Choose a paid map service before a wide launch.
- When a customer pauses meals, the plan keeps its end date. The team can plan those meals again in the panel.
- The old project was not changed. It still lets a visitor sign up as admin, unless `old_project_urgent_fix.sql` has been run there. Its
  service-role key is written in old scripts and should be replaced.
