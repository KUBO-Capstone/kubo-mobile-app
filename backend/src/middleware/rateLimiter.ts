import { Request, RequestHandler, Response } from "express";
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

/**
 * Whose budget a genuine, unexpired bearer token spends: its account and the
 * session version it was signed with (utils/token.ts). Only checks the
 * signature, so no database work. Every token of the current version shares
 * the account's budget; a revoked one (from before a password change) has a
 * budget of its own, so whoever still holds it cannot use up the account's.
 */
export const sessionBudgetKey = (userId: number, version: number): string => `${userId}:v${version}`;
const tokenBudgetKey = (req: Request): string | undefined => {
    const [scheme, token] = (req.headers.authorization ?? '').split(' ');
    const payload = scheme === 'Bearer' && token ? verifyToken(token) : undefined;
    return payload ? sessionBudgetKey(payload.sub, payload.ver) : undefined;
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
    skip: (req) => tokenBudgetKey(req) === undefined,
    keyGenerator: (req) => `user:${tokenBudgetKey(req)}`,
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
 * raised (RATE_LIMIT_REGISTER_PER_IP). Only accounts made count: one sign-up
 * is several requests when its email needs a code, and those before the last
 * cost little and have limits of their own (signupCodeAllowed).
 */
export const registerLimiter = limiter('Too many accounts created from this network. Please try again later.', {
    windowMs: 60 * MINUTE,
    limit: configured('REGISTER_PER_IP', 30),
    skipFailedRequests: true,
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

const TOO_MANY_RESETS = 'Too many password reset attempts. Please wait an hour and try again.';

/** Asking for a reset code, per email: each one sends an email and gives 5 more guesses at a code, so 3 an hour. */
export const resetRequestAccountLimiter = limiter(TOO_MANY_RESETS, {
    windowMs: 60 * MINUTE,
    limit: configured('RESET_PER_ACCOUNT', 3),
    skip: (req) => typeof req.body?.email !== 'string' || req.body.email.trim() === '',
    keyGenerator: (req) => `email:${(req.body.email as string).trim().toLowerCase()}`,
});

/** The same from one IP, for many emails. */
export const resetRequestIpLimiter = limiter(TOO_MANY_RESETS, {
    windowMs: 60 * MINUTE,
    limit: configured('RESET_PER_IP', 30),
    keyGenerator: clientIp,
});

/** Typing reset codes back, per IP. Only wrong ones count; each code takes 5 tries of its own. */
export const resetConfirmLimiter = limiter(TOO_MANY_RESETS, {
    windowMs: 60 * MINUTE,
    limit: configured('RESET_CONFIRM_PER_IP', 60),
    skipSuccessfulRequests: true,
    keyGenerator: clientIp,
});

/** Photo and video uploads: each one holds memory and goes to S3. Mounted behind requireAuth. */
export const uploadLimiter = limiter('Too many uploads. Please wait a while and try again.', {
    windowMs: 60 * MINUTE,
    limit: configured('UPLOADS_PER_USER', 120),
    keyGenerator: (req) => `user:${req.authUserId}`,
});

/**
 * Hits per key in fixed windows, for the limits express-rate-limit cannot
 * express: ones checked outside express (socket handshakes) and ones that
 * count only a kind of answer, after it is known (takenEmailLimiter).
 */
class WindowCounter {
    private readonly counts = new Map<string, { count: number; resetAt: number }>();

    constructor(private readonly windowMs: number) {
        // Forget keys whose window has passed, so the map does not grow forever.
        setInterval(() => {
            const now = Date.now();
            for (const [key, { resetAt }] of this.counts) if (now >= resetAt) this.counts.delete(key);
        }, windowMs).unref();
    }

    /** Hits so far in the key's current window. */
    count(key: string, now = Date.now()): number {
        const entry = this.counts.get(key);
        return entry && now < entry.resetAt ? entry.count : 0;
    }

    /** Records a hit; returns the count including it. */
    hit(key: string, now = Date.now()): number {
        const entry = this.counts.get(key);
        if (!entry || now >= entry.resetAt) {
            this.counts.set(key, { count: 1, resetAt: now + this.windowMs });
            return 1;
        }
        return ++entry.count;
    }

    /** Seconds until the key's window ends. */
    secondsLeft(key: string, now = Date.now()): number {
        const entry = this.counts.get(key);
        return entry ? Math.max(1, Math.ceil((entry.resetAt - now) / 1000)) : 0;
    }
}

const socketHandshakes = new WindowCounter(MINUTE);

/**
 * Socket.IO handshakes per account session version (sessionBudgetKey),
 * which express middleware never sees. A connection with a bad token is
 * refused on its signature alone; a good one costs a database lookup, which
 * a reconnect loop would repeat. Charged before that lookup, so a revoked
 * token in a loop spends only its own version's budget.
 */
export function socketHandshakeAllowed(budgetKey: string, now = Date.now()): boolean {
    return socketHandshakes.hit(budgetKey, now) <= configured('SOCKET_CONNECTS_PER_MINUTE', 30);
}

const takenEmailAnswers = new WindowCounter(60 * MINUTE);

// "An account with this email already exists" answers per IP. Sign-up has
// to say so - there is no email confirmation step to hide it behind - so
// this caps how many registered emails one network can find out about.
// Only those answers count, so a crowd signing up at once is not held back.
const takenEmailLimit = (): number => configured('TAKEN_EMAIL_PER_IP', 10);

const refuseTakenEmail = (res: Response, key: string): void => {
    res.set('Retry-After', String(takenEmailAnswers.secondsLeft(key)));
    res.status(429).json({ success: false, message: 'Too many sign-up attempts with emails that already have an account. Please try again later.' });
};

/**
 * Turns sign-ups away early once this IP has had all its "already has an
 * account" answers. Mounted after registerLimiter, which already caps
 * sign-ups of any kind. The answers themselves are counted by
 * sendEmailTaken, as each is given.
 */
export const takenEmailLimiter: RequestHandler = (req, res, next) => {
    const key = clientIp(req);
    if (takenEmailAnswers.count(key) >= takenEmailLimit()) {
        refuseTakenEmail(res, key);
        return;
    }
    next();
};

/**
 * Answers a sign-up whose email already has an account: the 409, or a 429
 * once this IP has had its share. Counted before the answer goes out, so
 * sign-ups running at once cannot learn about more emails than the limit.
 */
export function sendEmailTaken(req: Request, res: Response): void {
    const key = clientIp(req);
    if (takenEmailAnswers.hit(key) > takenEmailLimit()) {
        refuseTakenEmail(res, key);
        return;
    }
    res.status(409).json({ success: false, message: "An account with this email already exists" });
}

const signupCodesPerEmail = new WindowCounter(60 * MINUTE);
const signupCodesPerIp = new WindowCounter(60 * MINUTE);

/**
 * Whether another sign-up code may be emailed; answers with a 429 when not.
 * Per address, so nobody's inbox can be flooded and each gets few guesses;
 * per IP, so one network cannot use up the day's emails. Counted in the
 * controller, once the rest of the form is known to be fine.
 */
export function signupCodeAllowed(req: Request, res: Response, email: string): boolean {
    const ip = clientIp(req);
    for (const [counter, key, limit] of [
        [signupCodesPerEmail, email, configured('SIGNUP_CODES_PER_EMAIL', 3)],
        [signupCodesPerIp, ip, configured('SIGNUP_CODES_PER_IP', 40)],
    ] as const) {
        if (counter.count(key) < limit) continue;
        res.set('Retry-After', String(counter.secondsLeft(key)));
        res.status(429).json({ success: false, message: 'Too many codes were sent. Please try again in an hour, or continue with Google.' });
        return false;
    }
    signupCodesPerEmail.hit(email);
    signupCodesPerIp.hit(ip);
    return true;
}
