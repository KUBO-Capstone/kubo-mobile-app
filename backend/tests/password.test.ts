import { test } from "node:test";
import assert from "node:assert/strict";
import { hashPassword, verifyPassword } from "#utils/password";

test('a hash verifies its own password and no other', async () => {
    const stored = await hashPassword('Str0ng!pass');
    assert.match(stored, /^scrypt\$[0-9a-f]{32}\$[0-9a-f]{128}$/);
    assert.equal(await verifyPassword('Str0ng!pass', stored), true);
    assert.equal(await verifyPassword('Str0ng!pasS', stored), false);
});

test('rows from before hashing are never compared as plaintext', async () => {
    assert.equal(await verifyPassword('hunter2', 'hunter2'), false);
    assert.equal(await verifyPassword('', ''), false);
});

// The reason hashing is async: a burst of sign-ups must not freeze every
// other request. A timer that should tick every 10 ms keeps ticking while
// 24 hashes (over a second of CPU) run.
test('hashing does not block the event loop', async () => {
    let worstGap = 0;
    let last = performance.now();
    const ticker = setInterval(() => {
        const now = performance.now();
        worstGap = Math.max(worstGap, now - last);
        last = now;
    }, 10);
    try {
        const hashes = await Promise.all(Array.from({ length: 24 }, (_, i) => hashPassword(`Str0ng!pass${i}`)));
        assert.equal(new Set(hashes).size, 24);
    } finally {
        clearInterval(ticker);
    }
    // A sync scrypt holds the loop ~50-100 ms per hash.
    assert.ok(worstGap < 45, `event loop stalled for ${worstGap.toFixed(0)} ms`);
});
