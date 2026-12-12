import { Router } from "express";
import { googleLogin, login, me } from "#controllers/auth.controller";
import { createUser } from "#controllers/user.controller";
import { requireAuth } from "#middleware/auth.middleware";
import { googleLoginLimiter, loginAccountLimiter, loginIpLimiter, registerLimiter, takenEmailLimiter } from "#middleware/rateLimiter";

const router = Router();

router.post('/login', loginIpLimiter, loginAccountLimiter, login);
router.post('/google', googleLoginLimiter, googleLogin);
router.post('/register', registerLimiter, takenEmailLimiter, createUser);
router.get('/me', requireAuth, me);

export default router;
