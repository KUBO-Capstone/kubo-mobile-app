// LIKE treats % and _ as wildcards; typed text has to match them literally.
// Postgres's default LIKE escape character is the backslash.
export const escapeLike = (text: string): string => text.replace(/[\\%_]/g, '\\$&');

/** Matches [text] anywhere, taken literally. */
export const likePattern = (text: string): string => `%${escapeLike(text)}%`;
