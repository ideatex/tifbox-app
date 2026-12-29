# TIFBOX marketing website

The public website on `tifbox.in`. It explains the service and sends people to the mobile app. Ordering, payments,
accounts and every staff screen are in the apps and the admin panel, not here.

Its only link to the TIFBOX backend is the message form on `/contact` and `/delete-account`. The form adds a message to
the support list in the admin panel. It uses the public key and can read nothing. Without the two `VITE_SUPABASE_`
values the site still works, except for that form.

## Run and build

```sh
npm install
cp .env.example .env      # the address and public key of the backend, for the contact form
npm run dev
npm run build             # writes dist/, one finished HTML file per page
```

## Change the website

| To change | Edit |
|---|---|
| Phone, email, guide prices | `src/site/config.ts` |
| Store links | `.env` |
| Page titles, search descriptions, FAQ answers, redirects | `src/site/pages.ts` |
| Page text and layout | `src/site/views.tsx` |
| Header, footer, buttons, QR code | `src/site/ui.tsx` |
| Colours, type and spacing | `src/site/site.css` |
| Pictures of the app and food | `public/site/`, always in the two widths named at the end of each file |

Until a store link is set in `.env`, the store buttons read "Coming soon" and are not links, and the main button opens a
WhatsApp message. Set the link and build again: the buttons, `/download`, the QR code and the search data follow by themselves.

Only state what the service really does. Guide prices are copied by hand from the price list in the admin panel, so
update them when it changes. The phone pictures `public/site/app-*.webp` are
screenshots of the app with sample data. Take new ones with `tifbox_app/tool/shots_test.dart` when a screen changes.

## Check

Needs Chrome, or `BROWSER_CHANNEL=msedge`. It tests `dist/`: every page at three widths, links, search tags, redirects,
the plan picker, store buttons and the contact form with a made-up answer. `scripts/shoot.mjs` takes pictures of pages.

```sh
VITE_SUPABASE_URL=http://127.0.0.1:59999 VITE_SUPABASE_ANON_KEY=test npm run build
npm run check
```

Build again with the real values before you publish.

Headings use Anek Latin (SIL Open Font License, `src/site/fonts/OFL.txt`), cut down to basic Latin letters and the rupee
sign. Other letters fall back to a system font.
