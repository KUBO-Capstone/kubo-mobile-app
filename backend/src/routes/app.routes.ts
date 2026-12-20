import { Router } from "express";
import { getAppVersion } from "#controllers/app-version.controller";

// The app itself: which version is the latest, for its update check. The
// browser download is /app/download (app.ts).
const router = Router();

router.get('/version', getAppVersion);

export default router;
