// Filipino for push notifications, which the phone shows itself while the
// app is closed, so the app cannot translate them. Inside the app the same
// texts are translated by frontend/lib/l10n/fil.dart; keep the two in step.

const titles: Record<string, string> = {
    'New Message': 'Bagong Mensahe',
    'New Offer': 'Bagong Alok',
    'Offer Update': 'Update sa Alok',
    'Order Update': 'Update sa Order',
    'Delivered': 'Natanggap Na',
    'New Review': 'Bagong Review',
};

// The fixed start of the lines the server writes; the terms after it stay.
const openings: readonly [RegExp, string][] = [
    [/^Offered (?=PHP )/, 'Nag-alok ng '],
    [/^Countered (?=PHP )/, 'Nag-counter-offer ng '],
    [/^Accepted the offer of (?=PHP )/, 'Tinanggap ang alok na '],
    [/^Declined the offer of (?=PHP )/, 'Tinanggihan ang alok na '],
    [/^Cancelled the deal for (?=PHP )/, 'Kinansela ang kasunduan na '],
    [/^Withdrew the counter-offer of (?=PHP )/, 'Binawi ang counter-offer na '],
    [/^Withdrew the offer of (?=PHP )/, 'Binawi ang alok na '],
    [/^Placed order (?=#\d)/, 'Nag-order: '],
    [/^Cancelled order (?=#\d)/, 'Kinansela ang order '],
    [/^Picked up order (?=#\d)/, 'Nakuha na ang order '],
    [/^Received order (?=#\d)/, 'Natanggap na ang order '],
    [/^Sent a photo$/, 'Nagpadala ng larawan'],
    [/^Sent a video$/, 'Nagpadala ng video'],
];

export interface NotificationText { title: string; message: string }

/** [text] in the phone's language. Typed messages ('New Message') are never touched. */
export function notificationText(text: NotificationText, language: string): NotificationText {
    if (language !== 'fil') return text;
    const typed = text.title === 'New Message' && !/^Sent a (photo|video)$/.test(text.message);
    const opening = typed ? undefined : openings.find(([pattern]) => pattern.test(text.message));
    return {
        title: titles[text.title] ?? text.title,
        message: opening ? text.message.replace(opening[0], opening[1]) : text.message,
    };
}
