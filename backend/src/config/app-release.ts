// The latest Android app, for the app's update check (GET /api/app/version)
// and the download link (GET /app/download). Set on the server when a new
// APK is uploaded (docs/app_updates.md):
//   APP_LATEST_VERSION   the new APK's version, as in pubspec.yaml: 1.0.1+2
//   APP_APK_KEY          where it is in S3_BUCKET: app/kubo-1.0.1-2.apk
//   APP_MINIMUM_BUILD    optional: older builds must update before going on
//   APP_RELEASE_NOTES    optional: one or two lines on what changed

export type AppRelease = {
    /** What people see, e.g. 1.0.1. */
    version: string;
    /** What the app compares: pubspec's number after the +, Android's versionCode. */
    build: number;
    /** Builds below this have to update. Never above [build], so the latest always passes. */
    minimumBuild: number;
    notes: string;
    apkKey: string;
};

const versionPattern = /^(\d+\.\d+\.\d+)\+(\d+)$/;
const apkKeyPattern = /^app\/[A-Za-z0-9._-]+\.apk$/;

/**
 * The release the settings describe, or null when there is none: either
 * setting missing or not in its form. [problem] says what is wrong with
 * settings that are there, for the startup log.
 */
export const readAppRelease = (env: NodeJS.ProcessEnv = process.env): { release: AppRelease | null; problem?: string } => {
    const rawVersion = env.APP_LATEST_VERSION?.trim();
    const apkKey = env.APP_APK_KEY?.trim();
    if (!rawVersion && !apkKey) return { release: null };
    const match = rawVersion ? versionPattern.exec(rawVersion) : null;
    if (!match) return { release: null, problem: 'APP_LATEST_VERSION must look like 1.0.1+2 (the version line of pubspec.yaml)' };
    if (!apkKey || !apkKeyPattern.test(apkKey)) return { release: null, problem: 'APP_APK_KEY must be the APK\'s key in the bucket, like app/kubo-1.0.1-2.apk' };
    const build = Number(match[2]);
    const minimum = Number(env.APP_MINIMUM_BUILD?.trim() || 0);
    return {
        release: {
            version: match[1],
            build,
            minimumBuild: Number.isInteger(minimum) && minimum > 0 ? Math.min(minimum, build) : 0,
            notes: env.APP_RELEASE_NOTES?.trim() ?? '',
            apkKey,
        },
    };
};
