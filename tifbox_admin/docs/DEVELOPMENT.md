# Development setup

The local setup never touches the live project. `dev/stack.mjs`, `dev/seed.sql` and the tests refuse any address that is not this computer.

- **PostgreSQL 17** on port 55432. Data folder: `tifbox_app/build/tmp/pg`.
  Start: `pg_ctl -D <folder> -o "-p 55432" -w start`. Stop: `pg_ctl -D <folder> stop`.
- **Databases**: `tdev`, made from the installation file in `tifbox_app/supabase/migrations`.
- **PostgREST 14** (the API server Supabase uses): set `POSTGREST` to the program's path. Default: `F:/tfx/postgrest/v14/postgrest.exe`.
- `dev/auth.sql` makes a plain PostgreSQL answer like Supabase. `dev/seed.sql` fills it with invented people, and orders placed through the app's own function.

To reset the sample data: `psql -p 55432 -h 127.0.0.1 -U postgres -d tdev -f dev/seed.sql`

## A build for the browser tests

    set DIST_DIR=.next-test
    set NEXT_PUBLIC_SUPABASE_URL=http://127.0.0.1:54321
    set NEXT_PUBLIC_SUPABASE_ANON_KEY=local-anon
    npm run build

## What is different from real Supabase

Sign-in and file upload are small stand-ins. The rules for private pictures are the real ones. SMS, rate limits and live updates are not tested locally.
