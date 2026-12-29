# TIFBOX Admin

The admin panel for TIFBOX, rebuilt from scratch. The brief is in [docs/BRIEF.md](docs/BRIEF.md).

- **Next.js 16** (App Router), React 19, TypeScript. No CSS framework: the design system is `src/app/globals.css` and `src/ui/`.
- **Exported as static files.** There is no Next.js server and there are no API routes.
- The browser talks to the TIFBOX Supabase project with the signed-in admin's own rights. Row level security and database functions decide what is allowed. The service_role key is never used.
- It adds no tables or columns. It uses the tables and functions that the app uses.

## Run it on this computer (made-up data)

You need PostgreSQL on port 55432 with the `tdev` database, and PostgREST. See [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).

    npm install
    npm run dev:stack     # first window: local API on 127.0.0.1:54321
    npm run dev           # second window: http://127.0.0.1:5190

Sign in with `admin@dev.local` / `Tifbox-dev-1`. This account exists only in the local database.

## Put it online

See [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md). How to back up the database: [docs/BACKUP.md](docs/BACKUP.md).

## Where things are

| Folder | What it holds |
|---|---|
| `src/app/<module>/page.tsx` | One folder per page of the panel |
| `src/features/` | Parts that several pages share: meal status, kitchen and rider forms, wallet, payouts, report sums |
| `src/ui/` | Buttons, cards, forms, tables, dialogs, chart |
| `src/shell/` | Sign-in, menu, search, page frame |
| `src/lib/` | Database access and error messages, statuses, dates and money, CSV |
| `backup/` | Live database backup, with a restore test |
| `dev/` | Local API, sample data. Never used in production |
| `tests/` | Unit and browser tests |

## Rules the code follows

- **Never show success for a change that did not happen.** Every write goes through `write()` or `rpc()` in `src/lib/db.ts`. Row level security hides rows instead of failing, so a write that touched no rows is reported as an error.
- **Money and status changes use the database functions.** Pages never update `orders`, `meals_ledger` or a wallet directly.
- **Nobody can mark a cash order as paid here.** It becomes paid when the rider records the cash.
- **Every change is written to the activity log** (`audit_logs`), by the database function or by `audit()`.
- **Statuses have many spellings** in the database. Use the groups in `src/lib/status.ts`, never a raw value.
- **Days are Indian days.** Use `today()`, `dayStart()` and `dayEnd()`.
- Search, filters, sorting and page number are in the address, so any view can be bookmarked.

## Tests

    npm run test:unit            # dates, money, forms, reports, CSV
    npm run test:e2e             # uses every action, then checks the database and what the app reads
    npm run test:pages           # every page at desktop, tablet and phone width

The browser tests need Chrome and a test build in `.next-test` (see docs/DEVELOPMENT.md). They only accept a local database.
