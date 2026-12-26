// Signing up with an email needs the code sent to it (SIGNUP_EMAIL_CODE),
// through the real POST /api/auth/register. The database and Brevo are
// stand-ins: no email leaves this computer.
import { after, before, beforeEach, describe, test } from "node:test";
import assert from "node:assert/strict";
import type { Server } from "node:http";
import type { AddressInfo } from "node:net";

type Codes = typeof import("#services/signup-code.service");
let codes: Codes;
let server: Server;
let url: string;
let mails: { to: string; subject: string; text: string }[] = [];
let brevoWorks = true;
const accounts = new Map<string, number>();
const realFetch = globalThis.fetch;

before(async () => {
    Object.assign(process.env, {
        PGHOST: "127.0.0.1", PGPORT: "1", PGDATABASE: "none", PGUSER: "none", PGPASSWORD: "none", PGSSLMODE: "disable",
        AWS_REGION: "ap-southeast-1", S3_BUCKET: "none", DDB_MESSAGES_TABLE: "none",
        AUTH_SECRET: "signup-code-test-secret-at-least-32-chars", BREVO_API_KEY: "test", MAIL_FROM: "kubo@example.com",
        // Low, so the test reaches it: accounts made per network and hour.
        RATE_LIMIT_REGISTER_PER_IP: "6",
    });
    globalThis.fetch = (async (input: string | URL | Request, init?: RequestInit) => {
        if (!String(input).startsWith("https://api.brevo.com/")) return realFetch(input, init);
        if (!brevoWorks) return new Response("no", { status: 500 });
        const { to: [{ email }], subject, textContent } = JSON.parse(String(init!.body));
        mails.push({ to: email, subject, text: textContent });
        return new Response("{}", { status: 201 });
    }) as typeof fetch;
    const { UserModel } = await import("#models/user.model");
    const { LegalModel } = await import("#models/legal.model");
    Object.assign(UserModel, {
        findByEmail: async (email: string) => (accounts.has(email) ? { user_id: accounts.get(email), email } : undefined),
        createWithAddress: async (user: { email: string }) => {
            accounts.set(user.email, accounts.size + 1);
            return { user_id: accounts.size, role: "consumer", email: user.email, password_hash: "hash" };
        },
        tokenVersion: async () => 0,
    });
    LegalModel.needsAcceptance = async () => false;
    codes = await import("#services/signup-code.service");
    const { default: app } = await import("../src/app");
    await new Promise<void>((ok) => { server = app.listen(0, "127.0.0.1", () => ok()); });
    url = `http://127.0.0.1:${(server.address() as AddressInfo).port}/api/auth/register`;
});

after(async () => {
    globalThis.fetch = realFetch;
    server.closeAllConnections();
    await new Promise((ok) => server.close(ok));
});

beforeEach(() => { mails = []; brevoWorks = true; process.env.SIGNUP_EMAIL_CODE = "true"; });

const signUp = async (email: string, extra: Record<string, unknown> = {}) => {
    const { error } = console;
    console.error = () => undefined;
    try {
        const response = await fetch(url, {
            method: "POST",
            headers: { "content-type": "application/json" },
            body: JSON.stringify({
                first_name: "Ana", last_name: "Reyes", email, password: "Str0ng!pass", contact_number: "+639171234567",
                region: "NCR", province: "", city_municipality: "Manila", zip_code: "1000", accepted_terms: true, ...extra,
            }),
        });
        return { status: response.status, body: await response.json() as { code?: string; message?: string; data?: { token?: string } } };
    } finally { console.error = error; }
};
const codeIn = (mail: { text: string }) => /\d{6}/.exec(mail.text)![0];
const other = (code: string) => (code === "000000" ? "000001" : "000000");

test("the account is made only once the emailed code is typed back, and the code works once", async () => {
    const asked = await signUp("Ana@Example.com", { email_code: "" });
    assert.deepEqual([asked.status, asked.body.code], [403, "email_code_required"]);
    assert.equal(accounts.has("ana@example.com"), false, "no account yet");
    assert.equal(mails.length, 1);
    assert.equal(mails[0].to, "ana@example.com");
    const code = codeIn(mails[0]);
    assert.ok(!JSON.stringify(asked.body).includes(code), "the answer does not give the code away");

    const wrong = await signUp("ana@example.com", { email_code: other(code) });
    assert.equal(wrong.status, 400);
    assert.match(wrong.body.message!, /wrong or has expired/);
    assert.equal(accounts.has("ana@example.com"), false);

    const made = await signUp("ana@example.com", { email_code: ` ${code} ` });
    assert.equal(made.status, 201);
    assert.ok(made.body.data?.token, "signed in");
    assert.equal(codes.checkSignupCode("ana@example.com", code), false, "spent");
});

test("a code sent to one address does not work for another", async () => {
    await signUp("mine@example.com", { email_code: "" });
    const answer = await signUp("someone.else@example.com", { email_code: codeIn(mails[0]) });
    assert.equal(answer.status, 400);
    assert.equal(accounts.has("someone.else@example.com"), false);
});

test("an app that cannot ask for a code is told to update, and no email is sent", async () => {
    const answer = await signUp("old.app@example.com");
    assert.equal(answer.status, 403);
    assert.equal(answer.body.code, undefined);
    assert.match(answer.body.message!, /update Kubo/);
    assert.deepEqual(mails, []);
    assert.equal(accounts.has("old.app@example.com"), false);
});

test("nothing is emailed for an address that is taken, or is not one", async () => {
    accounts.set("taken@example.com", 99);
    assert.equal((await signUp("taken@example.com", { email_code: "" })).status, 409);
    for (const email of ["juan@gmail", "juan", "a@example.com,b@example.com"]) {
        const answer = await signUp(email, { email_code: "" });
        assert.deepEqual([answer.status, answer.body.message], [400, "Enter a valid email address"], email);
    }
    assert.deepEqual(mails, []);
});

test("when the email cannot be sent, the person is told", async () => {
    brevoWorks = false;
    const answer = await signUp("nomail@example.com", { email_code: "" });
    assert.equal(answer.status, 503);
    assert.match(answer.body.message!, /could not send your code/);
    assert.equal(answer.body.code, undefined);
});

test("an address gets three codes an hour, and only the newest works", async () => {
    for (let i = 0; i < 3; i++) assert.equal((await signUp("again@example.com", { email_code: "" })).body.code, "email_code_required");
    const limited = await signUp("again@example.com", { email_code: "" });
    assert.equal(limited.status, 429);
    assert.equal(mails.length, 3);
    const [first, , newest] = mails.map(codeIn);
    if (first !== newest) assert.equal(codes.checkSignupCode("again@example.com", first), false);
    assert.equal((await signUp("again@example.com", { email_code: newest })).status, 201);
});

test("with the switch off, sign-up works as before, for old and new apps, and sends nothing", async () => {
    for (const off of ["", "false"]) {
        process.env.SIGNUP_EMAIL_CODE = off;
        assert.equal((await signUp(`old${off}@example.com`)).status, 201);
        assert.equal((await signUp(`new${off}@example.com`, { email_code: "" })).status, 201);
    }
    assert.deepEqual(mails, []);
});

// Six accounts were made above, among many more requests.
test("the limit on accounts from one network counts accounts, not the requests before them", async () => {
    process.env.SIGNUP_EMAIL_CODE = "";
    assert.equal((await signUp("seventh@example.com")).status, 429);
});

describe("the code itself", () => {
    test("runs out after 15 minutes", () => {
        const code = codes.createSignupCode("time@example.com", 0);
        assert.match(code, /^\d{6}$/);
        assert.equal(codes.checkSignupCode("time@example.com", code, 15 * 60_000 - 1), true);
        assert.equal(codes.checkSignupCode("time@example.com", code, 15 * 60_000), false);
    });

    test("takes five wrong tries, then not even the right one", () => {
        const code = codes.createSignupCode("tries@example.com");
        for (let i = 0; i < codes.MAX_SIGNUP_CODE_ATTEMPTS; i++) assert.equal(codes.checkSignupCode("tries@example.com", other(code)), false);
        assert.equal(codes.checkSignupCode("tries@example.com", code), false);
    });
});
