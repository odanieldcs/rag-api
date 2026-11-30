import type { NextFunction, Request, Response } from "express";
import { z } from "zod";
import { AppError } from "../errors/AppError.js";

export function validateBody<T extends z.ZodTypeAny>(schema: T) {
	return (req: Request, res: Response, next: NextFunction) => {
		try {
			const validated = schema.parse(req.body);
			req.body = validated;
			next();
		} catch (error) {
			if (error instanceof z.ZodError) {
				const messages = error.issues.map((err) => ({
					field: err.path.join("."),
					message: err.message,
				}));
				throw new AppError(400, "Erro de validação", true, messages);
			}
			next(error);
		}
	};
}
