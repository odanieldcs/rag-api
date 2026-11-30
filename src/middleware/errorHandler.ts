import type { NextFunction, Request, Response } from "express";
import { AppError } from "../errors/AppError.js";

export function errorHandler(
	// Express passes whatever was thrown or given to next(), not only AppError
	err: unknown,
	req: Request,
	res: Response,
	next: NextFunction,
) {
	if (err instanceof AppError) {
		return res.status(err.statusCode).json({
			success: false,
			message: err.message,
			details: err.details || undefined,
		});
	}

	console.error("Unexpected error:", err);

	return res.status(500).json({
		success: false,
		message: "Internal Server Error",
	});
}
