# Database (PostgreSQL on Supabase)

The backend stores everything except chat messages in PostgreSQL on Supabase.
Chat messages are in DynamoDB (`backend/src/models/message.model.ts`) and
photos in S3 ([media_storage.md](media_storage.md)).

- Connection pool: `backend/src/database/pg.ts`. Every model queries through it.
- Schema: `backend/src/database/migrations/*.sql`, applied in file-name order
  by `npm run db:migrate`, which records each file in `schema_migrations`.

## Configuration (`backend/.env`)

| Variable | |
|---|---|
| `PGHOST`, `PGPORT`, `PGDATABASE`, `PGUSER`, `PGPASSWORD` | The Supabase host and login. In the dashboard, click **Connect** and choose **Session pooler**. |
| `PGSSLROOTCERT` | Set to `certs/supabase-ca.crt`, and run the backend from `backend/`. Without it, the backend expects the old RDS certificate and the connection fails. |
| `PGSSLMODE` | Leave unset for Supabase. Set to `disable` only for a Postgres on your own machine. |

Use the session pooler (port 5432). The transaction pooler (port 6543) does
not support the session-level lock that `npm run db:migrate` takes, and the
direct connection needs IPv6 or the paid IPv4 add-on.

`npx tsx src/scripts/test-connections.ts` checks the database, DynamoDB and S3
in one go. Its database line still says "RDS Postgres", but it checks whatever
`PGHOST` points at.

## Supabase project

- The project is `kubo-dev`, running Postgres 17.
- The free plan allows 500 MB per project and pauses a project after about a
  week of low activity. If the backend suddenly cannot connect, check whether
  the project is paused and restore it from the dashboard.
- The Data API is turned off. The backend does not use it: it connects
  directly as `postgres`.

## Commands (run in `backend/`)

| Command | |
|---|---|
| `npm run db:migrate` | Applies the migrations the database does not have yet. Safe to run again. |
| `npm run seed` | Adds the bagsakan centers. No accounts or listings: those come from the app. No market prices: those come from the kubo-market-price service. Safe to run again. |
| `npm run db:reset -- --yes` | **Deletes every row**, migrates, then seeds. Without `--yes` it only tells you which database it would wipe. On the shared Supabase database this wipes everyone's data. |
| `npm run db:backup` | Saves a copy of the whole database to a new file. Only reads. See [Backups](#backups). |
| `npm run db:restore-test` | Checks that the newest backup can be restored, using a temporary database on your own computer. |

The server checks on startup that every migration has been applied. If one
is missing it does not start, and tells you to run `npm run db:migrate`.

## Backups

Supabase's free plan makes no backups, so we make our own. They cover this
database only: chat messages (DynamoDB) and photos (S3) are not in them.

**A backup holds people's names, contact numbers, addresses and password
hashes.** Never share one, and never put one in this public repository
(`db:backup` refuses to, and git ignores `*.dump`).

### Set up a computer once

1. Download the PostgreSQL 17 zip for Windows x86-64 from
   <https://www.enterprisedb.com/download-postgresql-binaries>. Nothing needs
   installing. The version must not be older than the server's (17).
2. Extract only the three folders needed, in PowerShell:

       mkdir "$env:USERPROFILE\kubo-tools"
       tar -xf "<downloaded>.zip" -C "$env:USERPROFILE\kubo-tools" pgsql/bin pgsql/lib pgsql/share

   To keep them somewhere else, set `KUBO_PG_BIN` to their `bin` folder.
3. Backups go to `OneDrive\kubo-backups`. To use another folder, such as a USB
   drive, set `KUBO_BACKUP_DIR`. OneDrive must be running and signed in, or the
   files stay on this computer only.

### Make one and check it

Run in `backend/`:

    npm run db:backup
    npm run db:restore-test

Each backup is two files: `kubo-<date>_<time>.dump`, and a `.dump.json` with
the row counts that `db:restore-test` compares with. Keep both. Old backups are
never deleted. Make one every day that people use the app during the study, and
before every migration. Check the newest one with `db:restore-test` about once a
week. If OneDrive is not running, upload both files at onedrive.com.

### Optional: every day, by itself

Not turned on: backups are made by hand with the commands above. To have Windows
make one every day instead, run this in PowerShell, in `backend/` (once per computer; one computer is enough):

    $a = New-ScheduledTaskAction -Execute 'cmd.exe' -Argument '/c npm run db:backup >> "%LOCALAPPDATA%\kubo-backup.log" 2>&1' -WorkingDirectory (Get-Location).Path
    $t = New-ScheduledTaskTrigger -Daily -At 9pm
    $s = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -RunOnlyIfNetworkAvailable
    Register-ScheduledTask -TaskName 'Kubo database backup' -Action $a -Trigger $t -Settings $s

It runs only while you are signed in to Windows. If the computer was off at 9
pm, it runs when it is next on. Nothing warns you when it fails, so look at the
date of the newest file regularly; the reason is in
`%LOCALAPPDATA%\kubo-backup.log`. To stop it:
`Unregister-ScheduledTask -TaskName 'Kubo database backup'`.

### Restore after losing data

1. Stop the backend on Render (Settings > Suspend), so nothing is written
   halfway through.
2. If the old database can still be read, run `npm run db:backup` first. It may
   hold rows that are newer than the last backup.
3. Create a **new** Supabase project. Never restore over the old one: it may
   still be needed.
4. In PowerShell, using the new project's Session pooler host and user:

       & "$env:USERPROFILE\kubo-tools\pgsql\bin\pg_restore.exe" --exit-on-error --single-transaction --no-owner --no-privileges --schema=public --host=<new host> --port=5432 --username=<new user> --dbname=postgres "<file>.dump"

   It asks for the new database password. If anything fails, nothing is saved,
   and it can be run again.
5. Turn off the new project's Data API (see above).
6. Change `PGHOST`, `PGUSER` and `PGPASSWORD` on Render and in `.env`, then
   resume the backend. Its startup check confirms that every migration is there.

Everything after the backup was made is lost, except chat messages and photos.
A chat started after it is no longer in the database, and its number can be
given to a new chat, which would then show the old messages. Before resuming,
raise the counters past any number already used:

    SELECT setval('conversations_conversation_id_seq', (SELECT last_value FROM conversations_conversation_id_seq) + 1000);
    SELECT setval('users_user_id_seq', (SELECT last_value FROM users_user_id_seq) + 1000);

## Changing the schema

Add a new numbered file, for example `005_<what>.sql`. Never edit a file that
has already been applied. Wrap the file in `BEGIN; ... COMMIT;` and make it
safe to re-run (`IF NOT EXISTS`, guarded `DO` blocks), like the existing ones.
Then run `npm run db:migrate`, and tell the team to run it too.

## What the code relies on

- **Return types.** `numeric` and `bigint` (prices, quantities, `COUNT`) come
  back as JS numbers. `date` comes back as `'YYYY-MM-DD'`, and `timestamptz`
  as an ISO string. `jsonb` (`users.profile_privacy`, `reviews.tags`) comes
  back already parsed. All of this is set up in `pg.ts`.
- **Requests run concurrently.** SQLite ran one request at a time, so a
  "check, then write" in a controller could not be interrupted. On Postgres
  it can, so the writes guard themselves:
  - Status changes only apply from the status that was checked. The model
    returns `undefined` if another request got there first, and the
    controller answers 409.
  - Unique indexes back the "already exists" checks: one thread per buyer
    and listing, one open offer, one order per accepted offer, one review per
    side, one account per email. A violation also answers 409.
  - Stock is only taken if it is still there (see below).
- **Transactions.** Multi-step writes go through `withTransaction` in `pg.ts`.

## Offers, orders and the closed deal

An offer carries its full terms: price, quantity, and how the produce
changes hands (`negotiations.delivery_method` with `drop_off_center_id` or
`courier_name`). The buyer can only pick centers and couriers the seller
supports (`seller_bagsakan_centers`, `seller_couriers`; an empty list means
"any"). A seller can optionally give one listing its own choices
(`products.custom_fulfillment` with `product_bagsakan_centers` /
`product_couriers`, migration 007); that listing then uses them instead,
and the profile's are left as they are. A seller's counter can change any of the terms, including moving to
a farther center at a higher price, and replaces the offer on the table.
A seller's decline can carry a `decline_reason` the buyer sees in the chat.

Accepting an offer locks those terms and creates the order in the same
transaction (status `pending`, shown as "In progress"); there is no
separate "arrange pickup" step. Offers from before migration 006 have no
handover terms and keep the old flow: accepted, then the buyer places the
order.

When the seller hands the order over (to the courier, or at the center),
the order records the tracking number, optional photos of the produce
(`orders.handover_photos`, keys under `handovers/` in S3) and the time
(`orders.shipped_at`), migration 008. Both sides see them on the order.

The deal counts as closed when the buyer confirms receipt (order
`delivered`). That is when both sides see the "deal closed" screen
(`celebration_pending` in the conversation) and can review each other.

## Stock and "sold out"

`products.available_quantity` is what a buyer can still get, and a listing
reads `out of stock` only when that reaches zero (or the seller marks it by
hand).

- **Accepting an offer takes its quantity off the listing**, in the same
  transaction as the accept. If the listing has less left than the offer,
  the accept is refused (409) and the seller can counter with less. The
  order created at acceptance holds that stock. (An offer from before
  migration 006 records it in `negotiations.reserved_quantity` instead.)
- **Placing an older offer's order** does not take stock again: it clears
  `reserved_quantity`, and from then on the order holds the stock.
- **Stock comes back** when an accepted offer is cancelled before it is
  ordered (`PATCH /negotiations/:id` with `action: "cancel"`, either side),
  or when a pending order is cancelled. A listing that was sold out only
  because nothing was left becomes `available` again.
- Offers accepted before migration 005 have `reserved_quantity` NULL; their
  stock is taken when the order is placed, as it used to be.

## Listing locations and the map

A listing shows its seller's farm address (`farmer_profiles`) when they have
one, and otherwise the town they registered with. On the map a farm an admin
has verified (`verification_status = 'verified'`) is plotted at its own
coordinates; everyone else, a pending or rejected farm included, is plotted
at their town, and left off the map while their town has no point yet. Farmers add and move their farm in the app (Account Settings >
Farm Location, `PUT /api/users/:id/farm-address`); a new or moved farm goes
back to `pending`, and saving it unchanged keeps its status.

A seller with a verified farm can also offer **pickup at the farm** on a
listing (`products.allows_farm_pickup`, migration 019), as a third
`delivery_method` (`'farm'`) beside bagsakan center pickup and courier
delivery. It is never a listing's only method, and it is only offered while
the farm is verified with a pin (`farm_pickup_available` on listings, offers
and threads); the offer, accept and order paths check that again. Before a
deal buyers see only the town. The order copies the farm's address, landmark
and pin (`orders.pickup_*`) when it is made, and only the order's buyer and
seller get it. `pickup_address` is `text` (migration 020): the joined street,
barangay, town and province can be longer than 400 characters.
Town points are looked up once from OpenStreetMap by
`backend/src/services/geocoding.service.ts` and kept in `place_coordinates`.
Only the town and province names are sent. The lookup runs in the background
on server start and whenever a listing or an address may have added a town;
`GEOCODING_ENABLED=false` in `backend/.env` turns it off.

## Reports

Two tables, for two different things:

- `reports`: app feedback and bug reports from the drawer's Report page
  (`POST /reports`).
- `moderation_reports` (migration 010): a listing or an account reported
  from the kebab menu on the listing page or a profile
  (`POST /reports/listings/:id` and `POST /reports/users/:id`, body
  `{ "reason": "..." }`). `product_id` is set for a listing report and NULL
  for a profile report. `reported_user_id` is always set: for a listing it is
  the seller. `status` starts as `open`. Nobody can report themselves or
  their own listing, and a user can have only one open report per listing
  and per profile (a second one answers 409). Nothing in the app reads these
  yet: review them in the Supabase table editor.

## Legacy SQLite files

`backend/src/config/database.ts` is the old SQLite setup. The server no longer
uses it. Its data file, `backend/src/database/db.sqlite`, held only test data
and was removed from the repo in December 2026. The two one-off scripts that
read it, `migrate:uploads` (local photos to S3) and `migrate:messages` (old
chat messages to DynamoDB), have nothing left to copy.

## AWS RDS (previous setup, not in use)

The database ran on AWS RDS until November 2026, then moved to Supabase to
avoid RDS costs during development. The details below are kept for reference
in case the project moves back. `backend/certs/global-bundle.pem` and the
default certificate path in `backend/src/database/pg.ts` come from this setup.

| Variable | |
|---|---|
| `PGHOST`, `PGPORT`, `PGDATABASE`, `PGUSER`, `PGPASSWORD` | The RDS endpoint and login. |
| `PGSSLROOTCERT` | Optional. Path to the RDS CA bundle; defaults to `backend/certs/global-bundle.pem`. |
| `PGSSLMODE` | Leave unset for RDS. Set to `disable` only for a Postgres on your own machine. |

Your IP has to be allowed by the RDS security group (inbound TCP 5432) for
the connection to work. `npx tsx src/scripts/test-connections.ts` checks RDS,
DynamoDB and S3 in one go.

`npm run db:reset -- --yes` on the shared RDS wipes everyone's data.
