import 'dotenv/config';
import { execFile, spawn } from 'child_process';
import { randomBytes } from 'crypto';
import fs from 'fs';
import net from 'net';
import os from 'os';
import path from 'path';
import { promisify } from 'util';
import { Client } from 'pg';
import { backupFolder, pgTool, readContents, type Contents } from './backup-db';

// Proves that a backup can be restored: puts it in a temporary Postgres on
// this computer, compares it with what the live database held when the backup
// was made, and removes the temporary copy. Never connects to the live one.
//   npm run db:restore-test                 the newest backup
//   npm run db:restore-test -- <file>.dump  a given one

const run = promisify(execFile);

/** The newest backup in a folder; their names sort by date. */
export function newestBackup(folder: string): string {
    const files = fs.existsSync(folder) ? fs.readdirSync(folder).filter((name) => /^kubo-.*\.dump$/.test(name)).sort() : [];
    const newest = files.at(-1);
    if (!newest) throw new Error(`No backup in ${folder}. Make one with: npm run db:backup`);
    return path.join(folder, newest);
}

/** Every way the restored database differs from the one backed up. */
export function differences(expected: Contents, restored: Contents): string[] {
    const found: string[] = [];
    for (const part of ['rows', 'objects'] as const) {
        for (const name of new Set([...Object.keys(expected[part]), ...Object.keys(restored[part])])) {
            const [want, got] = [expected[part][name], restored[part][name]];
            if (want !== got) found.push(`${name}: ${want ?? 'missing'} in the backup, ${got ?? 'missing'} restored`);
        }
    }
    return found;
}

const freePort = (): Promise<number> => new Promise((resolve, reject) => {
    const probe = net.createServer().once('error', reject).listen(0, '127.0.0.1', () => {
        const { port } = probe.address() as net.AddressInfo;
        probe.close(() => resolve(port));
    });
});

// pg_ctl's own output is dropped: on Windows the server keeps it open, and
// waiting for it to close would never end.
const pgCtl = (args: string[]): Promise<void> => new Promise((resolve, reject) => {
    spawn(pgTool('pg_ctl'), args, { stdio: 'ignore' })
        .once('error', reject)
        .once('exit', (code) => (code === 0 ? resolve() : reject(new Error(`pg_ctl ${args[0]} failed (${code})`))));
});

/** Restores a backup to a temporary Postgres, runs `work` with its login, and removes it. */
export async function withRestored<T>(file: string, work: (login: NodeJS.ProcessEnv) => Promise<T>): Promise<T> {
    const temp = fs.mkdtempSync(path.join(os.tmpdir(), 'kubo-restore-test-'));
    const data = path.join(temp, 'data');
    let started = false;
    try {
        const password = randomBytes(24).toString('hex');
        const passwordFile = path.join(temp, 'password');
        fs.writeFileSync(passwordFile, password);
        await run(pgTool('initdb'), ['-D', data, '-U', 'postgres', '-A', 'scram-sha-256', `--pwfile=${passwordFile}`, '-E', 'UTF8', '--locale=C', '--no-sync']);
        const port = await freePort();
        started = true;
        await pgCtl(['start', '-w', '-D', data, '-l', path.join(temp, 'log'), '-o', `-p ${port} -c listen_addresses=127.0.0.1 -c fsync=off`]);
        const login = { PGHOST: '127.0.0.1', PGPORT: String(port), PGUSER: 'postgres', PGPASSWORD: password, PGDATABASE: 'postgres', PGSSLMODE: 'disable' };
        await run(pgTool('pg_restore'), ['--exit-on-error', '--no-owner', '--no-privileges', '--no-password', '--schema=public', '--dbname=postgres', file], {
            env: { ...process.env, ...login },
        });
        return await work(login);
    } finally {
        if (started) await pgCtl(['stop', '-w', '-m', 'immediate', '-D', data]).catch(() => undefined);
        fs.rmSync(temp, { recursive: true, force: true, maxRetries: 10, retryDelay: 300 });
    }
}

async function main(): Promise<void> {
    const file = path.resolve(process.argv[2] ?? newestBackup(backupFolder()));
    const expected = JSON.parse(fs.readFileSync(`${file}.json`, 'utf8')) as Contents;
    console.log(`Restoring ${file}`);
    const start = Date.now();
    const problems = await withRestored(file, async (login) => {
        const client = new Client({
            host: login.PGHOST, port: Number(login.PGPORT), user: login.PGUSER, password: login.PGPASSWORD, database: login.PGDATABASE,
        });
        await client.connect();
        try {
            const restored = await readContents(client);
            for (const [table, count] of Object.entries(restored.rows)) console.log(`  ${table}: ${count}`);
            console.log(`  (${Object.entries(restored.objects).map(([kind, count]) => `${count} ${kind}`).join(', ')})`);
            return differences(expected, restored);
        } finally {
            await client.end();
        }
    });
    if (problems.length > 0) throw new Error(`the restored copy is different:\n  ${problems.join('\n  ')}`);
    console.log(`OK: everything in the backup was restored, in ${Math.round((Date.now() - start) / 1000)} s. The temporary copy is removed.`);
}

if (require.main === module) {
    main().catch((error) => {
        console.error(`Restore test failed: ${error instanceof Error ? error.message : String(error)}`);
        process.exitCode = 1;
    });
}
