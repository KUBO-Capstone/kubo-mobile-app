// Turns error reports on. server.ts imports this before the rest of the app,
// so a module that fails to load (a missing setting, a broken file) is
// reported as a crash too: imports run in order, and before any other code.
import 'dotenv/config';
import { startErrorReports } from '../services/error-report.service';

if (startErrorReports()) console.log('Server errors are reported to Sentry.');
else if (process.env.NODE_ENV === 'production') console.warn('SENTRY_DSN is not set, so nobody is told about server errors (see docs/error_tracking.md).');
