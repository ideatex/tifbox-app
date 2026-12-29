# Backing up the live database

Only the owner can do this, because it needs the database password.

1. Open Supabase, then your project, then **Connect**. Choose **Session pooler** and copy the connection string (port 5432). Put your database password in it. If you do not know it: Project Settings → Database → Reset password. Resetting it breaks any server that uses the old one.
2. In a terminal, in the `tifbox_admin` folder:

       python backup/backup.py

3. Paste the connection string when asked. It is not shown and not saved.

The tool only reads from the live project. It then restores the copy into a temporary database on this computer and compares every table, row and rule. The last line must say **VERIFIED**. If it says NOT VERIFIED, stop, and do not install any update.

The backup is in `F:\tifbox_backups\<date and time>`. It holds customers' names, addresses and phone numbers. Keep it private, and keep a second copy somewhere safe.

**Not in the backup:** uploaded pictures (Storage files), and the settings of the Supabase dashboard (sign-in providers, SMS, API keys, edge functions).

## Restoring

    pg_restore --no-owner --clean --if-exists -d "<connection string>" tifbox.dump

This overwrites what is there. Try it on a new Supabase project first.
