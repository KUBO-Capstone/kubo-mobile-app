// Client for kubo-market-price, the separate service Market Watch prices come
// from (GET /v1/*). Used by controllers/market.controller.ts; the app never
// calls the service itself.
//
// The service runs on Render's free plan, which can take about a minute to
// wake, while the app gives up after 15 s. So a caller waits WAIT_MS at most,
// the request to the service carries on without it, and the answer is cached
// for the next try. Once something is cached, callers never wait: an old copy
// is returned at once and refreshed in the background.

const WAIT_MS = 12_000;
const REQUEST_TIMEOUT_MS = 70_000;
const FRESH_MS = 5 * 60_000;
const MAX_ENTRIES = 500;

// The service's own answers. 404 from /reference means "no price". Any other
// status is a fault between the two servers (401 is our key being wrong, not
// the user's session), so the app is never shown it.
const PASSED_THROUGH = [200, 400, 404];

/** A status and JSON body, ready to send to the app. */
export interface MarketAnswer {
    status: number;
    body: unknown;
}

const unavailable = (): MarketAnswer => ({
    status: 503,
    body: { success: false, message: 'Market prices are loading. Please try again in a minute.' },
});

// MARKET_SERVICE_URL is missing, so trying again will not help.
const notConfigured = (): MarketAnswer => ({
    status: 503,
    body: { success: false, message: 'Market prices are not available right now.' },
});

const serviceUrl = (): string => (process.env.MARKET_SERVICE_URL ?? '').trim().replace(/\/+$/, '');

/** Whether MARKET_SERVICE_URL is set. Without it there are no market prices. */
export const hasMarketService = (): boolean => serviceUrl() !== '';

// Never the error's message: fetch quotes a malformed header value in it,
// which here would be the key.
const errorLabel = (error: unknown): string => {
    const { name, code, cause } = (error ?? {}) as { name?: string; code?: unknown; cause?: { code?: unknown } };
    const detail = cause?.code ?? code;
    return typeof detail === 'string' ? detail : name ?? 'unknown error';
};

// { success: true, data } with a 200, { success: false, message } otherwise.
// Render's own error pages (a plain-text 404 when no server is there) are not.
const isEnvelope = (status: number, body: unknown): boolean =>
    body !== null && typeof body === 'object' && (body as { success?: unknown }).success === (status === 200);

// The service's answer, or undefined (and a log line) when it has none to give.
async function request(path: string, timeoutMs: number): Promise<MarketAnswer | undefined> {
    try {
        const response = await fetch(`${serviceUrl()}${path}`, {
            headers: { 'X-Api-Key': (process.env.MARKET_SERVICE_KEY ?? '').trim() },
            // A followed redirect would take the key to wherever it points.
            redirect: 'manual',
            signal: AbortSignal.timeout(timeoutMs),
        });
        const { status } = response;
        if (!PASSED_THROUGH.includes(status)) {
            await response.body?.cancel();
            console.error(`Market service: ${path} answered ${status}${status === 401 ? ' (check MARKET_SERVICE_KEY)' : ''}`);
            return undefined;
        }
        const body: unknown = await response.json();
        if (!isEnvelope(status, body)) {
            console.error(`Market service: ${path} answered ${status} with an unexpected body`);
            return undefined;
        }
        return { status, body };
    } catch (error) {
        console.error(`Market service: ${path} failed (${errorLabel(error)})`);
        return undefined;
    }
}

/** The service's default is DA figures only. */
export type MarketScope = 'all';

/** Where a listing's seller is, as their address writes it. */
export interface SellerPlace {
    region?: string;
    province?: string;
    city?: string;
}

/** A client with its own cache. The limits are parameters for the tests. */
export function createMarketService({
    waitMs = WAIT_MS,
    requestTimeoutMs = REQUEST_TIMEOUT_MS,
    freshMs = FRESH_MS,
    maxEntries = MAX_ENTRIES,
} = {}) {
    // Both are keyed by path and query. The cache is in order of last use,
    // so the first entry is the one to drop.
    const cache = new Map<string, { answer: MarketAnswer; storedAt: number }>();
    const inProgress = new Map<string, Promise<MarketAnswer | undefined>>();

    const load = (path: string): Promise<MarketAnswer | undefined> => {
        const running = inProgress.get(path);
        if (running) return running;
        const started = request(path, requestTimeoutMs).then((answer) => {
            inProgress.delete(path);
            // A failed request leaves any old copy in place.
            if (answer) {
                cache.delete(path);
                cache.set(path, { answer, storedAt: Date.now() });
                if (cache.size > maxEntries) cache.delete(cache.keys().next().value!);
            }
            return answer;
        });
        inProgress.set(path, started);
        return started;
    };

    const get = async (route: string, query: Record<string, string | undefined> = {}): Promise<MarketAnswer> => {
        if (!hasMarketService()) return notConfigured();
        const params = new URLSearchParams();
        for (const [name, value] of Object.entries(query)) if (value) params.set(name, value);
        const path = params.size > 0 ? `${route}?${params}` : route;

        const cached = cache.get(path);
        if (cached) {
            cache.delete(path);
            cache.set(path, cached);
            if (Date.now() - cached.storedAt >= freshMs) void load(path);
            return cached.answer;
        }

        let timer: NodeJS.Timeout | undefined;
        const gaveUp = new Promise<undefined>((resolve) => { timer = setTimeout(resolve, waitMs, undefined); });
        const answer = await Promise.race([load(path), gaveUp]);
        clearTimeout(timer);
        return answer ?? unavailable();
    };

    return {
        // scope 'all' adds PSA OpenSTAT: products only it covers, and for a
        // reference the price closest to the seller (city, province, region).
        listProducts: (q?: string, classification?: string, scope?: MarketScope) => get('/v1/products', { q, classification, scope }),
        findProduct: (productId: number, scope?: MarketScope) => get(`/v1/products/${productId}`, { scope }),
        findReference: (crop: string, place: SellerPlace = {}, scope?: MarketScope) =>
            get('/v1/reference', { crop, region: place.region, province: place.province, city: place.city, scope }),
        listMarkets: (region?: string, q?: string) => get('/v1/markets', { region, q }),
        // Market codes contain colons ('mkt:130000000:quinta-market').
        findMarket: (code: string) => get(`/v1/markets/${encodeURIComponent(code)}`),
    };
}

export const marketService = createMarketService();
