import { Router } from "express";
import { googleLogin, login, me } from "#controllers/auth.controller";
import { confirmPasswordReset, requestPasswordReset, verifyResetCode } from "#controllers/password-reset.controller";
import { createUser } from "#controllers/user.controller";
import { requireAuth } from "#middleware/auth.middleware";
import {
    googleLoginLimiter, loginAccountLimiter, loginIpLimiter, registerLimiter, resetConfirmLimiter,
    resetRequestAccountLimiter, resetRequestIpLimiter, takenEmailLimiter,
} from "#middleware/rateLimiter";

const router = Router();

router.post('/login', loginIpLimiter, loginAccountLimiter, login);
router.post('/google', googleLoginLimiter, googleLogin);
router.post('/register', registerLimiter, takenEmailLimiter, createUser);
// Forgot password: a code by email, the code checked, then the code with the
// new password. Wrong codes on /verify and /confirm count toward one limit.
router.post('/password-reset', resetRequestIpLimiter, resetRequestAccountLimiter, requestPasswordReset);
router.post('/password-reset/verify', resetConfirmLimiter, verifyResetCode);
router.post('/password-reset/confirm', resetConfirmLimiter, confirmPasswordReset);
router.get('/me', requireAuth, me);

export default router;
