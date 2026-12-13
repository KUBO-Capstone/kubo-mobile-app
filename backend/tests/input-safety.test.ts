import { test } from "node:test";
import assert from "node:assert/strict";
import type { Request, Response } from "express";
import { errorHandler } from "../src/middleware/error.middleware";
import { PasswordHashBusyError } from "#utils/password";
import { escapeLike, likePattern } from "#utils/like-pattern";

// What the error handler would send for [error].
function answerFor(error: unknown): { status: number; body: { message: string } } {
    const sent = { status: 0, body: { message: '' } };
    const res = {
        status(code: number) { sent.status = code; return this; },
        json(body: { message: string }) { sent.body = body; return this; },
    } as unknown as Response;
    const log = console.error;
    console.error = () => {};
    try {
        errorHandler(error, {} as Request, res, () => {});
    } finally {
        console.error = log;
    }
    return sent;
}

test("a server failure never sends its own message to the client", () => {
    // What node-postgres throws, for instance: names the host and the constraint.
    const pgError = Object.assign(new Error('duplicate key value violates unique constraint "uq_users_email_lower": Key (lower(email))=(ana@kubo.local)'), { code: '23505' });
    assert.deepEqual(answerFor(pgError), { status: 500, body: { success: false, message: 'Internal server error' } });
    assert.equal(answerFor(new Error('getaddrinfo ENOTFOUND db.internal.example')).body.message, 'Internal server error');
});

test("a request error, and one written to be shown, keep their message", () => {
    const badJson = Object.assign(new Error('Unexpected token } in JSON at position 10'), { status: 400, expose: true });
    assert.deepEqual(answerFor(badJson), { status: 400, body: { success: false, message: 'Unexpected token } in JSON at position 10' } });
    assert.deepEqual(answerFor(new PasswordHashBusyError()),
        { status: 503, body: { success: false, message: 'The server is busy. Please try again in a moment.' } });
    // A 5xx from a library that does not say it is safe stays hidden.
    assert.equal(answerFor(Object.assign(new Error('upstream at 10.0.0.5 refused'), { status: 502 })).body.message, 'Internal server error');
});

test("search text is matched literally, wildcards included", () => {
    assert.equal(escapeLike('50%_off\\'), '50\\%\\_off\\\\');
    assert.equal(likePattern('%'), '%\\%%');
    assert.equal(likePattern("o'brien"), "%o'brien%", 'quotes are left to the query parameter');
});
