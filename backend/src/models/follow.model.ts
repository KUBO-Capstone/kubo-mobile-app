import { pool } from "#database/pg";
import { fromMediaColumn } from "#controllers/upload.controller";

// Who follows whom (user_follows in database/migrations/005). The Following
// and Followers numbers on a profile are counted from here, never stored.

export interface FollowSummary {
    followers_count: number;
    following_count: number;
    // Whether the viewer follows this user; false for a signed-out viewer
    // and on the viewer's own profile.
    is_following: boolean;
}

export type FollowDirection = 'followers' | 'following';

// One account in a Followers or Following list. Only what the header of a
// profile shows anyway: name and photo.
export interface FollowListEntry {
    user_id: number;
    first_name: string;
    last_name: string;
    profile_photo_url: string | null;
    // Whether the viewer follows this account; false for a signed-out viewer.
    is_following: boolean;
    followed_at: string;
}

export const FollowModel = {
    // Who follows `userId` ('followers') or whom `userId` follows
    // ('following'), most recent first. Deleted accounts are left out.
    async list(userId: number, direction: FollowDirection, viewerId?: number): Promise<FollowListEntry[]> {
        const [matchColumn, otherColumn] = direction === 'followers'
            ? ['followee_id', 'follower_id']
            : ['follower_id', 'followee_id'];
        const { rows } = await pool.query(`
            SELECT u.user_id, u.first_name, u.last_name, u.profile_photo_key AS profile_photo_url,
                   EXISTS (SELECT 1 FROM user_follows v WHERE v.follower_id = $2 AND v.followee_id = u.user_id) AS is_following,
                   f.created_at AS followed_at
            FROM user_follows f
            JOIN users u ON u.user_id = f.${otherColumn}
            WHERE f.${matchColumn} = $1 AND u.deleted_at IS NULL
            ORDER BY f.created_at DESC
            LIMIT 500
        `, [userId, viewerId ?? null]);
        return rows.map((row) => ({
            user_id: Number(row.user_id),
            first_name: row.first_name,
            last_name: row.last_name,
            profile_photo_url: typeof row.profile_photo_url === "string" ? fromMediaColumn(row.profile_photo_url) : null,
            is_following: row.is_following === true,
            followed_at: row.followed_at instanceof Date ? row.followed_at.toISOString() : String(row.followed_at),
        }));
    },

    // Following someone twice is the same as following them once.
    async follow(followerId: number, followeeId: number): Promise<void> {
        await pool.query(`INSERT INTO user_follows (follower_id, followee_id) VALUES ($1, $2) ON CONFLICT DO NOTHING`,
            [followerId, followeeId]);
    },

    async unfollow(followerId: number, followeeId: number): Promise<void> {
        await pool.query(`DELETE FROM user_follows WHERE follower_id = $1 AND followee_id = $2`, [followerId, followeeId]);
    },

    // The counts for `userId`'s profile, as `viewerId` sees it.
    async summary(userId: number, viewerId?: number): Promise<FollowSummary> {
        const { rows: [row] } = await pool.query(`
            SELECT (SELECT COUNT(*) FROM user_follows WHERE followee_id = $1) AS followers_count,
                   (SELECT COUNT(*) FROM user_follows WHERE follower_id = $1) AS following_count,
                   EXISTS (SELECT 1 FROM user_follows WHERE follower_id = $2 AND followee_id = $1) AS is_following
        `, [userId, viewerId ?? null]);
        return {
            followers_count: Number(row.followers_count),
            following_count: Number(row.following_count),
            is_following: row.is_following === true,
        };
    },
};
