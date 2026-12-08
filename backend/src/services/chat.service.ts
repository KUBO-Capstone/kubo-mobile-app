import { ConversationModel } from "#models/conversation.model";
import { MessageModel, NewMessage, StoredMessage } from "#models/message.model";
import { NotificationModel } from "#models/notification.model";
import { UserModel } from "#models/user.model";
import { emitToUsers } from "#services/socket.service";
import { belongsToThread, ThreadBounds } from "#services/chat-thread-filter";
import { viewableMediaUrl } from "#controllers/upload.controller";

/** A message as the API returns it: the DynamoDB item plus the sender's name. */
export type ChatMessage = StoredMessage & { sender_name: string };

// Names are looked up at read time rather than copied into DynamoDB, so an
// anonymized sender shows as "Deleted User" everywhere at once.
async function withSenderNames(messages: StoredMessage[]): Promise<ChatMessage[]> {
    const names = new Map<number, string>();
    await Promise.all([...new Set(messages.map((m) => m.sender_id))].map(async (id) => {
        const user = await UserModel.findById(id);
        names.set(id, user ? `${user.first_name} ${user.last_name}` : 'Deleted User');
    }));
    return messages.map((m) => ({ ...m, sender_name: names.get(m.sender_id) ?? 'Deleted User' }));
}

// The title also sorts the notification for the app's filter: Messages,
// Offers (New Offer, Offer Update), Orders (Order Update, Delivered).
function notificationTitle(message: StoredMessage): string {
    if (message.message_type === 'offer' || message.message_type === 'counter') return 'New Offer';
    if (message.message_type === 'accepted' || message.message_type === 'declined' || message.message_type === 'cancelled'
        || message.message_type === 'withdrawn') {
        return 'Offer Update';
    }
    if (message.message_type === 'order') {
        return message.content.startsWith('Received order #') || message.content.startsWith('Picked up order #')
            ? 'Delivered'
            : 'Order Update';
    }
    return 'New Message';
}

// The one way a message enters a thread: typed text, offer events and order
// events all go through here. The message is saved to DynamoDB first, then
// the inbox preview and the recipient's notification are updated, then the
// message is pushed as `message:new` to both parties - including the
// sender's own room, so their other devices stay in sync. If nobody is
// connected the push is simply lost; clients catch up with
// GET /conversations/:id/messages?after=<message_id>.
export async function sendChatMessage(input: NewMessage): Promise<ChatMessage> {
    const parties = await ConversationModel.parties(input.conversation_id);
    if (!parties) throw new Error(`Conversation ${input.conversation_id} does not exist`);

    const stored = await MessageModel.create(input);
    await ConversationModel.recordLastMessage(input.conversation_id, stored);

    const recipientId = parties.buyer_id === input.sender_id ? parties.seller_id : parties.buyer_id;

    try {
        // What it is about, so tapping it opens this thread, offer or order.
        await NotificationModel.create({
            recipientId,
            senderId: input.sender_id,
            productId: parties.product_id,
            title: notificationTitle(stored),
            message: stored.content,
            conversationId: input.conversation_id,
            negotiationId: input.negotiation_id ?? null,
            orderId: input.order_id ?? null,
        });
    } catch (error) {
        console.error('Failed to create chat notification', error);
    }

    const [message] = await withSenderNames([stored]);
    // The socket push skips the JSON middleware that makes photo URLs
    // loadable (media.middleware.ts), so a photo is signed here; the REST
    // reply goes through the middleware and carries the stored URL.
    const pushed = message.image_url
        ? { ...message, image_url: await viewableMediaUrl(message.image_url) }
        : message;
    emitToUsers([parties.buyer_id, parties.seller_id], 'message:new', pushed);
    return message;
}

// Leftovers stored under a reused conversation_id are left out; see
// chat-thread-filter.ts.
export async function listChatMessages(
    thread: ThreadBounds & { conversation_id: number },
    afterId?: string,
): Promise<ChatMessage[]> {
    const stored = await MessageModel.listForConversation(thread.conversation_id, afterId);
    return withSenderNames(stored.filter((message) => belongsToThread(message, thread)));
}
