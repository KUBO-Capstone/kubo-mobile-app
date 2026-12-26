// What leaves the server when something fails (services/error-report.service.ts).
// A stand-in for Sentry on this computer receives the reports, so these tests
// look at the exact bytes sent.
import { after, before, beforeEach, test } from "node:test";
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { createServer, type Server } from "node:http";
import type { AddressInfo } from "node:net";
import { tmpdir } from "node:os";
import path from "node:path";
import { pathToFileURL } from "node:url";
import { gunzipSync } from "node:zlib";
import express from "express";

type Service = typeof import("#services/error-report.service");
let service: Service;
let fakeSentry: Server;
let api: Server;
let base: string;
let dsn: string;
let received: string[] = [];
let answer = 200;

const listen = (server: Server): Promise<number> =>
    new Promise((ok) => server.listen(0, "127.0.0.1", () => ok((server.address() as AddressInfo).port)));

before(async () => {
    fakeSentry = createServer((req, res) => {
        const parts: Buffer[] = [];
        req.on("data", (part) => parts.push(part)).on("end", () => {
            const body = Buffer.concat(parts);
            received.push((req.headers["content-encoding"] === "gzip" ? gunzipSync(body) : body).toString());
            // 0: never answers.
            if (answer) res.writeHead(answer).end("{}");
        });
    });
    dsn = `http://publickey@127.0.0.1:${await listen(fakeSentry)}/1`;
    service = await import("#services/error-report.service");
    const { errorHandler } = await import("#middleware/error.middleware");

    const users = express.Router();
    users.post("/:id/profile", () => {
        // Shaped like a Postgres error: the values are in `detail` too.
        throw Object.assign(new Error('duplicate key: "Juan Dela Cruz" juan@example.com +639171234567'), {
            code: "23505", detail: "Key (email)=(juan@example.com) already exists.", where: "secret-where",
        });
    });
    users.get("/:id/bad", () => { throw Object.assign(new Error("Bad request"), { status: 400 }); });
    const app = express();
    app.use(express.json());
    app.use("/api/users", users);
    app.use(errorHandler);
    api = createServer(app);
    base = `http://127.0.0.1:${await listen(api)}/api/users`;
});

after(async () => {
    for (const server of [fakeSentry, api]) { server.closeAllConnections(); await new Promise((ok) => server.close(ok)); }
});

beforeEach(() => { received = []; answer = 200; });

const quietly = async <T>(work: () => Promise<T>): Promise<T> => {
    const { error } = console;
    console.error = () => undefined;
    try { return await work(); } finally { console.error = error; }
};
const failingRequest = (id = "4821") => fetch(`${base}/${id}/profile?token=query-secret`, {
    method: "POST",
    headers: { "content-type": "application/json", authorization: "Bearer login-secret", cookie: "session=cookie-secret", "user-agent": "Pixel-9a" },
    body: JSON.stringify({ first_name: "body-secret" }),
});
const events = (): Record<string, any>[] =>
    received.flatMap((envelope) => envelope.split("\n")).filter((line) => line.includes('"exception"')).map((line) => JSON.parse(line));

test("nothing is sent while SENTRY_DSN is not set", async () => {
    delete process.env.SENTRY_DSN;
    assert.equal(service.startErrorReports(), false);
    assert.equal((await quietly(() => failingRequest())).status, 500);
    await service.sendPendingReports();
    assert.deepEqual(received, []);
});

test("a wrong SENTRY_DSN leaves reports off, and the server running", async () => {
    process.env.SENTRY_DSN = "not an address";
    const { warn } = console;
    const warnings: unknown[] = [];
    console.warn = (line) => { warnings.push(line); };
    try { assert.equal(await quietly(async () => service.startErrorReports()), false); } finally { console.warn = warn; }
    assert.match(String(warnings), /SENTRY_DSN is not a valid/);
});

test("a failed request is reported with where it failed, and nothing personal", async () => {
    process.env.SENTRY_DSN = dsn;
    process.env.NODE_ENV = "test";
    assert.equal(service.startErrorReports(), true);
    const response = await quietly(() => failingRequest());
    assert.deepEqual([response.status, await response.json()], [500, { success: false, message: "Internal server error" }]);
    await service.sendPendingReports();

    const [event, ...more] = events();
    assert.deepEqual(more, []);
    assert.deepEqual(event.tags, { where: "A request failed", method: "POST", route: "/api/users/:id/profile", status: "500", code: "23505" });
    assert.equal(event.exception.values[0].value, "duplicate key: [text] [email] #");
    const frames = event.exception.values[0].stacktrace.frames;
    assert.ok(frames.some((frame: { filename: string; lineno: number }) => frame.filename.includes("error-report.test") && frame.lineno > 0), "says where in the code");

    const sent = received.join("\n");
    for (const secret of ["Juan", "Dela Cruz", "juan@", "example.com", "917123", "4821", "login-secret", "cookie-secret", "query-secret", "body-secret", "secret-where", "Pixel", "127.0.0.1:" + new URL(base).port]) {
        assert.ok(!sent.includes(secret), `${secret} was sent`);
    }
    // A Sentry update that starts to add something must fail here first.
    assert.deepEqual(Object.keys(event).sort(), ["environment", "event_id", "exception", "level", "platform", "sdk", "tags", "timestamp"]);
    assert.equal(event.sdk.settings.infer_ip, "never");
});

test("the same failure is reported once, whoever it happens to; another one still is", async () => {
    await quietly(async () => { for (const id of ["1", "2", "3"]) await failingRequest(id); });
    service.reportError("Password reset email not sent", new Error("Brevo answered 401"));
    service.reportError("Password reset email not sent", new Error("Brevo answered 401"));
    await service.sendPendingReports();
    assert.deepEqual(events().map((event) => event.tags.where), ["Password reset email not sent"]);
});

test("a mistake in the request is not reported", async () => {
    assert.equal((await quietly(() => fetch(`${base}/7/bad`))).status, 400);
    await service.sendPendingReports();
    assert.deepEqual(events(), []);
});

test("whatever is thrown, only its kind is sent, and reporting never throws", async () => {
    for (const thrown of [{ email: "juan@example.com" }, "Juan", null, undefined]) {
        assert.doesNotThrow(() => service.reportError("Odd", thrown));
    }
    await service.sendPendingReports();
    assert.deepEqual(events().map((event) => event.exception.values[0].value).sort(), ["A object was thrown", "A string was thrown", "A undefined was thrown"]);
});

test("messages lose quoted text, addresses, numbers and keys, and keep the rest", () => {
    for (const [message, cleaned] of [
        ["connect ECONNREFUSED 10.31.4.5:5432", "connect ECONNREFUSED #.#.#.#:#"],
        ["The user's profile doesn't load", "The user's profile doesn't load"],
        ["invalid value 'Juan Santos' for column", "invalid value [text] for column"],
        ['Brevo answered 400: {"message":"juan@example.com is not', "Brevo answered #: {[text]:[text]"],
        ["GET https://bucket.s3.amazonaws.com/profiles/a.jpg?X-Amz-Signature=abc failed", "GET [url] failed"],
        ["bad token dGhpc2lzYXZlcnlsb25nc2VjcmV0a2V5", "bad token [key]"],
        ["sent to maría.niño@example.com", "sent to [email]"],
    ]) assert.equal(service.cleanMessage(message), cleaned);
    assert.equal(service.cleanMessage("a b ".repeat(200)).length, 200);
});

/** Runs a file or code of ours in a process of its own, away from backend/.env. */
const runApart = async (args: string[], env: NodeJS.ProcessEnv): Promise<{ code: number | null; output: string }> => {
    const { PATH, Path, SystemRoot, TEMP, TMPDIR } = process.env;
    const loader = pathToFileURL(require.resolve("tsx")).href;
    const child = spawn(process.execPath, ["--import", loader, ...args], {
        cwd: tmpdir(), env: { PATH: PATH ?? Path, SystemRoot, TEMP, TMPDIR, NODE_ENV: "test", ...env },
    });
    let output = "";
    child.stdout.on("data", (part) => { output += part; });
    child.stderr.on("data", (part) => { output += part; });
    const code = await new Promise<number | null>((ok) => child.once("close", ok));
    return { code, output };
};
const backend = path.resolve(__dirname, "..");

test("npm run error:test only says Sent when Sentry took the report", async () => {
    const script = path.join(backend, "src/scripts/test-error-report.ts");
    const taken = await runApart([script], { SENTRY_DSN: dsn });
    assert.equal(taken.code, 0, taken.output);
    assert.match(taken.output, /^Sent\./m);
    assert.equal(events()[0].exception.values[0].value, "Test error for [text], [email], #");

    const unreachable = `http://publickey@127.0.0.1:1/1`;
    for (const [how, status, to] of [["refused", 403, dsn], ["no answer", 0, dsn], ["unreachable", 200, unreachable]] as const) {
        answer = status;
        const failed = await runApart([script], { SENTRY_DSN: to });
        assert.equal(failed.code, 1, how);
        assert.doesNotMatch(failed.output, /^Sent\./m, how);
        assert.match(failed.output, /did not confirm the report/, how);
    }
});

test("a server that cannot load or start is reported", async () => {
    const server = path.join(backend, "src/server.ts");
    // A setting is missing: fails while the modules load.
    const loading = await runApart([server], { SENTRY_DSN: dsn });
    assert.equal(loading.code, 1, loading.output);
    assert.deepEqual(events().map((event) => [event.tags.where, event.exception.values[0].value]), [
        ["Server crash", "Missing required environment variable: PGHOST"],
    ]);

    // The database cannot be reached: fails in start().
    received = [];
    const starting = await runApart([server], {
        SENTRY_DSN: dsn, AUTH_SECRET: "error-report-test-secret-at-least-32-chars", AWS_REGION: "ap-southeast-1", S3_BUCKET: "none", DDB_MESSAGES_TABLE: "none",
        PGHOST: "127.0.0.1", PGPORT: "1", PGDATABASE: "none", PGUSER: "none", PGPASSWORD: "none", PGSSLMODE: "disable",
    });
    assert.equal(starting.code, 1, starting.output);
    assert.deepEqual(events().map((event) => event.tags.where), ["The server could not start"]);
});

for (const [how, code] of [["an uncaught error", "setTimeout(() => { throw new Error('crash of Juan@example.com') }, 10)"], ["a promise nobody caught", "Promise.reject(new Error('crash of Juan@example.com'))"]]) {
    test(`a crash from ${how} is reported, and still ends the server`, async () => {
        const script = `require("./src/services/error-report.service").startErrorReports(); setInterval(() => {}, 1000); ${code};`;
        const child = spawn(process.execPath, ["--import", "tsx", "-e", script], {
            cwd: path.resolve(__dirname, ".."), env: { ...process.env, SENTRY_DSN: dsn, NODE_ENV: "test" }, stdio: "ignore",
        });
        assert.equal(await new Promise((ok) => child.once("exit", ok)), 1);
        const [event, ...more] = events();
        assert.deepEqual(more, []);
        assert.equal(event.tags.where, "Server crash");
        assert.equal(event.exception.values[0].value, "crash of [email]");
    });
}
