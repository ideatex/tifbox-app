# Putting the panel online

The panel is a folder of files. The backend is already installed (see `database_migration/README.md`).

1. **Make the first admin** if there is none: `python setup.py admin` in `database_migration`.
2. **Build**:

       copy .env.example .env.production.local     (then fill in the address and the public key)
       npm install
       npm run build

   The finished site is the folder `out`.
3. **Host** the folder `out` at its own address, for example `admin.tifbox.in`. Any static host works.
4. **Security headers.** The build makes them. The policy against foreign scripts is inside every page. The rest is in `out/.htaccess`
   (Hostinger and other Apache servers) and `out/_headers` (Netlify, Cloudflare Pages). Upload these files too: names that start with a
   dot are easily missed. On any other host, set the headers that are listed in `_headers` by hand.

   The browser tests run with the same headers. Serve `404.html` for unknown addresses. Do not redirect them to `index.html`.
5. **Check**: sign in, open Today, Orders and Settings, and add the first kitchen. It should appear in the customer app.

To go back, put the previous `out` folder online again. Back up the database from time to time: [BACKUP.md](BACKUP.md).
