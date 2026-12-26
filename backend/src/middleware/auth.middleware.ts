import { NextFunction, Request, Response } from "express";
import { UserModel } from "#models/user.model";
import { authenticate, authenticateSession } from "#services/session.service";

declare global {
    namespace Express {
        interface Request {
            authUserId?: number;
        }
    }
}

const bearerToken = (req: Request): string | undefined => {
    const [scheme, token] = (req.headers.authorization ?? '').split(' ');
    return scheme === 'Bearer' && token ? token : undefined;
};

/**
 * Answers a request whose token is no good: forged, expired, revoked
 * (password changed) or a deleted account. The header is the standard way
 * (RFC 6750) to say that rather than "you may not do this". The app keeps
 * its session between launches and signs the user out when it sees this, and
 * only this: other 401s (a wrong current password, say) leave it alone.
 */
export const refuseSession = (res: Response): void => {
    res.set('WWW-Authenticate', 'Bearer error="invalid_token"');
    res.status(401).json({ success: false, message: 'Your session has expired. Please log in again.' });
};

export const requireAuth = async (req: Request, res: Response, next: NextFunction): Promise<void> => {
    const session = await authenticateSession(bearerToken(req));
    if (session === undefined) {
        refuseSession(res);
        return;
    }
    req.authUserId = session.sub;
    res.locals.userId = session.sub;
    res.locals.tokenVersion = session.ver;
    next();
};

export const attachAuth = async (req: Request, _res: Response, next: NextFunction): Promise<void> => {
    const userId = await authenticate(bearerToken(req));
    if (userId !== undefined) req.authUserId = userId;
    next();
};

/**
 * After requireAuth: only accounts whose role is 'admin' now. Read from the
 * database, not the token, so taking the role away takes effect at once.
 */
export const requireAdmin = async (req: Request, res: Response, next: NextFunction): Promise<void> => {
    const user = req.authUserId === undefined ? undefined : await UserModel.findById(req.authUserId);
    if (user?.role !== 'admin') {
        res.status(403).json({ success: false, message: 'Only administrators can do this' });
        return;
    }
    next();
};

export const requireOwner = (req: Request<{ id: string }>, res: Response, next: NextFunction): void => {
    const requestedUserId = Number(req.params.id);
    if (!Number.isInteger(requestedUserId) || requestedUserId !== req.authUserId) {
        res.status(403).json({ success: false, message: 'You can only change your own profile' });
        return;
    }
    next();
};

export const authUserId = (res: Response): number => res.locals.userId as number;
