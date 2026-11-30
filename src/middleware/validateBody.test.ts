import express from "express";
import request from "supertest";
import { describe, expect, it } from "vitest";
import { z } from "zod";
import { querySchema } from "../schemas/index.js";
import { errorHandler } from "./errorHandler.js";
import { validateBody } from "./validateBody.js";

// Echoes the validated body, so the tests see what the route handlers receive.
function appValidating(schema: z.ZodTypeAny) {
	const app = express();
	app.use(express.json());
	app.post("/", validateBody(schema), (req, res) => {
		res.json(req.body);
	});
	app.use(errorHandler);
	return app;
}

describe("validateBody", () => {
	it("reports every issue as a 400, with nested paths joined by dots", async () => {
		const schema = z.object({
			name: z.string(),
			address: z.object({ zip: z.string() }),
		});

		const response = await request(appValidating(schema))
			.post("/")
			.send({ name: 1, address: { zip: 2 } });

		expect(response.status).toBe(400);
		expect(response.body.details).toEqual([
			{ field: "name", message: expect.any(String) },
			{ field: "address.zip", message: expect.any(String) },
		]);
	});
});

describe("validateBody(querySchema)", () => {
	const app = appValidating(querySchema);

	// The same cases the smoke test runs against /query, /rag and /rag/stream.
	it.each([
		["missing question", {}, "question", "Question is required"],
		["question is not a string", { question: 123 }, "question", "Question must be a string"],
		["question is only spaces", { question: "   " }, "question", "Question cannot be empty"],
		["question with 501 characters", { question: "a".repeat(501) }, "question", "Question cannot exceed 500 characters"],
		["topK 0", { question: "x", topK: 0 }, "topK", "topK must be at least 1"],
		["topK 2.5", { question: "x", topK: 2.5 }, "topK", "topK must be an integer"],
	])("rejects %s with 400", async (_name, body, field, message) => {
		const response = await request(app).post("/").send(body);

		expect(response.status).toBe(400);
		expect(response.body.details).toEqual([{ field, message }]);
	});

	it("trims the question and defaults topK to 3", async () => {
		const response = await request(app)
			.post("/")
			.send({ question: "  What was the revenue?  " });

		expect(response.status).toBe(200);
		expect(response.body).toEqual({ question: "What was the revenue?", topK: 3 });
	});

	it("keeps topK at the maximum of 10", async () => {
		const response = await request(app).post("/").send({ question: "x", topK: 10 });

		expect(response.status).toBe(200);
		expect(response.body).toEqual({ question: "x", topK: 10 });
	});
});
