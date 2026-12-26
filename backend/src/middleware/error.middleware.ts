import { ErrorRequestHandler } from "express";
import { reportError } from "#services/error-report.service";

type ErrorWithStatus = {
	status?: number;
	statusCode?: number;
	message?: string;
	expose?: boolean;
};

export const errorHandler: ErrorRequestHandler = (error, req, res, _next): void => {
	// Postgres refuses text longer than its varchar column (SQLSTATE 22001).
	// Controllers check the limits they know about; this turns any they miss
	// into a 400 instead of a 500.
	if ((error as { code?: unknown } | null)?.code === '22001') {
		res.status(400).json({ success: false, message: "One of the fields is too long" });
		return;
	}

	const normalizedError = error as ErrorWithStatus;
	const statusCode = normalizedError.statusCode ?? normalizedError.status ?? 500;
	// A request error (a malformed JSON body, one too large) says what was
	// wrong with it, and so does an error written to be shown (`expose`, the
	// http-errors convention). Any other failure never goes out as is: a
	// database or AWS message can name hosts, tables, constraints and the
	// values that clashed. The log keeps the whole error.
	const shown = normalizedError.expose ?? statusCode < 500;
	const message = shown && normalizedError.message ? normalizedError.message : "Internal server error";

	console.error(error);
	if (statusCode >= 500) reportError("A request failed", error, { req, status: statusCode });

	res.status(statusCode).json({
		success: false,
		message,
	});
};
