import express from "express";
import request from "supertest";
import { describe, expect, it, vi } from "vitest";
import { AppError } from "../errors/AppError.js";
import { errorHandler } from "./errorHandler.js";

function appThrowing(error: unknown) {
	const app = express();
	app.get("/", () => {
		throw error;
	});
	app.use(errorHandler);
	return app;
}

describe("errorHandler", () => {
	it("responds with the AppError status, message and details", async () => {
		const details = [{ field: "question", message: "Question is required" }];

		const response = await request(
			appThrowing(new AppError(400, "Erro de validação", true, details)),
		).get("/");

		expect(response.status).toBe(400);
		expect(response.body).toEqual({
			success: false,
			message: "Erro de validação",
			details,
		});
	});

	it("leaves details out when the AppError has none", async () => {
		const response = await request(
			appThrowing(new AppError(400, "Nenhum arquivo enviado")),
		).get("/");

		expect(response.status).toBe(400);
		expect(response.body).toEqual({
			success: false,
			message: "Nenhum arquivo enviado",
		});
	});

	it("turns an unknown error into a generic 500 and logs it", async () => {
		const consoleError = vi
			.spyOn(console, "error")
			.mockImplementation(() => {});
		const error = new Error("database password is hunter2");

		const response = await request(appThrowing(error)).get("/");

		expect(response.status).toBe(500);
		expect(response.body).toEqual({
			success: false,
			message: "Internal Server Error",
		});
		expect(consoleError).toHaveBeenCalledWith(expect.anything(), error);
	});
});
