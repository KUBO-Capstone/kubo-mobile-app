import { randomBytes, scrypt, timingSafeEqual } from 'crypto';

// Password hashing built on node's crypto so the project gains no native dependency
const KEY_LENGTH = 64;
const SCHEME = 'scrypt';

// One scrypt takes ~50-100 ms of CPU. The async form runs on libuv's thread
// pool, so the event loop keeps serving everyone else meanwhile; the sync
// form froze the whole server for each hash, and 100 sign-ups at once kept
// every other request waiting ~10 s (measured).
//
// The pool is small (UV_THREADPOOL_SIZE, default 4) and also does DNS lookups
// for new Postgres/AWS connections and file reads. A burst of sign-ups
// could take every thread and stall those, so hashes run a thread fewer
// than the pool at a time and the rest wait their turn here.
const threadPoolSize = Number(process.env.UV_THREADPOOL_SIZE) || 4;
export const MAX_CONCURRENT_HASHES = Math.max(1, threadPoolSize - 1);
// Past this many waiting, answer 503 at once rather than keep a phone
// waiting half a minute. Rate limits (middleware/rateLimiter.ts) mean only a
// crowd of genuine users gets here.
export const MAX_QUEUED_HASHES = 500;

/**
 * Thrown when too many hashes are already waiting; the error handler turns
 * `status` into the response code, and `expose` lets this message through.
 */
export class PasswordHashBusyError extends Error {
    readonly status = 503;
    readonly expose = true;
    constructor() {
        super('The server is busy. Please try again in a moment.');
    }
}

let running = 0;
const waiting: Array<() => void> = [];

async function withHashSlot<T>(work: () => Promise<T>): Promise<T> {
    if (running >= MAX_CONCURRENT_HASHES) {
        if (waiting.length >= MAX_QUEUED_HASHES) throw new PasswordHashBusyError();
        // A finishing hash hands its slot straight to the next in line.
        await new Promise<void>((resolve) => waiting.push(resolve));
    } else {
        running++;
    }
    try {
        return await work();
    } finally {
        const next = waiting.shift();
        if (next) next();
        else running--;
    }
}

const deriveKey = (password: string, salt: string): Promise<Buffer> =>
    withHashSlot(() => new Promise<Buffer>((resolve, reject) => {
        scrypt(password, salt, KEY_LENGTH, (error, key) => (error ? reject(error) : resolve(key)));
    }));

/** Hashes a plaintext password into a `scrypt$salt$key` string for storage. */
export async function hashPassword(password: string): Promise<string> {
    const salt = randomBytes(16).toString('hex');
    const derivedKey = (await deriveKey(password, salt)).toString('hex');
    return `${SCHEME}$${salt}$${derivedKey}`;
}

// Hashed against when there is no real hash to check, so that takes as long as checking one.
const DECOY_SALT = randomBytes(16).toString('hex');

/**
 * Compares a plaintext password against a stored hash in constant time.
 * Always does one scrypt, even when `storedHash` is not a hash at all: ''
 * for a Google-only account or a login for an email nobody registered.
 * Answering those faster would tell which emails have an account.
 */
export async function verifyPassword(password: string, storedHash: string): Promise<boolean> {
    const [scheme, salt, key] = storedHash.split('$');
    if (scheme !== SCHEME || !salt || !key) {
        // Rows written before hashing existed are rejected rather than
        // silently compared as plaintext.
        await deriveKey(password, DECOY_SALT);
        return false;
    }

    const derivedKey = await deriveKey(password, salt);
    const storedKey = Buffer.from(key, 'hex');
    if (derivedKey.length !== storedKey.length) {
        return false;
    }
    return timingSafeEqual(derivedKey, storedKey);
}
