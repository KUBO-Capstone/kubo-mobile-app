import type { Request } from 'express';
import type * as Sentry from '@sentry/node';

// Tells the team about server errors through Sentry. Setup and what is sent:
// docs/error_tracking.md. This is the only file that talks to Sentry.
//   SENTRY_DSN  the address reports go to. Unset = off: errors are only logged.
//
// Reports leave our servers, so they carry no personal data. By default
// Sentry's library collects all it can (headers, bodies, IP addresses,
// variables), so none of its collectors are turned on, and cleanEvent builds
// what is sent from a short list of fields. Whatever is not on it stays here.

type Event = Sentry.ErrorEvent;

/** Fixed descriptions this file adds itself; anything else is dropped. */
const TAGS = ['where', 'method', 'route', 'status', 'code'];
// One report of the same problem in this time. An outage fails every request,
// and would use up the month's allowance of reports within the hour.
const REPEAT_MS = 10 * 60_000;
const MAX_MESSAGE = 200;

let sentry: typeof Sentry | undefined;
let lastReported = new Map<string, number>();
let undelivered = 0;

/**
 * An error message without what people typed or who they are. Libraries quote
 * the value they choked on ('invalid input syntax for type integer: "Juan"'),
 * so quoted text goes, and so do addresses, numbers and long keys.
 */
export function cleanMessage(message: string): string {
    return message
        .replace(/\b[a-z][a-z0-9+.-]*:\/\/\S+/gi, '[url]')
        .replace(/[^\s"'`<>()[\]{},;:=]+@[^\s"'`<>()[\]{},;:=]+/g, '[email]')
        // To the closing quote, or to the end when there is none.
        .replace(/"[^"]*("|$)/g, '[text]')
        .replace(/`[^`]*(`|$)/g, '[text]')
        // Not the apostrophe in "doesn't".
        .replace(/(^|[^\p{L}\p{N}])'[^']*('|$)/gu, '$1[text]')
        .replace(/[\p{L}\p{N}_-]{24,}/gu, '[key]')
        .replace(/\+?\d+/g, '#')
        .slice(0, MAX_MESSAGE);
}

/** "/api/users/:id/profile" for a request: the route, never the id or code in the address. */
export function routeOf(req: Pick<Request, 'originalUrl' | 'route'>): string {
    const pattern: unknown = req.route?.path;
    // Answered or refused before any route was reached.
    if (typeof pattern !== 'string') return '(no route)';
    const own = pattern.split('/').filter(Boolean);
    const asked = req.originalUrl.split(/[?#]/)[0].split('/').filter(Boolean);
    // express forgets the part the router was mounted on ("/api/users").
    const mount = asked.slice(0, Math.max(0, asked.length - own.length)).map((part) => (/^[a-z-]+$/.test(part) ? part : ':value'));
    return `/${[...mount, ...own].join('/')}`;
}

/** What is sent: the kind of error, where in the code it was, and our own tags. */
export function cleanEvent(event: Event): Event {
    return {
        type: undefined,
        event_id: event.event_id,
        timestamp: event.timestamp,
        platform: event.platform,
        level: event.level,
        environment: event.environment,
        release: event.release,
        sdk: event.sdk && { name: event.sdk.name, version: event.sdk.version, settings: { infer_ip: 'never' } },
        tags: Object.fromEntries(Object.entries(event.tags ?? {}).filter(([name]) => TAGS.includes(name))),
        exception: {
            values: event.exception?.values?.map(({ type, value, stacktrace }) => ({
                type,
                value: cleanMessage(value ?? ''),
                stacktrace: stacktrace && {
                    frames: stacktrace.frames?.map(({ filename, function: name, module, lineno, colno, in_app }) => ({
                        filename, function: name, module, lineno, colno, in_app,
                    })),
                },
            })),
        },
    };
}

/**
 * Turns reports on when SENTRY_DSN is set; returns whether it did. From then
 * on a crash is reported too, before the process ends as it always did.
 * `options` is for tests.
 */
export function startErrorReports(options: Partial<Sentry.NodeOptions> = {}): boolean {
    const dsn = process.env.SENTRY_DSN?.trim();
    if (!dsn) return false;
    // Loaded only here, so a server without reports does not spend memory on it.
    const library = require('@sentry/node') as typeof Sentry;
    const client = library.init({
        dsn,
        environment: process.env.NODE_ENV,
        // Which version of the code: Render sets it.
        release: process.env.RENDER_GIT_COMMIT,
        // No collectors: only what reportError hands over.
        defaultIntegrations: false,
        integrations: [],
        tracePropagationTargets: [],
        sendClientReports: false,
        dataCollection: {
            userInfo: false, cookies: false, httpHeaders: false, httpBodies: [], urlQueryParams: false,
            databaseQueryData: false, queues: false, stackFrameVariables: false, frameContextLines: 0,
        },
        beforeSend: cleanEvent,
        ...options,
    });
    if (!client?.getDsn()) {
        console.warn('SENTRY_DSN is not a valid Sentry address, so nobody is told about server errors (see docs/error_tracking.md).');
        return false;
    }
    sentry = library;
    lastReported = new Map();
    undelivered = 0;
    // Sentry's flush() says yes even when a report was refused or never left.
    client.on('afterSendEvent', (_event, { statusCode }) => {
        if (statusCode !== undefined && statusCode >= 200 && statusCode < 300) return;
        undelivered++;
        console.error(`Sentry did not take an error report (${statusCode ?? 'no answer'}).`);
    });
    // Also gets promises nobody caught, which end the process as well.
    let ending = false;
    process.on('uncaughtException', (error) => {
        console.error('The server crashed:', error);
        if (ending) process.exit(1);
        ending = true;
        reportError('Server crash', error);
        void sendPendingReports().finally(() => process.exit(1));
    });
    return true;
}

/**
 * Reports a failure on our side, once per ten minutes for the same one.
 * `where` is a fixed description: no names, ids or anything a person typed.
 * Never throws, and does nothing while reports are off.
 */
export function reportError(where: string, error: unknown, request?: { req: Request; status: number }): void {
    if (!sentry) return;
    try {
        const code = (error as { code?: unknown } | null)?.code;
        const tags: Record<string, string> = {
            where,
            // Postgres and Node name errors by short codes: 23505, ECONNREFUSED.
            ...(typeof code === 'string' && /^[A-Z0-9_]{3,40}$/.test(code) ? { code } : {}),
            ...(request ? { method: request.req.method, route: routeOf(request.req), status: String(request.status) } : {}),
        };
        const kind = error instanceof Error ? error.name : typeof error;
        const key = JSON.stringify([kind, tags]);
        const now = Date.now();
        if (now - (lastReported.get(key) ?? -Infinity) < REPEAT_MS) return;
        lastReported.set(key, now);
        // A thrown object that is not an Error could hold anything.
        sentry.captureException(error instanceof Error ? error : new Error(`A ${kind} was thrown`), { tags });
    } catch (failure) {
        console.error('Could not report an error:', failure);
    }
}

/**
 * Waits up to two seconds for reports still on their way, before the process
 * ends. Returns whether Sentry took every report made since they were turned on.
 */
export async function sendPendingReports(): Promise<boolean> {
    if (!sentry) return true;
    const finished = await sentry.flush(2000).catch(() => false);
    return finished && undelivered === 0;
}
