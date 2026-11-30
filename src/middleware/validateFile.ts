import type { NextFunction, Request, Response } from "express";
import { z } from "zod";
import { AppError } from "../errors/AppError.js";
import { fileUploadSchema } from "../schemas/index.js";

export function validateFile(req: Request, res: Response, next: NextFunction) {
	try {
		if (!req.file) {
			throw new AppError(400, "Nenhum arquivo enviado");
		}

		fileUploadSchema.parse({
			mimeType: req.file.mimetype,
			size: req.file.size,
			originalName: req.file.originalname,
		});

		next();
	} catch (error) {
		if (error instanceof z.ZodError) {
			const message = error.issues[0]?.message || "Arquivo inválido";
			throw new AppError(400, message);
		}
		next(error);
	}
}
