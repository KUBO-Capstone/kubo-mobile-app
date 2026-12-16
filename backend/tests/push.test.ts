import { test } from "node:test";
import assert from "node:assert/strict";
import { notificationText } from "#utils/notification-text";

// push.service.ts reaches the database module, which wants these set. Nothing connects.
Object.assign(process.env, { PGHOST: 'localhost', PGDATABASE: 'x', PGUSER: 'x', PGPASSWORD: 'x', PGSSLMODE: 'disable', AWS_REGION: 'ap-southeast-1', S3_BUCKET: 'x', DDB_MESSAGES_TABLE: 'x' });
const service = () => import("#services/push.service");
type Sent = { message: { notification: { title: string; body: string }; data: Record<string, string> } };

test('the push opens what it is about, with every data value a string', async () => {
    const { fcmMessage } = await service();
    const target = { type: 'offer' as const, conversation_id: 4, negotiation_id: 9, order_id: null };
    const { message } = fcmMessage('phone', { title: 'New Offer', message: 'Offered PHP 60/kg x 5 kg', target }, 'en', 'Ana Cruz') as Sent;
    assert.deepEqual(message.data, { type: 'offer', conversation_id: '4', negotiation_id: '9' });
    assert.deepEqual(message.notification, { title: 'New Offer', body: 'Offered PHP 60/kg x 5 kg' });
});

test('a chat message is titled with who sent it, and cut to fit', async () => {
    const { fcmMessage } = await service();
    const { message } = fcmMessage('phone', { title: 'New Message', message: 'x'.repeat(500), target: null }, 'fil', 'Ana Cruz') as Sent;
    assert.equal(message.notification.title, 'Ana Cruz');
    assert.equal(message.notification.body.length, 240);
});

test('Filipino phones get the server\'s own lines in Filipino, never a changed typed message', () => {
    assert.deepEqual(notificationText({ title: 'Offer Update', message: 'Accepted the offer of PHP 60/kg x 5 kg' }, 'fil'),
        { title: 'Update sa Alok', message: 'Tinanggap ang alok na PHP 60/kg x 5 kg' });
    assert.equal(notificationText({ title: 'New Message', message: 'Sent a photo' }, 'fil').message, 'Nagpadala ng larawan');
    const typed = { title: 'New Message', message: 'Offered PHP 60 yesterday' };
    assert.equal(notificationText(typed, 'fil').message, typed.message);
    assert.deepEqual(notificationText(typed, 'en'), typed);
});

test('only FCM saying the phone is gone drops it', async () => {
    const { isDeadToken } = await service();
    assert.equal(isDeadToken('{"error":{"details":[{"errorCode":"UNREGISTERED"}]}}'), true);
    assert.equal(isDeadToken('{"error":{"status":"NOT_FOUND","message":"project not found"}}'), false);
});

test('the service account key: unset, as JSON, in base64, and broken without quoting it', async () => {
    const { readServiceAccount } = await service();
    const key = JSON.stringify({ project_id: 'kubo', client_email: 'a@b', private_key: 'secret-key' });
    assert.equal(readServiceAccount({}), undefined);
    assert.equal(readServiceAccount({ FIREBASE_SERVICE_ACCOUNT: key })?.project_id, 'kubo');
    assert.equal(readServiceAccount({ FIREBASE_SERVICE_ACCOUNT: Buffer.from(key).toString('base64') })?.project_id, 'kubo');
    assert.throws(() => readServiceAccount({ FIREBASE_SERVICE_ACCOUNT: '{"private_key": secret-key' }), (error: Error) => !error.message.includes('secret-key'));
});
