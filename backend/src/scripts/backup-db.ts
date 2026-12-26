import 'dotenv/config'; // must stay first: database/pg reads PG* when loaded
import { execFile } from 'child_process';
import fs from 'fs';
import os from 'os';
import path from 'path';
import { promisify } from 'util';
import type { ClientBase } from 'pg';

// Saves a copy of the database PGHOST/PGDATABASE point at to a new dated file.
// Only reads the database, and never changes or removes an older backup:
//   npm run db:backup
// Check that a backup can be restored with `npm run db:restore-test`. How to
// restore one for real is in docs/database.md, "Backups".
//
//   KUBO_BACKUP_DIR  where the files go (default: OneDrive\kubo-backups)
//   KUBO_PG_BIN      the PostgreSQL 17 programs (default: kubo-tools\pgsql\bin
//                    in the user folder)

const run = promisify(execFile);

/** What a database holds, saved next to its backup to check a restore against. */
export interface Contents {
    rows: Record<string, number>;
    objects: Record<string, number>;
}

export const backupFolder = (env: NodeJS.ProcessEnv = process.env): string =>
    path.resolve(env.KUBO_BACKUP_DIR?.trim() || path.join(env.OneDrive || path.join(os.homedir(), 'OneDrive'), 'kubo-backups'));

/** The full path of a PostgreSQL program such as pg_dump. */
export function pgTool(name: string, env: NodeJS.ProcessEnv = process.env): string {
    const bin = env.KUBO_PG_BIN?.trim() || path.join(os.homedir(), 'kubo-tools', 'pgsql', 'bin');
    const file = path.join(bin, process.platform === 'win32' ? `${name}.exe` : name);
    if (!fs.existsSync(file)) {
        throw new Error(`${file} was not found. Get the PostgreSQL 17 files (docs/database.md, "Backups") or set KUBO_PG_BIN.`);
    }
    return file;
}

/**
 * Backups hold people's names, numbers, addresses and password hashes, and
 * this repository is public: refuses a folder inside any git repository. Also
 * refuses to create the parent folder, so a missing OneDrive or USB drive is
 * noticed instead of the files going somewhere that is not copied anywhere.
 */
export function checkBackupFolder(folder: string): void {
    for (let dir = path.resolve(folder); ; dir = path.dirname(dir)) {
        if (fs.existsSync(path.join(dir, '.git'))) {
            throw new Error(`Backups contain personal data and must not be inside a git repository (${dir}). Choose another KUBO_BACKUP_DIR.`);
        }
        if (dir === path.dirname(dir)) break;
    }
    if (!fs.existsSync(path.dirname(path.resolve(folder)))) {
        throw new Error(`${path.dirname(path.resolve(folder))} does not exist. Is the drive connected? Set KUBO_BACKUP_DIR to use another folder.`);
    }
}

/** kubo-2026-12-26_213005.dump, in this computer's time. */
export function backupName(now: Date): string {
    const two = (n: number): string => String(n).padStart(2, '0');
    return `kubo-${now.getFullYear()}-${two(now.getMonth() + 1)}-${two(now.getDate())}`
        + `_${two(now.getHours())}${two(now.getMinutes())}${two(now.getSeconds())}.dump`;
}

/** Rows in every table, and how many of each other kind of thing the schema has. */
export async function readContents(client: ClientBase): Promise<Contents> {
    const tables = await client.query<{ name: string; quoted: string }>(`
        SELECT tablename AS name, quote_ident(tablename) AS quoted FROM pg_tables WHERE schemaname = 'public' ORDER BY tablename
    `);
    const rows: Record<string, number> = {};
    for (const { name, quoted } of tables.rows) {
        rows[name] = (await client.query<{ n: number }>(`SELECT COUNT(*)::int AS n FROM public.${quoted}`)).rows[0].n;
    }
    const { rows: [objects] } = await client.query<Record<string, number>>(`
        SELECT (SELECT COUNT(*)::int FROM pg_class WHERE relnamespace = 'public'::regnamespace AND relkind = 'i') AS indexes,
               (SELECT COUNT(*)::int FROM pg_class WHERE relnamespace = 'public'::regnamespace AND relkind = 'S') AS sequences,
               (SELECT COUNT(*)::int FROM pg_constraint WHERE connamespace = 'public'::regnamespace) AS constraints,
               (SELECT COUNT(*)::int FROM pg_proc WHERE pronamespace = 'public'::regnamespace) AS functions,
               (SELECT COUNT(*)::int FROM pg_trigger t JOIN pg_class c ON c.oid = t.tgrelid
                WHERE c.relnamespace = 'public'::regnamespace AND NOT t.tgisinternal) AS triggers
    `);
    return { rows, objects };
}

async function main(): Promise<void> {
    const pgDump = pgTool('pg_dump');
    const folder = backupFolder();
    checkBackupFolder(folder);
    fs.mkdirSync(folder, { recursive: true });
    const file = path.join(folder, backupName(new Date()));
    if (fs.existsSync(file)) throw new Error(`${file} already exists.`);
    // Only a finished backup gets the .dump name.
    const partial = `${file}.partial`;

    // Loaded here, not at the top: it needs the PG* settings, which the tests
    // that load this file do not have.
    const { pool } = require('#database/pg') as typeof import('#database/pg');
    const client = await pool.connect();
    try {
        // Counted and copied from one snapshot, so the two agree even while
        // people are using the app.
        await client.query('BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY');
        const { rows: [{ snapshot }] } = await client.query<{ snapshot: string }>('SELECT pg_export_snapshot() AS snapshot');
        const contents = await readContents(client);
        const local = process.env.PGSSLMODE === 'disable';
        // The login reaches pg_dump through the environment, never its
        // command line, which other programs can see.
        await run(pgDump, [
            '--format=custom', '--schema=public', '--no-owner', '--no-privileges', '--no-password',
            '--lock-wait-timeout=30s', `--snapshot=${snapshot}`, `--file=${partial}`,
        ], {
            env: {
                ...process.env,
                PGCONNECT_TIMEOUT: '30',
                ...(local ? {} : { PGSSLMODE: 'verify-full', PGSSLROOTCERT: path.resolve(process.env.PGSSLROOTCERT ?? 'certs/global-bundle.pem') }),
            },
        });
        await client.query('COMMIT');
        fs.writeFileSync(`${file}.json`, JSON.stringify(contents, null, 2));
        fs.renameSync(partial, file);
        const tables = Object.values(contents.rows);
        console.log(`Saved ${file} (${Math.ceil(fs.statSync(file).size / 1024)} KB): ${tables.length} tables, ${tables.reduce((a, b) => a + b, 0)} rows.`);
    } finally {
        fs.rmSync(partial, { force: true });
        client.release(true);
        await pool.end();
    }
}

if (require.main === module) {
    main().catch((error) => {
        console.error(`Backup failed: ${error instanceof Error ? error.message : String(error)}`);
        process.exitCode = 1;
    });
}
