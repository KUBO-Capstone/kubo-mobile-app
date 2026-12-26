// Sends the app's few emails through Brevo's HTTPS API (SMTP ports are
// closed on many hosts). Setup: docs/email.md.
//   BREVO_API_KEY  the account's API key
//   MAIL_FROM      an address verified as a sender there
//   MAIL_LOG_ONLY  "true" on your own machine: print emails to the server log
//                  instead of sending them. Ignored once BREVO_API_KEY is set.

const BREVO_URL = 'https://api.brevo.com/v3/smtp/email';
const TIMEOUT_MS = 10_000;

export interface Mail { to: string; subject: string; text: string }

const setting = (name: string): string => process.env[name]?.trim() ?? '';
const logOnly = (): boolean => setting('MAIL_LOG_ONLY') === 'true' && !setting('BREVO_API_KEY');

/** Whether this server can send email at all. */
export const canSendMail = (): boolean =>
    logOnly() || (setting('BREVO_API_KEY') !== '' && setting('MAIL_FROM') !== '');

/** Sends [mail]; throws when the provider does not take it. */
export async function sendMail(mail: Mail, send: typeof fetch = fetch): Promise<void> {
    if (logOnly()) {
        console.log(`[MAIL_LOG_ONLY] To ${mail.to}: ${mail.subject}\n${mail.text}`);
        return;
    }
    if (!canSendMail()) throw new Error('BREVO_API_KEY and MAIL_FROM are not set');
    const response = await send(BREVO_URL, {
        method: 'POST',
        headers: { 'api-key': setting('BREVO_API_KEY'), 'content-type': 'application/json', accept: 'application/json' },
        body: JSON.stringify({
            sender: { name: 'Kubo', email: setting('MAIL_FROM') },
            to: [{ email: mail.to }],
            subject: mail.subject,
            textContent: mail.text,
        }),
        signal: AbortSignal.timeout(TIMEOUT_MS),
    });
    if (!response.ok) {
        // Says what is wrong with the setup (bad key, unverified sender).
        throw new Error(`Brevo answered ${response.status}: ${(await response.text()).slice(0, 300)}`);
    }
}

/** The email with a password reset code, in the language the app is set to. */
export function resetCodeMail(to: string, code: string, minutes: number, language: string): Mail {
    return language === 'fil'
        ? {
            to,
            subject: `${code} ang iyong Kubo code`,
            text: `Ang code para palitan ang password mo sa Kubo ay ${code}.\n\n`
                + `Gumagana ito sa loob ng ${minutes} minuto. Huwag itong ibigay kahit kanino.\n\n`
                + 'Kung hindi ikaw ang humiling nito, huwag pansinin ang email na ito. Walang nagbago sa password mo.',
        }
        : {
            to,
            subject: `${code} is your Kubo code`,
            text: `Your code to reset your Kubo password is ${code}.\n\n`
                + `It works for ${minutes} minutes. Do not share it with anyone.\n\n`
                + 'If you did not ask for this, ignore this email. Your password has not changed.',
        };
}

/** The email with a sign-up code, in the language the app is set to. */
export function signupCodeMail(to: string, code: string, minutes: number, language: string): Mail {
    return language === 'fil'
        ? {
            to,
            subject: `${code} ang iyong Kubo code`,
            text: `Welcome sa Kubo! Ang code para kumpirmahin ang email mo ay ${code}.\n\n`
                + `Gumagana ito sa loob ng ${minutes} minuto. Huwag itong ibigay kahit kanino.\n\n`
                + 'Kung hindi ikaw ang gumagawa ng Kubo account, huwag pansinin ang email na ito. Walang account na gagawin.',
        }
        : {
            to,
            subject: `${code} is your Kubo code`,
            text: `Welcome to Kubo! Your code to confirm your email is ${code}.\n\n`
                + `It works for ${minutes} minutes. Do not share it with anyone.\n\n`
                + 'If you are not creating a Kubo account, ignore this email. No account will be made.',
        };
}
