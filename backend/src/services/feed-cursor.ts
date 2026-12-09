// The explore feed's page cursor (ProductModel.findFeedPage): the last row's
// sort key, "<1 available | 0 sold out>.<created_at in ms>.<product_id>".
// Opaque to the app, which only passes back the next_cursor it was given.

export interface FeedCursor {
    available: boolean;
    createdAtMs: number;
    productId: number;
}

export function feedCursorOf(row: Record<string, unknown>): string {
    const created = row.created_at instanceof Date ? row.created_at : new Date(String(row.created_at));
    return `${row.status === 'available' ? 1 : 0}.${created.getTime()}.${Number(row.product_id)}`;
}

/** The cursor in [cursor], or null when it is not one. */
export function parseFeedCursor(cursor: string | null | undefined): FeedCursor | null {
    const match = /^([01])\.(\d{1,15})\.(\d{1,10})$/.exec(cursor ?? '');
    if (!match) return null;
    const productId = Number(match[3]);
    // product_id is a Postgres integer; anything outside it is not a row.
    if (productId < 1 || productId > 2_147_483_647) return null;
    return { available: match[1] === '1', createdAtMs: Number(match[2]), productId };
}
