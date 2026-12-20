// Settings for share links (controllers/share.controller.ts), all optional:
//   APP_DOWNLOAD_URL      where to get the app (the Get the app button)
//   ANDROID_CERT_SHA256   fingerprints of the keys the APKs are signed with,
//                         comma-separated; lets links open the app straight
//                         away (/.well-known/assetlinks.json)
//   ANDROID_PACKAGE       the app's ID, com.kubo.app unless changed
//   PUBLIC_BASE_URL       this server's address as people reach it, when
//                         the Host header does not say (a proxy rewriting it)

export const androidPackage = (): string => process.env.ANDROID_PACKAGE?.trim() || 'com.kubo.app';

/** APP_DOWNLOAD_URL, if it is an https address; null otherwise. */
export const appDownloadUrl = (raw: string | undefined = process.env.APP_DOWNLOAD_URL): string | null => {
    const value = raw?.trim();
    return value && /^https:\/\/\S+$/.test(value) ? value : null;
};

/** The fingerprints in ANDROID_CERT_SHA256 that look like one: 32 hex bytes with colons. */
export const androidCertFingerprints = (raw: string | undefined = process.env.ANDROID_CERT_SHA256): string[] =>
    (raw ?? '')
        .split(',')
        .map((value) => value.trim().toUpperCase())
        .filter((value) => /^([0-9A-F]{2}:){31}[0-9A-F]{2}$/.test(value));
