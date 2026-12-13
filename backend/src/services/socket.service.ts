import { Server as HttpServer } from "http";
import { Server } from "socket.io";
import { TokenPayload, verifyToken } from "#utils/token";
import { isSessionCurrent } from "#services/session.service";
import { sessionBudgetKey, socketHandshakeAllowed } from "#middleware/rateLimiter";

// Push channel only: clients never send chat over the socket (that goes
// through REST so there is one write path with normal HTTP errors). Each
// connection joins exactly one room, user:<id>, and the server picks the
// recipients of every event, so there are no per-room permissions to check.

let io: Server | undefined;

const userRoom = (userId: number): string => `user:${userId}`;

export function initSocket(httpServer: HttpServer): Server {
    io = new Server(httpServer, { cors: { origin: '*' } });

    // The token comes in the handshake `auth` field, not the URL, so it never
    // lands in access logs.
    io.use(async (socket, next) => {
        const token = socket.handshake.auth?.token;
        const payload = typeof token === 'string' ? verifyToken(token) : undefined;
        if (payload && !socketHandshakeAllowed(sessionBudgetKey(payload.sub, payload.ver))) {
            next(new Error('rate_limited'));
            return;
        }
        try {
            if (!payload || !(await isSessionCurrent(payload))) {
                next(new Error('unauthorized'));
                return;
            }
        } catch (error) {
            next(error instanceof Error ? error : new Error(String(error)));
            return;
        }
        socket.data.userId = payload.sub;
        socket.data.session = payload;
        next();
    });

    io.on('connection', (socket) => {
        socket.join(userRoom(socket.data.userId as number));
        // Checked once more now that the socket is in the room. A password
        // change that committed after the handshake's check sees this socket
        // when it calls disconnectUser; one that committed before that is
        // seen here. Either way no socket of a revoked token stays.
        isSessionCurrent(socket.data.session as TokenPayload)
            .then((current) => { if (!current) socket.disconnect(true); })
            .catch(() => socket.disconnect(true));
    });

    return io;
}

/**
 * Drops every live connection of a user whose sessions were just revoked
 * (password change); a token is only checked when a socket connects, so
 * without this an old device would keep receiving chat. The device that
 * made the change reconnects with its new token.
 */
export function disconnectUser(userId: number): void {
    io?.in(userRoom(userId)).disconnectSockets(true);
}

/** Emits to every connected device of each user. No-op before initSocket(). */
export function emitToUsers(userIds: number[], event: string, payload: unknown): void {
    if (!io) return;
    io.to([...new Set(userIds)].map(userRoom)).emit(event, payload);
}
