import { Request } from "express";
import { ipKeyGenerator, Options, rateLimit, RateLimitRequestHandler } from "express-rate-limit";
import { verifyToken } from "#utils/token";

// Request rate limits. Every request passes the two global limits (app.ts);
// the endpoints worth attacking (passwords, sign-up, uploads) have tighter
// ones of their own (auth.routes.ts, user.routes.ts and the upload routes).
//
// Counts live in this process's memory: they reset on restart, and several
// server instances would each count separately. One instance is what runs
// today; going to more needs a shared store (Redis) here.
//
// Clients are told by IP. Many phones can share one public IP (mobile
// carriers' NAT, a school or office Wi-Fi), so per-IP limits are set well
// above one person's use, and signed-in traffic is also limited per account.
// Behind a load balancer or reverse proxy, set TRUST_PROXY (see app.ts) or
// every phone looks like the proxy's one IP.
//
// Each limit can be changed without a code change: RATE_LIMIT_<NAME>.

const MINUTE = 60_000;

const configured = (name: string, fallback: number): number => {
    const value = Number(process.env[`RATE_LIMIT_${name}`]);
    return Number.isInteger(value) && value > 0 ? value : fallback;
};

/** The user id of a genuine, unexpired bearer token. Only checks the signature, so no database work. */
const tokenUserId = (req: Request): number | undefined => {
    const [scheme, token] = (req.headers.authorization ?? '').split(' ');
    return scheme === 'Bearer' && token ? verifyToken(token)?.sub : undefined;
};

// IPv6 clients are grouped by /56, what one home or phone is usually given,
// so hopping between addresses in one's own block does not reset the count.
const clientIp = (req: Request): string => ipKeyGenerator(req.ip ?? req.socket.remoteAddress ?? 'unknown');

const limiter = (message: string, options: Partial<Options>): RateLimitRequestHandler => rateLimit({
    // RateLimit-* and Retry-After response headers (IETF draft 8), so a
    // client can see how long to wait.
    standardHeaders: 'draft-8',
    legacyHeaders: false,
    // Same shape as every other API error; the app shows `message`.
    message: { success: false, message },
    ...options,
});

const SLOW_DOWN = 'Too many requests. Please wait a moment and try again.';

/** Every request, per IP: a ceiling against floods, high enough for many phones behind one carrier IP. */
export const ipLimiter = limiter(SLOW_DOWN, {
    windowMs: MINUTE,
    limit: configured('IP_PER_MINUTE', 1200),
    keyGenerator: clientIp,
});

/** Every request with a valid token, per account, wherever it comes from. */
export const userLimiter = limiter(SLOW_DOWN, {
    windowMs: MINUTE,
    limit: configured('USER_PER_MINUTE', 300),
    skip: (req) => tokenUserId(req) === undefined,
    keyGenerator: (req) => `user:${tokenUserId(req)}`,
});

const TOO_MANY_LOGINS = 'Too many sign-in attempts. Please wait 15 minutes and try again.';

// "Only failures count" works by counting every attempt as it arrives and
// giving it back when it succeeds, so attempts still in flight all count.
// The per-IP login limits are set high enough that a crowd on one network
// signing in at once (100 in a load test) all gets through; guessing at
// any one account is held to far less by loginAccountLimiter.

/** Trying many accounts' passwords from one IP. Only failed attempts count. */
export const loginIpLimiter = limiter(TOO_MANY_LOGINS, {
    windowMs: 15 * MINUTE,
    limit: configured('LOGIN_PER_IP', 100),
    skipSuccessfulRequests: true,
    keyGenerator: clientIp,
});

/**
 * Password guessing at one account from many IPs. Only failed attempts
 * count, so the owner signing in normally is never held back; someone
 * guessing can at worst make them wait 15 minutes.
 */
export const loginAccountLimiter = limiter(TOO_MANY_LOGINS, {
    windowMs: 15 * MINUTE,
    limit: configured('LOGIN_PER_ACCOUNT', 10),
    skipSuccessfulRequests: true,
    skip: (req) => typeof req.body?.email !== 'string' || req.body.email.trim() === '',
    keyGenerator: (req) => `email:${(req.body.email as string).trim().toLowerCase()}`,
});

/**
 * Account creation from one IP. Each sign-up costs a password hash and
 * database rows. A whole class on one Wi-Fi signing up together needs this
 * raised (RATE_LIMIT_REGISTER_PER_IP).
 */
export const registerLimiter = limiter('Too many accounts created from this network. Please try again later.', {
    windowMs: 60 * MINUTE,
    limit: configured('REGISTER_PER_IP', 30),
    keyGenerator: clientIp,
});

/** Google sign-in: each attempt is a token check against Google's keys. Only failures count. */
export const googleLoginLimiter = limiter(TOO_MANY_LOGINS, {
    windowMs: 15 * MINUTE,
    limit: configured('GOOGLE_LOGIN_PER_IP', 100),
    skipSuccessfulRequests: true,
    keyGenerator: clientIp,
});

/** Guessing the current password with a stolen session. Mounted behind requireAuth. */
export const passwordChangeLimiter = limiter('Too many wrong passwords. Please wait 15 minutes and try again.', {
    windowMs: 15 * MINUTE,
    limit: configured('PASSWORD_CHANGE_PER_USER', 5),
    skipSuccessfulRequests: true,
    keyGenerator: (req) => `user:${req.authUserId}`,
});

/** Photo and video uploads: each one holds memory and goes to S3. Mounted behind requireAuth. */
export const uploadLimiter = limiter('Too many uploads. Please wait a while and try again.', {
    windowMs: 60 * MINUTE,
    limit: configured('UPLOADS_PER_USER', 120),
    keyGenerator: (req) => `user:${req.authUserId}`,
});

/**
 * Socket.IO handshakes per account, which express middleware never sees.
 * A connection with a bad token is refused on its signature alone; a
 * good one costs a database lookup, which a reconnect loop would repeat.
 */
export function socketHandshakeAllowed(userId: number, now = Date.now()): boolean {
    const limit = configured('SOCKET_CONNECTS_PER_MINUTE', 30);
    const entry = socketHandshakes.get(userId);
    if (!entry || now >= entry.resetAt) {
        socketHandshakes.set(userId, { count: 1, resetAt: now + MINUTE });
        return true;
    }
    entry.count++;
    return entry.count <= limit;
}

const socketHandshakes = new Map<number, { count: number; resetAt: number }>();
// Forget accounts whose window has passed, so the map does not grow forever.
setInterval(() => {
    const now = Date.now();
    for (const [userId, { resetAt }] of socketHandshakes) if (now >= resetAt) socketHandshakes.delete(userId);
}, MINUTE).unref();
