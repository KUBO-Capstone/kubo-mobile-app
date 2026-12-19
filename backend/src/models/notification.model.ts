import { pool } from "#database/pg";
import { fromMediaColumn } from "#controllers/upload.controller";
import { emitToUsers } from "#services/socket.service";
import { NotificationTarget, notificationTarget } from "#services/notification-target";
import { pushToUser } from "#services/push.service";

export interface Notification {
    notification_id: number;
    sender: { id: number; name: string; email: string } | null;
    recipient: { id: number; name: string; email: string };
    product: {
        id: number;
        name: string;
        category: string;
        price: number;
        quantity: number;
        unit: string;
        status: string;
        image: string | null;
    } | null;
    title: string;
    message: string;
    // What the notification is about, so tapping it opens that screen: the
    // chat thread, the offer in it, or the order. Null on notifications from
    // before migration 012, which open their detail page instead.
    target: NotificationTarget | null;
    is_read: boolean;
    created_at: string;
}

const mapNotification = (row: Record<string, unknown>): Notification => ({
    notification_id: Number(row.notification_id),
    sender: row.sender_id === null ? null : {
        id: Number(row.sender_id),
        name: String(row.sender_name),
        // Someone else's email is never handed out (see publicUser in
        // user.controller.ts); the field stays for the app's model.
        email: '',
    },
    recipient: {
        id: Number(row.recipient_id),
        name: String(row.recipient_name),
        email: String(row.recipient_email),
    },
    product: row.product_id === null ? null : {
        id: Number(row.product_id),
        name: String(row.product_name),
        category: String(row.product_category),
        price: Number(row.product_price),
        quantity: Number(row.product_quantity),
        unit: String(row.product_unit),
        status: String(row.product_status),
        image: row.product_image === null ? null : fromMediaColumn(String(row.product_image)),
    },
    title: String(row.title),
    message: String(row.message),
    target: notificationTarget(String(row.title), row),
    is_read: Boolean(row.is_read),
    created_at: String(row.created_at),
});

export const NotificationModel = {
    async findForUser(recipientId: number): Promise<Notification[]> {
        const { rows } = await pool.query(`
                SELECT n.notification_id, n.sender_id, n.recipient_id, n.product_id,
                   n.title, n.message, n.is_read, n.created_at,
                   n.conversation_id, n.negotiation_id, n.order_id,
                   s.first_name || ' ' || s.last_name AS sender_name,
                   r.first_name || ' ' || r.last_name AS recipient_name,
                   r.email AS recipient_email,
                   p.crop_name AS product_name,
                   p.category AS product_category,
                   p.base_price AS product_price,
                   p.available_quantity AS product_quantity,
                   p.unit_measurement AS product_unit,
                   p.status AS product_status,
                   (SELECT pi.image_key FROM product_images pi
                    WHERE pi.product_id = p.product_id
                    ORDER BY pi.display_order LIMIT 1) AS product_image
                FROM notifications n
                JOIN users r ON r.user_id = n.recipient_id
                LEFT JOIN users s ON s.user_id = n.sender_id
                LEFT JOIN products p ON p.product_id = n.product_id
                WHERE n.recipient_id = $1
                ORDER BY n.created_at DESC, n.notification_id DESC
        `, [recipientId]);
        return rows.map(mapNotification);
    },

    async create(input: {
        recipientId: number;
        senderId: number;
        productId: number | null;
        title: string;
        message: string;
        conversationId?: number | null;
        negotiationId?: number | null;
        orderId?: number | null;
    }): Promise<void> {
        const ids = {
            conversation_id: input.conversationId ?? null,
            negotiation_id: input.negotiationId ?? null,
            order_id: input.orderId ?? null,
        };
        const { rows: [row] } = await pool.query(`
            INSERT INTO notifications (recipient_id, sender_id, product_id, title, message, conversation_id, negotiation_id, order_id)
            VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
            RETURNING notification_id
        `, [input.recipientId, input.senderId, input.productId, input.title, input.message,
            ids.conversation_id, ids.negotiation_id, ids.order_id]);
        // Lets the app bump the bell's unread badge without polling, and show
        // the notification as a banner that opens its target when tapped.
        const target = notificationTarget(input.title, ids);
        emitToUsers([input.recipientId], 'notification:new', {
            notification_id: Number(row.notification_id),
            title: input.title,
            message: input.message,
            target,
        });
        // The same for a phone whose app is closed. Not waited for.
        void pushToUser(input.recipientId, { title: input.title, message: input.message, target, senderId: input.senderId });
    },

    /** How many of the recipient's notifications are unread, for the bell badge. */
    async countUnread(recipientId: number): Promise<number> {
        const { rows } = await pool.query(
            'SELECT COUNT(*)::int AS unread FROM notifications WHERE recipient_id = $1 AND NOT is_read',
            [recipientId],
        );
        return Number(rows[0]?.unread ?? 0);
    },

    /** Marks one of the recipient's notifications read. False when it is not theirs. */
    async markRead(recipientId: number, notificationId: number): Promise<boolean> {
        const { rowCount } = await pool.query(`
            UPDATE notifications SET is_read = TRUE
            WHERE notification_id = $1 AND recipient_id = $2
        `, [notificationId, recipientId]);
        return (rowCount ?? 0) > 0;
    },

    /** Marks every unread notification of the recipient read; returns how many. */
    async markAllRead(recipientId: number): Promise<number> {
        const { rowCount } = await pool.query(`
            UPDATE notifications SET is_read = TRUE
            WHERE recipient_id = $1 AND NOT is_read
        `, [recipientId]);
        return rowCount ?? 0;
    },
};