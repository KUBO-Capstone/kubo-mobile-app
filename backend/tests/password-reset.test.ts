import { beforeEach, test } from "node:test";
import assert from "node:assert/strict";
import { checkResetCode, createResetCode, MAX_RESET_ATTEMPTS, PasswordResetStore, resetPassword } from "#services/password-reset.service";
import { canSendMail, resetCodeMail, sendMail } from "#services/mail.service";

process.env.AUTH_SECRET = 'password-reset-test-secret-32-characters';

class MemoryStore implements PasswordResetStore {
    codes = new Map<number, { hash: string; attempts: number }>();
    passwords = new Map<number, string>();
    async save(userId: number, hash: string) { this.codes.set(userId, { hash, attempts: 0 }); }
    // Compares and counts without awaiting in between, as the database does in one statement.
    async tryCode(userId: number, hash: string, max: number) {
        const code = this.codes.get(userId);
        if (!code || code.attempts >= max) return false;
        if (code.hash !== hash) code.attempts++;
        return code.hash === hash;
    }
    async setPassword(userId: number, hash: string, password: string) {
        if (this.codes.get(userId)?.hash !== hash) return false;
        this.codes.delete(userId);
        this.passwords.set(userId, password);
        return true;
    }
}

let store: MemoryStore;
let hashes: number;
const hash = async () => { hashes++; return 'hashed'; };
const other = (code: string) => (code === '000000' ? '000001' : '000000');
beforeEach(() => { store = new MemoryStore(); hashes = 0; });

test('the emailed code sets the password, once', async () => {
    const code = await createResetCode(7, store);
    assert.match(code, /^\d{6}$/);
    assert.ok(!store.codes.get(7)!.hash.includes(code), 'the code itself is not stored');
    assert.equal(await resetPassword(7, code, hash, store), true);
    assert.equal(store.passwords.get(7), 'hashed');
    assert.equal(await resetPassword(7, code, hash, store), false);
});

test('wrong guesses run out, cost no password hash, and then the right code fails too', async () => {
    const code = await createResetCode(7, store);
    for (let i = 0; i < MAX_RESET_ATTEMPTS; i++) assert.equal(await resetPassword(7, other(code), hash, store), false);
    assert.equal(hashes, 0);
    assert.equal(await resetPassword(7, code, hash, store), false);
});

test('a code works for its own account only, and a new one replaces it', async () => {
    const first = await createResetCode(7, store);
    store.codes.set(8, store.codes.get(7)!);
    assert.equal(await resetPassword(8, first, hash, store), false);
    let second = await createResetCode(7, store);
    while (second === first) second = await createResetCode(7, store);
    assert.equal(await resetPassword(7, first, hash, store), false);
    assert.equal(await resetPassword(7, second, hash, store), true);
});

test('checking the code first leaves it live for setting the password', async () => {
    const code = await createResetCode(7, store);
    assert.equal(await checkResetCode(7, other(code), store), false);
    // Checked more times than there are tries: a right code uses none.
    for (let i = 0; i < MAX_RESET_ATTEMPTS + 2; i++) assert.equal(await checkResetCode(7, code, store), true);
    assert.equal(store.codes.get(7)!.attempts, 1, 'only the wrong guess is counted');
    assert.equal(await resetPassword(7, code, hash, store), true);
    assert.equal(await checkResetCode(7, code, store), false, 'spent once the password is set');
});

test('with one try left, right codes sent together all pass, and a wrong one still uses it up', async () => {
    const code = await createResetCode(7, store);
    for (let i = 0; i < MAX_RESET_ATTEMPTS - 1; i++) await checkResetCode(7, other(code), store);
    const checks = await Promise.all([1, 2, 3].map(() => checkResetCode(7, code, store)));
    assert.deepEqual(checks, [true, true, true]);
    assert.equal(await checkResetCode(7, other(code), store), false);
    assert.equal(await checkResetCode(7, code, store), false, 'five wrong tries end the code');
});

test('a new code keeps its own wrong tries, whatever was checked before it', async () => {
    const first = await createResetCode(7, store);
    assert.equal(await checkResetCode(7, first, store), true);
    let second = await createResetCode(7, store);
    while (second === first) second = await createResetCode(7, store);
    await checkResetCode(7, other(second), store);
    await checkResetCode(7, other(second), store);
    assert.equal(await checkResetCode(7, second, store), true);
    assert.equal(store.codes.get(7)!.attempts, 2);
});

test('wrong checks use up the same tries as wrong resets', async () => {
    const code = await createResetCode(7, store);
    for (let i = 0; i < MAX_RESET_ATTEMPTS; i++) assert.equal(await checkResetCode(7, other(code), store), false);
    assert.equal(await checkResetCode(7, code, store), false);
    assert.equal(await resetPassword(7, code, hash, store), false);
    assert.equal(hashes, 0);
});

test('email goes out only when set up, and a refusal is an error', async () => {
    delete process.env.BREVO_API_KEY;
    delete process.env.MAIL_LOG_ONLY;
    assert.equal(canSendMail(), false);
    process.env.BREVO_API_KEY = 'key';
    process.env.MAIL_FROM = 'kubo@example.com';
    assert.equal(canSendMail(), true);
    let sent: { url: string; body: Record<string, unknown> } | undefined;
    const answer = (status: number): typeof fetch => async (url, init) => {
        sent = { url: String(url), body: JSON.parse(String(init?.body)) };
        return new Response('{"message":"sender not valid"}', { status });
    };
    await sendMail(resetCodeMail('ana@example.com', '123456', 15, 'en'), answer(201));
    assert.equal(sent?.url, 'https://api.brevo.com/v3/smtp/email');
    assert.deepEqual(sent?.body.to, [{ email: 'ana@example.com' }]);
    assert.match(String(sent?.body.textContent), /123456/);
    await assert.rejects(sendMail(resetCodeMail('ana@example.com', '123456', 15, 'fil'), answer(400)), /sender not valid/);
    assert.match(String(sent?.body.textContent), /minuto/);
});
