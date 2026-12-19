import { test } from "node:test";
import assert from "node:assert/strict";
import { GOOGLE_ONLY, loginRefusal, NO_ACCOUNT, WRONG_PASSWORD } from "#services/login.service";

test('a login that fails says whether the email or the password is wrong', () => {
    assert.equal(loginRefusal(undefined, false), NO_ACCOUNT);
    assert.equal(loginRefusal({ password_hash: 'scrypt$salt$key' }, false), WRONG_PASSWORD);
    assert.equal(loginRefusal({ password_hash: 'scrypt$salt$key' }, true), undefined);
});

test('an account made with Google and no password is pointed to Google', () => {
    assert.equal(loginRefusal({ password_hash: '' }, false), GOOGLE_ONLY);
});
