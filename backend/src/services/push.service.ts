import { JWT } from "google-auth-library";
import { DeviceTokenModel } from "#models/device-token.model";
import { UserModel } from "#models/user.model";
import type { NotificationTarget } from "#services/notification-target";
import { notificationText } from "#utils/notification-text";
import { reportError } from "#services/error-report.service";

// Push notifications to phones whose app is closed, through Firebase Cloud
// Messaging (HTTP v1). Off until FIREBASE_SERVICE_ACCOUNT holds the key of
// a Firebase service account; setup: docs/firebase.md. The app shows its own
// banner while it is open (socket `notification:new`).

const SCOPE = 'https://www.googleapis.com/auth/firebase.messaging';
const TIMEOUT_MS = 10_000;

interface ServiceAccount { project_id: string; client_email: string; private_key: string }

/** The key from FIREBASE_SERVICE_ACCOUNT (the JSON file's text, or that in base64); undefined when unset. */
export function readServiceAccount(env: NodeJS.ProcessEnv = process.env): ServiceAccount | undefined {
    const raw = env.FIREBASE_SERVICE_ACCOUNT?.trim();
    if (!raw) return undefined;
    let parsed: Partial<ServiceAccount>;
    try {
        parsed = JSON.parse(raw.startsWith('{') ? raw : Buffer.from(raw, 'base64').toString('utf8')) as Partial<ServiceAccount>;
    } catch {
        // Not the parser's message: it quotes the key.
        throw new Error('FIREBASE_SERVICE_ACCOUNT is not the JSON key of a service account (or that in base64)');
    }
    if (!parsed.project_id || !parsed.client_email || !parsed.private_key) {
        throw new Error('FIREBASE_SERVICE_ACCOUNT has no project_id, client_email or private_key');
    }
    return parsed as ServiceAccount;
}

export interface PushMessage {
    title: string;
    message: string;
    target: NotificationTarget | null;
    /** Who it is from; a chat message shows this name as its title. */
    senderId: number;
}

/** The request body for one phone. Data values have to be strings. */
export function fcmMessage(token: string, push: Omit<PushMessage, 'senderId'>, language: string, senderName?: string): Record<string, unknown> {
    const text = notificationText(push, language);
    const data = Object.fromEntries(Object.entries(push.target ?? {})
        .filter(([, value]) => value !== null)
        .map(([key, value]) => [key, String(value)]));
    return {
        message: {
            token,
            notification: { title: push.title === 'New Message' && senderName ? senderName : text.title, body: text.message.length > 240 ? `${text.message.slice(0, 237)}...` : text.message },
            data,
            // The channel MainActivity.kt creates.
            android: { priority: 'high', notification: { channel_id: 'kubo_updates' } },
            apns: { payload: { aps: { sound: 'default' } } },
        },
    };
}

/**
 * FCM's way of saying the phone will never get a push again. By its own
 * error code: a plain 404 can also mean a wrong project, which must not
 * drop everyone's phones.
 */
export const isDeadToken = (body: string): boolean => /"(UNREGISTERED|SENDER_ID_MISMATCH)"/.test(body);

let sender: { account: ServiceAccount; auth: JWT } | null | undefined;

function getSender(): { account: ServiceAccount; auth: JWT } | null {
    if (sender === undefined) {
        try {
            const account = readServiceAccount();
            sender = account
                ? { account, auth: new JWT({ email: account.client_email, key: account.private_key, scopes: [SCOPE] }) }
                : null;
        } catch (error) {
            // Said once, not for every message.
            console.error('Push notifications are off:', error instanceof Error ? error.message : error);
            reportError('Push notifications are off', error);
            sender = null;
        }
    }
    return sender;
}

/** Whether this server is set up to push; server.ts says so at startup. */
export const canPush = (): boolean => getSender() !== null;

/**
 * Pushes to every phone the user is signed in on. Never throws: what the
 * push is about is already saved, and waits for them in the app.
 */
export async function pushToUser(userId: number, push: PushMessage): Promise<void> {
    const active = getSender();
    if (!active) return;
    try {
        const devices = await DeviceTokenModel.findForUser(userId);
        if (devices.length === 0) return;
        const senderName = (await UserModel.displayNames([push.senderId])).get(push.senderId);
        const { token: accessToken } = await active.auth.getAccessToken();
        const url = `https://fcm.googleapis.com/v1/projects/${encodeURIComponent(active.account.project_id)}/messages:send`;
        const dead: string[] = [];
        await Promise.all(devices.map(async ({ token, language }) => {
            try {
                const response = await fetch(url, {
                    method: 'POST',
                    headers: { authorization: `Bearer ${accessToken}`, 'content-type': 'application/json' },
                    body: JSON.stringify(fcmMessage(token, push, language, senderName)),
                    signal: AbortSignal.timeout(TIMEOUT_MS),
                });
                if (response.ok) return;
                const body = await response.text();
                if (isDeadToken(body)) dead.push(token);
                else {
                    console.error(`Push to user ${userId} failed (${response.status}): ${body.slice(0, 300)}`);
                    reportError(`Push refused (${response.status})`, new Error('Firebase refused a push'));
                }
            } catch (error) {
                console.error(`Push to user ${userId} failed:`, error);
                reportError('Push not sent', error);
            }
        }));
        await DeviceTokenModel.forget(dead);
    } catch (error) {
        console.error(`Push to user ${userId} failed:`, error);
        reportError('Push not sent', error);
    }
}
