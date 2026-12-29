# TIFBOX security report

29 December 2026. Covers the customer, kitchen and rider apps, the admin panel, the website, and the Supabase database, sign-in and file storage.

## 1. Result

There were 25 findings: 4 high, 12 medium, 9 low, none critical. **24 are fixed and tested. One is open: the apps need your own
signing key.** No finding let an outsider read customer data or take over the system. The high ones needed a rider, a blocked staff member or
a second admin.

**The real project was updated on 29 December 2026** and passed the same 85 checks with temporary accounts, which are removed. The six
Android apps and the panel are rebuilt to match. Older kitchen and rider apps no longer work properly.

This is not a guarantee. It was a review and test by one party on copies with sample data. Have an independent
test done before a large launch, and settle section 9 first.

## 2. How the system is protected

The apps and the panel talk straight to Supabase with the public key, which is meant to be public. There is no server in between, so
**the database is the only real guard**: access rules for each row, rights for each column, and functions that work out prices, payments and
status changes. Whatever an app hides or shows makes no difference to safety.

| Role | Can do |
|---|---|
| Visitor | Read kitchens, meals and plans. Send a support message |
| Customer | Own profile, addresses, orders, plans, payments and messages |
| Kitchen | Own kitchen, the orders it cooks, names and numbers of its customers and riders |
| Rider | Deliveries given to them, and those customers until 30 days later |
| Admin | Everything in the panel. Money and orders only through logged functions |
| Owner | The same, and manages the admins |

## 3. Findings and fixes

Written down before anything was changed. The database findings that could be attacked were proven on a local copy first.

| No. | Severity | Where | Problem | Cause | Fix |
|---|---|---|---|---|---|
| 1 | High | `submit_cash_collection`, UPI orders | A rider records ₹0 on an unpaid UPI order. The order becomes paid and the meal delivered. Also turns cancelled meals into delivered ones | "Nothing left to collect" was treated as paid, whatever the payment method or meal status | Unpaid UPI orders, cancelled, paused and future meals are refused |
| 2 | High | `is_admin`, `get_vendor_id`, rider rules | A blocked admin, kitchen or rider keeps all rights. Only the apps check the block | Access rules look at the role, not at the status | Every access rule now asks whether the account is active. A blocked account loses all rights at once |
| 3 | High | `admin_reset_password`, `admin_set_sign_in_phone`, `admin_block_user`, `profiles` | Any admin can take over, demote or lock out the owner, and make more admins | One admin role, no owner role | New owner role. Only owners add, change or block admins |
| 4 | High | Same functions | Open sessions go on after a block or a new password. One-letter passwords are accepted. Password resets are never logged | Sessions not ended, no server check, and the log entry names a column that does not exist, with the error hidden | Sessions end after a block, new password or new number. At least 8 characters, 10 for admins. Resets are logged |
| 5 | Medium | `duty_sessions` | A rider writes the cash they should hand in themselves, and can change or delete finished duties | Direct table rights without checks | The database works out the cash and times. Finished duties cannot be changed or deleted |
| 6 | Medium | `tiffin_handovers`, `confirm_handover_*` | A rider can lower the number of boxes taken. Anyone, even a visitor, can confirm a record without a rider | Direct table rights, and a comparison with null | Riders only confirm. Kitchens record boxes only for riders they work with. A changed number must be confirmed again |
| 7 | Medium | `profiles` | Riders and kitchens read a customer's wallet, email, allergies and referral code. Riders keep this for ever | Rules open whole rows | Kitchens and riders read names and numbers from a narrow view. Riders for 30 days after their last delivery |
| 8 | Medium | Sign-up, `profiles.phone`, ordering | An email account claims someone else's number, and orders without any proven number | Email sign-up is open for kitchens and staff, and the number was taken from unproven data | Only a number proven with a code can be saved, and only such an account can order |
| 9 | Medium | `addresses` | The address of a running plan can be moved anywhere, outside the kitchen's area | Checked only when ordering | A place outside the kitchen's area is refused while the plan runs |
| 10 | Medium | `panel_set_meal_status` | Meals of future days can be marked delivered, which uses up the customer's plan | No date check | Refused for kitchens and riders until the day itself |
| 11 | Medium | Money tables | An admin session can delete or change orders, cash and wallet records without a trace | Broad admin table rights that the panel does not need | Orders, meals and money are read-only for everybody. Only logged functions change them |
| 12 | Medium | `customer_place_order` | One account can flood kitchens with cash orders | No limit | 10 orders a day for each customer |
| 13 | Medium | Kitchen tables | A kitchen can move itself, widen its area, change prices, and use pictures from other servers, which it can swap after approval | Rights wider than the kitchen app needs | Kitchens change only what their app offers. Photos must be their own uploads and cannot be replaced after approval |
| 14 | Medium | Phone apps | Sign-in tokens are stored as plain text, and Android may copy them into cloud backups | Default storage and default backup setting | Tokens are in the Android Keystore or iOS Keychain. Backups are off, unencrypted traffic is refused, and links cannot sign anybody in |
| 15 | Medium | Admin panel | Protection against injected scripts depends on the web host being set up by hand, and allows inline scripts. An unattended panel stays signed in | Headers are only described in the manual | The build puts a strict policy with script fingerprints into each page and writes the server headers. Sign-out after two hours without use |
| 16 | Medium | Release builds | Signed with the public debug key | No release key yet | **Open.** The build accepts your own key now, but only you can make it |
| 17 | Low | `is_admin`, `get_vendor_id`, `is_location_owner`, `_tifbox_phone_taken` | Reveal who is an admin or kitchen, and which numbers have an account | They answer about anybody | They answer only about the person who asks |
| 18 | Low | `coupons` | Every signed-in user can list all codes | Rule `true` | The list is closed. Codes are checked one at a time |
| 19 | Low | `orders`, `order_deliveries` | Customers and riders can read what the kitchen is paid and TIFBOX's profit | Column rights | Hidden. A kitchen reads its own share, admins read all |
| 20 | Low | `vendors` | Visitors can collect the kitchens' phone numbers and contact names | Column rights | Hidden from visitors |
| 21 | Low | File folders | Unlimited uploads, any file ending, and photos can be listed before approval | Rules check only the folder | Picture endings only, with a limit per order and per kitchen. The folder cannot be listed |
| 22 | Low | Contact form | One sender can use up the hourly limit for everybody | Only a total limit | 5 an hour for each sender, 300 in total |
| 23 | Low | Database | 8 privileged functions without a fixed search path. Visitors hold table rights and trigger functions they do not need | Left from the older backend | Fixed. Visitors can call only 5 functions |
| 24 | Low | Website build tool | Vite has a critical advisory. It affects the development server, not the published site | Old version | Updated to Vite 7. No known problems left |
| 25 | Low | Website | No content policy and no forced HTTPS in the server file | Never set | Policy, forced HTTPS and headers added |

**Checked and found in order:** access rules on all 43 tables; nobody but the server writes orders, meals, plans or payments of customers;
prices, discounts, wallet and cut-offs are worked out by the database; the same order cannot be placed twice; UPI numbers cannot be used
twice; screenshots are private; no dynamic SQL with user text; no private key in any app, panel or website; `npm audit` for the panel
and OSV for 137 app packages show nothing.

Three smaller problems came up during the fixing and are closed too: cash could be recorded for a meal without a rider by a request without a
person (not reachable from outside), the apps accepted a sign-in from any `tifbox://` link, and an admin could change a wallet balance without a record.

## 4. Sign-in

- Codes are made, checked and limited by Supabase. **Its settings decide how strong this is**, see section 9.
- Asking for a code does not tell whether the number has an account. A new code ends the old one.
- Signing out ends the session on the server. Blocking, a new password or a new number ends all sessions of that person. A token already
  handed out can live up to an hour, but the database refuses blocked accounts at once.

## 5. Database

- 43 tables, all with access rules switched on. 97 rules, 156 functions, 27 triggers, 3 views.
- The 3 views run with the owner's rights on purpose. Each has its condition inside, and tests check what every role gets.
- No text from users is put together into SQL. All privileged functions have a fixed search path.
- All changes are in one file: `tifbox_app/supabase/migrations/20261229120000_security_hardening.sql`. It changes rules, rights and
  functions, and adds two columns (`profiles.super_admin`, `support_tickets.sender`). No record is removed. All present admins become owners.

## 6. Keys, files and packages

- No private key in the apps, the panel or the website, and no source maps. The service-role key is only in `database_migration/secrets.env`.
- Payment screenshots are private. Only the customer, the kitchen of the order and admins open them. They cannot be replaced.
- Kitchen photos are public by address, also before approval. The app shows approved ones only.
- Packages: no known problems in the panel, the website (after the update) and the apps (143 packages). Tools: `npm audit` and the OSV database.

## 7. What changed for people

- Admins who are not owners no longer manage admins. Owners do this under Admin team.
- An admin signs in again after two hours without use.
- Kitchens and riders cannot mark a meal delivered before its day. An admin can.
- A customer needs a number proven with a code to order, and can place 10 orders a day.
- Android 7 or newer is needed.

## 8. Tests after the fixes

| Test | Result |
|---|---|
| Attacks and rights to keep, on the database (`audit_attacks_test.sql`) | 74 of 74. Before the fixes 22 passed; some of the others test things that did not exist yet |
| Older database tests | 289 of 289 |
| Upgrade rehearsal: old version, update, then all roles through the API, with 14 new attack checks | 85 of 85 |
| The same on the real project, with temporary accounts | 85 of 85 |
| Admin panel in Chrome, checked in the database | 384 of 384 |
| Every panel page at three widths, with the strict policy | 156 of 156 |
| Panel calculations | 22 of 22 |
| Apps with their real queries | 31 of 31 |
| App screens, flows and app security | 1,089 of 1,089 |
| Website pages at three widths, with the strict policy | 17 of 17 |
| The six finished Android files: backups off, unencrypted traffic refused, no private key inside | 6 of 6 |

Older tests were changed only where they expected the unsafe behaviour or prepared data in a way that is now refused.
Checked against the OWASP lists for web, API and mobile apps (MASVS and MASTG, by reading the code and settings).
**Not tested:** apps on a real phone, taking an app apart, real SMS codes, high load, and Supabase's own systems.

## 9. What is left

| Priority | What | Who |
|---|---|---|
| 1 | Give people only the new apps, and put the new panel online with its hidden file `.htaccess` | You |
| 2 | Make your own signing key before giving the apps to anyone (`tifbox_app/README.md`). With the test key, anybody can make a changed app that phones accept as an update | You |
| 3 | Supabase > Authentication: codes of 6 digits, 10 minutes, 60 seconds between codes, a limit per hour, and CAPTCHA when SMS is on. Bots can otherwise run up the SMS bill. The apps need a small change before CAPTCHA can be switched on | You |
| 4 | Two-step sign-in for admins. The panel does not have it yet | To be built |
| 5 | Turn on leaked-password protection in Supabase, and use a strong password and two-step sign-in for the Supabase account itself | You |
| 6 | Old project: run `old_project_urgent_fix.sql` and replace its service-role key | You |
| 7 | Remove admin accounts nobody uses | You |

**Known and accepted for now**

- Email sign-up must stay open while kitchens and staff sign in by email. Such accounts can read only their own empty account, and cannot order.
- One customer can use a coupon more than once, until the coupon's own limit.
- The price zone follows the area name in the address, so a customer could type another area. The kitchen's distance is checked by the map place.
- Uploaded pictures are checked by ending, stated type and size, not by content.
- A kitchen can change its own UPI ID. This is written to the activity log but nobody is alerted.
- A UPI screenshot can be faked. The kitchen must look in its bank account.
