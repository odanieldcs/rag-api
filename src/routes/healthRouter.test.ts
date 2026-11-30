import request from "supertest";
import { describe, expect, it } from "vitest";
import { createApp } from "../app.js";

describe("GET /health", () => {
	it("responds 200 with OK", async () => {
		const response = await request(createApp()).get("/health");

		expect(response.status).toBe(200);
		expect(response.text).toBe("OK");
	});
});
