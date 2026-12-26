import express, { Application } from "express";
import cors from "cors";
import routes from "./routes";
import { errorHandler } from "./middleware/error.middleware";
import { exposeMediaUrls } from "./middleware/media.middleware";
import { ipLimiter, userLimiter } from "./middleware/rateLimiter";
import { getLegalPage } from "./controllers/legal.controller";
import { getAssetLinks, getSharePage, getSharePageImage } from "./controllers/share.controller";
import { downloadApp } from "./controllers/app-version.controller";

const app: Application = express();

app.disable('x-powered-by');

// Which address a request is from, for the rate limits. Unset: the TCP peer,
// right when phones connect straight to this server. Behind a load balancer
// or reverse proxy that is the proxy, so set TRUST_PROXY to how many proxies
// sit in front and the client's address is read from X-Forwarded-For. A host
// can have more than one (a CDN, then its own load balancer), so test for the
// number: the lowest one that gives the client's real address. Never set it
// higher, or with no proxy in front: anyone could then claim any address and
// dodge the limits.
const trustProxy = process.env.TRUST_PROXY?.trim();
if (trustProxy && trustProxy !== 'false') {
    app.set('trust proxy', /^\d+$/.test(trustProxy) ? Number(trustProxy) : trustProxy);
}

// Any origin, as before. WWW-Authenticate is how requireAuth says a token is
// no longer good (see middleware/auth.middleware.ts); a browser only lets
// cross-origin code read response headers that are named here. RateLimit and
// Retry-After say how long to wait after a 429. First, so a 429 carries
// these headers too and a browser can read it.
app.use(cors({ exposedHeaders: ['WWW-Authenticate', 'RateLimit', 'RateLimit-Policy', 'Retry-After'] }));
// Before any body is read, so a flood is turned away cheaply. See
// middleware/rateLimiter.ts for the limits.
app.use(ipLimiter, userLimiter);
app.use(express.json());
// Photos are served by S3, not by this server; responses carry URLs the app
// can load straight from the bucket (or MEDIA_BASE_URL).
app.use(exposeMediaUrls);
app.use("/api", routes);
// The Terms of Service, Privacy Policy and account-deletion instructions as
// public web pages: the URLs to give the app stores. See legal/legal-documents.ts.
app.get("/legal", (_req, res) => { res.redirect(302, "/legal/privacy"); });
app.get("/legal/:slug", getLegalPage);
// Share links (controllers/share.controller.ts): the page anyone with a link
// sees, its preview photo, and what lets a tapped link open the app.
app.get("/s/:code", getSharePage);
app.get("/s/:code/image", getSharePageImage);
app.get("/.well-known/assetlinks.json", getAssetLinks);
// The latest APK for a browser (controllers/app-version.controller.ts); the
// app finds it through GET /api/app/version.
app.get("/app/download", downloadApp);
app.use(errorHandler);

export default app;
