// The safety rules of `npm run db:backup` and `npm run db:restore-test`.
import { after, before, test } from "node:test";
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";

const { backupFolder, backupName, checkBackupFolder, pgTool } = require("../src/scripts/backup-db") as typeof import("../src/scripts/backup-db");
const { differences, newestBackup } = require("../src/scripts/restore-test") as typeof import("../src/scripts/restore-test");

const repo = path.resolve(__dirname, "../..");
let temp: string;
before(() => { temp = fs.mkdtempSync(path.join(os.tmpdir(), "kubo-backup-rules-")); });
after(() => fs.rmSync(temp, { recursive: true, force: true }));

test("a backup is never saved inside a git repository", () => {
    for (const folder of [repo, path.join(repo, "backend", "backups"), path.join(repo, "not", "there", "yet")]) {
        assert.throws(() => checkBackupFolder(folder), /must not be inside a git repository/, folder);
    }
    assert.doesNotThrow(() => checkBackupFolder(path.join(temp, "kubo-backups")));
});

test("a missing drive or OneDrive folder is an error, not a new folder", () => {
    assert.throws(() => checkBackupFolder(path.join(temp, "no-drive", "kubo-backups")), /does not exist/);
    assert.deepEqual(fs.readdirSync(temp), []);
});

test("git ignores backup files, should one end up in the repository", () => {
    for (const name of ["kubo-2026-12-26_213005.dump", "backend/kubo.dump", "backend/kubo.dump.json", "docs/kubo.dump.partial"]) {
        assert.equal(execFileSync("git", ["check-ignore", name], { cwd: repo, encoding: "utf8" }).trim(), name);
    }
});

test("backups go to OneDrive unless KUBO_BACKUP_DIR says otherwise", () => {
    assert.equal(backupFolder({ OneDrive: temp }), path.join(temp, "kubo-backups"));
    assert.equal(backupFolder({ OneDrive: temp, KUBO_BACKUP_DIR: path.join(temp, "usb") }), path.join(temp, "usb"));
});

test("every backup gets its own name, and the newest one is restored", () => {
    const names = [new Date(2026, 11, 26, 21, 30, 5), new Date(2026, 11, 26, 21, 30, 6), new Date(2027, 0, 2, 1, 2, 3)].map(backupName);
    assert.deepEqual(names, ["kubo-2026-12-26_213005.dump", "kubo-2026-12-26_213006.dump", "kubo-2027-01-02_010203.dump"]);
    const folder = path.join(temp, "several");
    fs.mkdirSync(folder);
    assert.throws(() => newestBackup(folder), /No backup in/);
    // An unfinished backup does not count.
    for (const name of [...names, "kubo-2027-01-03_010203.dump.partial"]) fs.writeFileSync(path.join(folder, name), "");
    assert.equal(newestBackup(folder), path.join(folder, names[2]));
});

test("missing PostgreSQL programs are named", () => {
    assert.throws(() => pgTool("pg_dump", { KUBO_PG_BIN: temp }), /pg_dump.*was not found/);
});

test("a restore that lost a row, a table or an index is reported", () => {
    const live = { rows: { users: 11, orders: 8 }, objects: { indexes: 60 } };
    assert.deepEqual(differences(live, structuredClone(live)), []);
    assert.deepEqual(differences(live, { rows: { users: 10 }, objects: { indexes: 59 } }), [
        "users: 11 in the backup, 10 restored",
        "orders: 8 in the backup, missing restored",
        "indexes: 60 in the backup, 59 restored",
    ]);
});
