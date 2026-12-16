import { beforeEach, test } from "node:test";
import assert from "node:assert/strict";
import { createResetCode, MAX_RESET_ATTEMPTS, PasswordResetStore, resetPassword } from "#services/password-reset.service";
import { canSendMail, resetCodeMail, sendMail } from "#services/mail.service";

process.env.AUTH_SECRET = 'password-reset-test-secret-32-characters';

class MemoryStore implements PasswordResetStore {
    codes = new Map<number, { hash: string; attempts: number }>();
    passwords = new Map<number, string>();
    async save(userId: number, hash: string) { this.codes.set(userId, { hash, attempts: 0 }); }
    async takeAttempt(userId: number, max: number) {
        const code = this.codes.get(userId);
        if (!code || code.attempts >= max) return undefined;
        code.attempts++;
        return code.hash;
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
