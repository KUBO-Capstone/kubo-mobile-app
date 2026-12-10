// How names and other profile text are saved, so they read the same on the
// profile, listings, chat and orders whoever typed them and however.
//
// A value typed all in lower case ("juan dela cruz") or all in capitals
// ("JUAN DELA CRUZ") is turned into title case ("Juan Dela Cruz"). A value
// that already mixes cases ("McArthur", "dela Cruz") is the person's own
// spelling and is kept. Runs of spaces collapse to one.
//
// The title case matches Postgres initcap(), which migration 012 used on the
// rows saved before this: a word is a run of letters and digits, and only its
// first character is upper case ("o'brien" -> "O'Brien", "3a" -> "3a").
// frontend/lib/core/utils/name_format.dart does the same in the app.
//
// A combining mark (the accent of an "é" typed as "e" + U+0301) belongs to
// the letter before it, so it neither ends nor starts a word; initcap()
// treats it as a break, which only matters for rows typed that way.

const wordCharacter = /[\p{L}\p{N}]/u;
const combiningMark = /\p{M}/u;
const letter = /\p{L}/u;

export function titleCase(value: string): string {
    let result = '';
    let startOfWord = true;
    for (const character of value) {
        if (combiningMark.test(character)) {
            result += character;
        } else if (wordCharacter.test(character)) {
            result += startOfWord ? character.toLocaleUpperCase() : character.toLocaleLowerCase();
            startOfWord = false;
        } else {
            result += character;
            startOfWord = true;
        }
    }
    return result;
}

/** Trims, collapses spaces, and title-cases a value typed in a single case. */
export function normalizeNameCase(value: string): string {
    const trimmed = value.trim().replace(/\s+/g, ' ');
    if (!letter.test(trimmed)) return trimmed;
    const singleCase = trimmed === trimmed.toLocaleLowerCase() || trimmed === trimmed.toLocaleUpperCase();
    return singleCase ? titleCase(trimmed) : trimmed;
}
