// Where tapping a notification leads. Kept apart from notification.model.ts
// (no database), so it can be tested on its own.

// 'message' and 'offer' open the chat thread (the offer is the card at its
// top); 'order' and 'review' open the order, where both sides' reviews show.
export type NotificationTargetType = 'message' | 'offer' | 'order' | 'review';
export interface NotificationTarget {
    type: NotificationTargetType;
    conversation_id: number | null;
    negotiation_id: number | null;
    order_id: number | null;
}

// Mirrors the titles chat.service.ts and review.controller.ts give.
const targetType = (title: string): NotificationTargetType => {
    if (title === 'New Review') return 'review';
    if (title === 'Order Update' || title === 'Delivered') return 'order';
    if (title === 'New Offer' || title === 'Offer Update') return 'offer';
    return 'message';
};

const optionalId = (value: unknown): number | null => (value === null || value === undefined ? null : Number(value));

// Null when the row names nothing to open: notifications from before the
// target columns (migration 012), or whose thread or order has since gone.
export const notificationTarget = (title: string, row: Record<string, unknown>): NotificationTarget | null => {
    const conversationId = optionalId(row.conversation_id);
    const negotiationId = optionalId(row.negotiation_id);
    const orderId = optionalId(row.order_id);
    const type = targetType(title);
    const opensOrder = type === 'order' || type === 'review';
    if (opensOrder ? orderId === null : conversationId === null) return null;
    return { type, conversation_id: conversationId, negotiation_id: negotiationId, order_id: orderId };
};
