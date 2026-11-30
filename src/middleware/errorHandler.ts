import type { NextFunction, Request, Response } from "express";
import { AppError } from "../errors/AppError.js";

export function errorHandler(
	err: AppError,
	req: Request,
	res: Response,
	next: NextFunction,
) {
	if (err instanceof AppError) {
		return res.status(err.statusCode).json({
			success: false,
			message: err.message,
			...(err.details && { details: err.details }), // include details when present
		});
	}

	console.error("Unexpected error:", err);

	return res.status(500).json({
		success: false,
		message: "Internal Server Error",
	});
}
