# TIFBOX backend on Supabase

One project, `fktnwofpgioeabmaybzh`, serves the customer app, kitchen app, rider app and admin panel. It was set up empty on
28 December 2026. Nothing came from the old website or its database.

**Status:** installed, compared with the installation file, and tested through the real API with temporary accounts of
every role (85 checks, last on 29 December 2026 after the security update). Those accounts are removed. **Customers cannot sign in yet, because no SMS service is connected.**

## Before customers can use it

1. **SMS.** Supabase > Authentication > Sign In / Providers > Phone: switch it on and connect an SMS service. Code length 6, life 600
   seconds. Under Rate Limits, 60 seconds between codes. To try it without SMS, add a test number with a fixed code there, and remove it later.
2. **Site URL.** Authentication > URL Configuration: `https://tifbox.in`.
3. **First admin.** In this folder: `python setup.py admin`. It asks for email, name, number and password.
4. **Kitchens.** Sign in to the panel, add a kitchen with its place on the map, meals and serving times. The kitchen enters its UPI ID in
   its app, or you do on the kitchen's page.
5. Check prices under Plans, and the times under Settings.

## The tool

| Command | Does |
|---|---|
| `python setup.py check` | Looks at the project, changes nothing |
| `python setup.py install` | Installs `tifbox_app/supabase/migrations`, all or nothing. Refuses a project that has tables |
| `python setup.py update` | Adds newer files to an installed project, then compares. Changes rules and functions, no records |
| `python setup.py admin` | Makes a sign-in for the panel, with owner rights |
| `python setup.py verify` | Compares the project with the file, and tries to read private data as a stranger |
| `python setup.py selftest` | Orders, pays, cooks, delivers and holds with temporary accounts, then removes them. Refuses to run once there is a real kitchen or customer |

It reads `secrets.env` (see `secrets.env.example`). That file holds the database password and the service-role key: keep it on this
computer. The apps, the panel and the website only contain the public key.

## What is in it

- **43 tables**, all with access rules (97 rules). Main ones: `profiles`, `addresses`, `vendors` (kitchens) with locations, slots, meals and
  images, `plans`, `orders`, `order_deliveries` (kitchen and address of each meal of the day), `subscriptions`, `meals_ledger` (one row per
  meal), `payments` (UPI), `cash_collections`, `kitchen_holds`, `notifications`, `support_tickets`, `audit_logs`.
- **156 functions, 27 triggers and 3 views.** Prices, cut-offs, payments and status changes are decided here, never in an app.
- **Two file folders:** `meal-images` is public. `payment-proofs` is private: only the customer, the kitchen of the order and admins can open
  a screenshot. Pictures up to 5 MB.
- **One timed job:** every ten minutes, UPI orders not paid before the cut-off end.
- **Starting data:** five plans and the settings. Everything else is added in the panel.

There are no edge functions, because nothing needs one.

| Role | Can see and change |
|---|---|
| Visitor | Kitchens, meals and plans. Can send a support message |
| Customer | Own profile, addresses, orders, plans, payments and messages |
| Kitchen | Own kitchen, the deliveries it cooks, their payments, and the names and numbers of its customers and riders |
| Rider | Deliveries given to them, the names and numbers for them until 30 days later, cash they collected, own duty times |
| Admin | Everything, in the panel. Orders, meals and money change only through functions that keep a log |
| Owner | An admin who can also add, change and block admins |

A blocked account loses all rights at once, not only in the app.

## How UPI works

The customer pays the kitchen's own UPI ID in their UPI app, then sends the 12-digit number and a screenshot. The kitchen, or an admin,
looks in the bank account and confirms. Only then can the order be accepted. "Not found" goes back to the customer with a reason. TIFBOX
sees no bank data, and nothing is confirmed by itself: that needs a payment company such as Razorpay. An order from two kitchens
is cash only.

## Changing it later

Add a new, dated file in `tifbox_app/supabase/migrations`, try it on a copy first, and add it with `python setup.py update`. Do not edit the first file
once customers use the project. Make a backup before every change: `tifbox_admin/docs/BACKUP.md`.

## The old project

It is separate and was not changed. `old_project_urgent_fix.sql` closes a hole in it that lets a visitor sign up as admin. Run it in the
old project's SQL editor while the old website is online. Also replace the old project's service-role key, which is written in old scripts.
