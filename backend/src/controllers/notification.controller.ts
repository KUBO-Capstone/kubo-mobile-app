import { Request, Response } from "express";
import { authUserId } from "#middleware/auth.middleware";
import { DeviceTokenModel } from "#models/device-token.model";
import { NotificationModel } from "#models/notification.model";

export const getNotifications = async (_req: Request, res: Response): Promise<void> => {
    res.json({ success: true, data: await NotificationModel.findForUser(authUserId(res)) });
};

const deviceToken = (req: Request): string | undefined => {
    const token = typeof req.body?.token === 'string' ? req.body.token.trim() : '';
    return token && token.length <= 4096 ? token : undefined;
};

// Where to push this account's notifications while the app is closed. Sent
// again whenever Firebase changes the token or the app's language changes.
export const registerDevice = async (req: Request, res: Response): Promise<void> => {
    const token = deviceToken(req);
    const platform = req.body?.platform;
    if (!token || (platform !== 'android' && platform !== 'ios')) {
        res.status(400).json({ success: false, message: 'A device token and platform are required' });
        return;
    }
    await DeviceTokenModel.register({
        userId: authUserId(res),
        tokenVersion: res.locals.tokenVersion as number,
        token,
        platform,
        language: req.body.language === 'fil' ? 'fil' : 'en',
    });
    res.json({ success: true, data: { registered: true } });
};

export const removeDevice = async (req: Request, res: Response): Promise<void> => {
    const token = deviceToken(req);
    if (token) await DeviceTokenModel.remove(authUserId(res), token);
    res.json({ success: true, data: { registered: false } });
};

// The bell's badge.
export const getUnreadNotificationCount = async (_req: Request, res: Response): Promise<void> => {
    res.json({ success: true, data: { unread: await NotificationModel.countUnread(authUserId(res)) } });
};

// Opening a notification marks it read.
export const markNotificationRead = async (req: Request, res: Response): Promise<void> => {
    const id = Number(req.params.id);
    if (!Number.isInteger(id) || id <= 0) {
        res.status(400).json({ success: false, message: 'Invalid notification id' });
        return;
    }
    if (!(await NotificationModel.markRead(authUserId(res), id))) {
        res.status(404).json({ success: false, message: 'Notification not found' });
        return;
    }
    res.json({ success: true, data: { notification_id: id, is_read: true } });
};

// "Mark All as Read" on the notifications page.
export const markAllNotificationsRead = async (_req: Request, res: Response): Promise<void> => {
    const updated = await NotificationModel.markAllRead(authUserId(res));
    res.json({ success: true, data: { marked_read: updated } });
};
