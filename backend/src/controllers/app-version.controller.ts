import { GetObjectCommand } from "@aws-sdk/client-s3";
import { getSignedUrl } from "@aws-sdk/s3-request-presigner";
import { Request, Response } from "express";
import { requireEnv, s3 } from "#config/aws";
import { AppRelease, readAppRelease } from "#config/app-release";

// The app's update check. The APK is in the private bucket, so each answer
// carries a fresh signed link to it, good for an hour: long enough to
// download, short enough that a link passed around stops working. Its
// settings are in config/app-release.ts.

const downloadLifetimeSeconds = 60 * 60;

/** A signed link that downloads [release]'s APK as kubo.apk. */
export const apkDownloadUrl = (release: AppRelease): Promise<string> =>
    getSignedUrl(s3, new GetObjectCommand({
        Bucket: requireEnv('S3_BUCKET'),
        Key: release.apkKey,
        // Whatever type the upload was given, phones see an APK.
        ResponseContentType: 'application/vnd.android.package-archive',
        ResponseContentDisposition: 'attachment; filename="kubo.apk"',
    }), { expiresIn: downloadLifetimeSeconds });

/**
 * GET /api/app/version: the latest app, or null when none is set. Public:
 * the login screen checks too.
 */
export const getAppVersion = async (_req: Request, res: Response): Promise<void> => {
    const { release } = readAppRelease();
    res.set('Cache-Control', 'no-store');
    if (!release) {
        res.json({ success: true, data: null });
        return;
    }
    res.json({
        success: true,
        data: {
            version: release.version,
            build: release.build,
            minimumBuild: release.minimumBuild,
            notes: release.notes,
            downloadUrl: await apkDownloadUrl(release),
        },
    });
};

/**
 * GET /app/download: the latest APK, for a browser. What APP_DOWNLOAD_URL
 * can point at, so the share page's Get the app button always gives the
 * latest one.
 */
export const downloadApp = async (_req: Request, res: Response): Promise<void> => {
    const { release } = readAppRelease();
    if (!release) {
        res.status(404).type('text/plain').send('The app is not available for download yet.');
        return;
    }
    res.set('Cache-Control', 'no-store');
    res.redirect(302, await apkDownloadUrl(release));
};
