import { Request, Response } from "express";
import { PasswordResetModel } from "#models/password-reset.model";
import { UserModel } from "#models/user.model";
import { canSendMail, resetCodeMail, sendMail } from "#services/mail.service";
import { checkResetCode, createResetCode, resetPassword, RESET_CODE_MINUTES } from "#services/password-reset.service";
import { signedInAnswer } from "#services/session.service";
import { disconnectUser } from "#services/socket.service";
import { hashPassword } from "#utils/password";
import { passwordPolicyError } from "#utils/password-policy";
import { reportError } from "#services/error-report.service";

const bodyText = (value: unknown): string => (typeof value === 'string' ? value.trim() : '');

// POST /auth/password-reset { email, language }: emails a code. The answer
// is the same, and as quick, whether or not the email has an account, so
// this cannot be used to find out who is on Kubo. An account made with
// Google has no password yet; this gives it one, as reading the inbox
// proves the same thing Google did.
export const requestPasswordReset = async (req: Request, res: Response): Promise<void> => {
    const email = bodyText(req.body?.email).toLowerCase();
    if (!email.includes('@')) {
        res.status(400).json({ success: false, message: 'Enter the email of your Kubo account' });
        return;
    }
    if (!canSendMail()) {
        console.error('POST /auth/password-reset: BREVO_API_KEY and MAIL_FROM are not set in backend/.env');
        res.status(503).json({ success: false, message: 'Password reset is not available right now' });
        return;
    }
    const language = req.body?.language === 'fil' ? 'fil' : 'en';
    void sendCode(email, language).catch((error) => {
        console.error('Could not send a password reset code:', error);
        reportError('Password reset email not sent', error);
    });
    res.json({ success: true, data: { expires_in_minutes: RESET_CODE_MINUTES } });
};

async function sendCode(email: string, language: string): Promise<void> {
    const user = await UserModel.findByEmail(email);
    // A deleted account keeps its row, under an address that is not real.
    if (!user || !(await UserModel.isActive(user.user_id))) return;
    const code = await createResetCode(user.user_id, PasswordResetModel);
    await sendMail(resetCodeMail(user.email, code, RESET_CODE_MINUTES, language));
}

const WRONG_CODE = 'That code is wrong or has expired. Check your newest email from Kubo, or ask for a new code.';

// POST /auth/password-reset/verify { email, code }: whether the code is
// right, before the app asks for the new password. The code stays live for
// /confirm, which checks it again.
export const verifyResetCode = async (req: Request, res: Response): Promise<void> => {
    const email = bodyText(req.body?.email).toLowerCase();
    const code = bodyText(req.body?.code);
    const user = /^\d{6}$/.test(code) ? await UserModel.findByEmail(email) : undefined;
    if (!user || !(await checkResetCode(user.user_id, code, PasswordResetModel))) {
        res.status(400).json({ success: false, message: WRONG_CODE });
        return;
    }
    res.json({ success: true, data: { expires_in_minutes: RESET_CODE_MINUTES } });
};

// POST /auth/password-reset/confirm { email, code, new_password }: sets the
// password and answers like login, so the app goes straight in. Every other
// device is signed out, as with a password change.
export const confirmPasswordReset = async (req: Request, res: Response): Promise<void> => {
    const email = bodyText(req.body?.email).toLowerCase();
    const code = bodyText(req.body?.code);
    const newPassword = typeof req.body?.new_password === 'string' ? req.body.new_password : '';
    // Before the code is looked at, so a weak password does not use up a try.
    const passwordError = passwordPolicyError(newPassword);
    if (passwordError) {
        res.status(400).json({ success: false, message: passwordError });
        return;
    }
    const wrongCode = (): void => { res.status(400).json({ success: false, message: WRONG_CODE }); };
    const user = /^\d{6}$/.test(code) ? await UserModel.findByEmail(email) : undefined;
    if (!user || !(await resetPassword(user.user_id, code, () => hashPassword(newPassword), PasswordResetModel))) {
        wrongCode();
        return;
    }
    disconnectUser(user.user_id);
    const account = await UserModel.findLoginByEmail(email);
    if (!account) {
        wrongCode();
        return;
    }
    res.json({ success: true, data: await signedInAnswer(account.user, account.tokenVersion) });
};
