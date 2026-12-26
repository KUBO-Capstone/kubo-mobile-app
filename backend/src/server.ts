// Must stay first: config/aws.ts reads AWS_REGION as soon as it is imported.
import "dotenv/config";
import { createServer } from "http";
import app from "./app";
import { pendingMigrations } from "./database/migrate";
import { pool } from "./database/pg";
import { queuePlaceLookups } from "./services/geocoding.service";
import { hasMarketService } from "./services/market-service";
import { canSendMail } from "./services/mail.service";
import { canPush } from "./services/push.service";
import { checkAuthSecret } from "./utils/token";
import { missingOperatorDetails } from "./legal/legal-documents";
import { initSocket } from "./services/socket.service";
import { readAppRelease } from "./config/app-release";
import { reportError, sendPendingReports, startErrorReports } from "./services/error-report.service";

const PORT = Number(process.env.PORT || 3000);
const HOST = process.env.HOST || "0.0.0.0";

// Refuse to start rather than answer every request with a 500: the database
// must be reachable and have every migration applied (`npm run db:migrate`).
async function start(): Promise<void> {
    // First, so a server that cannot start is reported too.
    if (startErrorReports()) console.log('Server errors are reported to Sentry.');
    else if (process.env.NODE_ENV === 'production') console.warn('SENTRY_DSN is not set, so nobody is told about server errors (see docs/error_tracking.md).');
    // Outside development, a missing or weak AUTH_SECRET stops here: tokens
    // signed with it could be forged. See utils/token.ts.
    checkAuthSecret();
    // The Privacy Policy must say who runs Kubo and how to reach them; until
    // backend/legal/legal.json does, it shows "[to be filled in: ...]".
    const missing = missingOperatorDetails();
    if (missing.length > 0) {
        console.warn(`The Terms and Privacy Policy are missing ${missing.join(', ')}. Fill them in backend/legal/legal.json before going live.`);
    }
    if (!hasMarketService()) {
        console.warn('MARKET_SERVICE_URL is not set, so the Market tab has no prices. Set it and MARKET_SERVICE_KEY (see .env.example).');
    }
    if (!canSendMail()) console.warn('BREVO_API_KEY and MAIL_FROM are not set, so Forgot password cannot send codes (see docs/email.md).');
    if (!canPush()) console.warn('FIREBASE_SERVICE_ACCOUNT is not set, so there are no push notifications (see docs/firebase.md).');
    const { problem: appReleaseProblem } = readAppRelease();
    if (appReleaseProblem) console.warn(`${appReleaseProblem}, so the app offers no update (see docs/app_updates.md).`);
    const pending = await pendingMigrations();
    if (pending.length > 0) {
        throw new Error(`Postgres ${process.env.PGDATABASE} is missing migrations ${pending.join(', ')}. Run: npm run db:migrate`);
    }

    // Express and Socket.IO share one port; see services/socket.service.ts.
    const server = createServer(app);
    initSocket(server);

    server.listen(PORT, HOST, () => {
        console.log(`Server running on http://${HOST}:${PORT} (Postgres ${process.env.PGHOST}/${process.env.PGDATABASE})`);
        // Map points for the towns listings are in; see services/geocoding.service.ts.
        queuePlaceLookups();
    });
}

start().catch(async (error) => {
    console.error(`Cannot start: ${error instanceof Error ? error.message : String(error)}`);
    reportError('The server could not start', error);
    await sendPendingReports();
    await pool.end().catch(() => undefined);
    process.exit(1);
});
