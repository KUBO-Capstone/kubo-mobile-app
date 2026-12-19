import { createHmac, timingSafeEqual } from 'crypto';

// Signed session tokens built on node's crypto, same reasoning as password.ts:
// no dependency. Shape is `base64url(payload).base64url(hmac-sha256)` - a JWT
// without the header, since there is only ever one algorithm.
//
// A token is only as safe as AUTH_SECRET: whoever knows it can sign in as
// anyone. Revoking tokens before they expire is services/session.service.ts.

export type TokenPayload = {
    /** user_id of the signed-in user. */
    sub: number;
    role: string;
    /** Expiry, seconds since the epoch. */
    exp: number;
    /**
     * users.token_version when the token was issued; raising it (a password
     * change) revokes every token issued before. Tokens from before this
     * field existed have none and count as version 0.
     */
    ver: number;
};

const TOKEN_TTL_SECONDS = 7 * 24 * 60 * 60;
// Public (it is in git), so only ever used in development.
const DEV_SECRET = 'kubo-dev-secret-change-me';
const EXAMPLE_SECRET = 'change-me-to-a-long-random-string'; // .env.example
export const MIN_SECRET_LENGTH = 32;

/** Why AUTH_SECRET cannot be trusted to sign tokens, or undefined when it can. */
export function authSecretProblem(env: NodeJS.ProcessEnv = process.env): string | undefined {
    const configured = env.AUTH_SECRET ?? '';
    if (!configured.trim()) return 'AUTH_SECRET is not set';
    if (configured === DEV_SECRET || configured === EXAMPLE_SECRET) return 'AUTH_SECRET is still the example value';
    if (configured.length < MIN_SECRET_LENGTH) return `AUTH_SECRET is shorter than ${MIN_SECRET_LENGTH} characters`;
    return undefined;
}

const isDevelopment = (env: NodeJS.ProcessEnv = process.env): boolean =>
    env.NODE_ENV === 'development' || env.NODE_ENV === 'test';

const secretAdvice = 'Set AUTH_SECRET in backend/.env to a long random string, e.g. the output of: '
    + `node -e "console.log(require('crypto').randomBytes(48).toString('base64url'))"`;

/**
 * Checked when the server starts (server.ts). Outside development
 * (NODE_ENV=development or test) a missing or weak secret stops the server
 * rather than let it hand out tokens anyone could forge.
 */
export function checkAuthSecret(env: NodeJS.ProcessEnv = process.env): void {
    const problem = authSecretProblem(env);
    if (!problem) return;
    if (!isDevelopment(env)) throw new Error(`${problem}. ${secretAdvice}`);
    console.warn(`${problem}; allowed only because NODE_ENV=${env.NODE_ENV}. Tokens from this server can be forged. ${secretAdvice}`);
}

// Read lazily so dotenv.config() in server.ts has run by the time it is needed.
const secret = (): string => {
    const configured = process.env.AUTH_SECRET ?? '';
    const problem = authSecretProblem();
    if (!problem) return configured;
    // checkAuthSecret stops the server first; this covers scripts and tests.
    if (!isDevelopment()) throw new Error(`${problem}. ${secretAdvice}`);
    return configured.trim() ? configured : DEV_SECRET;
};

/** The key password reset codes are hashed with (services/password-reset.service.ts); never the token key itself. */
export const resetCodeSecret = (): string => `password-reset:${secret()}`;

const sign = (encodedPayload: string): Buffer =>
    createHmac('sha256', secret()).update(encodedPayload).digest();

/** Issues a token for a freshly authenticated user; `version` is their users.token_version. */
export function signToken(userId: number, role: string, version: number): string {
    const payload: TokenPayload = {
        sub: userId,
        role,
        exp: Math.floor(Date.now() / 1000) + TOKEN_TTL_SECONDS,
        ver: version,
    };
    const encodedPayload = Buffer.from(JSON.stringify(payload)).toString('base64url');
    return `${encodedPayload}.${sign(encodedPayload).toString('base64url')}`;
}

/**
 * Returns the payload of a genuine, unexpired token, or undefined. Whether it
 * has been revoked takes the database: services/session.service.ts.
 */
export function verifyToken(token: string): TokenPayload | undefined {
    const [encodedPayload, encodedSignature, extra] = token.split('.');
    if (!encodedPayload || !encodedSignature || extra !== undefined) return undefined;

    const expected = sign(encodedPayload);
    const actual = Buffer.from(encodedSignature, 'base64url');
    if (actual.length !== expected.length || !timingSafeEqual(actual, expected)) return undefined;

    try {
        const payload = JSON.parse(Buffer.from(encodedPayload, 'base64url').toString('utf8')) as Partial<TokenPayload>;
        if (!Number.isInteger(payload.sub) || typeof payload.exp !== 'number') return undefined;
        if (payload.exp <= Math.floor(Date.now() / 1000)) return undefined;
        const ver = payload.ver ?? 0;
        if (!Number.isInteger(ver)) return undefined;
        return { ...payload, ver } as TokenPayload;
    } catch {
        return undefined;
    }
}
