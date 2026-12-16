import { Router } from "express";
import { requireAuth } from "#middleware/auth.middleware";
import {
    getNotifications,
    getUnreadNotificationCount,
    markAllNotificationsRead,
    markNotificationRead,
    registerDevice,
    removeDevice,
} from "#controllers/notification.controller";

const router = Router();
router.use(requireAuth);
router.get('/', getNotifications);
router.get('/unread-count', getUnreadNotificationCount);
// The phone's push address: sent on sign-in, taken back on sign-out.
router.post('/devices', registerDevice);
router.delete('/devices', removeDevice);
router.patch('/read', markAllNotificationsRead);
router.patch('/:id/read', markNotificationRead);

export default router;
