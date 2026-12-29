# Publishing the website

The site is a folder of files. It needs no server program and no database of its own.

1. Copy `.env.example` to `.env` and fill it in.

| Setting | Use |
|---|---|
| `VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY` | The contact form. Use the public (anon or publishable) key, never the service-role key |
| `VITE_PLAY_STORE_URL`, `VITE_APP_STORE_URL` | Turn on the store buttons, and send phones from `/download` to their store |
| `ANDROID_CERT_SHA256`, `IOS_APP_ID` | Let `tifbox.in/open` links open the app |

2. Run `npm install` and `npm run build`.
3. Keep a copy of what is on the host now. Then upload everything in `dist/`, including the hidden files `.htaccess` and
   `.well-known`. On a host other than Apache, set up the same rules as `.htaccess`: `/plans` serves `plans.html`, `/menu`
   moves to `/meals`, `/support` moves to `/contact`, and any other address serves `app.html`.
4. Open `/`, `/plans`, `/menu`, `/login` (moves to `/download`) and `/no-such-page`. Send a message on `/contact` and look
   for it in the admin panel under Support.
5. Submit `sitemap.xml` in Google Search Console.

**Before you replace the old website:** its customer accounts, web ordering and staff panels are not part of this one.
While people still use them there, publish this site at another address, or wait until everyone has moved to the apps.

To go back, upload the copy from step 3.
