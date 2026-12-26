import 'dotenv/config';
import { reportError, sendPendingReports, startErrorReports } from '#services/error-report.service';

// Sends one made-up error, to check that the alert email arrives and that the
// personal data in it was removed (docs/error_tracking.md):
//   npm run error:test
async function main(): Promise<void> {
    if (!startErrorReports()) throw new Error('Set SENTRY_DSN first (docs/error_tracking.md).');
    const error = new Error('Test error for "Juan Dela Cruz", juan@example.com, +639171234567');
    error.name = `KuboTestError`;
    reportError('Test from a computer', error);
    if (!(await sendPendingReports())) {
        throw new Error('Sentry did not confirm the report. Check SENTRY_DSN and your internet connection, then try again.');
    }
    console.log('Sent. Look for KuboTestError in Sentry: it must not show the name, email or number.');
}

main().then(() => process.exit(0), (error) => {
    console.error(error instanceof Error ? error.message : String(error));
    process.exit(1);
});
